#pragma once
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <functional>
#include <stdexcept>
#include <string>
#include <vector>

namespace fsnv {
using u8=uint8_t;using u16=uint16_t;using u32=uint32_t;using u64=uint64_t;
using Page=std::array<u8,4096>;
using Reply=std::array<u32,10>;
inline void ensure(bool b,const char *m){if(!b)throw std::runtime_error(m);}
template<class T> T get(const void *p,int i=0){T x; memcpy(&x,(const char*)p+i,sizeof x);return x;}
template<class T> void put(void *p,int i,T x){memcpy((char*)p+i,&x,sizeof x);}
struct Params {
  u32 mmio=4, service=30000, gap=2, intr=20, physical_wait=0;
};
struct Queue {
  u64 sq=0,cq=0;
  u32 depth=0,capacity=0,head=0,tail=0,producer=0,consumer=0,phase=1;
  bool enabled=false;
  u32 used()const{return capacity?(producer+capacity-consumer)%capacity:0;}
};
struct Job {
  u32 q=0,head=0,result=0,status=0,done=0;
  u16 cid=0;
  u64 start=0,due=0,prp=0,second=0,third=0;
  std::vector<u8> bytes;
#ifdef SDP_PAUSE
  u64 deferred_lba=0;
  bool deferred=false;
#endif
};
struct Controller {
  Params config;
#ifdef SDP_PAUSE
  bool defer_issue=false;
#endif
  std::function<void(u64,u8*,u32)> read_disk;
  std::function<void(u64)> console;
  Page id{},ns{},pci{};
  Queue queues[2];
  u32 bar=0x50000000,cc=0,aqa=0,mask=0,bs=0;
  u64 asq=0,acq=0,now=0,write_info=0;
  u32 fetched=0,chunk=0,workq=0;
  u64 current_dma=0,dma_ready=0;
  u8 sqe[64]{};
  enum Stage { PICK,FETCH,LIST,PAYLOAD,COMPLETE,NOTIFY } state=PICK;
  std::deque<Job> jobs;
  Job job;
  unsigned reads=0,commits=0,interrupts=0;
  bool hello=false,store=false,active=false;
  u64 irq_due[2]={},irq_count[2]={};
  Controller(Params params,u32 ids,const Page&ctrl,const Page&space):config(params){
    ensure(ids!=0 && (ids&65535)!=65535,"PCI identity");
    put(pci.data(),0,ids);put(pci.data(),8,0x01080201u);
    put(pci.data(),16,bar|4u);put(pci.data(),44,ids);pci[61]=1;
    // Export only features implemented by the mediated interface. Preserve
    // physical vendor, serial, model, firmware, namespace capacity and LBA.
    memcpy(id.data(),ctrl.data(),72);
    id[77]=1;put(id.data(),78,u16(1));put(id.data(),80,0x00010200u);
    id[512]=0x66;id[513]=0x44;id[516]=1;
    memcpy(ns.data(),space.data(),24);
    memcpy(ns.data()+128,space.data()+128+4*(space[26]&15),4);
    ensure((ns[130]==9||ns[130]==12)&&!get<u16>(ns.data(),128)&&
           !(space[26]&0x70)&&get<u64>(ns.data()),"unsupported format");
    bs=1u<<ns[130];
  }
  static void range(u64 a,u32 n,u32 alignment){
    ensure(a>=0x80000000ULL && a<=0x100000000ULL-n && !(a&(alignment-1)),"DMA outside DDR or misaligned");
  }
  bool irq()const{
    return !(mask&1) && !(pci[5]&4) && (irq_count[0]||irq_count[1]);
  }
  void cfg_write(u32 a,u64 value,u8 strobes){
    for(int i=0;i<8;i++)if(strobes&(1u<<i)){
      u32 off=a+i;
      if(off==4||off==5||off==60||(off>=16&&off<20))pci[off]=value>>(8*i);
    }
    bar=get<u32>(pci.data(),16)&0xffffc000;
    put(pci.data(),16,bar|4u);
  }
  u64 load(u32 a)const{
    a&=~7u;
    if(a>=0x60000000 && a<0x61000000)
      return a<0x60001000?get<u64>(pci.data(),a-0x60000000):~0ULL;
    if(!(pci[4]&2)||a<bar||a-bar>=16384)return 0;
    switch(a-bar){
      case 0:return (1ULL<<37)|(10ULL<<24)|(1ULL<<16)|63;
      case 8:return 0x10200ULL|(u64(mask)<<32);
      case 16:return mask|(u64(cc)<<32);
      case 24:return u64((cc&1)|((cc&0xc000)?8:0))<<32;
      case 32:return u64(aqa)<<32;
      case 40:return asq;
      case 48:return acq;
      default:return 0;
    }
  }
  void reg_write(u32 off,u32 x){
    switch(off){
      case 12:mask|=x;return;
      case 16:mask&=~x;return;
      case 20:{
        if((x&1)&&!(cc&1)){
          auto &q=queues[0];
          q.depth=(aqa&4095)+1;q.capacity=((aqa>>16)&4095)+1;
          ensure(q.depth>=2&&q.capacity>=2&&q.depth<=64&&q.capacity<=64&&!(x&0x780),"admin queue geometry");
          range(asq,q.depth*64,4096);range(acq,q.capacity*16,4096);
          q.sq=asq;q.cq=acq;q.enabled=true;
        }
        if(!(x&1)){
          for(auto &q:queues)q=Queue{};
          jobs.clear();active=false;state=PICK;dma_ready=0;mask=0;
          irq_count[0]=irq_count[1]=0;
        }
        cc=x;return;
      }
      case 36:aqa=x;return;
      case 40:asq=(asq&~0xffffffffULL)|x;return;
      case 44:asq=(asq&0xffffffffULL)|(u64(x)<<32);return;
      case 48:acq=(acq&~0xffffffffULL)|x;return;
      case 52:acq=(acq&0xffffffffULL)|(u64(x)<<32);return;
      default:break;
    }
    if(off<4096||off>=4112)return;
    unsigned n=(off-4096)/8;
    auto &q=queues[n];
    ensure((cc&1)&&(pci[4]&4),"doorbell without bus master");
    if(off&4){
      ensure(x<q.capacity && (x+q.capacity-q.consumer)%q.capacity<=q.used(),"bad CQ head");
#ifdef SDP_SUITE132
      if(n==1)fprintf(stderr,"CQ_HEAD t=%lu n=%u slot=%u depth=%u\n",now,(x+q.capacity-q.consumer)%q.capacity,x,q.capacity);
#endif
      q.consumer=x;
      if(!q.used())irq_count[n]=0;
    }else{
      ensure(q.enabled&&x<q.depth,"bad SQ tail");
      // Leave one slot empty so a full queue cannot alias an empty one.
      ensure((x+q.depth-q.tail)%q.depth <= (q.head+q.depth-q.tail-1)%q.depth,"SQ overwrite");
#ifdef SDP_SUITE132
      if(n==1)fprintf(stderr,"SQ_TAIL t=%lu n=%u slot=%u depth=%u\n",now,(x+q.depth-q.tail)%q.depth,x,q.depth);
#endif
      q.tail=x;
    }
  }
  void write(u32 a,u64 value,u8 strobe){
    a&=~7u;
    if(a==0x50fff028){console(value);return;}
    if(a>=0x60000000 && a<0x60001000){cfg_write(a-0x60000000,value,strobe);return;}
    if(!(pci[4]&2)||a<bar||a-bar>=16384)return;
    ensure(strobe==15||strobe==240||strobe==255,"NVMe register width");
    if(strobe&15)reg_write(a-bar,value);
    if(strobe&240)reg_write(a-bar+4,value>>32);
  }
  void decode(){
    auto &q=queues[workq];
    q.head=(q.head+1)%q.depth;
    job=Job{};job.q=workq;job.head=q.head;job.cid=get<u16>(sqe,2);job.start=now;job.due=now;
    u32 op=sqe[0],nsid=get<u32>(sqe,4),d10=get<u32>(sqe,40),d11=get<u32>(sqe,44);
    job.prp=get<u64>(sqe,24);job.second=get<u64>(sqe,32);
    auto &io=queues[1];
    if(sqe[1]||get<u64>(sqe,16))job.status=2;
    else if(workq){
      const u64 lba=get<u64>(sqe,40),blocks=get<u64>(ns.data());
      const u32 len=(u32(get<u16>(sqe,48))+1)*bs;
      if(op!=2)job.status=1;
      else if(nsid!=1||len>8192||lba>=blocks||len/bs>blocks-lba)job.status=2;
      else{
        job.bytes.resize(len);
#ifdef SDP_PAUSE
        if(defer_issue){job.deferred=true;job.deferred_lba=lba;}
        else
#endif
        read_disk(lba,job.bytes.data(),len);
        reads++;job.due+=config.service;
        fprintf(stderr,"NVME_READ q=1 cid=%u lba=%lu bytes=%u fetch=%lu due=%lu\n",job.cid,lba,len,now,job.due);
      }
    }else switch(op){
      case 6:
        if((d10&255)==1)job.bytes.assign(id.begin(),id.end());
        else if((d10&255)==0 && nsid==1)job.bytes.assign(ns.begin(),ns.end());
        else if((d10&255)==2){job.bytes.resize(4096);job.bytes[0]=nsid==0;}
        else job.status=2;
        break;
      case 5:case 1:{
        u32 depth=(d10>>16)+1;
        if((d10&65535)!=1||depth<2||depth>64||!(d11&1)){job.status=2;break;}
        range(job.prp,depth*(op==5?16:64),4096);
        if(op==5 && !io.capacity){io=Queue{};io.cq=job.prp;io.capacity=depth;}
        else if(op==1 && (d11>>16)==1 && io.capacity && !io.enabled){io.sq=job.prp;io.depth=depth;io.enabled=true;}
        else job.status=2;
        break;
      }
      case 0:case 4:
        if((d10&65535)!=1 || (op==0 ? !io.enabled : (!io.capacity || io.enabled)) ||
           std::any_of(jobs.begin(),jobs.end(),[](const Job& j){return j.q==1;}))job.status=2;
        else if(op==0){io.enabled=false;io.head=io.tail=0;}
        else {io=Queue{};irq_count[1]=0;}
        break;
      case 9:case 10:
        if((d10&255)!=7&&(d10&255)!=11)job.status=2;
        break;
      case 12:state=PICK;return; // AER remains outstanding until controller reset.
      default:job.status=1;
    }
    if(!job.bytes.empty()){
      u32 first=std::min<u32>(job.bytes.size(),4096-(job.prp&4095));
      range(job.prp,first,4);
      if(job.bytes.size()>first+4096){
        range(job.second,16,8);ensure((job.second&31)<=16,"PRP list crosses beat");
        state=LIST;return;
      }
      if(job.bytes.size()>first)range(job.second,job.bytes.size()-first,4096);
    }
    enqueue();
  }
  void enqueue(){jobs.push_back(std::move(job));state=PICK;}
  void schedule(Reply &r,u64 due){r[9]|=1u<<28;put(r.data(),0,due);}
  void dma(Reply &r,u64 a,u32 size,const void *data=nullptr){
    range(a,1u<<size,1u<<size);
    r[9]|=((data?3u:2u)<<28)|size;r[8]=a;current_dma=a;
    if(data)memcpy((u8*)r.data()+(a&31),data,1u<<size);
  }
  void poll(Reply &r){
    // MMIO can wake the target scheduler early, including between two DMA beats.
    if(now<dma_ready){schedule(r,dma_ready);return;}
    if(state==PICK){
      u64 earliest=UINT64_MAX;
      for(auto it=jobs.begin();it!=jobs.end();++it){
        auto &q=queues[it->q];
        if(q.used()+1>=q.capacity)continue;
        if(it->due>now){earliest=std::min(earliest,it->due);continue;}
        job=std::move(*it);jobs.erase(it);
#ifdef SDP_PAUSE
        if(job.deferred){
          read_disk(job.deferred_lba,job.bytes.data(),job.bytes.size());
          job.deferred=false;
        }
#endif
        state=job.bytes.empty()?COMPLETE:PAYLOAD;break;
      }
      if(state==PICK){
        for(unsigned n:{0u,1u}){
          auto &q=queues[n];
          if(q.enabled&&q.tail!=q.head&&jobs.size()<128){
            workq=n;state=FETCH;fetched=0;break;
          }
        }
      }
      if(state==PICK){
        if(earliest!=UINT64_MAX)schedule(r,earliest);
        return;
      }
    }
    auto &q=queues[job.q];
    switch(state){
      case FETCH:dma(r,queues[workq].sq+64*queues[workq].head+fetched,5);break;
      case LIST:dma(r,job.second&~31ULL,5);break;
      case PAYLOAD:{
        u32 offset=job.done;
        u32 first=4096-(job.prp&4095);
        u64 dest=offset<first?job.prp+offset:offset<first+4096?job.second+offset-first:job.third+offset-first-4096;
        unsigned size=5;
        while((dest&((1u<<size)-1)) || job.bytes.size()-offset<(1u<<size))--size;
        ensure(size>=2,"DMA width");
        chunk=1u<<size;
        dma(r,dest,size,job.bytes.data()+offset);break;
      }
      case COMPLETE:{
        u32 cqe[4]={job.result,0,job.head|(job.q<<16),u32(job.cid)|(q.phase<<16)|(job.status<<17)};
        dma(r,q.cq+16*q.producer,4,cqe);break;
      }
      case NOTIFY:
        if(now<irq_due[job.q]){schedule(r,irq_due[job.q]);break;}
        if(q.used()){irq_count[job.q]=q.used();interrupts++;}
        fprintf(stderr,"NVME_CQ q=%u cid=%u status=%u irq_cycle=%lu\n",job.q,job.cid,job.status,now);
        state=PICK;schedule(r,now+1);break;
      default:throw std::runtime_error("bad poll");
    }
  }
  Reply event(u32 kind,u64 info,u64 t){
    ensure(t>=now,"target clock reversed");now=t;
    Reply r{};r[9]=1u<<31;
    ensure(hello||kind==1,"missing protocol version");
    ensure(!store||kind==7,"interrupted MMIO store");
    switch(kind){
      case 1:ensure(!hello&&info==0x4e564d450003ULL,"wrong bitstream");hello=true;r[0]=config.mmio;break;
      case 3:put(r.data(),0,load(info));break;
      case 5:ensure(!store,"nested store");store=true;write_info=info;break;
      case 7:
        ensure(store,"orphan store");store=false;
        write(write_info,info,write_info>>32);
        if((cc&1)&&((u32(write_info)-bar)<16384))r[9]|=4u<<28;
        break;
      case 9:poll(r);break;
      case 11:{
        ensure(info==current_dma,"DMA ACK address");
        if(state==PAYLOAD){
          job.done+=chunk;
          if(job.done==job.bytes.size())state=COMPLETE;
          dma_ready=now+config.gap;
          schedule(r,dma_ready);
        }else{
          ensure(state==COMPLETE,"unexpected DMA ACK");
          auto &q=queues[job.q];
          if(++q.producer==q.capacity){q.producer=0;q.phase^=1;}
          if(job.q&&!job.status)commits++;
          state=NOTIFY;irq_due[job.q]=now+config.intr;schedule(r,irq_due[job.q]);
        }
        break;
      }
      case 15:case 17:case 19:case 21:{
        ensure(state==FETCH||state==LIST,"unexpected DMA read");
        ensure((fetched%32)==4*(kind-15),"DMA read order");
        put(sqe,fetched,info);fetched+=8;
        if(kind!=21)break;
        if(state==FETCH && fetched==64){fetched=0;decode();}
        else if(state==LIST){
          auto i=job.second&31;
          job.second=get<u64>(sqe,i);job.third=get<u64>(sqe,i+8);
          range(job.second,4096,4096);range(job.third,4096,4096);
          enqueue();
        }
        dma_ready=now+config.gap;
        schedule(r,dma_ready);break;
      }
      default:throw std::runtime_error("unexpected bridge event or DMA error");
    }
    if(irq())r[9]|=1u<<27;
    return r;
  }
};
}
