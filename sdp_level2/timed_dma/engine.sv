// Target clock only. Separate AW and W cursors. No AXI READY -> VALID dependency.
// One descriptor, up to 511 beats. Each burst uses its sequence number mod 16.
// A slot is recycled only after both channels have completed and BID has retired.
module TimedWriter(
 input wire clock, reset, start, push,
 input wire [319:0] packet, input wire [63:0] cycles,
 output reg done, fault,
 output reg [63:0] first_b,last_b,first_w,last_w,first_aw,
 output reg [15:0] min_period, output reg [4:0] peak,
 output reg [8:0] issued,sent,retired,
 output wire awvalid,input wire awready,output wire [31:0] awaddr,
 output wire [2:0] awsize,output wire [7:0] awlen,output wire [3:0] awid,
 output wire wvalid,input wire wready,output wire [255:0] wdata,
 output wire [31:0] wstrb,output wire wlast,
 output wire bready,input wire bvalid,input wire [13:0] bid,input wire [1:0] bresp
);
  reg active;
  reg [8:0] expected,transactions,loaded,headers,finished;
  reg [4:0] window,aw_used,w_used;
  reg [15:0] aw_live,w_live,period,cool;
  reg [3:0] remaining;
  wire head=packet[299],tail=packet[298];
  wire [3:0] len=packet[303:300];
  wire [2:0] size=packet[290:288];
  wire [31:0] dest=packet[287:256];
  wire [31:0] mask=(32'hffffffff >> (32-(1<<size))) << dest[4:0];
  wire load=active && push && loaded<expected;
  (* ram_style="block" *) reg [288:0] data_mem[0:511];
  (* ram_style="block" *) reg [38:0] addr_mem[0:511];
  reg [288:0] data_q;
  reg [38:0] addr_q;
  reg a_valid,w_valid;
  assign awid=issued[3:0];
  assign awvalid=active && a_valid && aw_used<window && !aw_live[awid];
  assign {awlen,awsize,awaddr}={4'b0,addr_q};
  assign wvalid=active && w_valid && cool==0 && w_used<window && !w_live[finished[3:0]];
  assign {wlast,wstrb,wdata}=data_q;
  assign bready=active;
  wire af=awvalid&&awready,wf=wvalid&&wready,wf_end=wf&&wlast,bf=bvalid&&bready;
  wire [8:0] an=issued+af,wn=sent+wf;
  wire [15:0] clear=bf ? (16'h1<<bid[3:0]) : 0;
  wire [4:0] next_used=aw_used+af-bf;
  wire [63:0] delta=cycles-last_w;
  always @(posedge clock) begin
    if(load) begin
      data_mem[loaded]<={tail,mask,packet[255:0]};
      if(head) addr_mem[headers]<={len,size,dest};
    end
    if(!a_valid||af) addr_q<=addr_mem[an];
    if(!w_valid||wf) data_q<=data_mem[wn];
  end
  always @(posedge clock) begin
    done<=0;
    if(reset||start) begin
      active<=start&&!reset;fault<=0;
      expected<=packet[8:0];transactions<=packet[17:9];window<=packet[22:18];
      period<=packet[47:32];cool<=0;min_period<=16'hffff;
      aw_live<=0;w_live<=0;aw_used<=0;w_used<=0;peak<=0;
      loaded<=0;headers<=0;remaining<=0;issued<=0;sent<=0;retired<=0;finished<=0;
      a_valid<=0;w_valid<=0;
      if(!reset && (packet[8:0]==0 || packet[17:9]==0 || packet[17:9]>packet[8:0] ||
         packet[22:18]==0 || packet[22:18]>16 || packet[47:32]==0)) fault<=1;
    end else if(active) begin
      if(load) begin
        loaded<=loaded+1'b1;
        if(head)headers<=headers+1'b1;
        remaining<=head ? len : remaining-1'b1;
        if(head!=(remaining==0) || tail!=(head ? len==0 : remaining==1) ||
           size<2 || size>5 || !dest[31] || (dest & ((32'b1<<size)-1))!=0 ||
           (head && len!=0 && (size!=5 || dest[11:0]+({9'b0,len}+13'd1)*32>4096)) ||
           (loaded+1==expected && (!tail || headers+head!=transactions))) fault<=1;
      end
      if(push&&!load)fault<=1;
      if(!a_valid||af)a_valid<=an<headers;
      if(!w_valid||wf)w_valid<=wn<loaded;
      issued<=an;sent<=wn;
      aw_used<=next_used;w_used<=w_used+wf_end-bf;
      aw_live<=(aw_live&~clear)|(af?(16'h1<<awid):0);
      w_live<=(w_live&~clear)|(wf_end?(16'h1<<finished[3:0]):0);
      if(next_used>peak)peak<=next_used;
      if(af && issued==0)first_aw<=cycles;
      if(cool!=0)cool<=cool-1'b1;
      if(wf)begin
        if(sent==0)first_w<=cycles;
        else if(delta<min_period)min_period<=delta[15:0];
        last_w<=cycles;cool<=period-1'b1;
        if(wlast)finished<=finished+1'b1;
      end
      if(bf)begin
        if(bid>=16 || !aw_live[bid[3:0]] || !w_live[bid[3:0]] || bresp!=0)fault<=1;
        if(retired==0)first_b<=cycles;
        last_b<=cycles;retired<=retired+1'b1;
        if(retired+1==transactions)begin
          if(issued!=transactions || finished!=transactions || sent!=expected ||
             aw_used!=1 || w_used!=1)fault<=1;
          active<=0;done<=1;
        end
      end
    end
  end
endmodule
