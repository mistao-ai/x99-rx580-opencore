# Third-Party Notices & License Boundaries

本仓库自带的两个许可证仅覆盖**作者原创内容**：

- [`LICENSE`](LICENSE)（MIT）：仅适用于作者编写的脚本（`scripts/` 与 `archive/windows-flash/*.cmd`）。
- [`LICENSE-docs`](LICENSE-docs)（CC BY-SA 4.0）：仅适用于作者撰写的原创文档、实验摘录与排查报告（`README.md`、`docs/`、`data/`、`archive/reports/`、`archive/roms/README.md`、`archive/windows-flash/README-FLASH.txt`、`EFI/README.md`）。

**以下 `EFI/` 内的第三方二进制组件与 `assets/` 内的厂商商品图不在上述 MIT / CC BY-SA 4.0 许可覆盖范围内**，其版权与许可均归各自原权利人所有，并按其各自原始许可证或条款使用。

---

## 一、`EFI/` 第三方组件清单

### 1. Bootloader & UEFI Drivers

| 组件 / 文件 | 版本 | 许可证 | 版权 / 上游来源 | 备注 |
|---|---|---|---|---|
| `EFI/BOOT/BOOTx64.efi`<br>`EFI/OC/OpenCore.efi`<br>`EFI/OC/Drivers/OpenRuntime.efi`<br>`EFI/OC/Drivers/OpenCanopy.efi`<br>`EFI/OC/Drivers/OpenPartitionDxe.efi` | OpenCore `1.0.7` RELEASE | BSD-3-Clause | Acidanthera<br><https://github.com/acidanthera/OpenCorePkg> | 与官方 OpenCore 1.0.7 RELEASE 哈希完全一致 |
| `EFI/OC/Resources/`（`Acidanthera\GoldenGate` 图标/字体） | OcBinaryData | BSD-3-Clause | Acidanthera<br><https://github.com/acidanthera/OcBinaryData> | OpenCanopy 图形界面资源 |
| `EFI/OC/Drivers/exfat_x64.efi` | EfiFs `v1.13` | **GPL-3.0-or-later**（基于 GNU GRUB） | Pete Batard / FSF<br>源码仓库：<https://github.com/pbatard/efifs><br>对应版本：<https://github.com/pbatard/efifs/releases/tag/v1.13><br>协议正文：<https://www.gnu.org/licenses/gpl-3.0.txt> | 未修改的上游发布二进制；本机仅用于读取 exFAT 应急/恢复 U 盘（若无需读取 exFAT 分区可自行在 `config.plist` 中禁用并移除） |
| `EFI/OC/Drivers/NvmExpressDxe.efi` | EDK II / OpenCorePkg | BSD-2-Clause-Patent | TianoCore / Acidanthera<br><https://github.com/acidanthera/OpenCorePkg> | 仅预置备用（本机 AMI `2.18.1263` 原生支持 NVMe 启动，当前 `config.plist` 未启用） |
| `EFI/OC/Drivers/HfsPlus.efi` | OcBinaryData 打包版本 | Apple 专有二进制（版权归 Apple Inc.） | 分发来源：<https://github.com/acidanthera/OcBinaryData> | 如需纯开源替代，可替换为 OpenCorePkg 自带的 `OpenHfsPlus.efi`（BSD-3-Clause） |

### 2. Kernel Extensions (`EFI/OC/Kexts/`)

| Kext | 版本（Info.plist / 上游） | 许可证 | 版权 / 上游来源 |
|---|---|---|---|
| `Lilu.kext` | `1.7.2` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/Lilu> |
| `NVMeFix.kext` | `1.1.3` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/NVMeFix> |
| `VirtualSMC.kext`<br>`SMCProcessor.kext`<br>`SMCSuperIO.kext` | `1.3.7` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/VirtualSMC> |
| `WhateverGreen.kext` | `1.7.0` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/WhateverGreen> |
| `AppleALC.kext` | `1.9.7` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/AppleALC> |
| `RestrictEvents.kext` | `1.1.6` | BSD-3-Clause | Acidanthera — <https://github.com/acidanthera/RestrictEvents> |
| `CpuTscSync.kext` | `1.1.2` | BSD-3-Clause | lvs1974 — <https://github.com/lvs1974/CpuTscSync> |
| `RealtekRTL8111.kext` | `2.4.3` | **GPL-2.0** | Mieze — <https://github.com/Mieze/RTL8111_driver_for_OS_X> |
| `AMFIPass.kext` | `1.4.1` | BSD-3-Clause | Dortania / dhinakg — <https://github.com/dortania/OpenCore-Legacy-Patcher> |
| `USBMap.kext` | `1.2`（本机 14 口定制） | MIT（纯 plist 注入包，工具源自 CorpNewt） | CorpNewt — <https://github.com/corpnewt/USBMap> |
| `IOSkywalkFamily.kext` | OCLP `v1.2.0`（`Info.plist` 版本 `1.0`） | Apple 衍生二进制 / OCLP 打包 | 原权利人 Apple Inc.；OCLP 项目：<https://github.com/dortania/OpenCore-Legacy-Patcher> |
| `IO80211FamilyLegacy.kext`<br>（含 `PlugIns/AirPortBrcmNIC.kext`） | OCLP `v1.0.0`（`Info.plist` `12.0` / `1200.12.2b1`；插件 `14.0` / `1400.1.1`） | Apple 衍生二进制 / OCLP 打包 | 原权利人 Apple Inc.；OCLP 项目：<https://github.com/dortania/OpenCore-Legacy-Patcher> |

> **关于 Apple / OCLP 无线驱动组件**：`IOSkywalkFamily.kext` 与 `IO80211FamilyLegacy.kext`（含 `AirPortBrcmNIC.kext`）版权归属原权利人，此处随实机脱敏 EFI 附带仅作同平台学习交流与复现参考，不构成任何商业或再分发授权。若下游分发需严格剥离专有二进制，请移除上述文件并引导用户从 OpenCore Legacy Patcher 官方发布包自行获取。

### 3. ACPI 表 (`EFI/OC/ACPI/`)

- `SSDT-EC.aml`、`SSDT-UNC.aml`、`SSDT-PLUG.aml`、`SSDT-RTC.aml`、`SSDT-DNVMe.aml`、`SSDT-HPET.aml`、`SSDT-USBX.aml`、`SSDT-SBUS-MCHC.aml`：基于 OpenCore 官方示例、Dortania 指南模板及 [CorpNewt/SSDTTime](https://github.com/corpnewt/SSDTTime) 结合本机 DSDT 生成与编译。

---

## 二、非代码图片资源 (`assets/`)

| 文件 | 来源与版权说明 |
|---|---|
| `assets/x99-4mf-plus.png` | 截取自华南金牌（HUANANZHI）X99-4MF PLUS 主板官方/电商商品规格页，仅用于硬件配置说明与图文引用；图片版权归原权利人所有，不受本仓库 CC BY-SA 4.0 许可覆盖。如权利人有异议请联系仓库维护者移除或替换。 |

---

## 三、GPL 源码获取说明

对于本仓库 `EFI/` 中随附的 GPL 组件（`EFI/OC/Drivers/exfat_x64.efi` — GPL-3.0-or-later；`EFI/OC/Kexts/RealtekRTL8111.kext` — GPL-2.0），两者均为未作任何修改的上游发布二进制，其完整对应源代码与许可证正文可直接从上表列出的各自上游 GitHub 仓库对应版本标签获取。
