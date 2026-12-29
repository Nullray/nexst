`timescale 1ns/1ps
module tb_scope_proxy;
reg  clk;
reg  rst;
reg [31:0] s_ecam_axi_awaddr;
reg [2:0] s_ecam_axi_awprot;
reg  s_ecam_axi_awvalid;
wire  s_ecam_axi_awready;
reg [31:0] s_ecam_axi_wdata;
reg [3:0] s_ecam_axi_wstrb;
reg  s_ecam_axi_wvalid;
wire  s_ecam_axi_wready;
wire [1:0] s_ecam_axi_bresp;
wire  s_ecam_axi_bvalid;
reg  s_ecam_axi_bready;
reg [31:0] s_ecam_axi_araddr;
reg [2:0] s_ecam_axi_arprot;
reg  s_ecam_axi_arvalid;
wire  s_ecam_axi_arready;
wire [31:0] s_ecam_axi_rdata;
wire [1:0] s_ecam_axi_rresp;
wire  s_ecam_axi_rvalid;
reg  s_ecam_axi_rready;
wire [31:0] m_ecam_shadow_axi_araddr;
wire [2:0] m_ecam_shadow_axi_arprot;
wire  m_ecam_shadow_axi_arvalid;
reg  m_ecam_shadow_axi_arready;
reg [31:0] m_ecam_shadow_axi_rdata;
reg [1:0] m_ecam_shadow_axi_rresp;
reg  m_ecam_shadow_axi_rvalid;
wire  m_ecam_shadow_axi_rready;
wire [31:0] m_ecam_shadow_axi_awaddr;
wire [2:0] m_ecam_shadow_axi_awprot;
wire  m_ecam_shadow_axi_awvalid;
reg  m_ecam_shadow_axi_awready;
wire [31:0] m_ecam_shadow_axi_wdata;
wire [3:0] m_ecam_shadow_axi_wstrb;
wire  m_ecam_shadow_axi_wvalid;
reg  m_ecam_shadow_axi_wready;
reg [1:0] m_ecam_shadow_axi_bresp;
reg  m_ecam_shadow_axi_bvalid;
wire  m_ecam_shadow_axi_bready;
reg [31:0] s_mbx_axi_awaddr;
reg [2:0] s_mbx_axi_awprot;
reg  s_mbx_axi_awvalid;
wire  s_mbx_axi_awready;
reg [31:0] s_mbx_axi_wdata;
reg [3:0] s_mbx_axi_wstrb;
reg  s_mbx_axi_wvalid;
wire  s_mbx_axi_wready;
wire [1:0] s_mbx_axi_bresp;
wire  s_mbx_axi_bvalid;
reg  s_mbx_axi_bready;
reg [31:0] s_mbx_axi_araddr;
reg [2:0] s_mbx_axi_arprot;
reg  s_mbx_axi_arvalid;
wire  s_mbx_axi_arready;
wire [31:0] s_mbx_axi_rdata;
wire [1:0] s_mbx_axi_rresp;
wire  s_mbx_axi_rvalid;
reg  s_mbx_axi_rready;
reg [63:0] s_mmio_axi_awaddr;
reg [7:0] s_mmio_axi_awlen;
reg [2:0] s_mmio_axi_awsize;
reg [1:0] s_mmio_axi_awburst;
reg [3:0] s_mmio_axi_awcache;
reg [0:0] s_mmio_axi_awlock;
reg [2:0] s_mmio_axi_awprot;
reg [3:0] s_mmio_axi_awqos;
reg  s_mmio_axi_awvalid;
wire  s_mmio_axi_awready;
reg [127:0] s_mmio_axi_wdata;
reg [15:0] s_mmio_axi_wstrb;
reg  s_mmio_axi_wlast;
reg  s_mmio_axi_wvalid;
wire  s_mmio_axi_wready;
wire [1:0] s_mmio_axi_bresp;
wire  s_mmio_axi_bvalid;
reg  s_mmio_axi_bready;
reg [63:0] s_mmio_axi_araddr;
reg [7:0] s_mmio_axi_arlen;
reg [2:0] s_mmio_axi_arsize;
reg [1:0] s_mmio_axi_arburst;
reg [3:0] s_mmio_axi_arcache;
reg [0:0] s_mmio_axi_arlock;
reg [2:0] s_mmio_axi_arprot;
reg [3:0] s_mmio_axi_arqos;
reg  s_mmio_axi_arvalid;
wire  s_mmio_axi_arready;
wire [127:0] s_mmio_axi_rdata;
wire [1:0] s_mmio_axi_rresp;
wire  s_mmio_axi_rlast;
wire  s_mmio_axi_rvalid;
reg  s_mmio_axi_rready;
wire [511:0] m_axis_c2h_tdata;
wire [63:0] m_axis_c2h_tkeep;
wire  m_axis_c2h_tlast;
wire  m_axis_c2h_tvalid;
reg  m_axis_c2h_tready;
wire  interrupt_out;
virtual_pcie_switch_proxy dut (.clk(clk), .rst(rst), .s_ecam_axi_awaddr(s_ecam_axi_awaddr), .s_ecam_axi_awprot(s_ecam_axi_awprot), .s_ecam_axi_awvalid(s_ecam_axi_awvalid), .s_ecam_axi_awready(s_ecam_axi_awready), .s_ecam_axi_wdata(s_ecam_axi_wdata), .s_ecam_axi_wstrb(s_ecam_axi_wstrb), .s_ecam_axi_wvalid(s_ecam_axi_wvalid), .s_ecam_axi_wready(s_ecam_axi_wready), .s_ecam_axi_bresp(s_ecam_axi_bresp), .s_ecam_axi_bvalid(s_ecam_axi_bvalid), .s_ecam_axi_bready(s_ecam_axi_bready), .s_ecam_axi_araddr(s_ecam_axi_araddr), .s_ecam_axi_arprot(s_ecam_axi_arprot), .s_ecam_axi_arvalid(s_ecam_axi_arvalid), .s_ecam_axi_arready(s_ecam_axi_arready), .s_ecam_axi_rdata(s_ecam_axi_rdata), .s_ecam_axi_rresp(s_ecam_axi_rresp), .s_ecam_axi_rvalid(s_ecam_axi_rvalid), .s_ecam_axi_rready(s_ecam_axi_rready), .m_ecam_shadow_axi_araddr(m_ecam_shadow_axi_araddr), .m_ecam_shadow_axi_arprot(m_ecam_shadow_axi_arprot), .m_ecam_shadow_axi_arvalid(m_ecam_shadow_axi_arvalid), .m_ecam_shadow_axi_arready(m_ecam_shadow_axi_arready), .m_ecam_shadow_axi_rdata(m_ecam_shadow_axi_rdata), .m_ecam_shadow_axi_rresp(m_ecam_shadow_axi_rresp), .m_ecam_shadow_axi_rvalid(m_ecam_shadow_axi_rvalid), .m_ecam_shadow_axi_rready(m_ecam_shadow_axi_rready), .m_ecam_shadow_axi_awaddr(m_ecam_shadow_axi_awaddr), .m_ecam_shadow_axi_awprot(m_ecam_shadow_axi_awprot), .m_ecam_shadow_axi_awvalid(m_ecam_shadow_axi_awvalid), .m_ecam_shadow_axi_awready(m_ecam_shadow_axi_awready), .m_ecam_shadow_axi_wdata(m_ecam_shadow_axi_wdata), .m_ecam_shadow_axi_wstrb(m_ecam_shadow_axi_wstrb), .m_ecam_shadow_axi_wvalid(m_ecam_shadow_axi_wvalid), .m_ecam_shadow_axi_wready(m_ecam_shadow_axi_wready), .m_ecam_shadow_axi_bresp(m_ecam_shadow_axi_bresp), .m_ecam_shadow_axi_bvalid(m_ecam_shadow_axi_bvalid), .m_ecam_shadow_axi_bready(m_ecam_shadow_axi_bready), .s_mbx_axi_awaddr(s_mbx_axi_awaddr), .s_mbx_axi_awprot(s_mbx_axi_awprot), .s_mbx_axi_awvalid(s_mbx_axi_awvalid), .s_mbx_axi_awready(s_mbx_axi_awready), .s_mbx_axi_wdata(s_mbx_axi_wdata), .s_mbx_axi_wstrb(s_mbx_axi_wstrb), .s_mbx_axi_wvalid(s_mbx_axi_wvalid), .s_mbx_axi_wready(s_mbx_axi_wready), .s_mbx_axi_bresp(s_mbx_axi_bresp), .s_mbx_axi_bvalid(s_mbx_axi_bvalid), .s_mbx_axi_bready(s_mbx_axi_bready), .s_mbx_axi_araddr(s_mbx_axi_araddr), .s_mbx_axi_arprot(s_mbx_axi_arprot), .s_mbx_axi_arvalid(s_mbx_axi_arvalid), .s_mbx_axi_arready(s_mbx_axi_arready), .s_mbx_axi_rdata(s_mbx_axi_rdata), .s_mbx_axi_rresp(s_mbx_axi_rresp), .s_mbx_axi_rvalid(s_mbx_axi_rvalid), .s_mbx_axi_rready(s_mbx_axi_rready), .s_mmio_axi_awaddr(s_mmio_axi_awaddr), .s_mmio_axi_awlen(s_mmio_axi_awlen), .s_mmio_axi_awsize(s_mmio_axi_awsize), .s_mmio_axi_awburst(s_mmio_axi_awburst), .s_mmio_axi_awcache(s_mmio_axi_awcache), .s_mmio_axi_awlock(s_mmio_axi_awlock), .s_mmio_axi_awprot(s_mmio_axi_awprot), .s_mmio_axi_awqos(s_mmio_axi_awqos), .s_mmio_axi_awvalid(s_mmio_axi_awvalid), .s_mmio_axi_awready(s_mmio_axi_awready), .s_mmio_axi_wdata(s_mmio_axi_wdata), .s_mmio_axi_wstrb(s_mmio_axi_wstrb), .s_mmio_axi_wlast(s_mmio_axi_wlast), .s_mmio_axi_wvalid(s_mmio_axi_wvalid), .s_mmio_axi_wready(s_mmio_axi_wready), .s_mmio_axi_bresp(s_mmio_axi_bresp), .s_mmio_axi_bvalid(s_mmio_axi_bvalid), .s_mmio_axi_bready(s_mmio_axi_bready), .s_mmio_axi_araddr(s_mmio_axi_araddr), .s_mmio_axi_arlen(s_mmio_axi_arlen), .s_mmio_axi_arsize(s_mmio_axi_arsize), .s_mmio_axi_arburst(s_mmio_axi_arburst), .s_mmio_axi_arcache(s_mmio_axi_arcache), .s_mmio_axi_arlock(s_mmio_axi_arlock), .s_mmio_axi_arprot(s_mmio_axi_arprot), .s_mmio_axi_arqos(s_mmio_axi_arqos), .s_mmio_axi_arvalid(s_mmio_axi_arvalid), .s_mmio_axi_arready(s_mmio_axi_arready), .s_mmio_axi_rdata(s_mmio_axi_rdata), .s_mmio_axi_rresp(s_mmio_axi_rresp), .s_mmio_axi_rlast(s_mmio_axi_rlast), .s_mmio_axi_rvalid(s_mmio_axi_rvalid), .s_mmio_axi_rready(s_mmio_axi_rready), .m_axis_c2h_tdata(m_axis_c2h_tdata), .m_axis_c2h_tkeep(m_axis_c2h_tkeep), .m_axis_c2h_tlast(m_axis_c2h_tlast), .m_axis_c2h_tvalid(m_axis_c2h_tvalid), .m_axis_c2h_tready(m_axis_c2h_tready), .interrupt_out(interrupt_out));
always #5 clk=~clk;
integer mode=0,packets=0,wcount=0,wexpected=0; reg monitor_write=0; reg toggle=0; reg [31:0] seq; reg [511:0] pkt;
always @(posedge clk) if(!rst) begin if(m_axis_c2h_tvalid && m_axis_c2h_tready) packets<=packets+1; if(monitor_write) begin if(s_mmio_axi_wvalid && s_mmio_axi_wready) wcount<=wcount+1; if(s_mmio_axi_bvalid && (wcount<wexpected)) $fatal(1,"EARLY_B wcount=%0d expected=%0d",wcount,wexpected); end end
initial begin
clk=0;
rst=0;
s_ecam_axi_awaddr=0;
s_ecam_axi_awprot=0;
s_ecam_axi_awvalid=0;
s_ecam_axi_wdata=0;
s_ecam_axi_wstrb=0;
s_ecam_axi_wvalid=0;
s_ecam_axi_bready=0;
s_ecam_axi_araddr=0;
s_ecam_axi_arprot=0;
s_ecam_axi_arvalid=0;
s_ecam_axi_rready=0;
m_ecam_shadow_axi_arready=0;
m_ecam_shadow_axi_rdata=0;
m_ecam_shadow_axi_rresp=0;
m_ecam_shadow_axi_rvalid=0;
m_ecam_shadow_axi_awready=0;
m_ecam_shadow_axi_wready=0;
m_ecam_shadow_axi_bresp=0;
m_ecam_shadow_axi_bvalid=0;
s_mbx_axi_awaddr=0;
s_mbx_axi_awprot=0;
s_mbx_axi_awvalid=0;
s_mbx_axi_wdata=0;
s_mbx_axi_wstrb=0;
s_mbx_axi_wvalid=0;
s_mbx_axi_bready=0;
s_mbx_axi_araddr=0;
s_mbx_axi_arprot=0;
s_mbx_axi_arvalid=0;
s_mbx_axi_rready=0;
s_mmio_axi_awaddr=0;
s_mmio_axi_awlen=0;
s_mmio_axi_awsize=0;
s_mmio_axi_awburst=0;
s_mmio_axi_awcache=0;
s_mmio_axi_awlock=0;
s_mmio_axi_awprot=0;
s_mmio_axi_awqos=0;
s_mmio_axi_awvalid=0;
s_mmio_axi_wdata=0;
s_mmio_axi_wstrb=0;
s_mmio_axi_wlast=0;
s_mmio_axi_wvalid=0;
s_mmio_axi_bready=0;
s_mmio_axi_araddr=0;
s_mmio_axi_arlen=0;
s_mmio_axi_arsize=0;
s_mmio_axi_arburst=0;
s_mmio_axi_arcache=0;
s_mmio_axi_arlock=0;
s_mmio_axi_arprot=0;
s_mmio_axi_arqos=0;
s_mmio_axi_arvalid=0;
s_mmio_axi_rready=0;
m_axis_c2h_tready=0;
rst=1; s_mbx_axi_bready=1; m_axis_c2h_tready=1; if(!$value$plusargs("CASE=%d",mode)) mode=0; repeat(5) @(negedge clk); rst=0; configure;
case(mode)
0,3: normal;
1: read_errors;
2: write_errors;
4: overlap;
5: lanes;
6: reset_inflight;
default: $fatal(1,"unknown case");
endcase
$display("PROXY_PASS case=%0d packets=%0d",mode,packets);$finish;end

task mbx(input [31:0] addr,input [31:0] data);
 begin
 @(negedge clk); s_mbx_axi_awaddr=addr;s_mbx_axi_awvalid=1;
 do @(posedge clk); while(!s_mbx_axi_awready);
 @(negedge clk);s_mbx_axi_awvalid=0;
 repeat(2) @(negedge clk);s_mbx_axi_wdata=data;s_mbx_axi_wstrb=15;s_mbx_axi_wvalid=1;
 do @(posedge clk);while(!s_mbx_axi_wready);
 @(negedge clk);s_mbx_axi_wvalid=0;
 do @(posedge clk);while(!s_mbx_axi_bvalid);
 if(s_mbx_axi_bresp!==0) $fatal(1,"mailbox BRESP");
 @(negedge clk);
 end
endtask
task configure;
 begin mbx('h100,'h50000000);mbx('h108,'h1000);mbx('h10c,'h300);mbx('h110,3);mbx('h114,2);mbx('h030,1);end
endtask
task ar(input [63:0] addr,input [7:0] len,input [2:0] size);
 begin @(negedge clk);s_mmio_axi_araddr=addr;s_mmio_axi_arlen=len;s_mmio_axi_arsize=size;s_mmio_axi_arburst=1;s_mmio_axi_arvalid=1;
 do @(posedge clk);while(!s_mmio_axi_arready);
 @(negedge clk);s_mmio_axi_arvalid=0;end
endtask
task aw(input [63:0] addr,input [7:0] len,input [2:0] size);
 begin @(negedge clk);s_mmio_axi_awaddr=addr;s_mmio_axi_awlen=len;s_mmio_axi_awsize=size;s_mmio_axi_awburst=1;s_mmio_axi_awvalid=1;
 do @(posedge clk);while(!s_mmio_axi_awready);
 @(negedge clk);s_mmio_axi_awvalid=0;end
endtask
task w(input bit last);
 begin @(negedge clk);s_mmio_axi_wdata=128'h123456789abcdef0_deadbeef55aa0099;s_mmio_axi_wstrb=16'hffff;s_mmio_axi_wlast=last;s_mmio_axi_wvalid=1;
 do @(posedge clk);while(!s_mmio_axi_wready);
 @(negedge clk);s_mmio_axi_wvalid=0;end
endtask
task packet(input [31:0] typ);
 begin wait(m_axis_c2h_tvalid); @(negedge clk); pkt=m_axis_c2h_tdata;seq=pkt[159:128];
 if(pkt[63:32]!==typ || pkt[31:0]!==32'h5844504b || m_axis_c2h_tkeep!==64'hffffffff || !m_axis_c2h_tlast) $fatal(1,"packet header");
 repeat(5) begin @(negedge clk);if(!m_axis_c2h_tvalid || m_axis_c2h_tdata!==pkt) $fatal(1,"unstable packet under backpressure");end
 m_axis_c2h_tready=1;@(posedge clk);@(negedge clk);m_axis_c2h_tready=0;end
endtask
task respond(input [31:0] s,input bit done_req);
 begin mbx('h034,'h11223344);mbx('h04c,'h55667788);mbx('h038,s);
 if(mode==3) begin repeat(4) @(negedge clk);if(s_mmio_axi_rvalid || s_mmio_axi_bvalid) $fatal(1,"UNPUBLISHED_RESPONSE before CTRL toggle");end
 toggle=~toggle;mbx('h03c,{28'd0,done_req,toggle,2'b00});end
endtask
task get_r(input bit last,input [1:0] resp,input [127:0] data,input integer stall);
 reg [130:0] saved;
 begin wait(s_mmio_axi_rvalid);@(negedge clk);saved={s_mmio_axi_rdata,s_mmio_axi_rresp,s_mmio_axi_rlast};
 if(s_mmio_axi_rlast!==last) $fatal(1,"BAD_RLAST expected=%b got=%b",last,s_mmio_axi_rlast);
 if(s_mmio_axi_rresp!==resp || s_mmio_axi_rdata!==data) $fatal(1,"bad R response resp=%h data=%h",s_mmio_axi_rresp,s_mmio_axi_rdata);
 repeat(stall) begin @(negedge clk);if(!s_mmio_axi_rvalid || saved!=={s_mmio_axi_rdata,s_mmio_axi_rresp,s_mmio_axi_rlast}) $fatal(1,"R unstable");end
 s_mmio_axi_rready=1;@(posedge clk);@(negedge clk);s_mmio_axi_rready=0;end
endtask
task get_b(input [1:0] resp);
 begin wait(s_mmio_axi_bvalid);@(negedge clk);if(s_mmio_axi_bresp!==resp) $fatal(1,"bad BRESP=%h",s_mmio_axi_bresp);
 repeat(5) begin @(negedge clk);if(!s_mmio_axi_bvalid || s_mmio_axi_bresp!==resp) $fatal(1,"B unstable");end
 s_mmio_axi_bready=1;@(posedge clk);@(negedge clk);s_mmio_axi_bready=0;end
endtask
task normal;
 begin
 m_axis_c2h_tready=0;
 ar('h50000008,0,3);packet(3);
 if(pkt[191:160]!==8 || pkt[127:96]!==32 || pkt[95:64]!==32'h00820300) $fatal(1,"read route metadata %h",pkt[191:64]);
 if(mode==3) begin respond(seq+9,0);repeat(10) @(negedge clk);if(s_mmio_axi_rvalid) $fatal(1,"wrong sequence accepted");end
 $display("NORMAL read response seq=%0d",seq);respond(seq,0);get_r(1,0,128'h5566778811223344_0000000000000000,7);
 // W before AW, then B stalled: WRITE_DONE must follow B acceptance.
 $display("NORMAL read complete");w(1);repeat(4) @(negedge clk);aw('h50000008,0,3);packet(2);
 if(pkt[255:192]!==64'h123456789abcdef0 || pkt[95:64]!==32'hff820300) $fatal(1,"write lane/route");
 $display("NORMAL write response seq=%0d",seq);respond(seq,1);wait(s_mmio_axi_bvalid);repeat(8) @(negedge clk);if(m_axis_c2h_tvalid) $fatal(1,"early WRITE_DONE");
 get_b(0);$display("NORMAL B complete");packet(4);$display("NORMAL done packet complete");
 // Reset clears routes, buffered traffic, and notification state.
 @(negedge clk);rst=1;repeat(3) @(negedge clk);rst=0;
 ar('h50000008,0,3);get_r(1,0,{128{1'b1}},3);
 $display("NORMAL_ROUTING_BACKPRESSURE_SPLIT_AW_W_SEQUENCE_RESET_PASS");end
endtask
task read_errors;
 integer l,idx,j;reg [63:0] addr;reg [2:0] size;
 begin
 for(idx=0;idx<9;idx=idx+1) begin
 l=idx%3==0 ? 1 : idx%3==1 ? 3 : 255;
 addr=idx<3 ? 'h50000000 : 'h50f00000;
 size=idx>=6 ? 4 : 3;
 ar(addr,l,size);
 for(j=0;j<=l;j=j+1) get_r(j==l,2,{128{1'b1}},j%3);
 repeat(3) @(negedge clk);
 if(m_axis_c2h_tvalid || packets!=0) $fatal(1,"rejected read notified host");
 $display("READ_REJECT_PASS len=%0d addr=%h size=%0d",l,addr,size);
 end
 end
endtask
task write_errors;
 integer l,idx,j;
 begin
 for(idx=0;idx<6;idx=idx+1) begin
 l=idx%3==0 ? 1 : idx%3==1 ? 3 : 255;
 @(negedge clk);wcount=0;wexpected=l+1;monitor_write=1;
 if(idx%2) begin w(0);repeat(3) @(negedge clk);aw('h50f00000,l,3);end
 else aw('h50000000,l,3);
 for(j=idx%2;j<=l;j=j+1) w(j==l);
 get_b(2);monitor_write=0;
 if(wcount!=l+1 || m_axis_c2h_tvalid || packets!=0) $fatal(1,"write drain/notification");
 $display("WRITE_REJECT_PASS len=%0d W_before_AW=%0d beats=%0d",l,idx%2,wcount);
 end end
endtask
task overlap;
 integer j;
 begin mbx('h120,'h50000000);mbx('h128,'h1000);mbx('h130,3);
 ar('h50000000,3,3);for(j=0;j<4;j=j+1)get_r(j==3,2,{128{1'b1}},2);
 aw('h50000000,3,3);for(j=0;j<4;j=j+1)w(j==3);get_b(2);
 ar('h50000000,0,3);get_r(1,2,{128{1'b1}},2);
 aw('h50000000,0,3);w(1);get_b(2);
 if(packets!=0 || !dut.route_error_sticky || dut.route_error_count!=4) $fatal(1,"overlap accounting");
 $display("OVERLAP_REJECTION_PASS");end
endtask
task lanes;
 integer size,lane,count;reg [15:0] strb;
 begin count=0;m_axis_c2h_tready=0;
 for(size=0;size<4;size=size+1) for(lane=0;lane<16;lane=lane+(1<<size))begin
 ar('h50000000+lane,0,size);packet(3);respond(seq,0);
 get_r(1,0,lane<8 ? 128'h0000000000000000_5566778811223344 : 128'h5566778811223344_0000000000000000,lane%4);
 aw('h50000000+lane,0,size);
 @(negedge clk);strb=((1<<(1<<size))-1)<<lane;
 s_mmio_axi_wstrb=strb;s_mmio_axi_wdata=128'h123456789abcdef0_deadbeef55aa0099;s_mmio_axi_wlast=1;s_mmio_axi_wvalid=1;
 do @(posedge clk);while(!s_mmio_axi_wready);
 @(negedge clk);s_mmio_axi_wvalid=0;packet(2);
 if(pkt[255:192]!==(lane<8 ? 64'hdeadbeef55aa0099 : 64'h123456789abcdef0) || pkt[95:88]!==(lane<8 ? strb[7:0] : strb[15:8]) || pkt[87:84]!==(1<<size)) $fatal(1,"narrow packet lane=%0d size=%0d",lane,size);
 respond(seq,0);get_b(0);count=count+1;
 end
 $display("NARROW_LANES_PASS transactions=%0d",2*count);end
endtask
task reset_inflight;
 begin
 ar('h50f00000,3,3);wait(s_mmio_axi_rvalid);
 @(negedge clk);rst=1;repeat(3)@(negedge clk);rst=0;
 if(s_mmio_axi_rvalid) $fatal(1,"R survived reset");
 aw('h50f00000,3,3);w(0);repeat(12)@(negedge clk);
 if(s_mmio_axi_bvalid) $fatal(1,"B before remaining W");
 rst=1;repeat(3)@(negedge clk);rst=0;
 ar('h50f00000,0,3);get_r(1,0,{128{1'b1}},4);
 if(s_mmio_axi_bvalid || m_axis_c2h_tvalid) $fatal(1,"stale state survived reset");
 $display("INFLIGHT_RESET_PASS");end
endtask
initial begin #3000000;$display("WATCH done_req=%b pending=%b axisvalid=%b ready=%b type=%h mbxctrl=%h",dut.mmio_active_done_req,dut.bar_done_pending,m_axis_c2h_tvalid,m_axis_c2h_tready,m_axis_c2h_tdata[63:32],dut.mbx_bar_resp_ctrl);$fatal(1,"watchdog mode=%0d state=%0d",mode,dut.mmio_state);end
endmodule
