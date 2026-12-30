# 06 · 音频与 USB 排查记录（2026-12-25）

> 这一篇讲**外置 USB 音频**（喇叭不响、麦克风没声）的排查，以及 **USB 3.0 从掉 2.0 到 BIOS 调优跑满 433 MB/s 的全过程（§二）**；
> 板载 ALC897 的修复过程另见 `05-OpenCore移植与硬件验收.md` §4.1（layout-id=99 + SSDT-HPET，已修好）。

机器：X99 黑苹果，初测于 macOS 15.7.5 (24G624)，OpenCore 1.0.7（EFI 已迁入内置盘 800 MB ESP）；12-26 完成 BIOS 调优与 14 口 `USBMap.kext` 定型并升级至 **15.8.5 (24H350)**。

## 一、主问题：USB 喇叭「没有被启动」——已解决

### 诊断
设备 **BT66**（USB 音频输出，VID 0x8087 / PID 0x1024，Manufacturer Generic，
Serial 2017…5923，Location ID `0x1d120000 / 4`，挂在 EHCI `0x8d26` 的 Hub 端口 4）。

CoreAudio 侧状态全部正常：
- `alive=1`、`hidden=0`、`canDefault=1`、`canDefaultSystemDevice=1`
- 1 个输出流，48 kHz / 2 声道，`mute=0`，音量 `0.67`
- `AppleUSBAudio` (750.4) 与 `AppleUSBAudioEngine` IORegistry 节点均已 registered/matched/active
- UID：`AppleUSBAudioEngine:Generic:BT66:2017…5923:1`

**唯一问题**：默认输出设备是显卡 HDMI `F24B22F`（AppleGFXHDA），
默认系统输出也是它，所以音频引擎一直是 `IOAudioEngineState=0`，喇叭不响。
即"设备已被识别，但没有被启用为输出设备"，不是驱动或 USB 枚举故障。

### 处理
把 `kAudioHardwarePropertyDefaultOutputDevice` 和
`kAudioHardwarePropertyDefaultSystemOutputDevice` 都设为 BT66（设备 ID 75）。
`system_profiler SPAudioDataType` 现在显示 BT66 = Default Output Device / Default System Output Device。

### 验证
播放 5 秒 440 Hz 测试音期间检查内核：
`AppleUSBAudioEngine (BT66)` 的 `IOAudioEngineState=1`、
`IOAudioEngineNumActiveUserClients=1` → 引擎确实启动并在输出。
（注：Sequoia 上 HAL 的 `kAudioDevicePropertyDeviceIsRunning` 对 USB 设备一直报 0，
不能作为判据，以 IORegistry 的 `IOAudioEngineState` 为准。）

## 二、USB 3.0 实测（2026-12-25 历史排查：全掉 2.0 → 12-26 已解决跑满 5 Gb/s，见 2.8–2.9）

> 证据原文摘录见 [`data/usb-probe-excerpt-2026-12-25.txt`](../data/usb-probe-excerpt-2026-12-25.txt)。

### 2.1 先把接口对上号（官方规格 X99-4MF PLUS V1.0）

| 位置 | 接口 |
|---|---|
| 后挡板 | **2× USB 3.0（蓝色）** + 4× USB 2.0 + PS/2 + RJ45 + 3 孔音频 |
| 前置插针 | **1 组 USB 3.0（19/20-pin，对应 2 路通道）** + 1 组 USB 2.0 |
| 备注 | 主板无独立 Type-E 插针；本机机箱通过 19-pin 前置 3.0 插针一分为二引出 **前面板 USB-A 3.0（`SS06+HS09`）** 与 **前面板 USB-C（`SS05+HS10`）** |

（README 硬件表原先写的「2× USB 2.0 + 4× USB 3.0」是错的，已按官方规格改正。）

### 2.2 USBMap 与端口现状

- `USBMap.kext` **确实生效**：XHCI（`8086:8d31`，`AppleUSBXHCIPCI`，location `0x14000000`）挂着 15 个端口（HS01/02/03/04/05/07/08/09/12 + SS01~SS06），`port-count=0x15`、`kUSBMuxEnabled=Yes` 全部 registered/matched；`config.plist` 里 `XhciPortLimit=0`（用定制映射，不靠解除限制）。
- 但**所有设备都在两颗 EHCI 下**：`8086:8d26`（location `0x1d000000`）与 `8086:8d2d`（location `0x1a000000`）；XHCI 下始终 0 个设备。
- 结论没变：USB 端口映射本身没坏，喇叭问题与 USBMap 无关。

### 2.3 拔插实测：三处「3.0 口」都落在 EHCI 8d26

两个 U 盘（梵想 F302 64 GB、金士顿 DataTraveler 3.0 32 GB，均标称 USB 3.0）在两个后挡板蓝口与前面板 20-pin 之间换插，`locationID` 与所在控制器：

| 盘 | 插的位置 | locationID | 控制器 / 端口 | 协商速率 |
|---|---|---|---|---|
| 梵想 F302 | 后挡板蓝口 A | `0x1d140000` | EHCI 8d26 端口 4 | 480 Mb/s（`Device Speed=2`） |
| 梵想 F302 | 后挡板蓝口 B | `0x1d130000` | EHCI 8d26 端口 3 | 480 Mb/s |
| 金士顿 DT3.0 | 前面板 20-pin | `0x1d150000` | EHCI 8d26 端口 5 | 480 Mb/s |
| 金士顿 DT3.0 | 后挡板蓝口 A | `0x1d140000` | EHCI 8d26 端口 4 | 480 Mb/s |

（同一颗 EHCI 8d26 的端口 1、2 是两个键盘接收器 AULA-SC580EVO_2.4G 与 FGG NANO 68 V2；端口 3/4/5 就是试过的三个「3.0 口」。）

### 2.4 XHCI 侧的硬证据：SuperSpeed 从头到尾没发起过链路训练

测试期间用脚本每 1.5 s 采一次 `AppleUSB30XHCIPort` / `AppleUSB20XHCIPort` 的 IORegistry 属性：

- `SS01`~`SS06` 的 `port-status` 始终 **0**；
- `SS01` 的 `link-error-count = 2016` 从开机起一直不动，中间拔插多次**一次也没增加**（SS02~SS06 为 0）；
- XHCI 的 HS 口除 `HS05`（USBMap 标成 Internal=255，`port-status=2`，没有设备枚举出来）外全为 0；
- 控制器统计：XHCI 各口 `kPowerStateSuspended` 99~100%，`kPowerStateOn` 仅 372 ms（开机 30 分钟里端口几乎没被点亮）。

也就是说：**后挡板蓝口和前面板 20-pin 的 USB 2.0 差分线都接在 EHCI 8d26 上，SuperSpeed 那一对线没有和 XHCI 接上，或 XHCI 的 SS 侧没在工作**（BIOS 设置 / 板级走线的可能性最大，见 2.7 待测）。

### 2.5 测速：两块盘都贴着 USB 2.0 上限

只读 1 GiB 裸盘（`sudo dd if=/dev/rdiskXs1 of=/dev/null bs=1m count=1024`）：

| 盘 | 读速 |
|---|---|
| 金士顿 DataTraveler 3.0 | **33.1 MB/s** |
| 梵想 F302 | **32.2 MB/s** |

两者都贴着 USB 2.0 High-Speed 的实际上限（~35–40 MB/s）。金士顿这块是真 3.0 盘（`0951:1666`），在 3.0 下应有 100 MB/s 以上 → **瓶颈在主板这一侧，不在盘**。

### 2.6 附带发现：梵想 F302 是 USB 2.0 主控（标称 3.0）

`ioreg -p IOUSB -w0 -l -t` 读设备描述符：

| 字段 | 梵想 F302 | 金士顿 DataTraveler 3.0 |
|---|---|---|
| VID:PID | **`058f:6387`**（Alcor Micro 安国） | `0951:1666`（Kingston） |
| iManufacturer / iProduct | Fanxiang / `USB Disk` | Kingston / `DataTraveler 3.0` |
| bcdDevice | `0x0002` | `0x0110` |
| bcdUSB（2.0 总线上看到的值） | `0x0210` | `0x0210` |
| 容量 | 62.91 GB | 30.99 GB |
| 序列号 | `566F…0821` | `E0D5…0D23` |

`058f:6387` 是 Alcor Micro **USB 2.0** 闪存主控的通用 ID（AU6989 / SC908 那一代，公开的 lsusb 报告 bcdUSB 全是 2.00），`bcdDevice` 只有 0x0002。加上实测 32.2 MB/s，这块标着「USB 3.0」的梵想 F302 **基本可以判定只有 USB 2.0 通路**。买廉价 U 盘别信包装上的「3.0」，看 VID:PID 和实测速度。

> 保留一句严谨：由于主板这边 SS 一直没起来（2.4），没法在 3.0 环境里交叉验证；要坐实，把它插到一台确认能跑 5 Gb/s 的机器上看——那边也只有 480 Mb/s 就是实锤。
>
> **【2026-12-26 正式平反】上面那句严谨保留救了场——梵想 F302 不是假 3.0！**
> BIOS 改完 `xHCI Mode=Enabled` 后将梵想 F302 插回前面板 USB-A 3.0（`SS06`），直接协商为 **Up to 5 Gb/s**，实测 512 MiB 无缓存顺序读速 **`108.2 MB/s`**（甚至快过金士顿 DT 3.0 的 `87.9 MB/s`）。原因是安国新版 USB 3.0 主控复用了老 ID `058f:6387`，12-25 纯粹是被主板 `xHCI Mode=Auto` 锁在 EHCI 2.0 给冤枉了。

### 2.7 待测（已于 12-26 落地，见 2.8）

1. ~~进 BIOS 查 USB 相关选项~~ → **已命中根因**：`xHCI Mode` 原为 `Auto`、`EHCI Hand-off` 原为 `Disabled`（见 2.8）。
2. ~~用已知可用的 USB 3.0 设备复测~~ → **已通过**：致态 1 TB PSSD 在 `SS01` 跑出 5 Gb/s UASP / **433 MB/s**。
3. ~~要坐实梵想 F302 真假~~ → **已平反**：改完 BIOS 后在 `SS06` 直接协商 5 Gb/s，无缓存读速 **108.2 MB/s**（见 2.9）。

### 2.8 最终结案（2026-12-26）：BIOS 改两项，USB 3.0 直接跑满 433 MB/s

按 [`08-BIOS配置与调优记录.md`](08-BIOS配置与调优记录.md) 进主板 BIOS（AMI Aptio `2.18.1263`），只改了与 USB 相关的两项：

1. `Advanced → USB Configuration → EHCI Hand-off`：`Disabled` → **`Enabled`**
2. `IntelRCSetup → PCH Configuration → USB Configuration → xHCI Mode`：`Auto` → **`Enabled`**

**重启后实测结果（全部一次过）**：

- **旧 EHCI 退场，XHCI 全接管**：`AppleUSBEHCIPCI` 从 2 变为 **0**，全部端口统一归口 `XHCI@14000000`（`8086:8d31`），开机日志里原有的 `EHC1/EHC2 abortPipe` 报错彻底消失。
- **原 `USBMap.kext` 精准命中，零外设掉线**：
  - `HS01`：鼠标接收器 `AULA-SC580EVO_2.4G`（480 Mb/s）
  - `HS02`：键盘 `FGG NANO 68 V2`（480 Mb/s）
  - `HS05`（Internal）：`BRCM20702 Hub` → 蓝牙 `BCM_20702B0`（精准回到原先标好内建的 `HS05`）
  - `HS07`：USB 喇叭 `BT66`（12 Mb/s）
  - `HS08`：USB 电容麦（12 Mb/s）
  - **`SS01@14a00000`**：**致态 `SPIRIT PREMIUM` 1 TB PSSD**（`Device Speed = 3` / **Up to 5 Gb/s**，`port-status = 5120`，加载 **`IOUSBMassStorageUASDriver`** UASP 驱动，供电 `900 mA` 可用 / `896 mA` 需求）
- **实测顺序只读速度**：从 `/Volumes/My PSSD` 读 426 MiB 现有文件到 `/dev/null`，耗时 1.03 s，实测 **`433 MB/s`（`413 MiB/s`）**——相比之前 33 MB/s 提升 **13 倍**，已跑满 USB 3.0 5 Gb/s UASP 实战上限。

### 2.9 全物理口验证、梵想 F302 平反与最终 14 口 `USBMap.kext`（2026-12-26）

在 `SS01` 跑通 433 MB/s 后，对机箱前后全部 4 个物理 USB 3.0 口及前置 Type-C 的 USB 2.0 伴随口逐一做了插拔实测：

| 物理位置 | USB 2.0 通道 | USB 3.0 通道 | `UsbConnector` | 实测设备与成绩 |
|---|---|---|---|---|
| 后置 USB 2.0 ×4 | `HS01 / HS02 / HS07 / HS08` | — | `0` (Type-A 2.0) | 鼠标 / 键盘 / BT66 喇叭 / USB 电容麦 |
| 后置蓝口 A | `HS04` | **`SS01`** | `3` (Type-A 3.0) | 致态 PSSD：**5 Gb/s UASP，433 MB/s** 读 |
| 后置蓝口 B | `HS03` | **`SS02`** | `3` (Type-A 3.0) | 致态 PSSD / 金士顿 DT 3.0：**5 Gb/s** |
| 前面板 USB-A 3.0 | **`HS09`** | **`SS06`** | `3` (Type-A 3.0) | 创惟读卡器（`05e3:0751`）命中 `HS09`；金士顿 DT 3.0 **87.9 MB/s** 读 / **11.2 MB/s** 写；**梵想 F302 5 Gb/s、108.2 MB/s 读（正式平反）**，`link-error-count=0` |
| 前面板 USB-C | **`HS10`** *(新增)* | **`SS05`** | `9` (Type-C + Sw) | 致态 PSSD 命中 `SS05`（**5 Gb/s UASP**，`link-error-count=0`）；换标准 C-to-C 线接**魅族 21**、**华为平板 `DBR-W10`**、iPhone / 读卡器均精准命中 **`HS10`**（480 Mb/s） |
| 内置 9-pin 蓝牙 | `HS05` | — | `255` (Internal) | Broadcom `BCM_20702B0` 蓝牙模块 |
| 保留预留口 | `HS12` | — | `0` (Type-A 2.0) | 保留原表端口 |

**两项关键排查结论**：

1. **最终 14 口 `USBMap.kext`（v1.2）定型**：原 15 口映射里包含两个不存在的幽灵口 `SS03 / SS04`，且漏掉了前面板 USB-C 的 2.0 伴随口 `HS10`。通过 15 口探测表定位到 `HS10` 后，删除 `SS03 / SS04`、补入 `HS10` 并恢复全部实口，定型为 **14 口**（≤ 15 口 macOS 上限，无需 `XhciPortLimit`，`port-count=0x15`）。
2. **前面板 USB-C 接手机/平板初测无反应的真实双因**：排查过程中发现前置 C 口原接致态 3.0 正常但接魅族 21 / 华为平板仅充电不弹选项，最终拆出两个叠加原因：① 原 `USBMap.kext` 确实漏掉了前置 C 口的 2.0 伴随口 **`HS10`**；② 初测用的那根手机 C-to-C 线对双角色设备（DRP）CC 协商不标准（纯从设备移动硬盘能走 2.0，但手机/平板不握手）。补齐 **`HS10`**（定型 14 口 `USBMap.kext`）并换用致态附带的标准全功能 C-to-C 线后，**魅族 21（`2a45:2008`）与华为平板 `DBR-W10`（`12d1:107d`）均在前置 USB-C 口 `HS10` 直接秒认**，同时支持 MTP 与 ADB 调试（macOS 端传安卓 MTP 文件配合 OpenMTP 即可）。

## 三、板载 3.5mm（ALC897）说明

> 该项已于 2026-12-25 通过 `layout-id=99` + `SSDT-HPET`（FixHPET）彻底修复，`AppleHDA` 600.2 与 5 个音频引擎均已正常建立；完整排查与验收过程归档于 [`05-OpenCore移植与硬件验收.md`](05-OpenCore移植与硬件验收.md) §4.1（本节旧的未修复待办已精简移除）。

## 四、工具

`audio-output`（源码 `audio-output.swift`，`swiftc -O audio-output.swift -o audio-output` 重建）：

```
./audio-output list          # 列出设备、UID、默认设备、音量/静音状态
./audio-output set BT66      # 按名称或 ID 设为默认输出 + 默认系统输出
./audio-output set F24B22F   # 切回 HDMI 输出
./audio-output test          # 播放 Ping.aiff 测试音
```

黑苹果重启或 USB 喇叭拔插后若默认输出跳回 HDMI，直接 `./audio-output set BT66` 即可恢复。

## 五、麦克风排查（2026-12-25，已解决：物理静音开关被关闭）

设备 **USB Condenser Microphone**（DCMT Technology，VID 0x31b2 / PID 0x0011，
Serial 214b…0178，Location `0x1a130000 / 3`，EHCI `0x8d2d` Hub 端口 3）。

### macOS / 驱动侧全部正常
- 已是 **Default Input Device**（ID 71），`alive=1`、`canDefaultInput=1`、48 kHz / 单声道 / 16-bit
- 内核控制节点：`IOAudioLevelControl` Usage=`inpt` SubType=`vlme`，**值 100 / 上限 100**（输入增益已拉满）；
  `IOAudioToggleControl` Usage=`inpt` SubType=`mute`，**值 0**（未静音）；CoreAudio `mute(input)=0`
- 麦克风权限：TCC 里 `kTCCServiceMicrophone | com.tencent.workbuddy.mac | auth_value=2`（已允许）
- 实际录音 3 秒拿到 144000 帧，录音期间内核 `AppleUSBAudioEngine` 的
  `IOAudioEngineState=1`、`NumActiveUserClients=1` → 输入引擎确实启动，USB 等时链路正常
- 设备不暴露软件输入音量（`VolumeScalar(input)` 不存在），增益靠麦克风硬件旋钮

### 但采不到声音
- 电平 `peak≈0.000044`、`rms≈0.000029`、**-90.9 dBFS**，几乎恒等于 16-bit 的
  1 LSB（3.05e-05）量化噪声，即 ADC 输出的是"数字静音"
- 声学回路验证：BT66 播放 440 Hz 测试音时同步录音 = **-92.6 dBFS**，
  安静环境 = -90.8 dBFS，**毫无变化** → 麦克风对外界声音无响应
- 结论：**不是配置/驱动/端口/权限问题**，是麦克风硬件侧没有信号进来

### 最终定位（用户确认，问题已关闭）
用户自己把麦克风上的物理静音/开关**关闭**了；打开后实测录音正常。
所以上文的 -90 dBFS 数字静音完全由物理静音造成，麦克风本体、
AppleUSBAudio 驱动、USB 端口、TCC 权限、输入增益控制均无故障。
**无需改 EFI、驱动或 USBMap**；`mic-meter` 保留作为以后快速自检工具。

**实测闭环（用户提供的语音备忘录 `新录音.m4a`）**：3.625 s，AAC 单声道 48 kHz / 61 kbps，31.8 KB；
整体 `peak=-22.1 dBFS`、`rms=-44.8 dBFS`，每 0.25 s 分段电平在 -60.2 ~ -34.7 dBFS 之间起伏
（15/15 段均有信号，有明显语音动态）。相比静音时的 -90.9 dBFS 提升约 46~56 dB，
确认物理静音开关就是唯一原因，麦克风采集链路完全正常。此后音频问题整体关闭。

### 排查顺序（第 2 项命中，已解决）
1. 用 `./mic-meter`（实时电平表）边看边操作：正常说话应到 -40 ~ -10 dBFS
2. **检查麦克风上的物理静音键、增益旋钮是否拧到 0、麦克风头/3.5mm 连接是否插好 ← 命中（物理静音被关闭）**
3. 换一个 USB 口（尤其换到另一条 EHCI 总线或直接试蓝色 USB 3.0 口）再测
4. 拿到另一台机器（Windows）上验证麦克风本体；若仍无信号则是硬件故障
5. 若只是需要"能用的麦克风"，板载 ALC897 已修好（见 `05` §4.1），可直接接主板 3.5 mm 输入

### 工具
`mic-meter`（源码 `mic-meter.swift`）：
```
./mic-meter          # 持续显示电平，Ctrl+C 停止
./mic-meter 10       # 录 10 秒后给出结论
```

