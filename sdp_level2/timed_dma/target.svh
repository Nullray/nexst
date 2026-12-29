// FireSim target domain. One registered request per token, one reply per request.
// Posted DMA commands are distinct from CPU responses. Only completed B/R
// handshakes advance the backend. A sleeping scheduler never blocks MMIO.
localparam START=0, RUN=1, REPLY=2, AR=3, R=4, AW=5, B=6, STOP=7;
localparam HELLO=1, LOAD=3, STORE=5, DATA=7, POLL=9, LAST=11, ERROR=13,
           PART0=15, PART1=17, PART2=19, PART3=21;
reg [3:0] state;
localparam WRITING=8;
reg [63:0] cycles,wake,wd,cpu_rd;
reg [7:0] kind,mask,remain;
reg [30:0] ra,wa;
reg [2:0] rs,ws;
reg [1:0] rid,wid;
reg arfull,awfull,wfull,rv,bv,scheduled,awdone,wdone;
reg [31:0] cost,rc,bc,pa;
reg [255:0] bufdata;
reg [2:0] unit_size;
wire [63:0] rom=ra[15:3]==0 ? 64'h01f292930010029b :
                ra[15:3]==1 ? 64'h0000001300028067 : 64'h0000001300000013;
wire local_read=ra[30:16]==15'h1000;
assign peripheral_0_arready=!arfull;
assign peripheral_0_awready=!awfull;
assign peripheral_0_wready=!wfull;
assign peripheral_0_bvalid=bv && bc==0;
assign peripheral_0_bid=wid;
assign peripheral_0_bresp=0;
assign peripheral_0_rvalid=rv && rc==0;
assign peripheral_0_rid=rid;
assign peripheral_0_rresp=0;
assign peripheral_0_rdata=local_read ? rom : cpu_rd;
assign peripheral_0_rlast=remain==0;

assign dma_0_arvalid=state==AR;
assign dma_0_araddr={4'b0,pa};
assign dma_0_arlen=0; assign dma_0_arsize=5; assign dma_0_arburst=1;
assign dma_0_arid=0; assign dma_0_arlock=0; assign dma_0_arcache=15;
assign dma_0_arprot=0; assign dma_0_arqos=0;
assign dma_0_rready=state==R;
wire writing=state==WRITING;
wire start_writer=state==REPLY && reply[319:316]==4'hd && kind==POLL;
wire wdone_dma,wfault,av,wv,br,wl;
wire [63:0] first_b,last_b,first_w,last_w,first_aw;
wire [15:0] spacing;
wire [8:0] nw,na,nb;
wire [4:0] peak;
wire [31:0] addr_dma,strobe;
wire [255:0] payload_dma;
wire [3:0] id_dma;
wire [2:0] size_dma;
wire [7:0] len_dma;
TimedWriter writer(
 .clock(clock),.reset(reset),.cycles(cycles),.start(start_writer),
 .push(writing&&reply[319:316]==4'he),.packet(reply),
 .done(wdone_dma),.fault(wfault),.first_b(first_b),.last_b(last_b),
 .first_w(first_w),.last_w(last_w),.first_aw(first_aw),.min_period(spacing),
 .issued(na),.retired(nb),.sent(nw),.peak(peak),
 .awvalid(av),.awready(dma_0_awready),.awaddr(addr_dma),.awsize(size_dma),.awid(id_dma),.awlen(len_dma),
 .wvalid(wv),.wready(dma_0_wready),.wdata(payload_dma),.wstrb(strobe),.wlast(wl),
 .bvalid(dma_0_bvalid),.bready(br),.bid(dma_0_bid),.bresp(dma_0_bresp));
assign dma_0_awvalid=writing ? av : state==AW && !awdone;
assign dma_0_awaddr={4'b0,writing ? addr_dma : pa};
assign dma_0_awlen=writing?len_dma:0; assign dma_0_awsize=writing?size_dma:unit_size; assign dma_0_awburst=1;
assign dma_0_awid=writing?{10'b0,id_dma}:0; assign dma_0_awlock=0; assign dma_0_awcache=15;
assign dma_0_awprot=0; assign dma_0_awqos=0;
assign dma_0_wvalid=writing ? wv : state==AW && !wdone;
assign dma_0_wdata=writing ? payload_dma : bufdata;
assign dma_0_wstrb=writing ? strobe : (unit_size==5 ? 32'hffffffff : unit_size==4 ? 32'hffff : unit_size==3 ? 32'hff : 32'hf) << pa[4:0];
assign dma_0_wlast=writing ? wl : 1;
assign dma_0_bready=writing ? br : state==B;

task automatic emit_event(input [7:0] code,input [63:0] info);
begin
  request<={cycles,info,24'b0,code};
  kind<=code;
  state<=REPLY;
end
endtask
always @(posedge clock) begin
  request<=0;
  if(reset) begin
    state<=START; irq<=0; cycles<=0; cost<=0;
    arfull<=0; awfull<=0; wfull<=0; rv<=0; bv<=0;
    rc<=0; bc<=0; scheduled<=0; awdone<=0; wdone<=0;
  end else begin
    cycles<=cycles+1;
    if(rc!=0) rc<=rc-1;
    if(bc!=0) bc<=bc-1;
    if(peripheral_0_arvalid && peripheral_0_arready) begin
      arfull<=1; rid<=peripheral_0_arid; ra<=peripheral_0_araddr;
      rs<=peripheral_0_arsize; remain<=peripheral_0_arlen;
      rv<=peripheral_0_araddr[30:16]==15'h1000;
    end
    if(peripheral_0_rvalid && peripheral_0_rready) begin
      if(remain==0) begin arfull<=0;rv<=0;end
      else begin remain<=remain-1; ra<=ra+8; end
    end
    if(peripheral_0_awvalid && peripheral_0_awready) begin
      wa<=peripheral_0_awaddr; wid<=peripheral_0_awid; awfull<=1; ws<=peripheral_0_awsize;
    end
    if(peripheral_0_wvalid && peripheral_0_wready) begin
      wd<=peripheral_0_wdata; mask<=peripheral_0_wstrb; wfull<=1;
    end
    if(peripheral_0_bvalid && peripheral_0_bready) begin bv<=0;awfull<=0;wfull<=0;end
    case(state)
      START: emit_event(HELLO,64'h4e564d450003);
      RUN: begin
        if(awfull && wfull && !bv) emit_event(STORE,{21'b0,ws,mask,1'b0,wa});
        else if(arfull && !rv) begin
          if(remain!=0) emit_event(ERROR,1);
          else emit_event(LOAD,{21'b0,rs,9'b0,ra});
        end else if(scheduled && cycles>=wake) begin
          emit_event(POLL,0); scheduled<=0;
        end
      end
      REPLY: if(reply[319]) begin
        state<=RUN;
        irq<=reply[315];
        case(kind)
          HELLO: cost<=reply[31:0];
          STORE: emit_event(DATA,wd);
          LOAD: begin cpu_rd<=reply[63:0];rv<=1;rc<=cost;end
          DATA: begin bv<=1;bc<=cost;end
          PART0: emit_event(PART1,bufdata[127:64]);
          PART1: emit_event(PART2,bufdata[191:128]);
          PART2: emit_event(PART3,bufdata[255:192]);
          23: emit_event(25,first_b);
          25: emit_event(27,first_w);
          27: emit_event(29,last_w);
          29: emit_event(31,first_aw);
          31: emit_event(33,{16'b0,spacing,peak,na,nb,nw});
          default: ;
        endcase
        case(reply[318:316])
          0: ;
          1: begin scheduled<=1;wake<=reply[63:0];end
          2,3: begin
            pa<=reply[287:256];unit_size<=reply[290:288];bufdata<=reply[255:0];
            if(!reply[287] || reply[290:288]<2 || reply[290:288]>5 ||
               (|(reply[260:256] & ((32'b1<<reply[290:288])-1))) || (reply[290:288]!=5 && reply[318:316]==2)) emit_event(ERROR,2);
            else state<=reply[318:316]==2 ? AR : AW;
          end
          4: begin scheduled<=1;wake<=0;end
          5: if(kind==POLL)state<=WRITING;else emit_event(ERROR,5);
          default: emit_event(ERROR,6);
        endcase
      end
      WRITING: begin
        if(wfault)emit_event(ERROR,7);
        else if(wdone_dma)emit_event(23,last_b);
      end
      AR: if(dma_0_arready) state<=R;
      R: if(dma_0_rvalid) begin
        bufdata<=dma_0_rdata;
        if(dma_0_rresp!=0 || !dma_0_rlast) emit_event(ERROR,3);
        else emit_event(PART0,dma_0_rdata[63:0]);
      end
      AW: begin
        if(dma_0_awready) awdone<=1;
        if(dma_0_wready) wdone<=1;
        if((awdone||dma_0_awready)&&(wdone||dma_0_wready)) begin
          awdone<=0;wdone<=0;state<=B;
        end
      end
      B: if(dma_0_bvalid) begin
        if(dma_0_bresp!=0) emit_event(ERROR,4);
        else emit_event(LAST,{32'b0,pa});
      end
      default: ;
    endcase
  end
end
