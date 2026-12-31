# X99 黑苹果 · RX 580 2048SP：从「5 秒真男人」到 Metal 满速

> 华南金牌 X99-4MF PLUS + Xeon E5-2680 v4 + 一张 2048SP 白牌 RX 580，
> 从锁 300 MHz 的「5 秒真男人」矿卡，到能跑 Metal 2 的黑苹果工作站。

![platform](https://img.shields.io/badge/macOS-15.8.5%20Sequoia-1f6feb)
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

## 最终验收（2026-12-25～31，删除所有 device-id 注入并完成全项补齐与 M.2 NVMe 迁移复测）

| 项目 | 状态 | 证据 |
|---|---|---|
| macOS | Sequoia **15.8.5 (24H350)**，从 **M.2 NVMe 内置盘 ESP** 启动（15.7.5 OTA 升级后用 OCLP 2.5.1 补回 Wi-Fi，全项零回归） | `boot-device-path` 指向 `WD Blue SN570`；拔掉 U 盘正常引导 |
| 显卡 | 原生 **AMD Radeon RX 570**，8 GB，Metal 2，H.264/HEVC 硬解硬编，DP + HDMI **双屏异刷 30-Bit** 正常 | `MTLCreateSystemDefaultDevice()` 非空，`AMDEllesmereGraphicsAccelerator` 正常激活，VideoToolbox 硬解/硬编均开启 |
| Metal 计算 | 20 s / 495 次 dispatch / **3.401 TFLOPS** / **0 错误** | `data/metal_stress_result.txt` |
| 显存带宽 | 4 s / 605 次拷贝 / **162.2 GB/s** / 校验无错误 | 同上 |
| 烤机温度 | 26 → 峰值 51 → 回落到 40 °C，核心稳定 1284 MHz，风扇 1560 → 1752 RPM | 同上 |
| Wi-Fi | Broadcom BCM4360（BCM94360CD 类），5 GHz 802.11ac，正常（`en1` 已标 `built-in`） | OCLP Modern Wireless + 根补丁；`en1` `IOBuiltin=Yes` |
| 蓝牙 | BCM20702B0，固件 v150，正常 | `system_profiler SPBluetoothDataType` |
| 有线 | Realtek RTL8111，千兆，正常（`en0` 主网卡 `built-in`） | `RealtekRTL8111 2.4.3`；`en0` `IOBuiltin=Yes` |
| 电源管理 | XCPM mode=1，`X86PlatformPlugin` 已加载；`USBX` 电源上限生效；板载 COM 串口与 EMS 已在 BIOS 关闭 | `kmutil showloaded`、`AppleUSBHostResources`（5100 / 2100 mA）；`serial0`/`UAR1`/`SPCR` 已消失 |
| SMBus / RTC | `SSDT-SBUS-MCHC`（`SMBS→BUS0` + `MCHC`）已加载；`DisableRtcChecksum=True` | `IOACPIPlane` 均 `_STA=15`，`AppleSMBusPCI/Controller` 已加载；见 `docs/05` §4.6 |
| 存储 / TRIM | **WD Blue SN570 1 TB M.2 NVMe 主系统盘**（PCIe 3.0 x4 `8.0 GT/s`，`NVMeFix 1.1.3`，2 GiB 无缓存实测 **写 `3205 MB/s` / 读 `2176 MB/s`**）+ Fanxiang S100PRO 1 TB SATA 数据盘；**双盘 TRIM 开启** | `IONVMeFamily 2.1.0` + `NVMeFix 1.1.3` + `ThirdPartyDrives=True`；`TRIM Support: Yes`，`0` 内核恐慌 |
| 传感器 | VirtualSMC + SMCProcessor + SMCSuperIO（BIOS 实机为 `NCT5532D`，驱动识别 `NCT6779D`） | 14 核温度、封装功耗、主板风扇 RPM 实时可读 |
| CPU 性能 | Geekbench 6 单核 **957** / 多核 **6468**（28 线程；开启 `AppleXcpmForceBoost=True` 后睿频兑现，较 661 / 4333 提升 +45% / +49%，回到同型号参考区间 930–1150 / 6700–8000 附近） | [`/v6/cpu/19637592`](https://browser.geekbench.com/v6/cpu/19637592)；三轮对比见 `docs/05` §4.3 |
| GPU 性能 | Geekbench 6 Compute (**OpenCL**) **33769**；识别为 AMD Radeon RX 570，32 CU，最高频率 1284 MHz，8 GB，成绩正常 | [`/v6/compute/7027032`](https://browser.geekbench.com/v6/compute/7027032)；分析见 `docs/05` §4.4 |
| 音视频 | HDMI 音频正常；USB 喇叭 / USB 电容麦正常 | `docs/06-音频与USB排查.md` |
| 声卡 | 板载 ALC897 **已修复**：`layout-id=99` + `SSDT-HPET`，Built-in Speaker / Headphone / Line In / Mic 全部枚举 | `SPAudioDataType`；`AppleHDA` 600.2 已加载；过程见 `docs/05` §4.1 |
| USB 3.0 | ✅ **已修复（4 个物理 3.0 口全跑 5 Gb/s）**：BIOS 改 `xHCI Mode=Enabled` + `EHCI Hand-off=Enabled`，定型 **14 口 `USBMap.kext`**（删幽灵口 `SS03/04`，补前置 C 口 2.0 `HS10`）；致态 PSSD **433 MB/s** UASP、梵想 F302 **108.2 MB/s**（正式平反）、金士顿 DT 3.0 **87.9 MB/s** | `SS01/02/05/06` 均 5 Gb/s、`IOUSBMassStorageUASDriver`；见 `docs/06` §2.8–2.9、`docs/08` |
| M.2 兼容性 | ✅ **当前不屏蔽 M.2**（已换装兼容盘 WD Blue SN570，`SSDT-DNVMe.aml` 保留备用但默认 `Enabled=False`）；不兼容盘避坑名单（Micron 2200S / PM981 等）见 [`EFI/README.md`](EFI/README.md) | `docs/05` §4.2、`EFI/README.md` |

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
| 存储 | **WD Blue SN570 1 TB M.2 NVMe**（主系统盘，PCIe 3.0 x4，TRIM + `NVMeFix 1.1.3`） + Fanxiang S100PRO 1 TB SATA SSD（APFS 数据盘，TRIM 开启） + 西数 500 GB HDD（NTFS 只读挂载）；*注：原 M.2 位不兼容 macOS 的 Micron 2200S 已拆换* |
| 引导 | OpenCore 1.0.7，SMBIOS `iMacPro1,1`，OpenCore Legacy Patcher 2.5.1 |
| 系统 | macOS Sequoia 15.8.5 (24H350) |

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
| 2026-12-25 | EFI 迁入内置盘 800 MB ESP；全硬件巡检；排查 USB 音频与麦克风；**声卡 ALC897 修复**（layout 99 + SSDT-HPET）；实测 USB 3.0（全口掉 EHCI 2.0，曾误判梵想 F302 为 2.0 主控） |
| 2026-12-26 | `disk0` 合并为整盘 1 TB APFS；深度体检补齐 SATA SSD TRIM、`SSDT-USBX`、`SSDT-SBUS-MCHC`、`DisableRtcChecksum`、Wi-Fi `built-in`、清理 ESP 日志；进 BIOS 关 COM 串口 & EMS，改 `xHCI Mode=Enabled` + `EHCI Hand-off=Enabled`，**4 个物理 USB 3.0 口全跑 5 Gb/s（致态 433 MB/s）**、**给梵想 F302 平反（108.2 MB/s）**，定型 14 口 `USBMap.kext`；随后 OTA 升级至 **macOS Sequoia 15.8.5（24H350）**并重打 OCLP 2.5.1 根补丁，全项零回归 |
| 2026-12-27 | DP + HDMI **双屏异刷 30-Bit** 原生点亮 |
| 2026-12-31 | 拆下不兼容的 Micron 2200S，换装 **WD Blue SN570 1 TB M.2 NVMe** 并完成全系统迁移（绕过 Sequoia + OCLP 迁移助理 30 秒重启死循环，改用「撤回 OCLP → `asr` 1:1 整盘克隆 → 二次重启重打 OCLP」）：关闭 `SSDT-DNVMe.aml`（保留备用）、加入 **`NVMeFix.kext 1.1.3`**，PCIe 3.0 x4 实测无缓存 **写 `3205 MB/s` / 读 `2176 MB/s`**，旧 SATA 盘转作数据盘，全系统体检零 panic |

详细叙事见 [`docs/01-时间线.md`](docs/01-时间线.md)，8 月完整排查报告原文见 [`archive/reports/显卡锁频排查报告-2026-08-29.md`](archive/reports/显卡锁频排查报告-2026-08-29.md)。

---

## 仓库地图

```
.
├── README.md                          ← 你在这里
├── LICENSE / LICENSE-docs             ← 作者原创脚本（MIT）与文档/数据（CC BY-SA 4.0）许可
├── THIRD_PARTY_NOTICES.md             ← EFI 第三方组件与图片资源的版权/许可证及 GPL 源码来源
├── assets/x99-4mf-plus.png            ← 主板规格图（来源：主板商品页截图）
├── EFI/                               ← 脱敏版 OpenCore 1.0.7 完整引导（含 14 口 USBMap 与自编 SSDT；用前请读 EFI/README.md 重生三码）
├── docs/
│   ├── 01-时间线.md                    ← 完整叙事（3 月→12 月）
│   ├── 02-显卡5秒真男人复盘.md           ← 8.29 排查的精华与结局
│   ├── 03-VBIOS三字节手术.md             ← 6FDF → 67DF 实施全记录
│   ├── 04-WiFi-OCLP修复.md              ← BCM4360 在 Sequoia 的复活
│   ├── 05-OpenCore移植与硬件验收.md       ← ESP 迁移、巡检、压测、CPU 跑分（§4.3）、处理器名称（§4.5）
│   ├── 06-音频与USB排查.md               ← USB 喇叭 / 麦克风排障；USB 3.0 实测与 BIOS 结案（§二）
│   ├── 07-踩坑清单.md                   ← 29 条血泪教训
│   └── 08-BIOS配置与调优记录.md           ← 华南 X99-4MF PLUS（AMI 2.18.1263）BIOS 实调记录与验收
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
│   ├── windows-flash/                  ← Windows 刷写脚本与说明
│   └── roms/                           ← 你的两份 ROM 本地存档（默认 .gitignore，不随仓库发布）
```

> ⚠️ **仓库不含 VBIOS ROM 二进制，但已提供脱敏版 `EFI/` 目录。** 显卡 ROM 属于厂商固件且因卡而异，仓库只提供补丁脚本与哈希；`EFI/OC/config.plist` 已移除本机真实 SMBIOS 序列号、MLB、UUID 与网卡 MAC，**直接套用前请务必先阅读 [`EFI/README.md`](EFI/README.md)**（用 `GenSMBIOS` 重新生成三码，换主板/BIOS/CPU 时需重做 DSDT 相关补丁与 `USBMap.kext`；当前默认不屏蔽 M.2，若插有 Micron 2200S / PM981 等不兼容 M.2 固态请重新启用 `SSDT-DNVMe.aml`）。`archive/roms/` 与 `video/` 仅作本机存档，已被 `.gitignore` 排除，**请勿提交到公开仓库**。
>
> ℹ️ **关于 Git 历史脱敏说明**：当前 `HEAD` 所有文件均已脱敏（且本机真实 SMBIOS 序列号 / UUID / MAC 从未提交过）；但早期历史提交（`a998292` 之前）保留了脱敏前的两块普通 U 盘出厂序列号，仓库未对历史做 `force-push` 重写。

---

## 复现路线

> 前提：你有一张 `1002:6FDF` 的白牌 RX 580 2048SP，以及能进 Windows + 能正常启动的 macOS。

1. **备份原厂 VBIOS（硬性前置，最重要）**  
   **本仓库不含任何 ROM 文件，没有拿到自己卡的双份原厂 dump 前不要开始刷写。** Windows 下装 `AMDVBFlashDriverInstaller.exe`，用 `amdvbflash.exe -s 0 dump1.rom` 读两遍并逐字节比对，留存 SHA-256。
2. **打补丁**  
   `python3 scripts/vbios_patch.py dump1.rom patched.rom`，脚本会先校验输入 legacy 校验和与镜像结构，只改三处：strap `0xFD→0x7D`、PCIR Device ID `6F→67`（兼容 Legacy 与 UEFI/GOP 镜像）、legacy 校验字节。
3. **刷入**  
   `amdvbflash -unlockrom 0` → `amdvbflash -p 0 patched.rom -fa -fp` → 回读比对并留档哈希 → **完全关机**再开机。（`archive/windows-flash/` 的批处理内置的是作者本卡路径与哈希，复现他卡时需先修改顶部变量或改用通用命令。）
4. **移除注入**  
   挂载你的 ESP 分区后运行 `python3 scripts/remove_deviceid_inject.py /Volumes/ESP/EFI/OC/config.plist`（会自动创建 `.bak` 备份），或手工删掉 `DeviceProperties` 里显卡的 `device-id=df670000`；用 `ocvalidate` 校验。
5. **验收**  
   查 `system_profiler SPDisplaysDataType` 是否出现 Metal；再在已安装 Xcode Command Line Tools（提供 `swift` 工具链）的 macOS 上运行 `python3 scripts/run_metal_stress.py`（默认写入 `data/metal_stress_result.txt`，可用 `-o` 指定输出路径），看算力能否上 3 TFLOPS 且 0 错误。

详细步骤与每一步的判据见 [`docs/03-VBIOS三字节手术.md`](docs/03-VBIOS三字节手术.md)。

---

## 已知问题 / 待办

> 历史已解决项（板载 ALC897、CPU 睿频、处理器名称、SATA TRIM / USBX / SMBus / RTC / Wi-Fi built-in、BIOS 关串口与 **USB 3.0 5 Gb/s 满速 433 MB/s**）均已归档至上方「最终验收」表及 [`docs/05`](docs/05-OpenCore移植与硬件验收.md)、[`docs/06`](docs/06-音频与USB排查.md)、[`docs/08`](docs/08-BIOS配置与调优记录.md)。

- **睡眠 / 唤醒与 3.5 mm 物理插孔实测（延后待测）**：目前 `sleep=0` 尚未实测 S3 睡眠/唤醒；板载 ALC897 已通过驱动层验收但尚未实插耳机/麦。
- **Windows 下装 AMD 驱动报 Code 43（预期行为，不是故障）**：刷过三字节的 VBIOS 动了 PCIR Device ID 与校验字节，AMD 官方驱动加载时会校验 VBIOS 签名，过不了就把设备判为异常 → 设备管理器里出现黄色感叹号 /「该设备无法启动（代码 43）」，显卡被识别为 RX 570 但 3D 加速与驱动面板不可用，只剩基本显示。**硬件没坏、驱动也没装错**；macOS（Metal 2，3.4 TFLOPS）与 Linux `amdgpu` 都没有这道签名校验，照常工作。要让卡回 Windows 正常用：在 Windows 下使用**你自己事先备份的原厂 ROM**（公开仓库不包含 ROM，作者本机归档在被 `.gitignore` 排除的 `archive/roms/`，本卡参考哈希见 `data/SHA256SUMS`），确认 `EXPECT_STOCK` 哈希无误后跑 `archive/windows-flash/Restore-STOCK-VBIOS.cmd` 刷回原厂 VBIOS 即可。详见 [`docs/03-VBIOS三字节手术.md`](docs/03-VBIOS三字节手术.md) §3.4。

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

- 原创脚本（`scripts/`、`archive/windows-flash/*.cmd`）：MIT，见 [`LICENSE`](LICENSE)
- 原创文档与数据（`README.md`、`docs/`、`data/`、`archive/reports/` 等）：CC BY-SA 4.0，见 [`LICENSE-docs`](LICENSE-docs)
- 第三方二进制与图片（`EFI/` 内 OpenCore / Kexts / 驱动（含 GPLv3 `exfat_x64.efi`、GPLv2 `RealtekRTL8111.kext`、Apple/OCLP 组件）及 `assets/x99-4mf-plus.png`）：不适用上述仓库许可证，各自归原权利人所有并沿用其原始许可证，详见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)
