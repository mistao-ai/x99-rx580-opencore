# 05 · OpenCore 移植、验收与硬件巡检

> 目标：EFI 从 U 盘搬进内置硬盘的 ESP，拔掉 U 盘也能正常启动；
> 然后逐个确认硬件。板载声卡 ALC897 的修复与验证记录在本篇 §4.1。

---

## 一、最终 EFI 配置要点

| 项 | 值 |
|---|---|
| 引导 | OpenCore **1.0.7**（`ocvalidate` 无问题） |
| SMBIOS | `iMacPro1,1`；`PlatformInfo → Generic → ProcessorType = 3841`（`0x0F01`，Xeon W 族，用于处理器名称，见 §4.5） |
| Kexts | Lilu 1.7.2、WhateverGreen 1.7.0、VirtualSMC 1.3.7（含 SMCProcessor / SMCSuperIO）、AppleALC 1.9.7、RealtekRTL8111 2.4.3、USBMap 1.2（14 口）、CpuTscSync 1.1.2、RestrictEvents 1.1.6、IOSkywalkFamily（OCLP 1.2.0 / bundle 1.0）、IO80211FamilyLegacy（OCLP 1.0.0 / bundle 12.0，含 AirPortBrcmNIC 14.0）、AMFIPass 1.4.1 |
| ACPI | `SSDT-EC.aml`、`SSDT-UNC.aml`、`SSDT-PLUG.aml`、`SSDT-RTC.aml`、`SSDT-DNVMe.aml`（原用于屏蔽 Micron 2200S，**12-31 换 WD SN570 后已改为 `Enabled=False` 备用**）、`SSDT-HPET.aml`（FixHPET，修声卡，见 §4.1）、**`SSDT-USBX.aml`**（USB 电源上限，见 §4.6）、**`SSDT-SBUS-MCHC.aml`**（`SMBS→BUS0` + `MCHC`，见 §4.6）；`ACPI → Patch` 4 条：HPET `_STA→XSTA`、`_CRS→XCRS`、RTC 去 IRQ 8、TMR 去 IRQ 0 |
| boot-args | `-v keepsyms=1 debug=0x100 npci=0x2000 revpatch=sbvmm,cpuname ipc_control_port_options=0 -amfipassbeta`（保留 `-v` 开机跑码；`cpuname` 用于处理器名称，见 §4.5） |
| NVRAM | `csr-active-config = 03080000`；`SecureBootModel = Disabled`；`4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102`：`revcpu = 1`、`revcpuname = Intel Xeon E5-2680 v4`（见 §4.5） |
| DeviceProperties | 声卡 `PciRoot(0x0)/Pci(0x1B,0x0)` → `layout-id=63000000`（99，华南金牌 QD4 布局）；有线 `PciRoot(0x0)/Pci(0x1C,0x5)/Pci(0x0,0x0)` → `built-in=01`；无线 `PciRoot(0x0)/Pci(0x1C,0x4)/Pci(0x0,0x0)` → `built-in=01`（12-26 补齐）；**已删除显卡的 `device-id=df670000` 注入** |
| Kernel → Block | `com.apple.iokit.IOSkywalkFamily`（Exclude，24.0.0~24.99.99） |
| Kernel → Quirks | `XhciPortLimit=False`（用 USBMap 端口映射）、`AppleXcpmForceBoost=True`（见 §4.3）、**`ThirdPartyDrives=True`**（SATA SSD TRIM，见 §4.6）、**`DisableRtcChecksum=True`**（防 X99 CMOS 校验错，见 §4.6） |
| Misc → Debug | `Target=3`（12-26 从 `67` 下调并清理 ESP 根目录旧 `opencore-*.txt` 日志，保留 `-v` 屏幕跑码） |

为什么删掉显卡 `device-id` 注入？因为它只让 framebuffer 加载，Metal 加速器实例仍是 0；真正起作用的是 VBIOS 改出的 67DF（见文档 03）。删掉后 `system_profiler SPDisplaysDataType` 里看到的还是 RX 570 + Metal，证明不依赖注入。

---

## 二、把 EFI 搬进内置硬盘（ESP 新建实录）

### 2.1 事前状态

内置 Fanxiang S100PRO 1 TB（`disk0`）：

| 分区 | 内容 | 大小 |
|---|---|---|
| disk0s1 | Windows NTFS（Microsoft Basic Data） | 755.8 GB |
| disk0s2 | APFS 容器（macOS） | 原 268.4 GB |

**没有 ESP，也没有未分配空间。**

### 2.2 操作步骤

1. 在线缩小 APFS 容器：268.4 GB → 267.5 GB（267,499,999,232 字节），腾出空间；
2. 在磁盘尾部新建 **800 MB EFI System Partition**：
   - 分区类型必须用 GPT 类型 UUID `C12A7328-F81F-11D2-BA4B-00A0C93EC93B`（`diskutil` 里写成 `%C12A7328-…%` 形式）并指定 `%noformat%`；
   - **不能用 `diskutil eraseVolume FAT32 EFI`**：它会把分区类型改成 Microsoft Basic Data（而且分区编号还会跳），系统/Win 都不认；
   - 新分区编号最终是 **disk0s3**；
3. 手工在 `disk0s3` 上创建 FAT32 文件系统，卷名 `ESP`：

   ```bash
   newfs_msdos -F 32 -v ESP /dev/disk0s3
   ```

   注意：**只格式化，不改分区类型**；
4. 挂载。`diskutil mount disk0s3` 可能因为 msdosfs 模块未加载而失败，用：

   ```bash
   sudo /sbin/mount_msdos /dev/disk0s3 /tmp/esp_mnt
   ```

5. 把 U 盘 VTOYEFI 上的完整 EFI 用 `ditto` 复制到 `/tmp/esp_mnt/EFI`；
6. 逐文件校验 SHA-256：**134 个文件，与 U 盘 EFI 完全一致**；
7. `diskutil unmount` 卸载，重启进 BIOS 选内置盘 UEFI 项。

### 2.3 踩过的坑

| 坑 | 现象 | 解决 |
|---|---|---|
| `diskutil addPartition disk0s2 EFI ESP 800M` | 报 EFI 类型非法 | 用 GPT 类型 UUID + `%noformat%` |
| `diskutil eraseVolume FAT32 EFI disk0s3` | 分区类型变成 Microsoft Basic Data，编号变 disk0s4 | 删掉重新按 EFI 类型建，用 `newfs_msdos` 只格式化 |
| `diskutil mount disk0s3` | 挂载失败 | `/sbin/mount_msdos` 手工挂载 |
| `gpt remove/add` 直接改分区表 | 被系统拒绝 | 放弃，改用 `diskutil` |
| 沙箱里执行挂载 | 需要管理员权限、脚本含中文路径报错 | 把脚本拷到 `/tmp` 再 `osascript ... with administrator privileges` 执行 |

### 2.4 验证结果

- 启动项 `boot-device-path` 指向内置盘 ESP（不是 U 盘）；
- **拔掉 U 盘重启仍能正常进 macOS**；
- 12-26 已清空原 Windows NTFS 分区并将 `disk0` 合并为整盘单系统：**`disk0s1`（1.0 TB APFS）+ `disk0s2`（800 MB ESP）**；
- U 盘的 VTOYEFI 分区作为回退方案（想回退时开机选 U 盘启动即可）；12-25 已与内置盘 ESP 同步为最新版（layout-id=99 + SSDT-HPET，135 文件 SHA-256 一致），旧版备份在 U 盘 `X99-EFI-backup-2026-12-25/EFI-before-hpet-sync/`；
- EFI 备份位置：
  - 工作盘/ U 盘：`X99-EFI-backup-2026-12-24/`（EFI-original、EFI-OCLP-Wireless）
  - `X99-EFI-backup-2026-12-25/`（EFI-final-67DF-no-inject、config.plist.with-device-id）
  - 本机 `gpu-fix/efi-backup/`（含 12-25 与 12-26 各轮改前/改后完整 EFI 快照）

---

## 三、Metal 验收

### 3.1 系统级检查

```bash
system_profiler SPDisplaysDataType
# → AMD Radeon RX 570，Metal 支持：Metal 2，VRAM 8 GB

ioreg -r -c AMDRadeonX4000_AMDEllesmereGraphicsAccelerator -l | head
# → 能看到加速器节点（或用 ioreg -r -c IOAccelerator 查看）

kmutil showloaded | grep -iE 'WhateverGreen|Lilu|AMDRadeon'
# → 均正常加载
```

`MTLCreateSystemDefaultDevice()` 返回非空（见压测输出第一行 `METAL_DEVICE: AMD Radeon RX 570`）。

> **关于 Metal 版本（2026-12-25 查证）**：系统 `system_profiler` 报告的是 **Metal 2**，不是 Metal 3。
> 用 Swift 实测：`device.supportsFamily(.metal3) == false`，`supportsFamily(.mac2) == true`、`supportsFamily(.common3) == true`。
> 这是 Polaris（RX 570/580）架构在 macOS 上的能力上限，并非驱动没配好；Metal 2 的完整计算管线足以跑满这张卡的算力（3.401 TFLOPS）。

### 3.2 压测工具

- [`scripts/metal_stress.swift`](../scripts/metal_stress.swift)：纯 Swift + Metal 命令行程序
  - 20 秒计算压测：循环 dispatch 浮点运算，累计并校验结果是否 finite；
  - 4 秒显存压力：两块 512 MB buffer 来回 blit 拷贝；
  - 输出 TFLOPS、GB/s、错误数。
- [`scripts/run_metal_stress.py`](../scripts/run_metal_stress.py)：拉起 Swift 程序，同时每 0.5 秒用 `ioreg` 抓 GPU 温度/频率/风扇/功耗/占用，最后汇总时间线默认保存到 `data/metal_stress_result.txt`（可通过 `-o <路径>` 指定其他文件）。

运行（需 macOS 已安装 Xcode Command Line Tools 提供 `swift` 工具链）：

```bash
python3 scripts/run_metal_stress.py
# 若不想覆盖仓内基线结果，可用 -o 指定输出路径：
python3 scripts/run_metal_stress.py -o /tmp/metal_stress_result.txt
```

### 3.3 结果（删除 device-id 注入后复测，2026-12-25）

| 指标 | 结果 |
|---|---|
| Metal 设备 | AMD Radeon RX 570，非 headless，非低功耗 |
| 最大工作集 | 8192 MB |
| 计算线程组上限 | 1024 |
| 20 s 计算 | 495 dispatch，**3.401 TFLOPS**，**0 错误**，结果全 finite |
| 显存拷贝 | 605 次，**162.2 GB/s**，校验无错误 |
| 温度 | 26 → 峰值 51 → 回落到 40 °C |
| 核心频率 | 1284 MHz 全程稳定（个别 1272~1273） |
| 风扇 | 1560 → 1752 RPM |
| 传感器功耗读数 | 空载 37 W，负载 235~306 W（IOAccelerator 估算值，仅参考趋势） |

完整输出见 [`data/metal_stress_result.txt`](../data/metal_stress_result.txt)。

> 首测（EFI 还留着 device-id 注入、且从 U 盘引导）为 3.13 TFLOPS / 160 GB/s；复测为 3.401 TFLOPS / 162.2 GB/s。前后一致，说明性能来自真 67DF VBIOS，而非注入。

---

## 四、硬件巡检（初检 2026-12-25，12-26 补齐并升级至 15.8.5）

> 注：下表基于 12-25 macOS 15.7.5 首轮全硬件巡检整理，并已同步 12-26 底层补齐、BIOS 调优、14 口 USBMap 定型及 OTA 升级至 **15.8.5 (24H350)** 后的最终状态；§4.3 / §4.4 跑分保留 12-25 当时实测快照。

方法：`system_profiler SP*`、`ioreg -a -l -w0` 经 Python plistlib 解析、`kmutil showloaded`、`log show --last boot`、`pmset`；音频用 `docs/06` 里的小工具。

| 部件 | 状态 | 依据 |
|---|---|---|
| 显卡 | ✅ RX 570 67DF，Metal 2，8 GB | 见上 |
| HDMI 音频 | ✅ | `F24B22F` AppleGFXHDA 正常 |
| Wi-Fi | ✅ BCM4360 5 GHz | `en1` 已连接，吞吐正常 |
| 蓝牙 | ✅ BCM20702B0，固件 v150 | `SPBluetoothDataType` |
| 有线网卡 | ✅ RTL8111 | 驱动 `RealtekRTL8111 2.4.3` 加载，`en0` 拿到 DHCP |
| SATA / TRIM | ✅ Fanxiang SSD（TRIM 已开启）+ WD HDD（NTFS 只读），均 6 Gbps | `SPSerialATADataType`；见 §4.6 |
| CPU 电源管理 | ✅ XCPM mode=1，`X86PlatformPlugin` 已加载 | IORegistry 与 `kmutil showloaded` |
| SMC | ✅ VirtualSMC + SMCProcessor + SMCSuperIO（BIOS 实机 `NCT5532D`，驱动识别 `NCT6779D`） | 14 核温度、功耗与主板风扇 RPM 实时可读 |
| USB 电源 / SMBus | ✅ `SSDT-USBX` + `SSDT-SBUS-MCHC` + `DisableRtcChecksum` | `AppleUSBHostResources`（5100/2100 mA）；`SMBS→BUS0` + `MCHC` 生效，见 §4.6 |
| USB 映射 | ✅ **USBMap 14 端口最终定型**（12-25 初检 15 口，12-26 删幽灵口 `SS03/04`、补前置 C 口 `HS10` 后定型 14 口；XHCI 全接管，旧 EHCI 已退场） | `HS01–05/07–10/12` + `SS01/02/05/06` 全部命中，见 §4.6 与 `docs/06` §2.9 |
| USB 音频 | ✅ USB 喇叭 BT66 / USB 电容麦 | 见 `06-音频与USB排查.md` |
| 板载声卡 ALC897 | ✅ **已修复** | `layout-id=99` + `SSDT-HPET`；`AppleHDAController@1B` registered/matched，codec `0x10ec0897`，5 个 `AppleHDAEngine`，见 §4.1 |
| M.2 NVMe | ⛔ **故意屏蔽** | Micron 2200S `1344:5410`，SSDT 伪 class-code 让 `IONVMeFamily` 不绑定 |
| USB 3.0 | ✅ **已修复（5 Gb/s UASP 满速）** | BIOS 改 `xHCI Mode=Enabled` + `EHCI Hand-off=Enabled`；致态 1 TB PSSD 挂 `SS01` 实测只读 **433 MB/s**；详见 `docs/06` §2.8、`docs/08` |
| 处理器名称 | ✅ **已修复**：`Intel Xeon E5-2680 v4` | `ProcessorType=0x0F01` + `RestrictEvents` 的 `revcpu`/`revcpuname`，见 §4.5 |

### 4.1 板载 ALC897：从「无声」到修好（12-25）

**症状**：`HDEF@1B`（8086:8d20）存在，`AppleALC 1.9.7` 与 `Lilu` 都已加载，但
`AppleHDAController@1B` 与 `IOHDACodecDevice@1B,0` 都是 `!matched`，
`AppleHDA` 主 kext 没加载，`AppleHDAEngine` 为 0，`SPAudioDataType` 里只有 HDMI 与 USB。

**走过的弯路（每一步都重启验证过）**：

| 注入 | 结果 | 原因 |
|---|---|---|
| `layout-id=7`（原配置） | ❌ | 7 不在 AppleALC 1.9.7 的 ALC897 支持列表里 |
| `layout-id=31` | ❌ | 31 是 **MSI X670E GAMING WIFI** 的布局，不对板 |
| `layout-id=99` | ❌ | 99 是 **华南金牌 HUANANZHI QD4** 的布局，选对了，但仍不匹配 |

到这一步才意识到：ioreg 里 `alc-layout-id` 确实已经是 `0x63`（99），但 **`AppleHDAController@1B` 一直是 `!matched`**——
**问题不在 layout，而是控制器根本没起来**，换哪个布局都不会有反应。

**真正的原因：X99 老平台的 HPET / RTC IRQ 冲突**：

1. 写了个几十行的 IOKit 小工具，从 `AppleACPIPlatformExpert` 的 `ACPI Tables` 属性导出 DSDT 与全部 SSDT，用 iasl 反编译；
2. DSDT 里看到：`HPET` 没有任何 `IRQ` 声明，而 `RTC` 占着 IRQ 8、`TMR` 占着 IRQ 0——典型的老平台 ACPI；
3. `AppleHDAController` 因 IRQ 资源冲突无法注册（`!matched`），编解码器与引擎自然全部缺席。

**修复（SSDTTime FixHPET，针对本机 DSDT 生成）**：

- 新增 `EFI/OC/ACPI/SSDT-HPET.aml`：为 macOS 补上 HPET 的 `IRQ 0,8` 与 `_STA`；
- `config.plist → ACPI → Add` 追加该项；
- `config.plist → ACPI → Patch` 追加 4 条二进制补丁（在 DSDT 里各只匹配 1 处）：
  - HPET `_STA` → `XSTA`
  - HPET `_CRS` → `XCRS`
  - RTC 去掉 IRQ 8
  - TMR 去掉 IRQ 0
- `ocvalidate 1.0.7` 通过。

**重启后的验证（不插耳机也能做的判据）**：

| 判据 | 修复前 | 修复后 |
|---|---|---|
| `AppleHDAController@1B` | `!registered, !matched` | `registered, matched, active` |
| `IOHDACodecDevice@1B,0` | 属性为空 | `IOHDACodecVendorID=0x10ec0897`（ALC897） |
| `AppleHDA` 主 kext | 未加载 | `com.apple.driver.AppleHDA 600.2` 已加载 |
| 音频引擎 | 0 | `AppleHDAEngineOutput`×2（Built-in Speaker / Headphone）+ `AppleHDAEngineInput`×3 |
| `SPAudioDataType` | 只有 HDMI 与 USB | 多出 Built-in Speaker、Built-in Headphone、Built-in Microphone、2× Built-in Line Input |

再用 `scripts/audio-output.swift` 做了一次"无声验收"：把默认输出临时切到 **Built-in Speaker（ID 93）** 播放测试音，
`ioreg` 里该引擎的 `IOAudioEngineState` 从 0 变成 **1（运行）**，播放结束恢复；随后把默认输出切回 USB 喇叭 `BT66`。
这证明 CoreAudio 已能把音频流送进板载控制器（DMA + codec verbs 正常）。物理发声只差最后一段 DAC → 运放 → 3.5 mm 插孔，
接上耳机或有源音箱即可听到；**不插耳机也能确认驱动层已修好**。

> 附注：ioreg 里 HDEF 的 `layout-id` 属性仍显示 `7`，那是 AppleALC 报给 AppleHDA 的占位值；它真正用来加载布局的是
> `alc-layout-id=0x63`（99）。判断布局有没有生效，看引擎是否建立（这里 5 个引擎全部出现）。

### 4.2 原先为什么要「屏蔽」NVMe（以及 12-31 换盘后的现状）

- 此前插在 M.2 位的是一块 **Micron 2200S**（`1344:5410`，PCIe Gen3 x4）；这型号在 macOS 黑苹果社区属于不兼容黑名单（`IONVMeFamily` 一绑定就可能内核 panic）；
- 当时使用 `OC/ACPI/SSDT-DNVMe.aml` 对 `_SB.PCI0.BR1B.H000` 注入 `_DSM`，把 `class-code` 伪造成 `ff080100`，让 `IONVMeFamily` 忽略整条 M.2 通道；
- **【2026-12-31 换盘迁移更新】**：已拆下 Micron 2200S，换装兼容 macOS 的 **WD Blue SN570 1 TB M.2 NVMe**（`15b7:501a`，固件 `234110WD`，PCIe 3.0 x4 `8.0 GT/s`）并将整套 Sequoia 15.8.5 系统迁移至该盘：
  - 将 `SSDT-DNVMe.aml` 改为 **`Enabled = False`**（当前**不再屏蔽 M.2**，但文件仍保留在 `OC/ACPI/` 备用）；
  - 新增并启用 **`NVMeFix.kext 1.1.3`**；
  - 实测 2 GiB 无缓存随机不可压缩顺序读写：**写 `3,205.2 MB/s` / 读 `2,175.8 MB/s`**（相比旧 SATA 固态提升 4～6 倍），`TRIM Support: Yes`，`S.M.A.R.T. Verified`，零内核恐慌；旧 Fanxiang S100PRO 1 TB SATA SSD 转为 `/Volumes/SATA-1TB` 数据盘。
- **已知不兼容 / 易踩坑的 M.2 NVMe 型号提醒**：`Micron 2200S / 2210`、`Samsung PM981 / PM981a / PM991`（OEM 版）、`SK Hynix PC601 / PC611 / BC501`、`Intel 600p / 660p` 等在 macOS 下极易出现内核 panic 或掉盘；如 M.2 位装有上述型号且不想拆盘，可将 `SSDT-DNVMe.aml` 改回 `Enabled = True` 屏蔽。

#### 4.2.1 换盘迁移实测避坑：「迁移助理」不可用 → 改用 `asr` 1:1 克隆

1. **「迁移助理（Migration Assistant）」死循环不可用**：
   - 新 M.2 盘装完干净 macOS 15.8.5 后，尝试用系统自带「迁移助理」从带 OCLP 根补丁（`Sealed: Broken`）的旧 SATA 盘迁入 130 GB 数据，无论是否勾选网络与设置，**两次均失败**；
   - 失败后每次开机都会卡在 `Migration BaseSystem Shove` 并触发 `shutdown_stall`，反复弹出 **「迁移已完成，30 秒后重启」死循环**（核查目标盘发现 `Applications` 仅 8 KB，旧盘数据根本未迁入）。
   - 同时切勿用第三方工具的「标准数据备份」强行覆盖另一套独立安装系统的 Data 卷（会导致 `Preboot`、认证数据库与残留迁移状态错乱无法启动）。
2. **实测跑通的正确迁移路线（约 10 分钟，零丢数据）**：
   - **① 在旧盘临时撤回 OCLP 补丁**：打开 OCLP → `Post-Install Root Patch` → **`Revert Root Patches`** → 重启回旧盘，让源盘 APFS 系统快照恢复完整封签（`Sealed: Yes`；期间博通 Wi-Fi 暂失效，有线 `en0` 正常）。
   - **② 用苹果原生 `asr` 引擎 1:1 整盘克隆**（底层等同 CCC 7「传统可启动副本 / Legacy Bootable Copy」，**不会动目标盘独立的 `EFI` 分区**）：
     ```bash
     sudo diskutil unmountDisk /dev/diskX
     sudo asr restore --source / --target /dev/diskX --erase --noprompt --noverify
     ```
     实测 SATA → WD Blue SN570 吞吐约 **311 MB/s**，130 GB 约 7–10 分钟完整复制 `System / Data / Preboot / Recovery` 全卷组。
   - **③ 克隆后重打 OCLP 补丁的「首启 `Return Code: 66`」坑**：`asr` 克隆后**第一次**从新盘开机时，macOS 后台尚未把 `Update` 卷挂载到 `/System/Volumes/Update`（缺 `mnt1` 挂载点），此时直接跑 OCLP Root Patch 会报 `Return Code: 66 (invalid file system)`。**只需再重启一次新盘**，等系统自动挂载 `Update` 卷后，再执行 OCLP **`Post-Install Root Patch → Start Root Patching`**（**切勿点 `Build and Install OpenCore`**）并重启即可一次恢复博通 Wi-Fi。

### 4.3 CPU 性能：超线程与睿频（12-25 实测，已解决）

E5-2680 v4 是 14 核 28 线程、基频 2.4 GHz、单核睿频 3.3 GHz。在 macOS 下用 Geekbench 6 实测，一开始只有 604 / 3703，明显低于同型号参考值；经三轮定位已恢复到 **957 / 6468**。

**三轮实测对比**（2026-12-25 跑分快照：Geekbench 6.7.1，iMacPro1,1，macOS 15.7.5，32 GB DDR4；12-26 升级 15.8.5 零回归）

| 项目 | ① HT 关 | ② HT 开，ForceBoost=False | ③ HT 开，ForceBoost=True（最终） | 同型号参考（14C/28T） |
|---|---|---|---|---|
| 逻辑线程 | 14 | **28** | **28** | 28 |
| 单核 | 604 | 661 | **957** | 约 930 ~ 1150 |
| 多核 | 3703 | 4333 | **6468** | 约 6700 ~ 8000 |
| 结果链接 | `/v6/cpu/19637193` | `/v6/cpu/19637403` | `/v6/cpu/19637592` | — |

原始子项成绩见 [`data/geekbench6-excerpt.txt`](../data/geekbench6-excerpt.txt)。

**结论**

- 第一层原因：BIOS 里 **Hyper-Threading 被关闭**。开 HT 后系统正确识别 28 线程，多核 3703 → 4333（+17%），单核 604 → 661（+9%）。
- 第二层原因（真正的缺口）：EFI 的 `Kernel → Quirks → AppleXcpmForceBoost = False`。此时 XCPM 已经正常（`machdep.xcpm.mode=1`、档位 800–3300 MHz、`SSDT-PLUG`、`AppleXcpmExtraMsrs=True`、`ProvideCurrentCpuInfo=True` 都在，也无热节流），但最高倍频请求没有稳定发出去；自写 dependent-add 探针只在 2.1 ~ 2.8 GHz 徘徊，偶见 3.3 GHz 不持续。
- 只把这一个布尔改成 `True` → 重启后单核 661 → **957**（+45%），多核 4333 → **6468**（+49%）。单核已进入参考区间下沿，多核距参考下沿约 -3.5%，可视为恢复到正常可用水平。
- CPUID 伪装（`Cpuid1Data=d4060300`，Broadwell-E → Broadwell-U）是 XCPM 加载的必要条件，全程未动；也没有添加 CPUFriend。
- 代价：`AppleXcpmForceBoost=True` 让 CPU 基本常驻最高倍频，待机功耗、温度与风扇噪音会上升。目前保持开启；想省电可以改回 `False`，代价是回到 661 / 4333。

**排查时排除过的项**

| 检查 | 结果 |
|---|---|
| BIOS 开关 | Turbo 本来已是 Enabled；本轮只把 Hyper-Threading 从 Disabled 改 Enabled，同时开了 Above 4G Decoding、关了 VT-d |
| XCPM | `machdep.xcpm.mode=1`、`vectors_loaded_count=1`、`hard_plimit_max_100mhz_ratio=33`（3.3 GHz 上限）、`bootpst=33` |
| X86PlatformPlugin | 已加载，PStates 800 ~ 3300 MHz 共 26 档 |
| 热节流 | `pmset -g therm`：`CPU_Speed_Limit=100`，无节流 |
| EFI 配置 | `SSDT-PLUG.aml` 已启用（路径 `\_SB_.SCK0.CP00`）、`plugin-type=1`、`AppleXcpmExtraMsrs=True`、`ProvideCurrentCpuInfo=True`、CPUID 伪装 Broadwell-U（`Cpuid1Data=d4060300`）；最终 `AppleXcpmForceBoost=True` |
| 内存 | 2×16 GB DDR4-2400，双通道（NODE1/DIMM_B1 + NODE2/DIMM_D1）；参考成绩同样是双通道，不是瓶颈 |

**未采用的方向（仅供后来者参考）**

- CPUFriend + CPUFriendDataProvider 定制 frequency vectors（本例证明不需要）；
- 换 SMBIOS（`iMacPro1,1` → `MacPro7,1`）。

**顺手记录的其它可见现象**

- 「关于本机」处理器显示 Unknown：纯外观问题，本轮已一并修复（见 §4.5）；
- 系统空闲时 `load average` 偏高是已知现象（Spotlight 索引、OCLP 根补丁后重建缓存等），跑分时建议等几分钟再测。

### 4.4 GPU 性能：Geekbench 6 Compute（OpenCL，12-25 实测）

GPU 侧同样用 Geekbench 6.7.1 跑了一轮，结果如下（早于当天开启超线程后的 CPU 复测；超线程不影响 GPU 成绩）。

**识别信息**

| 项目 | 结果 |
|---|---|
| 平台 / 系统 | 2026-12-25 跑分快照：macOS 15.7.5 (24G624)，iMacPro1,1，32 GB DDR4（12-26 升级 15.8.5 零回归） |
| 计算 API | OpenCL（macOS 上 Geekbench 6 Compute 默认走 OpenCL，**不是 Metal**） |
| 设备 | **AMD Radeon RX 570**，32 CU，最高频率 1284 MHz，显存 8 GB |

**成绩**

| 项目 | 分数 | 吞吐 |
|---|---|---|
| **OpenCL Score** | **33769** | — |
| Background Blur | 16545 | 68.5 images/sec |
| Face Detection | 11863 | 38.7 images/sec |
| Horizon Detection | 32686 | 1.02 Gpixels/sec |
| Edge Detection | 41106 | 1.52 Gpixels/sec |
| Gaussian Blur | 38503 | 1.68 Gpixels/sec |
| Feature Matching | 7467 | 294.4 Mpixels/sec |
| Stereo Matching | 183639 | 174.6 Gpixels/sec |
| Particle Physics | 121453 | 5345.2 FPS |

结果链接：[`browser.geekbench.com/v6/compute/7027032`](https://browser.geekbench.com/v6/compute/7027032)；原始数据见 [`data/geekbench6-excerpt.txt`](../data/geekbench6-excerpt.txt)。

**结论**

- 系统认出的就是改过 VBIOS 的 **RX 570（32 CU）**，最高频率 **1284 MHz**，与 §3.3 Metal 压测里全程稳定的 1284 MHz 完全一致——**没有「5 秒真男人」式的锁频**。
- OpenCL 33769 与自写 Metal 压测 **3.401 TFLOPS** 属于同一性能档位，两条计算路径（OpenCL / Metal）都能吃满，互相印证。
- 注意口径：macOS 上 GB6 Compute 是 OpenCL；本仓库的 3.401 TFLOPS 是 Metal。要跟 Windows 成绩对比，请对齐 API（OpenCL 对 OpenCL / Vulkan 对 Vulkan），不要跨 API 直接比。

### 4.5 处理器名称：「Unknown」→「Intel Xeon E5-2680 v4」（12-25 已解决）

**症状**：「关于本机」显示 `2.4 GHz 未知`，系统信息 → 处理器名称 `Unknown`；但 Geekbench 等工具能正常识别 E5-2680 v4，性能也不受影响。

**原因**：「关于本机」不读 CPUID 品牌串，而是按 `ProcessorType`（处理器族）+ 核心数拼键，再到 `AppleSystemInfo` 的 `Processors.loctable` 里查名字。原配置 `PlatformInfo → Generic → ProcessorType = 0`，查不到键所以显示 Unknown。查本机 `Processors.loctable`：14 核的 Xeon 条目只有 `14-Core Intel Xeon W`，E5 只有 6 / 8 / 10 / 12 核，没有 14 核 E5 条目——所以先落到 Xeon W，再用 RestrictEvents 替换成完整型号。

**最终改动（EFI `config.plist`，共 3 处）**

| 位置 | 键 | 值 |
|---|---|---|
| `PlatformInfo → Generic` | `ProcessorType` | `3841`（`0x0F01`，Xeon W 族；`Automatic` 保持勾选） |
| `NVRAM → Add → 4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102` | `revcpu` / `revcpuname` | `1` / `Intel Xeon E5-2680 v4`（21 字符，上限 48） |
| `NVRAM → Add → 7C436110-AB2A-4BBB-A880-FE41995C9F82` | `boot-args` | `revpatch=sbvmm` → `revpatch=sbvmm,cpuname` |

`RestrictEvents.kext` 1.1.6 原本就已启用；按 README 说明，8 核以上 CPU 标识必须为 `0x0F01`，所以第一处是前提。`revcpuname` 不要写进 boot-args（含空格），走 NVRAM 键即可。

**验证（重启后）**

- 「关于本机」：`2.4 GHz Intel Xeon E5-2680 v4`
- `system_profiler SPHardwareDataType`：`Processor Name: Intel Xeon E5-2680 v4`
- `sysctl -n machdep.xcpm.mode` 仍为 `1`，性能不受影响（Geekbench 6 仍为 957 / 6468）

**回退**：删掉上述两个 NVRAM 键、`ProcessorType` 改回 `0`、boot-args 去掉 `,cpuname`。

### 4.6 深度体检与遗留项补齐（12-26）

在显卡、Wi-Fi、声卡和 CPU 跑分稳定后，对系统做了一轮底层深度体检（ACPI 表、PCI 驱动绑定、VideoToolbox 硬编硬解、SMC 键值、存储 TRIM、电源与关机日志），确认显卡 H.264/HEVC 硬件编解码与 VirtualSMC/NCT6779D 传感器均正常，同时补齐了 6 处遗留缺口：

| 项目 | 修复前 | 改动 | 重启后实测 |
|---|---|---|---|
| **SATA SSD TRIM** | `TRIM Support: No`，开机日志报 `(no trims)` | `Kernel → Quirks → ThirdPartyDrives = True` | **`TRIM Support: Yes`**；首启 APFS 立即完成全盘空闲块 TRIM（224,614,239 块 ≈ **856 GiB**，`5161 trims/s`） |
| **USBX 电源节点** | `SSDT-EC` 仅含 `\_SB.EC`，缺少 `USBX` | 新增 `SSDT-USBX.aml`（基于 OpenCore 1.0.7 官方示例） | `AppleUSBHostResources` 已读入 `kUSBWakePowerSupply=5100`、`kUSBSleepPowerSupply=5100`、`PortCurrentLimit=2100` |
| **SMBus & MCHC** | `SMBS@1F,3`（`8086:8d22`）无子节点，缺 `MCHC` | 按本机 DSDT 路径 `\_SB.PCI0.SMBS` 编译 `SSDT-SBUS-MCHC.aml`（遵循 OpenCore 1.0.7 规范不伪造 `DVL0 0x57`） | `IOACPIPlane` 出现 `MCHC@0` 与 `SMBS/BUS0@0`（`_STA=15`，`compatible="smbus"`），`AppleSMBusPCI`/`AppleSMBusController` 正常加载且无卸载报错 |
| **RTC CMOS 保护** | `DisableRtcChecksum = False` | 改为 `True` | 重启走时与 BIOS 正常，避免 X99 CMOS 校验错 |
| **Wi-Fi 内置标记** | `en0` 为 `IOBuiltin=Yes`，`en1`（BCM4360）为 `No` | `DeviceProperties` 新增 `PciRoot(0x0)/Pci(0x1C,0x4)/Pci(0x0,0x0)` → `built-in=01` | `en0` 与 `en1` 均显示 `IOBuiltin=Yes` |
| **ESP 调试日志清理** | `Misc → Debug → Target = 67`，ESP 根目录堆积 15+ 个 `opencore-*.txt` | `Target` 改为 `3` 并清理旧日志（保留 `-v` 开机跑码） | ESP 根目录仅保留 `EFI/`，`ocvalidate 1.0.7` 通过 |
| **BIOS 关串口 & EMS** | `serial0`、`UAR1`、`SPCR` 常驻 | BIOS 关 `Serial Port 1`（`NCT5532D SSIO`）与 `EMS Console Redirection` | `networksetup`、`IOACPIPlane`、`ACPI Tables` 均已彻底清除串口与 `SPCR` |
| **BIOS 修 USB 3.0 & 14 口 USBMap** | `xHCI Mode=Auto`、`EHCI Hand-off=Disabled`，全口掉 EHCI 33 MB/s；原 USBMap 含幽灵口 `SS03/04` 且缺 `HS10` | BIOS 改为 `xHCI Mode=Enabled`、`EHCI Hand-off=Enabled`；定型 **14 口 `USBMap.kext`**（删 `SS03/04`，补前置 C 口 2.0 `HS10`） | `AppleUSBEHCIPCI=0`，**4 个物理 3.0 口（`SS01/02/05/06`）全部跑通 5 Gb/s**：致态 PSSD **433 MB/s** UASP、梵想 F302 **108.2 MB/s**（平反）、金士顿 DT 3.0 **87.9 MB/s**；详见 `docs/06` §2.9 |

**延后 / 待后续处理项**：
- S3 睡眠/唤醒实测（延后）；
- 板载 ALC897 的 3.5 mm 物理插孔实测；
- ~~后续若更换兼容 macOS 的 M.2 NVMe 固态，务必先把 `SSDT-DNVMe.aml` 设为 `Enabled=False`~~ → **已于 2026-12-31 完成**：换装 WD Blue SN570 1 TB、关闭 `SSDT-DNVMe.aml` 并启用 `NVMeFix.kext 1.1.3`（见 §4.2）。

---

## 五、日常维护提醒

- macOS 小版本更新后：先用 U 盘/备份 EFI，升级完重新跑 OCLP 根补丁（Wi-Fi）。
- 改 `config.plist` 后用 `ocvalidate` 对齐版本再重启；改前备份。
- 启动时如果长时间黑屏，等 30 秒看是否自恢复；反复失败就进 U 盘 EFI 或改回备份配置。
- 想回退显卡到 Windows 可用状态：Windows 下跑 `Restore-STOCK-VBIOS.cmd`，再把 EFI 的 device-id 注入加回去（备份里有）。
