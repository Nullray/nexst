module tb;
 bit clk=0,rst=1,ready=1,valid=1,write=0;
 always #1 clk=!clk;
 bit [159:0] req;
 bit [31:0] value;
 bit [24:0] addr;
 wire ar,wr,br,rdy,v;
 wire [319:0] rep;
 SdpBridgeModule dut(.clock(clk),.reset(rst),.io_ctrl_aw_ready(ar),.io_ctrl_aw_valid(write),
 .io_ctrl_aw_bits_addr(addr),.io_ctrl_w_ready(wr),.io_ctrl_w_valid(write),.io_ctrl_w_bits_data(value),
 .io_ctrl_b_ready(1'b1),.io_ctrl_b_valid(br),.io_ctrl_ar_valid(1'b0),.io_ctrl_r_ready(1'b1),
 .hPort_hBits_request(req),.hPort_hBits_reply(rep),.hPort_toHost_hReady(rdy),
 .hPort_toHost_hValid(valid),.hPort_fromHost_hReady(ready),.hPort_fromHost_hValid(v));
 task tick; @(negedge clk); endtask
 task put(input int offset,input int data);
   addr=offset;value=data;write=1;
   @(posedge clk); if(!ar||!wr)$fatal(1,"BAR not ready");tick();write=0;
   while(!br)tick();tick();
 endtask
 task respond(input bit arm);
   put(44,arm?32'h84000000:32'h80000000);
   put(4,!dut.seen);
 endtask
 int n;
 initial begin
  repeat(4)tick();rst=0;put(0,1);
  for(n=0;n<128;n++)begin
   req=19;repeat(4)tick();
   if(!dut.pending||rdy||v)$fatal(1,"PART2 not blocked");
   ready=0;respond(n[0]);ready=1;@(posedge clk);
   if(!rdy||!rep[319])$fatal(1,"PART2 lost");
   tick(); req={64'd99,64'd12345,32'd21};
   @(posedge clk);
   if(rdy!=n[0]||rep[319])$fatal(1,"mode");
   tick();if(n[0])req=0;
   repeat(50)begin
     ready=$urandom_range(0,1);tick();
     if(!dut.pending||dut.event0!=21||dut.event1!=12345||dut.event3!=99||rep[319]||v!=n[0])$fatal(1,"pending");
   end
   ready=0;tick();respond(0);ready=1;
   if(n[0])begin @(posedge clk);if(rep[319])$fatal(1,"unstable stall");tick();end
   @(posedge clk);if(!rep[319]||!rdy)$fatal(1,"missing reply");
   tick();req=0;repeat(4)tick();
   if(dut.outstanding||dut.pending||rep[319]||dut.armed)$fatal(1,"duplicate");
  end
  req=9; repeat(3)tick();ready=0;
  for(n=0;n<256;n++)begin
    put(8,n+10);put(40,32'h80000000+32*n);put(44,32'h02000c05+(n<<16));
  end
  put(8,256);put(44,32'hd0000000);put(4,!dut.seen);ready=1;
  @(posedge clk);if(rep[319:316]!=13)$fatal(1,"descriptor");tick();req=0;
  for(n=0;n<256;)begin
    ready=$urandom_range(0,1);valid=$urandom_range(0,1);
    @(posedge clk);
    if(rep[319:316]!=14||rep[31:0]!=n+10||rep[287:256]!=32'h80000000+32*n)$fatal(1,"word %d",n);
    if(rdy&&valid)n++;tick();
  end
  ready=1;valid=1;tick();if(rep!=0)$fatal(1,"extra word");
  req=9;repeat(3)tick();ready=0;
  put(8,2);put(44,32'hd0000000);put(4,!dut.seen);ready=1;
  @(posedge clk);if(rep[319:316]!=15)$fatal(1,"missing payload accepted");tick();req=0;tick();
  $display("PASS staged BAR transfer and underfill rejection");
  req=19;repeat(3)tick();ready=0;respond(1);ready=1;tick();req=21;tick();req=0;
  if(!dut.outstanding)$fatal;
  rst=1;repeat(4)tick();
  if(dut.outstanding||dut.armed||dut.seen||dut.held_empty)$fatal;
  $display("PASS 128 alternating SQE token modes, register writes, stalls and reset");$finish;
 end
 initial #1000000 $fatal;
endmodule
