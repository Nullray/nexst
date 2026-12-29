#include "writer.h"
#include <cassert>
#include <random>
using namespace fsnv;
int main(){
  std::mt19937 rng(132);
  Reply bar{};bar.fill(0x5a5a5a5a);
  for(unsigned pattern=0;pattern<3;pattern++){
    Job j{};j.q=1;j.prp=0x80001000;j.bytes.resize(4096);
    for(size_t i=0;i<j.bytes.size();i++)
      j.bytes[i]=pattern==0?0:pattern==1?u8(i):u8(rng());
    StageRegisters regs;
    unsigned writes=0,appends=0;
    Transfer x;
    stage_job(j,{16,1,1},x,0,[&](const Reply &w){
      regs.append(w,[&](unsigned i,u32 v){
        ++writes;bar[i]=v;
        if(i==9){assert(bar==w);++appends;}
      });
    });
    assert(appends==128);
    assert(writes==(pattern?1280:264));
    printf("pattern=%u baseline=1280 staged=%u appends=%u\n",pattern,writes,appends);
  }
}
