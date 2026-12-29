#include "bridges/sdp.h"
#include "bridges/clock.h"
#include "bridges/fased_memory_timing_model.h"
#include "core/simulation.h"
#include "writer.h"
#include <sys/socket.h>
#ifdef SDP_EMPTY
#include <poll.h>
#include <unistd.h>
static bool shell_ready=false;
static uint64_t rx_polls=0,rx_bytes=0;
#endif
#include <memory>
#include <cerrno>
#include <chrono>
#ifdef SDP_ARM_ILA
#include <thread>
#endif
#if defined(SDP_SUITE132) || defined(SDP_BOOT_SAMPLE)
#include "bridges/loadmem.h"
#include <fstream>
#endif

using namespace fsnv;
static bool pass_read=false;
static WriteConfig cfg;
static Transfer xfer;
#ifdef SDP_SUITE132
#ifdef SDP_PAUSE
#include "instrument.h"
#endif
#include "suite.h"
#endif
static std::unique_ptr<Controller> dev;
static std::string line;
#ifdef SDP_SUITE132
static std::string checkpoint;
static unsigned long progress=0;
#endif
[[maybe_unused]] static int phase=0;
static u64 limit;
#ifdef SDP_PHYSICAL_TRACE
static Page expected_page{};
static unsigned verified_words=0;
static bool have_page=false;
#endif
static u32 number(const std::vector<std::string>&args,std::string key,u64 fallback){
  key="+"+key+"=";
  for(auto &s:args)if(s.starts_with(key)){
    auto value=s.substr(key.size());
    ensure(!value.empty() && value.find_first_not_of("0123456789")==std::string::npos,"invalid numeric parameter");
    auto val=std::stoull(value);
    ensure(val<=UINT32_MAX,"timing out of range");
    return val;
  }
  return fallback;
}
#if !defined(PROTOCOL_TEST) && !defined(SDP_EMPTY)
static void receive(int fd,void *data,size_t n){
  auto *out=static_cast<u8*>(data);
  while(n){
    auto got=recv(fd,out,n,0);
    if(got<0 && errno==EINTR)continue;
    ensure(got>0,"physical NVMe broker disconnected");
    out+=got;n-=got;
  }
}
#endif
char sdp_t::KIND;
sdp_t::sdp_t(simif_t &sim,const SDPBRIDGEMODULE_struct &regs,unsigned index,
             const std::vector<std::string>& args):bridge_driver_t(sim,&KIND),a(regs){
  ensure(index==0,"expected one bridge");
  if(std::find(args.begin(),args.end(),"+check-fingerprint")!=args.end())return;
  cfg={number(args,"window",8),number(args,"burst",2),number(args,"period",1)};
  Params p;
  p.service=number(args,"service",p.service);
  p.mmio=number(args,"mmio_delay",p.mmio);
  p.gap=number(args,"dma_gap",p.gap);
  p.intr=number(args,"irq_delay",p.intr);
  p.physical_wait=number(args,"physical_wait",0);
  Page ctrl{},ns{};
  u32 ids=0;
#ifdef SDP_EMPTY
#ifdef SDP_TX_TEST
  shell_ready=true;
#endif
  limit=30000000000ULL;
  fprintf(stderr,"NM37 Linux boot, empty PCI bus\n");
  return;
#elif defined(PROTOCOL_TEST)
  ids=0x12348086;put(ns.data(),0,u64(2048));ns[130]=9;
  pass_read=number(args,"flow",0);
  limit=200000;
  fprintf(stderr,"PROTOCOL TEST ONLY, NO PHYSICAL DEVICE\n");
#else
  fd=number(args,"nvme-fd",UINT32_MAX);
  ensure(fd>=3,"physical device connection required");
  receive(fd,&ids,4);receive(fd,ctrl.data(),4096);receive(fd,ns.data(),4096);
  limit=30000000000ULL;
#endif
  dev=std::make_unique<Controller>(p,ids,ctrl,ns);
  dev->read_disk=[this](u64 lba,u8 *dst,u32 n){
    for(u32 i=0;i<dev->config.physical_wait;i++)(void)read(a.waits);
#ifdef SDP_EMPTY
    throw std::runtime_error("no disk");
#elif defined(PROTOCOL_TEST)
    ensure(lba==0&&n==4096,"unexpected test transaction");
    for(u32 i=0;i<512;i++)put(dst,8*i,u64(i+1));
#else
#ifdef SDP_PAUSE
    auto sample=[&]()->Window{
      return {bridge_clock->tcycle(),bridge_clock->hcycle(),read(a.waits),Wall::now()};
    };
    Window pre{};
    if(measuring)pre=sample();
#endif
    u8 cmd[12];put(cmd,0,lba);put(cmd,8,n);
    for(size_t off=0;off<sizeof cmd;){
      auto sent=send(fd,cmd+off,sizeof(cmd)-off,MSG_NOSIGNAL);
      if(sent<0 && errno==EINTR)continue;
      ensure(sent>0,"read request failed");
      off+=sent;
    }
    u64 ns;receive(fd,&ns,8);receive(fd,dst,n);
#ifdef SDP_PAUSE
    if(measuring){
      auto physical_ns=elapsed_ns(pre.start);
      auto mid=sample();
      if(sleep_us)std::this_thread::sleep_for(std::chrono::microseconds(sleep_us));
      auto slept=elapsed_ns(mid.start);
      auto post=sample();
      fprintf(stderr,"FREEZE fetch=%lu cid=%u lba=%lu submit=%lu t0=%lu t1=%lu t2=%lu h0=%lu h1=%lu h2=%lu w0=%u w1=%u w2=%u physical_ns=%lu sleep_ns=%lu\n",
        dev->job.start,dev->job.cid,lba,dev->now,pre.t,mid.t,post.t,pre.h,mid.h,post.h,
        pre.wait,mid.wait,post.wait,physical_ns,slept);
    }
#endif
#ifdef SDP_PHYSICAL_TRACE
    ensure(!have_page && lba==0 && n==4096,"expected one physical 4KiB read");
    memcpy(expected_page.data(),dst,n);
    have_page=true;
#endif
    fprintf(stderr,"PHYSICAL_READ lba=%lu n=%u host_ns=%lu\n",lba,n,ns);
#endif
  };
  dev->console=[this](u64 v){
#ifdef SDP_PHYSICAL_TRACE
    if(!have_page || verified_words>=512 || v!=get<u64>(expected_page.data(),8*verified_words)){
      result=27;
      fprintf(stderr,"Physical page mismatch at word %u\n",verified_words);
      return;
    }
    if(++verified_words==512){
      result=(dev->reads==1 && dev->commits==1 && dev->interrupts==3)?0:27;
      fprintf(stderr,"PHYSICAL_COMPARE words=512 bytes=4096 result=%d\n",result);
    }
#elif defined(PROTOCOL_TEST)
#ifdef SDP_STAGE_TRACE
    if((v>>56)==0x5a){
      fprintf(stderr,"CPU_STAMP %u %lu\n",unsigned((v>>48)&255),v&((u64(1)<<48)-1));
      return;
    }
#endif
    result=(v==131328 && dev->reads==1 && dev->commits==1 && dev->interrupts>=3)?0:27;
    fprintf(stderr,"TEST_REPORT %lu result=%d\n",v,result);
#else
    ensure(v>=256&&v<512,"invalid SBI byte");
    char c=v&255;
#ifndef SDP_SUITE132
    putchar(c);
#endif
    if(c=='\n'){
#ifdef SDP_SUITE132
      puts(line.c_str());
      fflush(stdout);
      ++progress;
      if(line.starts_with("SDP_") || line.starts_with("Run status group") ||
         line.starts_with("   READ:")) checkpoint=line;
      suite_marker(line,*dev);
      if(line.starts_with("SDP_CASE_"))
        fprintf(stderr,"COUNTERS waits=%u memR=%u memW=%u\n",read(a.waits),read(220),read(216));
#endif
      fflush(stdout);
      if(line.find("Kernel panic")!=std::string::npos||line=="SDP_LINUX_FAIL"||
         line.find("Oops:")!=std::string::npos || line.find("I/O error")!=std::string::npos)result=20;
      const char *markers[]={"Linux version ","SDP_USERSPACE fsnvme","SDP_BOOT_PASS",
                             "SDP_NVME_DRIVER nvme ","SDP_REAL_READ_PASS","SDP_LINUX_PASS"};
      if(phase<6 && line.find(markers[phase])!=std::string::npos)phase++;
      if(line=="SDP_LINUX_PASS")result=(phase==6&&dev->reads&&dev->reads==dev->commits&&dev->interrupts)?0:21;
      line.clear();
    }else if(c!='\r'&&line.size()<4096)line+=c;
#endif
  };
}
sdp_t::~sdp_t()=default;
void sdp_t::tick(){
  auto st=read(a.status);
  if(st>3){result=23;return;}
  if(!(st&1))return;
  u32 kind=read(a.event0);
  u64 info=read(a.event1)|(u64(read(a.event2))<<32);
  u64 t=read(a.event3)|(u64(read(a.event4))<<32);
  try{
#ifdef SDP_EMPTY
    Reply r{};
    r[9]=1u<<31;
    if(kind==1 && !initialized && info==0x4e564d450001ULL){
      initialized=true;
      fprintf(stderr,"NM37_HELLO t=%lu\n",t);
    }else if(!initialized){
      throw std::runtime_error("missing NVMe bridge HELLO");
    }else if(kind==3){
      if(u32(info)>=0x60000000 && u32(info)<0x61000000)r[0]=r[1]=~0u;
      if(u32(info)==0x50fff030){
        r[0]=r[1]=~0u;
        ++rx_polls;
        struct pollfd input{STDIN_FILENO,POLLIN,0};
        if(shell_ready && poll(&input,1,0)>0 && (input.revents&POLLIN)){
          unsigned char ch;
          if(::read(STDIN_FILENO,&ch,1)==1){++rx_bytes;r[0]=ch;r[1]=0;}
        }
      }
    }else if(kind==5){
      sector=u32(info);
    }else if(kind==7){
      if(sector==0x50fff028){
        ensure((info>>8)==1,"invalid console data");
        char c=info&255; putchar(c);
        if(shell_ready)fflush(stdout);
        if(c=='\n'){
          fflush(stdout);
#ifdef SDP_TX_TEST
          if(line=="TX_OK")result=0;
#else
          if(line=="SDP_SHELL_READY")shell_ready=true;
          if(line=="SDP_SHELL_EXIT")shell_ready=false;
          if(!shell_ready && line=="SDP_LINUX_PASS")result=0;
#endif
          if(line=="SDP_LINUX_FAIL" || line.find("Kernel panic")!=std::string::npos)result=20;
          line.clear();
        }else if(c!='\r' && line.size()<4096)line+=c;
      }
    }else throw std::runtime_error("unexpected empty bus event");
#else
    const bool arm=pass_read && kind==19 && dev->state==Controller::FETCH &&
                   dev->workq==1 && dev->fetched==48;
    Reply r{};
    const bool cq=kind==11 && dev->state==Controller::COMPLETE && dev->job.q==1;
    if(kind>=23 && kind<=33){
      xfer.report(kind,info,t,cfg);
      r[9]=0x80000000|(dev->irq()?1u<<27:0);
      if(kind==33){
        auto& j=dev->job;
        ensure(dev->state==Controller::PAYLOAD && !j.done,"wrong completion");
        fprintf(stderr,"WRITER fetch=%lu cid=%u dispatch=%lu first_aw=%lu first_w=%lu last_w=%lu first_b=%lu last_b=%lu beats=%u bursts=%u peak=%u min_period=%u window=%u burst=%u period=%u\n",
          j.start,j.cid,xfer.dispatch,xfer.first_aw,xfer.first_w,xfer.last_w,xfer.first_b,xfer.last_b,xfer.beats,xfer.bursts,xfer.peak,xfer.spacing,cfg.window,cfg.burst,cfg.period);
        dev->chunk=j.bytes.size();
        r=dev->event(11,dev->current_dma,t);
      }
    }else{
      ensure(!xfer.next,"interrupted writer");
      r=dev->event(kind,info,t);
      if(arm){r[9]|=1u<<26;fprintf(stderr,"ARM t=%lu\n",t);}
      if(kind==9 && ((r[9]>>28)&7)==3 && dev->state==Controller::PAYLOAD && dev->job.q==1){
        auto irq=r[9]&(1u<<27);
        StageRegisters regs;
        r=stage_job(dev->job,cfg,xfer,t,[&](const Reply& w){
          regs.append(w,[&](unsigned i,u32 value){
            write(i==9?a.word9:a.word0+i*4,value);
          });
        });
        r[9]|=irq;
      }
    }
    if(cq){
      auto &j=dev->job;
      fprintf(stderr,"IO cid=%u status=%u bytes=%zu fetch=%lu due=%lu first_ack=%lu last_ack=%lu beats=%u cq_ack=%lu irq_due=%lu\n",
              j.cid,j.status,j.bytes.size(),j.start,j.due,xfer.first_b,xfer.last_b,xfer.beats,t,dev->irq_due[1]);
    }
#ifdef SDP_STAGE_TRACE
    // No additional bridge MMIO. Never log payload bytes.
    u32 address=(kind==5||kind==3||kind==11)?u32(info):0;
    fprintf(stderr,"STAGE %lu %u %08x %u %08x %u\n",t,kind,address,
            (r[9]>>28)&7,r[8],(r[9]>>27)&1);
#endif
#endif
    // Always replace the two low words, including after a previous DMA beat.
    unsigned count=((r[9]>>28)&7)==3?9:2;
    if(((r[9]>>28)&7)==2)count=9;
    for(unsigned i=0;i<count;i++)write(a.word0+i*4,r[i]);
    write(a.word9,r[9]);write(a.ack,1-((st>>1)&1));
  }catch(const std::exception&e){
    fprintf(stderr,"NVME_FAIL t=%lu kind=%u info=%lx %s\n",t,kind,info,e.what());
    result=24;
  }
}
void sdp_t::finish(){
#ifdef SDP_EMPTY
  fprintf(stderr,"EMPTY_DONE result=%d\n",result);
  return;
#endif
  fprintf(stderr,"NVME_DONE reads=%u commits=%u IRQ=%u stalls32=%u result=%d\n",
          dev->reads,dev->commits,dev->interrupts,read(a.waits),result);
}
class sim_t final:public simulation_t {
  bool expired=false;
 public:
  simif_t &bus;
  sim_t(simif_t &s,widget_registry_t &r,const std::vector<std::string>&args)
    :simulation_t(r,args),bus(s){
#if defined(SDP_SUITE132) || defined(SDP_BOOT_SAMPLE)
    for(const auto &arg:args)if(arg.starts_with("+loadmem="))image=arg.substr(9);
#endif
  }
#if defined(SDP_SUITE132) || defined(SDP_BOOT_SAMPLE)
  std::string image;
  void simulation_init() override {
    fflush(stdout);
    if(!image.empty()){
      std::ifstream in(image);
      auto &mem=registry.get_widget<loadmem_t>();
      mpz_t expected,got;
      mpz_inits(expected,got,nullptr);
      unsigned checked=0,errors=0;
      std::string hex;
      for(size_t addr=0;std::getline(in,hex);addr+=32){
        // The image is one 256-bit beat per line. Include ROM entry, SBI,
        // DTB, kernel entry, and periodic samples throughout the initramfs.
        if(addr>=4096 && addr!=0x2500 && addr!=0xa000 && addr%0x100000)continue;
        if(hex.size()!=64 || mpz_set_str(expected,hex.c_str(),16))throw std::runtime_error("invalid firmware hex");
        mem.read_mem(addr,got);
        ++checked;
        if(mpz_cmp(expected,got)!=0 && ++errors<=5)
          fprintf(stderr,"[DDR] mismatch offset=0x%zx\n",addr);
      }
      mpz_clears(expected,got,nullptr);
      fprintf(stderr,"[DDR] sampled=%u errors=%u before SDP_RUN\n",checked,errors);
      if(!checked || errors)std::exit(29);
#ifdef SDP_ARM_ILA
      // The launcher owns a fresh working directory for each capture.
      fprintf(stderr,"[ILA] waiting for trigger setup before starting the DUT\n");
      std::ofstream("ddr.checked") << checked << '\n';
      for(int i=0;!std::ifstream("ila.armed");++i){
        if(i>=1800 || std::ifstream("ila.failed"))std::exit(32);
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
      }
#endif
    }
    simulation_t::simulation_init();
  }
#endif
#if (defined(SDP_EMPTY) && !defined(SDP_TX_TEST)) || defined(SDP_SUITE132)
  // Read-only NM37 counters from FireSim-generated.const.h.
  void snapshot(uint64_t t){
    fprintf(stderr,"\n[stall] target=%lu sdp=%u waits=%u writeStall=%u readStall=%u tokenStall=%u idle=%u pendingW=%u pendingR=%u maxW=%u maxR=%u wbeats=%u rbeats=%u writes=%u reads=%u rerr=%u berr=%u\n",
      t,bus.read(48),bus.read(72),bus.read(128),bus.read(132),bus.read(136),
      bus.read(140),bus.read(144),bus.read(148),bus.read(160),bus.read(164),
      bus.read(208),bus.read(212),bus.read(216),bus.read(220),bus.read(228),bus.read(232));
  }
#endif
  bool simulation_timed_out() override{return expired;}
  void simulation_finish() override{
    for(auto*m:registry.get_bridges<FASEDMemoryTimingModel>())m->profile();
    simulation_t::simulation_finish();
  }
  int simulation_run() override{
    auto &clk=registry.get_widget<clockmodule_t>();
#ifdef SDP_PAUSE
    bridge_clock=&clk;
#endif
    uint64_t polls=0;
#if (defined(SDP_EMPTY) && !defined(SDP_TX_TEST)) || defined(SDP_SUITE132)
    using Clock=std::chrono::steady_clock;
    auto changed=Clock::now(),reported=changed;
    uint64_t previous=UINT64_MAX;
    bool warned=false;
#ifdef SDP_SUITE132
    constexpr bool shell_ready=false;
    constexpr unsigned long rx_polls=0,rx_bytes=0;
    fprintf(stderr,"[FASED] writeLatency=%u readLatency=%u\n",bus.read(152),bus.read(156));
#endif
    fprintf(stderr,"[FASED] maxW=%u maxR=%u\n",bus.read(160),bus.read(164));
#endif
#ifdef SDP_SUITE132
    unsigned long observed=0;
    u64 last_tick=0;
    unsigned warnings=0;
#endif
    while(true){
      for(auto *b:registry.get_all_bridges()){
        b->tick();
        if(b->terminate())return b->exit_code();
      }
#ifdef SDP_BOOT_SAMPLE
      if(!(++polls%64)){
        auto t=clk.tcycle();
        fprintf(stderr,"[reference] t=%lu reads=%u beats=%u\n",t,bus.read(220),bus.read(212));
        if(t>2500)return bus.read(220)>1?0:31;
#else
      if(!(++polls%4096)){
        auto t=clk.tcycle();
#endif
#if (defined(SDP_EMPTY) && !defined(SDP_TX_TEST)) || defined(SDP_SUITE132)
        auto now=Clock::now();
#ifdef SDP_SUITE132
        if(phase>=4 && phase<6){
          if(progress!=observed || t<last_tick){
            observed=progress;last_tick=t;warnings=0;
          }else if(t-last_tick >= (warnings+1)*250000000ULL){
            snapshot(t);
            fprintf(stderr,"[GUEST_QUIET] last=%s partial=%s silent_cycles=%lu reads=%lu commits=%lu irq=%lu jobs=%zu state=%u\n",
                    checkpoint.c_str(),line.c_str(),t-last_tick,u64(dev->reads),u64(dev->commits),
                    u64(dev->interrupts),dev->jobs.size(),unsigned(dev->state));
            if(++warnings>=4){expired=true;return 32;}
          }
        }
        if(!image.empty() && phase==0 && t>100000000 && bus.read(220)<=1){
          snapshot(t);
          fprintf(stderr,"[BOOT_FAIL] no Linux banner, at most one FASED read after 100M target cycles\n");
          return 30;
        }
#endif
        if(shell_ready && now-reported>=std::chrono::seconds(2)){
          if(auto *f=fopen("console.stats","a")){
            fprintf(f,"target=%lu polls=%lu bytes=%lu\n",t,rx_polls,rx_bytes);
            fclose(f);
          }
          reported=now;
        }
        if(t!=previous){
          previous=t;
          changed=now;
          warned=false;
          if(!shell_ready && line.empty() && now-reported>=std::chrono::seconds(10)){
            fprintf(stderr,"[target] %lu cycles\n",t);
            reported=now;
          }
        }else if(now-changed>=std::chrono::seconds(15)){
          snapshot(t);
          fprintf(stderr,"[TIMEOUT] target clock stopped for 15s\n");
          expired=true;
          return 28;
        }else if(!warned && now-changed>=std::chrono::seconds(3)){
          snapshot(t);
          warned=true;
        }
#else
        if(!(polls%1048576))fprintf(stderr,"[target] %lu cycles\n",t);
#endif
        if(t==UINT64_MAX || t>limit){expired=true;return 18;}
      }
    }
  }
};
std::unique_ptr<simulation_t> create_simulation(simif_t&sim,widget_registry_t&r,const std::vector<std::string>&args){
  return std::make_unique<sim_t>(sim,r,args);
}
