# 脱敏版 OpenCore 1.0.7 EFI（华南金牌 X99-4MF PLUS）

> 本目录为实机稳定运行 **macOS Sequoia 15.7.5 / 15.8.5（24H350）** 的完整 OpenCore `1.0.7` 引导目录，已移除本机真实 SMBIOS 三码与 MAC 地址，并通过 `ocvalidate 1.0.7` 零报错校验。
>
> ⚠️ **适用边界（换机 / 换 BIOS / 换 CPU 必看）**：本 EFI 是**针对本机实机定制的引导包，不是通用 X99 EFI**，仅验证于 **华南金牌 X99-4MF PLUS + AMI BIOS `2.18.1263` + Xeon E5-2680 v4**。
> - `SSDT-HPET.aml` + 4 条 ACPI 二进制 Patch、`SSDT-SBUS-MCHC.aml`（`SMBS` 路径）、`SSDT-DNVMe.aml`（`BR1B.H000` 路径）均由本机 DSDT 生成；
> - `USBMap.kext`（14 口）与 `DeviceProperties` PCI 路径均按本机实测端口/插槽定型；
> - `Cpuid1Data`、`ProcessorType=3841`、`revcpuname`、`AppleXcpmForceBoost=True` 针对 E5-2680 v4 配置；
> - **`ocvalidate` 通过仅表示 `config.plist` 语法与结构合规，不代表这些补丁与他机 DSDT / BIOS / 硬件匹配**。换主板、BIOS 版本或 CPU 时，必须先备份原有引导，并按自己机器的 DSDT 重新生成或校验 ACPI Patch、`SSDT-HPET` 与 `USBMap.kext`。

---

## 一、适用硬件环境

| 部件 | 实机配置 |
|---|---|
| 主板 | 华南金牌 X99-4MF PLUS（Intel X99 / C612 芯片组，AMI Aptio `2.18.1263`） |
| CPU | Intel Xeon E5-2680 v4（Broadwell-EP，14 核 28 线程，SMBIOS `iMacPro1,1`） |
| 显卡 | AMD Radeon RX 570 8 GB（含经三字节 VBIOS 手术改为 `1002:67DF` 的 RX 580 2048SP，免注入原生 Metal 2） |
| 声卡 | Realtek ALC897（`alc-layout-id = 99` + `SSDT-HPET`） |
| 有线网卡 | Realtek RTL8111 千兆网卡（`en0` `built-in`） |
| 无线 / 蓝牙 | Broadcom BCM4360（OCLP `2.5.1` Modern Wireless，`en1` `built-in`）+ BCM20702B0 蓝牙 |
| 存储 | **WD Blue SN570 1 TB M.2 NVMe 主系统盘**（PCIe 3.0 x4 `8.0 GT/s`，`NVMeFix.kext 1.1.3` + TRIM 开启，实测无缓存写 `3205 MB/s` / 读 `2176 MB/s`）+ Fanxiang S100PRO 1 TB SATA SSD（数据盘，TRIM 开启）；**当前不屏蔽 M.2 槽**（原不兼容盘 Micron 2200S 已拆换，`SSDT-DNVMe.aml` 默认 `Enabled = False`） |

---

## 二、使用前必看（4 条红线）

1. **必须先重新生成 SMBIOS 三码（不要用占位符登 Apple ID / iCloud）**  
   `OC/config.plist` 中 `PlatformInfo → Generic` 的 4 个身份字段已替换为 OpenCore 官方占位符：
   - `SystemSerialNumber`：`W00000000001`
   - `MLB`：`M0000000000000001`
   - `SystemUUID`：`00000000-0000-0000-0000-000000000000`
   - `ROM`：`112233000000`  
   使用前请用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 为 **`iMacPro1,1`** 生成一套全新的三码与网卡 MAC（`ROM`）填入后再登录苹果服务。

2. **M.2 NVMe 固态兼容性与 `SSDT-DNVMe.aml` 开关（当前默认不屏蔽 M.2）**  
   本机已将 M.2 槽更换为兼容 macOS 的 **WD Blue SN570 1 TB NVMe**，因此当前 `ACPI → Add → SSDT-DNVMe.aml` 默认为 **`Enabled = False`**（不屏蔽 M.2），并启用了 **`NVMeFix.kext 1.1.3`**。  
   **⚠️ 已知不兼容 / 易引发 macOS 内核 Panic 的 M.2 NVMe 固态型号（避坑清单）**：
   - **Micron（镁光）**：**`Micron 2200S`**（`1344:5410`，本机此前实测不兼容）、`Micron 2210`、`Micron 3400`（旧固件偶发异常）
   - **Samsung（三星）**：**`PM981` / `PM981a` / `PM991`**（OEM 版极易触发 `IONVMeFamily` kernel panic；`970 EVO Plus` 需升级新版固件）
   - **SK Hynix（海力士）**：**`PC601` / `PC611` / `BC501`**
   - **Intel**：**`600p` / `660p`**（部分平台不稳定）
   - **其他**：部分早期 Phison E12/E16 OEM 方案及极少数无缓杂牌主控  
   如果你的 M.2 插槽正好装有上述不兼容固态（例如仅留给 Windows 使用、不想拆盘），只需将 `config.plist → ACPI → Add → SSDT-DNVMe.aml` 改为 **`Enabled = True`**，即可按路径 `_SB.PCI0.BR1B.H000` 屏蔽整条 M.2 通道避免 macOS 崩溃（`OC/ACPI/SSDT-DNVMe.aml` 文件仍特意保留备用）。

3. **必须配合正确的 BIOS 配置（尤其是 USB 3.0 与串口）**  
   完整 BIOS 清单见 [`docs/08-BIOS配置与调优记录.md`](../docs/08-BIOS配置与调优记录.md)，核心项包括：
   - 开启：`Hyper-Threading`、`Intel Turbo Boost`、`Above 4G Decoding`、`AHCI`、**`xHCI Mode = Enabled`**、**`EHCI Hand-off = Enabled`**；
   - 关闭：`VT-d`、`Secure Boot`、`Fast Boot`、板载 `Serial Port 1` 与 `EMS Console Redirection`。

4. **按自己硬件微调的可选项**
   - **无线网卡（BCM4360 / OCLP）**：本 EFI 预置了 Sequoia 下的 OCLP Modern Wireless 驱动（`IOSkywalkFamily`、`IO80211FamilyLegacy`、`AMFIPass`、`Kernel → Block`、`csr-active-config = 03080000`、`SecureBootModel = Disabled`）。如果你用同款 BCM4360，装完系统或小版本更新后需运行 **OpenCore Legacy Patcher 2.5.1 → Post-Install Root Patch** 恢复 Wi-Fi；如果你没有这张无线网卡，可按需删掉上述无线 Kext、屏蔽规则及 `DeviceProperties` 里的 `PciRoot(0x0)/Pci(0x1C,0x4)/Pci(0x0,0x0)` 项。
   - **换盘整机迁移提醒（Sequoia + OCLP）**：从已打 OCLP 根补丁的旧 Sequoia 盘换新盘时，macOS 自带 **「迁移助理（Migration Assistant）」不可用**（会卡在 `Migration BaseSystem Shove` 反复弹出「迁移已完成，30 秒后重启」死循环）。正确做法是先在旧盘执行 OCLP `Revert Root Patches` 恢复封签，再用苹果原生 `asr restore`（或 CCC 7 传统可启动副本）1:1 整盘克隆；克隆进新盘后若首次运行 OCLP 报 `Return Code: 66`（`/System/Volumes/Update` 未挂载），**再重启一次新盘**即可正常重打 Root Patch，完整步骤见 [`docs/05-OpenCore移植与硬件验收.md`](../docs/05-OpenCore移植与硬件验收.md) §4.2.1。
   - **更换其它 CPU**：若不是 E5-2680 v4，请修改 `NVRAM → Add → 4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102 → revcpuname` 为实际型号（或删去 `revcpu`/`revcpuname`）；如果更看重待机低功耗，可将 `Kernel → Quirks → AppleXcpmForceBoost` 从 `True` 改为 `False`。
   - **外观与引导菜单**：默认保留 `-v keepsyms=1 debug=0x100`（方便排障）与 `Misc → Boot → Timeout = 0`（停在选单等待回车）；稳定后可删掉跑码参数并把 `Timeout` 改为 `5`。

---

## 三、ACPI 与 Kext 清单

### ACPI（`OC/ACPI/`，共 8 个）

| 文件 | 作用 |
|---|---|
| `SSDT-EC.aml` | 伪造 EC 节点 |
| `SSDT-USBX.aml` | 注入 `\_SB.USBX` USB 电源上限（5100 mA / 2100 mA） |
| `SSDT-PLUG.aml` | CPU XCPM 电源管理（`plugin-type = 1`） |
| `SSDT-UNC.aml` | X99 Uncore 设备兼容处理 |
| `SSDT-RTC.aml` | X99 RTC 兼容修复 |
| `SSDT-HPET.aml` | 修复 HPET IRQ 冲突（配合 4 条 ACPI Patch 让板载 ALC897 `AppleHDA` 正常工作） |
| `SSDT-SBUS-MCHC.aml` | 按本机 DSDT 路径 `\_SB.PCI0.SMBS` 补全 `BUS0` 与 `MCHC`（`AppleSMBusPCI/Controller`） |
| `SSDT-DNVMe.aml` | **默认 `Enabled = False`（不屏蔽 M.2）**；仅当 M.2 位插有 Micron 2200S / PM981 等不兼容固态时改 `True` 屏蔽 `_SB.PCI0.BR1B.H000` |

### Kexts（`OC/Kexts/`，共 14 个）

| Kext | 版本 | 说明 |
|---|---|---|
| `Lilu.kext` | 1.7.2 | 核心补丁框架 |
| `NVMeFix.kext` | 1.1.3 | 优化非苹果原厂 NVMe 固态（如 WD Blue SN570）电源管理与兼容性 |
| `VirtualSMC.kext` + `SMCProcessor` + `SMCSuperIO` | 1.3.7 | SMC 模拟 + CPU/主板传感器（NCT5532D/NCT6779D） |
| `WhateverGreen.kext` | 1.7.0 | 显卡修复 |
| `AppleALC.kext` | 1.9.7 | 板载 ALC897 音频（`layout-id = 99`） |
| `RealtekRTL8111.kext` | 2.4.3 | 板载千兆有线网卡 |
| `CpuTscSync.kext` | 1.1.2 | X99 多核 TSC 同步 |
| `RestrictEvents.kext` | 1.1.6 | `revpatch=sbvmm,cpuname`（OTA 推送 + 关于本机 CPU 名称） |
| `USBMap.kext` | 1.2 | 华南 X99-4MF PLUS 实测 **14 口**定制映射（4 个 5 Gb/s 3.0 口 `SS01/02/05/06` + 10 个 2.0 口 `HS01/02/03/04/05(内建蓝牙)/07/08/09/10/12`，无 `XhciPortLimit`） |
| `IOSkywalkFamily.kext` + `IO80211FamilyLegacy.kext` + `AMFIPass.kext` | OCLP 1.2.0 (`Info.plist` 1.0) / OCLP 1.0.0 (`Info.plist` 12.0, `1200.12.2b1`) / 1.4.1 | OCLP Sequoia BCM4360 无线驱动套件（`MinKernel=24.0.0`, `MaxKernel=24.99.99`；含插件 `AirPortBrcmNIC` 14.0） |

---

## 四、免责声明与第三方许可

- 本 EFI 仅按本机实机配置整理并验证，请先备份自己原有引导分区（建议准备独立应急 U 盘），再用 `ocvalidate 1.0.7` 校验修改后的 `config.plist`（注意 `ocvalidate` 只校验结构合法性，不能替代实机 DSDT/硬件匹配验证）。
- 本目录包含的 OpenCore、驱动与 Kext（含 GPL-3.0-or-later 的 EfiFs `exfat_x64.efi`、GPL-2.0 的 `RealtekRTL8111.kext`、Apple 专有 `HfsPlus.efi` 以及 OCLP 打包的 Apple 衍生无线组件 `IOSkywalkFamily.kext` / `IO80211FamilyLegacy.kext`；另 `OC/Drivers/NvmExpressDxe.efi` 仅预置备用、默认未启用）**不受仓库 MIT / CC BY-SA 4.0 许可覆盖**，各组件版权、许可证与上游源码地址请见根目录 [`THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md)。其中 `exfat_x64.efi` 仅用于读取 exFAT 恢复 U 盘，如不需要可在 `config.plist` 中禁用并移除。
