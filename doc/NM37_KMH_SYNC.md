# NM37 南湖单核构建

基线为 nexst_usb 4f2d766 与 qemu_usb bbc8bbb。目标为 nm37_vu37p、NanHuGNEXSTConfig 单核、2 GiB、XDMA DMA32、共享 INTx 到 PLIC 2。使用 proxy_17 的 30 个已生成 Verilog 文件和原有的 DDR、MMIO、C2H、CQ/CC 探针。Shell 和 role 都重新综合。CPU RTL 源自本地已有生成结果，未重新运行 Scala 生成器。输入清单在 build/verification/inputs.sha256。

代理对拒绝的读 burst 返回全部错误拍，对写 burst 收齐数据再响应。Mailbox 在发布时锁存响应。QEMU 通过扩展能力链处理 xHCI 早期交接，保留 DMA_READY/BME 门控。QEMU 正常退出或设备移除时先停止接收线程并排空 82580，再释放 DMA32。排空失败时禁止复用 DDR，须检查真实设备状态。SIGKILL 不会执行进程退出通知。

## 复测

从当前工程根目录执行。需要原 work_farm 的脚本及链接、已生成的 CPU RTL、Vivado 2020.2 和 VU37P 许可。硬件构建使用新的输出目录时请保留相同工程结构。运行 build_nm37.sh 会重新创建 Vivado 工程并写入同名产物。

```bash
bash tools/host/build.sh
bash tests/nm37-sync/run.sh
bash tests/host-proxy/run.sh
bash build_nm37.sh
```

新增测试使用 Icarus Verilog 和文件模型。原有回归需要 Linux 的 scope-p2p-dma.h 及 XDMA 驱动源码。QEMU 修改由 tools/host/patches/nm37-exit-handoff.patch 保存，bootstrap.sh 可在基线应用，重复运行跳过。保留原 USB guest DMA 模式。本次未合并实验性 USB Shadow、OAI、独立 Multi-QD 分支或 KMH 专有 QDMA、IRQ63、缓存修改。

## 验收

查看 logs/build.log 和 logs/target_nanhu-g_proto_nm37_vu37p-bit_gen.log。输出目录为 work_farm/hw_plat/target_nanhu-g_proto_nm37_vu37p，校验文件为 SHA256SUMS。最终布线状态和时序在 work_farm/fpga/vivado_out/target_nanhu-g_proto_nm37_vu37p/impl_rpt 的 post_route_status.rpt、post_route_timing.rpt。生成比特流、时序通过和板上验证分别记录。构建脚本不会烧录。
