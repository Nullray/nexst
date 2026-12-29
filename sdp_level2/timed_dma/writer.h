#pragma once
#include "controller.h"
namespace fsnv {
struct WriteConfig { u32 window=8,burst=2,period=1; };
// word0..7 are retained until overwritten. Scope the cache to one payload:
// other bridge replies can overwrite any word between requests.
struct StageRegisters {
  Reply prev{};
  bool valid=false;
  template<class Put> void append(const Reply& w, Put put){
    for(unsigned i=0;i<8;i++){
      if(!valid || prev[i]!=w[i]){
        put(i,w[i]);
        prev[i]=w[i];
      }
    }
    valid=true;
    put(8,w[8]); // address
    put(9,w[9]); // append strobe, always last
  }
};
struct Transfer {
  u64 dispatch=0,first_b=0,last_b=0,first_w=0,last_w=0,first_aw=0;
  u32 beats=0,bursts=0,peak=0,spacing=0,next=0;
  void report(u32 kind,u64 info,u64 t,WriteConfig cfg){
    ensure(kind==next && kind>=23 && kind<=33,"unordered telemetry");
    next+=2;
    switch(kind){
      case 23:last_b=info;break;
      case 25:first_b=info;break;
      case 27:first_w=info;break;
      case 29:last_w=info;break;
      case 31:first_aw=info;break;
      case 33:
        peak=(info>>27)&31;spacing=(info>>32)&65535;
        ensure((info&511)==beats && ((info>>9)&511)==bursts &&
               ((info>>18)&511)==bursts && peak && peak<=cfg.window &&
               spacing>=cfg.period && first_aw>=dispatch && first_w>=dispatch &&
               first_w<=last_w && last_w<last_b && first_b<=last_b &&
               first_b>first_aw && first_b>first_w && last_b<t,"invalid DMA retirement");
        next=0;
    }
  }
};
template<class Sink> Reply stage_job(const Job& j, WriteConfig cfg, Transfer& x, u64 t,Sink sink){
  ensure(cfg.window>=1 && cfg.window<=16 && cfg.burst>=1 && cfg.burst<=16 &&
    !(cfg.burst&(cfg.burst-1)) && cfg.period>=1 && cfg.period<=65535,"bad writer config");
  ensure(!x.next && !j.done && j.q==1 && j.status==0 && !j.bytes.empty() &&
         j.bytes.size()<=8192 && j.bytes.size()%4==0 && t>=j.due,"bad staged request");
  x=Transfer{};x.dispatch=t;x.next=23;
  u32 first=4096-(j.prp&4095);
  for(u32 off=0;off<j.bytes.size();){
    u64 a=off<first?j.prp+off:off<first+4096?j.second+off-first:j.third+off-first-4096;
    u32 n=std::min<u32>(4096-(a&4095),j.bytes.size()-off);
    u32 size=5;
    while(size>2 && ((a&((1u<<size)-1)) || n<(1u<<size)))--size;
    u32 width=1u<<size;
    u32 count=size==5?cfg.burst:1;
    while(count>1 && (count*width>n || (a&(count*width-1)))) count/=2;
    Controller::range(a,count*width,width);
    ++x.bursts;
    for(unsigned i=0;i<count;++i){
      ensure(x.beats<511 && off+width<=j.bytes.size(),"staging overflow");
      Reply w{};
      memcpy((u8*)w.data()+(a&31),j.bytes.data()+off,width);
      w[8]=a;
      w[9]=(1u<<25)|(x.beats<<16)|((count-1)<<12)|((i==0)<<11)|((i+1==count)<<10)|size;
      sink(w);++x.beats;off+=width;a+=width;
    }
  }
  Reply r{};
  r[9]=0xd0000000;
  r[0]=x.beats|(x.bursts<<9)|(cfg.window<<18);
  r[1]=cfg.period;
  return r;
}
}
