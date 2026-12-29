#pragma once
#include <thread>
#include <map>
struct Setting {u32 service,gap,intr,sleep_us,defer,window,burst,period;};
static const std::map<std::string,Setting> settings={
#include "pause_cases.inc"
};
static clockmodule_t *bridge_clock=nullptr;
static u32 sleep_us=0;
static bool measuring=false;
using Wall=std::chrono::steady_clock;
static u64 elapsed_ns(Wall::time_point start){
  return std::chrono::duration_cast<std::chrono::nanoseconds>(Wall::now()-start).count();
}
struct Window {
  u64 t,h;
  u32 wait;
  Wall::time_point start;
};
