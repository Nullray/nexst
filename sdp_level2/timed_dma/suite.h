// Called synchronously on the newline of a guest case marker, before the
// console reply releases that token. MMIO cost is latched at HELLO.
static void suite_marker(const std::string &s, Controller &c) {
  static std::string running;
  auto idle=[&]{
    return c.state==Controller::PICK && c.jobs.empty() && c.reads==c.commits &&
           c.queues[1].tail==c.queues[1].head && !c.queues[1].used() && !c.irq_count[1];
  };
  if(s.starts_with("SDP_CASE_BEGIN ")){
    ensure(running.empty() && idle(),"busy at profile boundary");
    auto name=s.substr(15);
    Params next;
#ifdef SDP_PAUSE
    pass_read=name.find("_free_")!=std::string::npos;
    const auto &sweep=settings.at(name);
    cfg={sweep.window,sweep.burst,sweep.period};
    next.service=sweep.service;next.gap=sweep.gap;next.intr=sweep.intr;
    sleep_us=sweep.sleep_us;c.defer_issue=sweep.defer;measuring=true;
    fprintf(stderr,"CONTROL sleep_us=%u defer=%u\n",sleep_us,unsigned(c.defer_issue));
#else
    if(name=="host")next.physical_wait=64;
    else if(name=="service")next.service=31000;
    else if(name=="gap")next.gap=8;
    else if(name=="irq")next.intr=1020;
    else ensure(name=="base" || name=="qd4" || name=="qd16" || name=="repeat","unknown profile");
#endif
    c.config=next;
    running=name;
    fprintf(stderr,"PROFILE %s service=%u gap=%u irq=%u wait=%u\n",
            name.c_str(),next.service,next.gap,next.intr,next.physical_wait);
  }else if(s.starts_with("SDP_CASE_END ")){
    ensure(!running.empty() && s.substr(13)==running && idle(),"wrong profile or incomplete I/O");
#ifdef SDP_PAUSE
    cfg=WriteConfig{};pass_read=false;measuring=false;c.defer_issue=false;sleep_us=0;c.config=Params{};
#endif
    running.clear();
  }else return;
  fprintf(stderr,"BOUNDARY t=%lu reads=%u commits=%u irq=%u\n",c.now,c.reads,c.commits,c.interrupts);
}
