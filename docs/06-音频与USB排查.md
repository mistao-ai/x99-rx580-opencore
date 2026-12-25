# 06 · 音频与 USB 排查记录（2026-12-25）

> 这一篇主要讲**外置 USB 音频**（喇叭不响、麦克风没声）的排查；
> 板载 ALC897 的修复过程另见 `05-OpenCore移植与硬件验收.md` §4.1（layout-id=99 + SSDT-HPET，已修好）。

机器：X99 黑苹果，macOS 15.7.5 (24G624)，OpenCore 1.0.7（EFI 已迁入内置盘 800 MB ESP）。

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

## 二、USB 层面排查结论

- `USBMap.kext` **确实生效**：IORegistry 里 XHCI (00:14.0) 有
  `ports`（HS01/02/03/04/05/07/08/09/12 + SS01~SS06 共 15 个）、
  `port-count=0x15`、`kUSBMuxEnabled=Yes`；config.plist 里 `XhciPortLimit=0`（用定制映射，不靠解除限制）。
- 当前所有 USB 设备（Akko 键盘、USB 电容麦、金士顿 U 盘、BT66、AULA 2.4G 接收器、
  BRCM20702 蓝牙）都挂在两个 EHCI 总线 `0x8d2d` / `0x8d26` 下；
  **USB 3.0 总线（XHCI）下没有任何设备**。
- 金士顿 DataTraveler 3.0（USB 3.0 U 盘）只跑 `Up to 480 Mb/s`，说明它插在
  被 EHCI 接管 / 没有 3.0 引脚的口上。若要验证 USB 3.0 是否可用，
  把 U 盘插到主板蓝色 USB 3.0 口，再看 `system_profiler SPUSBDataType` 的
  "USB 3.0 Bus" 下是否出现该设备且速度 5 Gb/s。
- 结论：USB 端口映射本身没坏，喇叭问题与 USBMap 无关。

## 三、声音的另一半：板载 3.5mm 无输出（待办，未改动）

- HDEF@1B 是 **Realtek ALC897**（`CodecID=0x10ec0897` = 283904151），
  `AppleALC.kext 1.9.7` + `Lilu 1.7.2` 均已加载，`layout-id=7` 已注入。
- 但 `AppleHDAController@1B` / `IOHDACodecDevice@1B,0` 都是 `!registered, !matched`，
  没有 `AppleHDAEngine` 节点，CoreAudio 设备列表里也没有板载输出 → 主板音频口不响。
- 根因：`AppleALC.kext/Contents/Info.plist` 的 `HDAConfigDefault` 中，
  CodecID 283904151 (ALC897) 的条目 LayoutID 是 **31、23、21** 等，**没有 7**。
  当前注入的 7 对该 codec 无匹配布局，AppleALC 无法完成补丁。
- 建议修复（需重启、要改内置盘 ESP 中的 config.plist）：
  1. 低风险试法：boot-args 追加 `alcid=31`（不删原 layout-id，alcid 优先），重启验证
  2. 或把 config.plist `DeviceProperties → Add → PciRoot(0x0)/Pci(0x1B,0x0)` 的
     `layout-id` 从 `07000000` 改成 `1f000000`（31），重启验证
  3. 判据：`system_profiler SPAudioDataType` 出现内置输出设备；
     不行再依次试 23 (`17000000`)、21 (`15000000`)
  4. 回退：删除 `alcid=` 或把 layout-id 改回 `07000000`
- 注意：AppleALC 布局号必须同时被 AppleALC 的 HDAConfigDefault 与 AppleHDA
  的 layout 资源支持，试之前先确认对应 layout 文件存在。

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

