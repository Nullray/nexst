#include "VTimedWriter.h"
#include "writer.h"
#include <cassert>
#include <random>
#include <map>
using namespace fsnv;
std::mt19937 gen(132);
static uint64_t tick_count=0;
void tick(VTimedWriter &v){
  v.clock=1;v.eval();v.clock=0;v.cycles=++tick_count;v.eval();
}
void run(unsigned window,unsigned burst,unsigned period,unsigned off,unsigned len,int inject=0){
  VTimedWriter v;
  Job job{};job.q=1;job.prp=0x80001000+off;job.second=0x80008000;job.third=0x80004000;
  job.bytes.resize(len);
  for(auto &b:job.bytes)b=gen();
  Transfer x;
  std::vector<Reply> seq,heads;
  StageRegisters regs;
  Reply bar{};bar.fill(0xdeadbeef);
  auto desc=stage_job(job,{window,burst,period},x,0,[&](Reply w){
    unsigned writes=0;
    regs.append(w,[&](unsigned i,u32 value){
      ++writes;
      bar[i]=value;
      if(i==9)assert(bar==w);
    });
    assert(bar==w && (seq.empty()?writes==10:writes>=2));
    seq.push_back(bar);
    if(w[9]&(1<<11))heads.push_back(w);
  });
  auto send=[&](const Reply& w){for(int i=0;i<10;i++)v.packet[i]=w[i];};
  v.reset=1;tick(v);v.reset=0;
  v.start=1;send(desc);tick(v);v.start=0;
  unsigned a=0,w=0,c=0,tails=0,offset=0,m=0;u64 last=0;
  std::map<int,unsigned> live;
  bool holdA=false,holdW=false;
  for(unsigned i=0;i<100000;i++){
    v.push=i<seq.size();
    if(v.push)send(seq[i]);
    v.awready=gen()%3!=0 && i>=(off?0:35);
    v.wready=gen()%4!=0;
    v.bvalid=0;
    if(gen()%3)for(auto it=live.rbegin();it!=live.rend();++it){
      if(it->second<tails && i>50){
        v.bvalid=1;v.bid=inject==2?31:it->first;v.bresp=inject==1?2:0;break;
      }
    }
    v.eval();
    assert(!holdA||v.awvalid);assert(!holdW||v.wvalid);
    if(v.bvalid&&v.bready&&!inject){assert(live.erase(v.bid)==1);++c;}
    if(v.awvalid){
      auto &h=heads.at(a);
      assert(v.awaddr==h[8] && v.awid==a%16 && v.awsize==(h[9]&7) && v.awlen==((h[9]>>12)&15));
      assert((v.awaddr&4095)+((v.awlen+1)<<v.awsize)<=4096);
      if(v.awready){assert(!live.count(v.awid));live[v.awid]=a++;}
    }
    if(v.wvalid){
      auto &p=seq.at(w);u32 addr=p[8];
      u32 base=off+offset<4096?0x80001000:off+offset<8192?0x80008000:0x80004000;
      assert(addr==base+((off+offset)&4095));
      unsigned width=1u<<(p[9]&7);
      assert(v.wlast==((p[9]>>10)&1));
      assert(v.wstrb==u32(((1ULL<<width)-1)<<(addr&31)));
      for(unsigned n=0;n<width;n++)assert(((u8*)&v.wdata[0])[(addr&31)+n]==job.bytes.at(offset+n));
      if(v.wready){
        if(w)assert(tick_count-last>=period);
        last=tick_count;w++;offset+=width;tails+=v.wlast;
      }
    }
    holdA=v.awvalid&&!v.awready;holdW=v.wvalid&&!v.wready;
    m=std::max(m,a-c);assert(m<=window && tails-c<=window);
    tick(v);
    if(v.fault){assert(inject);return;}
    if(v.done){
      assert(!inject && c==x.bursts && w==x.beats && live.empty() && tails==c && offset==len);
      assert(m==v.peak && v.retired==c && v.sent==w && v.min_period>=period);
      return;
    }
  }
  assert(false);
}
int main(){
  for(unsigned n:{1,2,4,8,16})for(unsigned b:{1,2,4,8,16})
   for(unsigned gap:{1,3,64})for(unsigned off:{0,4,32,4092})for(unsigned size:{512,4096,8192})
     run(n,b,gap,off,size);
  run(8,2,1,0,4096,1);run(16,1,1,0,4096,2);
  puts("PASS 900 transfers incl. split PRPs, out-of-order B, channel stalls, period, window, bad BID/BRESP");
}
