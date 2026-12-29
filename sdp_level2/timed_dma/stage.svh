// BAR word9[25] without ACK appends one staged word. Descriptor ACK
// commits the whole transfer. The stream advances only on a token handshake.
wire append_dma=crFile_io_mcr_write_11_valid && crFile_io_mcr_write_11_bits[25]
                && !crFile_io_mcr_write_11_bits[31];
reg [8:0] staged,left,index_dma;
reg bad_stage;
wire begin_dma=fire && deliver && word9[31:28]==4'hd;
wire stream=left!=0;
wire stream_bad=bad_stage || staged!=word0[8:0] || staged==0;
(* ram_style="block" *) reg [303:0] staged_mem[0:511];
reg [303:0] staged_q;
always @(posedge clock) begin
  if(append_dma) staged_mem[staged]<={crFile_io_mcr_write_11_bits[15:0],word8,word7,word6,word5,word4,word3,word2,word1,word0};
  if(begin_dma || (stream&&fire))staged_q<=staged_mem[begin_dma ? 9'd0 : index_dma];
  if(reset) begin staged<=0;bad_stage<=0;left<=0;index_dma<=0;end
  else if(begin_dma)begin
    left<=stream_bad?0:staged;
    staged<=0;bad_stage<=0;index_dma<=1;
  end else if(stream&&fire)begin left<=left-1'b1;index_dma<=index_dma+1'b1;end
  else if(append_dma)begin
    if(staged==511 || crFile_io_mcr_write_11_bits[24:16]!=staged || stream)bad_stage<=1;
    else staged<=staged+1'b1;
  end
end
