# NM37 上可控制目标时间的多在途 DMA

工程使用新目录 timed_dma 和 build/timed_dma。沿用非 CIV 南湖、FireSim、FASED W16、Linux 原生 nvme 驱动、只读 P4510 代理。paper、nvme、原有比特流和实验包均作为只读输入。协议指纹 0x4e564d450003。此版直接从 paper 的消融版出发，没有引入首拍抢占。

## 语义与边界

- 目标时间采用香山时钟周期。物理 SSD 和主机按墙钟工作。默认在物理取数、主机准备描述符和传输到 Bridge 期间使用 FireSim 反压。命令的 eligible 时间为 fetch + service。调度器从此刻起才能选中请求。dispatch 是目标端发起 POLL 的时刻，first_aw 和 first_w 是实际通道握手，三者分别记录。支持保留物理取数窗口放行的仿真对照。
- writer.h 将一条已取数的 NVMe 读请求按 PRP、4 KiB 边界和对齐要求拆成合法的 INCR Burst。上限 8 KiB，未对齐的首尾使用窄写和 WSTRB。仅数据写回走新路径，SQE 获取、管理命令和 CQE 仍走原路径。一个请求独占数据通道直到完成，控制器仍可保存多项已获取的请求。不能据此声称物理 SSD 多命令并发。
- stage.svh 利用原有 BAR word0..9。word9 位 25 触发按序追加，位 24..16 为条目序号。数据写完后用 op5 和 ACK 提交总拍数、Burst 数、窗口及周期。标头不符时拒绝发送。仅在 token 握手时推进流指针。stream op6 通过原有 320 位通道传输。两侧均有本地存储，不跨时钟域直接读取对侧 RAM。
- engine.sv 独立推进 AW/W，在途上限 1..16 个 Burst，轮转使用 16 个 AXI ID，按 BID 回收并允许 B 乱序。AW 与 WLAST 均已握手且收到成功 B 才能回收。window 计数从地址握手到写响应。period 是相邻成功 W 握手间的最小目标周期，背压可拉长间隔。与旧版 ACK 到下一次调度的 gap 含义不同。服务时间、间隔、IRQ 延迟、FASED 内存配置相互独立。
- 写响应出错或 BID 非法时触发错误，驱动中止测试。所有 B 成功后回传统计，再写 CQ，再按配置通知。遥测会占用少量目标周期，计入 cq_write。数据阶段 CPU 的外设 MMIO 可缓冲但会延后处理。关注长请求下的队头阻塞。仅用于受信的板测包，不在共享生产设备上运行。
- 真实 SSD 访问使用主机同步代理，硬件缓冲仍通过逐拍 BAR 写入装载。优化目标是目标时间的准确性和可控性，宿主执行速度须另报 FMR 与墙钟时长。

## 复现

本机以 sdp_level2 为当前目录。已有编译运行时不要重新生成。依赖 build/paper 的已校验 RTL、fsnvme16 生成物及现有 Linux、FireSim 工具链。

```bash
python3 timed_dma/generate.py
bash timed_dma/test
bash timed_dma/sim >build/timed_dma/sim.log 2>&1
python3 timed_dma/check_sim.py
bash timed_dma/reference
bash timed_dma/isolation
bash timed_dma/pack
python3 timed_dma/test_guest.py
python3 timed_dma/test_parser.py
bash timed_dma/build_bit >build/timed_dma/compile.log 2>&1
bash timed_dma/deploy
```

检查编译及部署的命令如下。

```bash
cat build/timed_dma/{stage,exit,sim/exit}
tail -f build/timed_dma/compile.log
tail build/timed_dma/deploy.log
```

仅在出现 STAGED 后，在 132 执行。inspect 参数只预检。run.sh 会重新烧录，内部使用 sudo，自动完成三次 Linux 启动。请勿与其他 NM37 任务同时运行。

```bash
cd ~/sdp_nm37_w16/timed_dma
./run.sh
```

全部成功后，本机执行 bash timed_dma/collect_all。可显式传入三个启动目录名，默认取最新三次。原始记录、各轮统计和逐项差值分别保留。出现异常时可用 bash timed_dma/collect 取回最近的日志。单次结果为 timed_io.csv、runs.csv、timed_summary.csv。三次启动的配对分析输出到 build/timed_dma/analysis.*/three_boot.csv。

## 软件和硬件验收

1. test_writer.cpp 使用实际描述符生成器，覆盖 512 B、4 KiB、8 KiB，跨页、乱序、反压、ID 回绕、窗口、节拍和错误注入。bridge_tb.sv 覆盖流反压、下发不足及原有停时控制。
2. sim 使用南湖完整 RTL 和确定性裸机读，核对固件读取的求和、CQ、IRQ、B 响应、峰值和计时。reference 复用上版二进制并固定相同参数。isolation 对照放行开关与附加主机轮询。
3. 真盘校验包括 Linux 启动、首个页面和额外 128 KiB 区间哈希、每组 32 次物理读、地址及长度、状态、DMA 窗口、节拍、完成顺序、Linux 中断和门铃数量。区间哈希是独立预检，未逐笔哈希 fio 的用户缓冲区。实际观测不到并发时分析脚本报错。测试包只读取前 128 KiB。

## 论文证据

详见 [SYSTEMS.md](SYSTEMS.md)。总线和 Linux 指标需分开报告，避免将局部仿真倍率写成应用加速比。
