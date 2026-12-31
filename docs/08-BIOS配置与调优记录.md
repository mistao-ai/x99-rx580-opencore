# 08 · BIOS 配置与调优记录（华南金牌 X99-4MF PLUS）

> **平台**：华南金牌 X99-4MF PLUS（Intel X99 / C612 芯片组，**AMI Aptio Setup Utility `Version 2.18.1263` (2024)**；BIOS 实机 Super IO 芯片为 **`NCT5532D`**，`SMCSuperIO` 驱动按兼容 ID 识别为 `NCT6779D`）。
> 本文整理本机实测稳定运行 **macOS Sequoia 15.7.5 / 15.8.5（24H350）**（OpenCore 1.0.7）所需的完整 BIOS 核心配置，以及 2026-12-26 解决 **COM 串口残留** 与 **USB 3.0 掉 2.0** 的 4 项关键调整。

---

## 一、核心保底配置（不可误改）

| 选项 | 推荐值 | 作用与说明 |
|---|---|---|
| `Hyper-Threading`（超线程） | **`Enabled`** | E5-2680 v4 需保持 14 核 28 线程；关闭会导致多核大幅缩水（见 `docs/05` §4.3） |
| `Intel Turbo Boost / Turbo Mode` | **`Enabled`** | 睿频前提 |
| `Above 4G Decoding` | **`Enabled`** | 64 位 PCI MMIO 地址空间支持 |
| `VT-d` | **`Disabled`** | 规避 X99 IOMMU / `AppleVTD` 兼容问题（VT-x / Intel Virtualization Technology 保持 `Enabled`） |
| `SATA Mode` | **`AHCI`** | 不可改为 RAID / IDE |
| `Secure Boot` / `Fast Boot` | **`Disabled`** | OpenCore 引导前提 |
| `Boot Option #1` | 内置 NVMe SSD UEFI OpenCore | 指向 `WD Blue SN570 1TB` 的 ESP（12-31 换盘迁移前指向 `Fanxiang S100PRO 1TB` SATA ESP） |

---

## 二、2026-12-26 关键调优（共改 4 项，串口清除 + USB 3.0 跑满 433 MB/s）

未执行 `Load Optimized Defaults`，仅精准修改以下 4 项：

| 归属目标 | 实机 BIOS 菜单路径 | 选项名 | 改前原值 | 改后新值 | 备注 |
|---|---|---|---|---|---|
| 关板载串口 | `Advanced` → `NCT5532D SSIO Configuration` → `Serial Port 1 Configuration` | `Serial Port` | `Enabled` (`IO=3F8h; IRQ=4`) | **`Disabled`** | 仅存在 Serial Port 1，无 Serial Port 2 / 并口 |
| 关 EMS 串口重定向 | `Advanced` → `Serial Port Console Redirection` → `Out-of-Band Management / Windows EMS` | `Console Redirection` | `Enabled` | **`Disabled`** | 同页 `COM0 → Console Redirection` 原即为 `Disabled` |
| USB 控制器交接 | `Advanced` → `USB Configuration` | `EHCI Hand-off` | `Disabled` | **`Enabled`** | 同页 `Legacy USB Support`、`XHCI Hand-off` 原即为 `Enabled` |
| **USB 3.0 关键开关** | `IntelRCSetup` → `PCH Configuration` → `USB Configuration` | `xHCI Mode` | `Auto` | **`Enabled`** | 改为 `Enabled` 后原可见项 `Trunk Clock Gating (BTCG)` 自动隐藏 |

---

## 三、已核对保持原值的 USB 相关项（供同主板参考）

### 1. `Advanced` → `USB Configuration`
- `Legacy USB Support`：`Enabled`（BIOS 与 OpenCore 选单键盘可用所必需）
- `XHCI Hand-off`：`Enabled`
- `EHCI Hand-off`：**`Enabled`**（本次改为开启）
- `USB Mass Storage Driver Support`：`Enabled`
- `Port 60/64 Emulation`：`Enabled`（保持默认）
- `USB transfer time-out` / `Device reset time-out` / `Device power-up delay`：`20 sec` / `20 sec` / `Auto`

### 2. `IntelRCSetup` → `PCH Configuration` → `USB Configuration`
- `xHCI Mode`：**`Enabled`**（本次由 `Auto` 改为 `Enabled`）
- `USB Precondition`：`Disabled`
- `USB Ports Per-Port Disable Control`：`Disabled`
- `XHCI Idle L1`：`Enabled`
- `USB XHCI s755 WA`：`Enabled`

---

## 四、重启进 macOS 验收结果

| 验收项 | 调整前 | 调整后实测 | 结论 |
|---|---|---|---|
| **板载 COM 串口** | `networksetup` 出现 `Built-in Serial Port (serial0)`，`IOACPIPlane` 有 `UAR1`，ACPI 有 `SPCR` 表 | `serial0`、`UAR1`、`SPCR`（`false`）**全部彻底消失** | ✅ |
| **USB 控制器接管** | 两颗旧 EHCI（`8d26` / `8d2d`）劫持全部设备，`XHCI` 下 0 设备，开机刷 `abortPipe` 报错 | `AppleUSBEHCIPCI` 归零，全部端口统一由原生 **`XHCI (8086:8d31)`** 接管，无 `abortPipe` 报错 | ✅ |
| **`USBMap.kext` 最终映射** | 原 15 口含 2 个幽灵口（`SS03/04`）且缺前置 C 口 2.0 通道 | 改 BIOS 后原外设零掉线全部归位 `XHCI`；进一步全口探测后定型为 **14 口 `USBMap.kext`（v1.2）**：移除幽灵口 `SS03/04`，补齐前置 USB-C 2.0 伴随口 `HS10`（与 `SS05` 配对，`UsbConnector=9`），保留全部 4 个真 3.0 口与 10 个 2.0 口 | ✅ |
| **USB 3.0 全口实测速度** | 蓝口与前置 20-pin 全掉 480 Mb/s，读速 32–33 MB/s | **全部 4 个物理 3.0 口（后置 `SS01/SS02` + 前置 `SS05/SS06`）均实测 5 Gb/s**：致态 PSSD 在 `SS01` 跑出 **433 MB/s** UASP（提速 13 倍），前置 `SS06` 测得金士顿 DT 3.0 **87.9 MB/s**、梵想 F302 **108.2 MB/s**（正式平反非假 3.0），前置 `SS05` 致态 5 Gb/s UASP 零链路错误 | ✅ |
| **核心保底项复查** | 28 线程、`XCPM mode=1`、SATA TRIM、`USBX`、`en0`/`en1` `built-in` | 全部保持正常，零回归 | ✅ |
