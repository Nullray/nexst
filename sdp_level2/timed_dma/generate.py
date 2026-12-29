from pathlib import Path as P
d=P('build/timed_dma')
d.mkdir(parents=True,exist_ok=True)
def once(src,a,b):
    assert src.count(a)==1,a
    return src.replace(a,b)
s=P('build/paper/FireSim-generated.sv').read_text()
s=once(s,P('nvme/target.svh').read_text().replace('4e564d450001','4e564d450002'),P('timed_dma/target.svh').read_text())
s=once(s,"  assign hPort_hBits_reply = deliver ? _hPort_hBits_reply_T : 320'h0;",P('timed_dma/stage.svh').read_text()+"""
  assign hPort_hBits_reply = stream ? {16'he000,staged_q} :
    deliver ? ((word9[31:28]==4'hd && stream_bad) ? {4'hf,316'b0} : _hPort_hBits_reply_T) : 320'h0;""")
a=s.index('module SdpBridgeModule(')
(d/'bridge.sv').write_text(s[s.index('module MCRFile_3('):s.index('endmodule',a)+9])
(d/'FireSim-generated.sv').write_text(s+'\n'+P('timed_dma/engine.sv').read_text())
