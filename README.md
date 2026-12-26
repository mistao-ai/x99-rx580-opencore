# X99 黑苹果 · RX 580 2048SP：从「5 秒真男人」到 Metal 满速

> 华南金牌 X99-4MF PLUS + Xeon E5-2680 v4 + 一张 2048SP 白牌 RX 580，
> 从锁 300 MHz 的「5 秒真男人」矿卡，到能跑 Metal 2 的黑苹果工作站。

![platform](https://img.shields.io/badge/macOS-15.7.5%20Sequoia-1f6feb)
![bootloader](https://img.shields.io/badge/OpenCore-1.0.7-2ea043)
![gpu](https://img.shields.io/badge/GPU-RX%20580%202048SP%20%EF%BC%886FDF%EF%BC%89%20%E2%86%92%20RX%20570%20%EF%BC%8867DF%EF%BC%89-e36209)
![license](https://img.shields.io/badge/docs-CC%20BY--SA%204.0-lightgrey)
![license](https://img.shields.io/badge/code-MIT-blue)

![华南金牌 X99-4MF PLUS 主板](assets/x99-4mf-plus.png)

---

## TL;DR

一张淘宝矿卡 RX 580 2048SP 曾让我折腾了整整五个月：高负载 3~7 秒就从 1209 MHz 被打回 300 MHz，被戏称为「**5 秒真男人**」。换了 5 颗 BIOS 无解，差点判它死刑。最后发现罪魁是「**外来 BIOS 的遥测标定和这张白牌卡不匹配**」——刷回唯一存世的原厂备份，卡满血复活。

年底我把它塞进一台 华南金牌 X99-4MF PLUS 的黑苹果。Sequoia 只认 67DF，不认 2048SP 的 6FDF。这次没有换 ROM，而是**给卡自己的 VBIOS 做了三字节手术**：改 1 位 strap、改 1 个 PCIR Device ID、重算 1 个校验字节。重启后系统原生认出 RX 570，Metal 2 正常，3.4 TFLOPS 压测零错误。

这套仓库是全过程的技术文档、脚本与数据，**给后来者省点时间，也给曾经的自己一个交代**。

---

## 最终验收（2026-12-25～26，删除所有 device-id 注入并完成全项补齐复测）

| 项目 | 状态 | 证据 |
|---|---|---|
| macOS | Sequoia 15.7.5 (24G624)，从**内置盘 ESP** 启动 | `boot-device-path` 指向内置盘；拔掉 U 盘正常引导 |
| 显卡 | 原生 **AMD Radeon RX 570**，8 GB，Metal 2，H.264/HEVC 硬解硬编 | `MTLCreateSystemDefaultDevice()` 非空，`AMDEllesmereGraphicsAccelerator` 10 个实例，VideoToolbox 硬解/硬编均开启 |
| Metal 计算 | 20 s / 495 次 dispatch / **3.401 TFLOPS** / **0 错误** | `data/metal_stress_result.txt` |
| 显存带宽 | 4 s / 605 次拷贝 / **162.2 GB/s** / 校验无错误 | 同上 |
| 烤机温度 | 26 → 峰值 51 → 回落到 40 °C，核心稳定 1284 MHz，风扇 1560 → 1752 RPM | 同上 |
| Wi-Fi | Broadcom BCM4360（BCM94360CD 类），5 GHz 802.11ac，正常（`en1` 已标 `built-in`） | OCLP Modern Wireless + 根补丁；`en1` `IOBuiltin=Yes` |
| 蓝牙 | BCM20702B0，固件 v150，正常 | `system_profiler SPBluetoothDataType` |
| 有线 | Realtek RTL8111，千兆，正常（`en0` 主网卡 `built-in`） | `RealtekRTL8111 2.4.3`；`en0` `IOBuiltin=Yes` |
| 电源管理 | XCPM mode=1，`X86PlatformPlugin` 已加载；`USBX` 电源上限生效 | `kmutil showloaded`、`AppleUSBHostResources`（5100 / 2100 mA） |
| SMBus / RTC | `SSDT-SBUS-MCHC`（`SMBS→BUS0` + `MCHC`）已加载；`DisableRtcChecksum=True` | `IOACPIPlane` 均 `_STA=15`，`AppleSMBusPCI/Controller` 已加载；见 `docs/05` §4.6 |
| 存储 / TRIM | 1 TB SATA SSD 整盘 APFS + 800 MB ESP；**TRIM 已开启** | `ThirdPartyDrives=True`；`TRIM Support: Yes`，首启释放约 856 GiB 空闲块 |
| 传感器 | VirtualSMC + SMCProcessor + SMCSuperIO（Nuvoton NCT6779D） | 14 核温度、封装功耗、主板风扇 RPM 实时可读 |
| CPU 性能 | Geekbench 6 单核 **957** / 多核 **6468**（28 线程；开启 `AppleXcpmForceBoost=True` 后睿频兑现，较 661 / 4333 提升 +45% / +49%，回到同型号参考区间 930–1150 / 6700–8000 附近） | [`/v6/cpu/19637592`](https://browser.geekbench.com/v6/cpu/19637592)；三轮对比见 `docs/05` §4.3 |
| GPU 性能 | Geekbench 6 Compute (**OpenCL**) **33769**；识别为 AMD Radeon RX 570，32 CU，最高频率 1284 MHz，8 GB，成绩正常 | [`/v6/compute/7027032`](https://browser.geekbench.com/v6/compute/7027032)；分析见 `docs/05` §4.4 |
| 音视频 | HDMI 音频正常；USB 喇叭 / USB 电容麦正常 | `docs/06-音频与USB排查.md` |
| 声卡 | 板载 ALC897 **已修复**：`layout-id=99` + `SSDT-HPET`，Built-in Speaker / Headphone / Line In / Mic 全部枚举 | `SPAudioDataType`；`AppleHDA` 600.2 已加载；过程见 `docs/05` §4.1 |
| USB 3.0 | ⚠️ **未跑出 5 Gb/s（待查 BIOS）**：三个「3.0 口」实测全落 EHCI 480 Mb/s，读速 32–33 MB/s | 见 `docs/06` §二、`data/usb-probe-excerpt-2026-12-25.txt` |
| 屏蔽项 | M.2 NVMe Micron 2200S **故意屏蔽**（macOS 不兼容会 panic） | `SSDT-DNVMe.aml` |

---

## 硬件清单

| 部件 | 型号 / 规格 |
|---|---|
| 主板 | **华南金牌 X99-4MF PLUS**（原生 Intel X99 / C612 芯片组；LGA 2011-3；215 × 190 mm，4 层 PCB；6 相供电；1× PCIe 3.0 x16 + 1× PCIe x1；4× DDR4 最大 128 GB，支持普通内存与 REG ECC；1× M.2 2280 NVMe；4× SATA 3.0；后置 2× USB 3.0 + 4× USB 2.0，前置 1 组 USB 3.0（20-pin）+ 1 组 USB 2.0（无 Type-C 插针）；千兆网口；Realtek ALC897 声卡） |
| CPU | Intel Xeon E5-2680 v4（Broadwell-EP，14 核 28 线程，2.4 GHz 基频，35 MB L3，120 W TDP，支持 AVX2） |
| 内存 | 32 GB DDR4 |
| 显卡 | 白牌 RX 580 2048SP 8 GB（Polaris 20 XL，2048 SP，三星 K4G80325FB ×8，Device ID `1002:6FDF`，SSID `1002:0B31`，3×DP + 1×HDMI，涡轮单风扇，原生 6+2 pin，SPI Flash M25P40/c 512 KB，背板标明 PC PARTNER LIMITED） |
| 无线 | Broadcom BCM4360（`14e4:43a0` / 子系统 `106b:0117`）+ 蓝牙 BCM20702（`05AC:828F`） |
| 有线 | Realtek RTL8111 |
| 存储 | Fanxiang S100PRO 1 TB SATA SSD（已合并为整盘 macOS APFS + 800 MB ESP，TRIM 已开启） + 西数 500 GB HDD（NTFS 只读挂载）；M.2 位是一块被故意屏蔽的 Micron 2200S NVMe |
| 引导 | OpenCore 1.0.7，SMBIOS `iMacPro1,1`，OpenCore Legacy Patcher 2.5.1 |
| 系统 | macOS Sequoia 15.7.5 (24G624) |

---

## 这项折腾的三条关键经验

1. **刷 VBIOS 前必须双 dump、双校验、留哈希。** 原厂 BIOS 一旦丢失，白牌矿卡几乎找不回来；而「参数看起来全对」的外来 BIOS，标定系数也不一定对得上。
2. **黑苹果驱动不认的 Device ID，优先改自己卡的 VBIOS，而不是靠 EFI 注入。** 注入 `device-id` 最多骗到帧缓冲，Metal 加速器根本不挂载；改 strap + PCIR 才是真身。
3. **`shutdown` 而不是重启。** 改 strap 的 VBIOS 刷完后必须完全断电重新上电，PCI ID 才会变；点「重启」大概率白忙。

完整故事见 [`docs/02-显卡5秒真男人复盘.md`](docs/02-显卡5秒真男人复盘.md) 与 [`docs/03-VBIOS三字节手术.md`](docs/03-VBIOS三字节手术.md)。

---

## 时间线（持续更新）

| 日期 | 事件 |
|---|---|
| 2026-03-31 | i5-12400F 平台 + 原厂 BIOS，鲁大师显卡 160,996 分，满血正常 |
| 2026-04-03 | 淘宝商家为装 macOS 刷入外来 570 BIOS（未备份），原厂 BIOS 自此丢失；**当天** macOS 负载即异常 |
| 2026-05-29 | 换 E5-2680 v4 + 华南 X99-4MF PLUS，重装 Windows |
| 2026-06-17 起 | Windows 日志出现 TDR 掉驱动（一晚 4 次） |
| 2026-08-27~28 | 自行刷 4 颗 BIOS 排查，「5 秒真男人」仍未解 |
| 2026-08-29 | 刷入最匹配的 Sapphire 中国版 #282854，仍锁 300；写成长篇排查报告；深夜卡过不了 POST |
| 2026-08-30 | 核显机盲刷回原厂备份，**满血复活**；黑神话 1080p 低画质平均 62 FPS |
| 2026-12-24 | 装 Sequoia 黑苹果：OCLP 修 Wi-Fi、VBIOS 三字节改 67DF、删注入、Metal 压测通过 |
| 2026-12-25 | EFI 迁入内置盘 800 MB ESP；全硬件巡检；排查 USB 音频与麦克风；**声卡 ALC897 修复**（layout 99 + SSDT-HPET）；实测 USB 3.0（全口 2.0，发现梵想假主控） |
| 2026-12-26 | `disk0` 清空旧 Windows 合并为整盘 1 TB APFS；深度体检补齐 **SATA SSD TRIM**（`ThirdPartyDrives=True`）、**`SSDT-USBX`**、**`SSDT-SBUS-MCHC`**（`SMBS→BUS0`）、`DisableRtcChecksum=True`、Wi-Fi `en1` `built-in=01`；`Misc→Debug→Target` 改为 `3` 并清理 ESP 旧日志（保留 `-v` 开机跑码） |

详细叙事见 [`docs/01-时间线.md`](docs/01-时间线.md)，8 月完整排查报告原文见 [`archive/reports/显卡锁频排查报告-2026-08-29.md`](archive/reports/显卡锁频排查报告-2026-08-29.md)。

---

## 仓库地图

```
.
├── README.md                          ← 你在这里
├── LICENSE / LICENSE-docs
├── assets/x99-4mf-plus.png            ← 主板规格图（来源：主板商品页截图）
├── docs/
│   ├── 01-时间线.md                    ← 完整叙事（3 月→12 月）
│   ├── 02-显卡5秒真男人复盘.md           ← 8.29 排查的精华与结局
│   ├── 03-VBIOS三字节手术.md             ← 6FDF → 67DF 实施全记录
│   ├── 04-WiFi-OCLP修复.md              ← BCM4360 在 Sequoia 的复活
│   ├── 05-OpenCore移植与硬件验收.md       ← ESP 迁移、巡检、压测、CPU 跑分（§4.3）、处理器名称（§4.5）
│   ├── 06-音频与USB排查.md               ← USB 喇叭 / 麦克风排障；USB 3.0 实测（§二）
│   └── 07-踩坑清单.md                   ← 28 条血泪教训
├── scripts/
│   ├── vbios_patch.py                 ← 核心：三字节补丁脚本（改你自己卡的 dump）
│   ├── remove_deviceid_inject.py       ← 从 config.plist 删除 device-id 伪装
│   ├── metal_stress.swift / run_metal_stress.py ← Metal 压测 + 传感器采样
│   ├── audio-output.swift / mic-meter.swift     ← CoreAudio 排障小工具
│   └── (需自备 amdvbflash.exe，见 archive/windows-flash)
├── data/
│   ├── metal_stress_result.txt         ← 删注入后复测的完整原始输出
│   ├── hwinfo-5s-excerpt.txt           ← 「5 秒真男人」的 HWiNFO 关键 4 行
│   ├── gpu-z-loop-excerpt.txt          ← GPU-Z 传感器日志摘录
│   ├── geekbench6-excerpt.txt          ← Geekbench 6 CPU 与 GPU(Compute/OpenCL) 成绩摘录与参考值
│   ├── usb-probe-excerpt-2026-12-25.txt ← USB 3.0 实测证据摘录（端口映射、SS 计数、设备描述符、读速）
│   └── SHA256SUMS                      ← 关键文件哈希
├── archive/
│   ├── reports/显卡锁频排查报告-2026-08-29.md  ← 完整原文（含大结局）
│   ├── windows-flash/                  ← Windows 刷写脚本、说明与 AI 任务书
│   └── roms/                           ← 你的两份 ROM 本地存档（默认 .gitignore，不随仓库发布）
```

> ⚠️ **仓库不含 ROM 二进制与 EFI 目录。** ROM 属于厂商固件，且 EFI 的 `config.plist` 含 SMBIOS 序列号等隐私信息；本仓库只提供补丁脚本、脱敏文档、哈希与数据。`archive/roms/` 与 `video/`（视频分镜表、口播稿）仅作本机存档，已被 `.gitignore` 排除，**请勿提交到公开仓库**。

---

## 复现路线

> 前提：你有一张 `1002:6FDF` 的白牌 RX 580 2048SP，以及能进 Windows + 能正常启动的 macOS。

1. **备份原厂 VBIOS（最重要）**  
   Windows 下装 `AMDVBFlashDriverInstaller.exe`，用 `amdvbflash.exe -s 0 dump1.rom` 读两遍并逐字节比对，留存 SHA-256。
2. **打补丁**  
   `python3 scripts/vbios_patch.py dump1.rom patched.rom`，脚本只改三处：strap `0xFD→0x7D`、PCIR Device ID `6F→67`、legacy 校验字节。
3. **刷入**  
   `amdvbflash -unlockrom 0` → `amdvbflash -p 0 patched.rom -fa -fp` → 回读比对 → **完全关机**再开机。
4. **移除注入**  
   删掉 `DeviceProperties` 里显卡的 `device-id=df670000`，只保留声卡等必要项；`ocvalidate` 校验。
5. **验收**  
   查 `system_profiler SPDisplaysDataType` 是否出现 Metal；再运行 `scripts/run_metal_stress.py`，看算力能否上 3 TFLOPS 且 0 错误。

详细步骤与每一步的判据见 [`docs/03-VBIOS三字节手术.md`](docs/03-VBIOS三字节手术.md)。

---

## 已知问题 / 待办

- ~~板载 ALC897 无声~~ **已修复（12-25）**：最终方案 `layout-id=99`（华南金牌 QD4 布局）+ SSDTTime FixHPET（`SSDT-HPET.aml` + 4 条 ACPI Patch）。走过的弯路与验证记录见 [`docs/05-OpenCore移植与硬件验收.md`](docs/05-OpenCore移植与硬件验收.md) §4.1。
- **USB 3.0 实测了，但没跑出 5 Gb/s（待查 BIOS，12-25）**：梵想 F302（64 GB）与金士顿 DT 3.0（32 GB）在两个后挡板蓝口 + 前面板 20-pin 之间换插，两个盘都只落到 **EHCI 8d26**（`0x1d13/0x1d14/0x1d15`，480 Mb/s），XHCI 下始终 0 设备，SS 口 `port-status` 全 0、`SS01 link-error-count=2016` 一次没涨（SuperSpeed 从未发起链路训练）；读速 32.2 / 33.1 MB/s 贴着 USB2 上限。**下一步待测**：① 进 BIOS 看 XHCI Mode / USB 3.0 Support / EHCI Hand-off；② 用 USB3 移动硬盘复测；③ 把梵想插到确认能跑 3.0 的机器上验证（它报的是 `058f:6387` Alcor 安国 USB 2.0 主控，疑似「假 3.0」）。详见 [`docs/06`](docs/06-音频与USB排查.md) §二。
- ~~CPU 睿频未完全生效（Geekbench 6 偏低）~~ **已解决（12-25）**：分两层定位——① BIOS 的 Hyper-Threading 被关，打开后 14 → 28 线程（604/3703 → 661/4333）；② 剩下的缺口来自 EFI 的 `Kernel → Quirks → AppleXcpmForceBoost = False`，XCPM 本身正常但最高倍频请求没发出去；改成 `True` 重启后实测 **957 / 6468**（单核 +45%、多核 +49%），回到同型号参考区间。CPUID 伪装、`SSDT-PLUG`、`AppleXcpmExtraMsrs` 全程未动，也不需要 CPUFriend。代价是 CPU 常驻最高倍频（待机功耗、温度、风扇略升），目前保持开启；过程见 [`docs/05-OpenCore移植与硬件验收.md`](docs/05-OpenCore移植与硬件验收.md) §4.3。
- ~~「关于本机」处理器显示 Unknown~~ **已解决（12-25）**：`PlatformInfo → Generic → ProcessorType = 3841`（`0x0F01`，Xeon W 族），再用已启用的 `RestrictEvents.kext` 加 `revcpu = 1`、`revcpuname = Intel Xeon E5-2680 v4` 与 `boot-args` 的 `revpatch=sbvmm,cpuname`；重启后关于本机与系统信息均显示 `2.4 GHz Intel Xeon E5-2680 v4`。纯外观改动，不影响 XCPM 与性能。详见 [`docs/05-OpenCore移植与硬件验收.md`](docs/05-OpenCore移植与硬件验收.md) §4.5。
- ~~SATA SSD 未开 TRIM、缺 `USBX` / `SMBus` / `MCHC`、缺 RTC CMOS 保护、Wi-Fi 未标 `built-in`~~ **已修复（12-26）**：开启 `ThirdPartyDrives=True`（首启 TRIM 释放约 856 GiB 空闲块）、补齐针对本机 DSDT 的 `SSDT-USBX.aml` 与 `SSDT-SBUS-MCHC.aml`（路径 `\_SB.PCI0.SMBS`）、开启 `DisableRtcChecksum=True`、为 `RP05` 无线网卡补 `built-in=01`，并将 `Misc → Debug → Target` 从 `67` 降至 `3`、清理 ESP 根目录旧日志（保留 `-v` 开机跑码）。详见 [`docs/05-OpenCore移植与硬件验收.md`](docs/05-OpenCore移植与硬件验收.md) §4.6。
- **睡眠 / 唤醒与 3.5 mm 物理插孔实测（延后待测）**：目前 `sleep=0` 尚未实测 S3 睡眠/唤醒；板载 ALC897 已通过驱动层验收但尚未实插耳机/麦。另 BIOS 内板载 COM 串口（Serial Port）待下次进 BIOS 一并设为 Disabled（可消除关机日志里的 `IOUserDockChannelSerial` `shutdown_stall`）。
- **Windows 下装 AMD 驱动报 Code 43（预期行为，不是故障）**：刷过三字节的 VBIOS 动了 PCIR Device ID 与校验字节，AMD 官方驱动加载时会校验 VBIOS 签名，过不了就把设备判为异常 → 设备管理器里出现黄色感叹号 /「该设备无法启动（代码 43）」，显卡被识别为 RX 570 但 3D 加速与驱动面板不可用，只剩基本显示。**硬件没坏、驱动也没装错**；macOS（Metal 2，3.4 TFLOPS）与 Linux `amdgpu` 都没有这道签名校验，照常工作。要让卡回 Windows 正常用：在 Windows 下跑 `archive/windows-flash/Restore-STOCK-VBIOS.cmd` 刷回原厂 VBIOS（原厂 ROM 在 `archive/roms/` 本地存档，哈希见 `data/SHA256SUMS`）即可。详见 [`docs/03-VBIOS三字节手术.md`](docs/03-VBIOS三字节手术.md) §3.4。

---

## 免责声明

- 刷 VBIOS 有风险，操作不当可能导致显卡无法点亮，需要 SPI 编程器救砖。**请先备份、确认 SHA-256、确保刷写过程不断电。**
- 不同批次、不同显存（三星 FB / FC / 海力士）、不同 PCB 的白牌 2048SP 卡**不能照抄本仓库的字节偏移**，务必用 `scripts/vbios_patch.py` 校验原始 strap 字节后再操作。
- 本文档仅记录个人折腾过程，不构成任何保修或兼容性承诺；由此造成的任何损失由操作者自行承担。
- 文档引用到的 AMD、Apple、Broadcom、Realtek、华南金牌、Sapphire、PC Partner 等商标归各自权利人所有。

---

## 参考与致谢

- [Kemerd/rx580-2048sp-mac-egpu](https://github.com/Kemerd/rx580-2048sp-mac-egpu)：同款 2048SP 在 Sequoia 的 VBIOS 三字节方案与刷写思路，本项目的起点。
- [OpenCore Legacy Patcher](https://github.com/dortania/OpenCore-Legacy-Patcher) 及 Dortania OpenCore 指南：Modern Wireless 补丁与 OpenCore 配置。
- TechPowerUp VBIOS 数据库、PolarisBiosEditor、MorePowerTool、HWiNFO、GPU-Z、memtest_vulkan：8 月排查用到的工具。
- 贴吧、迅维网（chinafix）、痞酷網（pigoo）上那些同病相怜的帖子和维修案例——知道「不是我一个人」有时候比技术线索更重要。
- 以及这张卡的老主人、淘宝商家、和每一个在深夜陪它掉驱动的 AI。

---

## 许可

- 代码（`scripts/`）：MIT，见 [`LICENSE`](LICENSE)
- 文档与数据（其余）：CC BY-SA 4.0，见 [`LICENSE-docs`](LICENSE-docs)
