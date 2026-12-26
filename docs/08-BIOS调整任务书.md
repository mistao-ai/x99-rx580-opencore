# 08 · BIOS 调整任务书（供手机端 Gemini 辅助读屏使用）

> **用途**：本机重启进入 BIOS 时无法运行桌面 AI，可将本文档发给**手机端 Gemini**（拍照或开启实时摄像头对着显示器 BIOS 界面），由其对照本文档的「目标」「路径」「红线」一步步核对与指导调整。

---

## 给手机端 Gemini 的指令（可直接整段复制发送）

```text
我现在准备重启电脑进入主板 BIOS，请对照下面这份《BIOS 调整任务书》帮我核对并指导修改。
规则：
1. 我会拍 BIOS 界面照片（或开摄像头）给你看，你每次只告诉我当前页面该进哪个菜单、或把哪一项改成什么值。
2. 严禁让我点「恢复出厂默认 / Load Optimized Defaults」，严禁改动「红线清单」里已调好的项目。
3. 任何改动前，先提醒我拍一张「改前原值」照片留底；优先保证改完后能正常进 macOS，不确定就先拍照记录、不要盲改。
4. 我本次有两个目标：目标一（必做）关闭板载 COM 串口；目标二（排查与尝试）确认并修复 USB 3.0 掉到 EHCI 2.0 的问题。
```

---

## 一、本机硬件与当前黑苹果状态（背景上下文）

| 项目 | 当前配置 / 状态 |
|---|---|
| 主板 | **华南金牌 X99-4MF PLUS**（Intel X99 / C612 芯片组，**AMI Aptio Setup Utility `Version 2.18.1263` (2024)**；BIOS 实机 Super IO 芯片为 **`NCT5532D`**，`SMCSuperIO` 驱动按兼容 ID 识别为 `NCT6779D`） |
| CPU | Intel Xeon E5-2680 v4（14 核 28 线程） |
| 显卡 | AMD Radeon RX 570（VBIOS 已三字节改为 `1002:67DF`，macOS 原生 Metal 2） |
| 系统与引导 | macOS Sequoia 15.7.5 (24G624)，OpenCore 1.0.7（内置 1 TB SATA SSD 整盘 APFS + 800 MB ESP 启动） |
| USB 物理口 | 后挡板：2× 蓝色 USB 3.0 + 4× USB 2.0；前置插针：1 组 20-pin USB 3.0（2 口）+ 1 组 USB 2.0 |
| 当前 USB 映射 | `USBMap.kext` 已对 XHCI（`8086:8d31`）映射 15 个口（`HS01/02/03/04/05/07/08/09/12` + `SS01~SS06`），`XhciPortLimit=False`；当前所有外设（键鼠、BCM20702 蓝牙、BT66 喇叭、电容麦）都跑在 `EHC1 (8086:8d26)` / `EHC2 (8086:8d2d)` 下 |

---

## 二、绝对不能改动的红线清单（保底能进系统）

> 以下选项已在前期调通，**进 BIOS 时切勿误改**，更**不要点 Load Optimized Defaults**：

- **`Hyper-Threading`（超线程）**：保持 **`Enabled`**（确保 28 线程，关掉性能会暴跌）
- **`Intel Turbo Boost / Turbo Mode`（睿频）**：保持 **`Enabled`**
- **`Above 4G Decoding`**：保持 **`Enabled`**
- **`VT-d`**：保持 **`Disabled`**（VT-x / Intel Virtualization Technology 保持 `Enabled`）
- **`SATA Mode`**：保持 **`AHCI`**（不要改成 RAID / IDE）
- **`Secure Boot` / `Fast Boot`**：保持 **`Disabled`**
- **启动项（Boot Option #1）**：保持内置 1 TB SATA SSD（`Fanxiang S100PRO 1TB`）的 UEFI OpenCore 引导项

---

## 三、目标一（必做）：关闭板载 COM 串口

### 为什么改
macOS 检测到主板开启了用不上的旧式 COM 串口（ACPI `UAR1` / `serial0`），常驻加载 `IOUserDockChannelSerial` / `16X50UART` 驱动，导致每次关机/重启都卡超 2 秒并生成一份 `shutdown_stall` 报告，也会干扰后续的睡眠/唤醒。

### BIOS 菜单路径与目标值（AMI Aptio V 常见位置）

1. **主串口开关**
   - 路径：`Advanced`（高级） → `Super IO Configuration`（或 `NCT6779D Super IO Configuration` / `SIO Configuration`） → `Serial Port 1 Configuration`
   - 目标：将 **`Serial Port`** 改为 **`Disabled`**
   - 如果页面里还有 `Serial Port 2 Configuration` 或 `Parallel Port`（并口），一并设为 **`Disabled`**
2. **串口控制台重定向（顺手核对）**
   - 路径：`Advanced`（高级） → `Serial Port Console Redirection`
   - 目标：确认 **`Console Redirection`**（COM0 / COM1 / Legacy Console Redirection）均为 **`Disabled`**

### 重启进 macOS 后的验收标准
- `networksetup -listallhardwareports` 中**不再出现** `Built-in Serial Port / serial0`；
- 关机/重启时不再因 `IOUserDockChannelSerial` 触发 `shutdown_stall`。

---

## 四、目标二（排查与按需修复）：解决 USB 3.0 全掉到 USB 2.0（480 Mb/s）

### 问题现象（让手机 Gemini 理解根因）
- 实测真 3.0 U 盘（金士顿 DT 3.0 `0951:1666`）插在**后置两个蓝色 USB 3.0 口**与**机箱前置 20-pin 3.0 口**时，设备全部落在 **`EHC1 (8086:8d26)`** 下，协商速率仅 **480 Mb/s**，裸盘读速仅 **33 MB/s**；
- `XHCI (8086:8d31)` 控制器下始终 **0 设备**，`SS01~SS06` 的 `port-status` 全为 `0`，`SS01 link-error-count=2016` 拔插全程不涨——说明 SuperSpeed 链路压根没启动训练。

### 需要先拍照确认的 BIOS 页面（先看再动！）

华南 X99（AMI Aptio V / C612）的 USB 设置通常分散在下面 **2 个地方**，都点进去拍照给 Gemini 看：

1. **`Advanced`（高级） → `USB Configuration`**
2. **`IntelRCSetup` → `PCH Configuration` → `USB Configuration`**  
   *(部分 BIOS 版本路径叫 `Chipset` → `South Bridge / PCH-IO Configuration` → `USB Configuration`)*

### 重点核对项与推荐调整策略

| 选项名（可能的中英文变体） | 先查当前值 | 推荐目标值 | 说明与风险提醒 |
|---|---|---|---|
| **`Legacy USB Support`** | 拍照记录 | **`Enabled`** | **必须保持开启**，否则进 BIOS 和 OpenCore 启动菜单时键盘可能失灵 |
| **`XHCI Hand-off`** | 拍照记录 | **`Enabled`** | macOS 接管 XHCI 控制器必须开启 |
| **`EHCI Hand-off`** | 拍照记录 | **`Enabled`** | macOS 接管 EHCI 控制器必须开启 |
| **`xHCI Mode` / `Intel xHCI Mode`** | 拍照记录（常见值：`Disabled` / `Auto` / `Smart Auto` / `Enabled` / `Manual`） | 优先尝试 **`Enabled`**（若无则 **`Smart Auto`**） | 若当前是 `Disabled` 或 `Auto`，改为 `Enabled` 是让蓝口走 XHCI 5 Gb/s 的最关键开关 |
| **`USB 3.0 Support` / `xHCI Pre-Boot Driver`** | 拍照记录 | **`Enabled`** | 若为 `Disabled`，3.0 SuperSpeed 不会启用 |
| **`Route USB 2.0 Ports to xHCI` / `EHCI1` / `EHCI2`** | 拍照记录 | 先拍照确认原值 | 若 `xHCI Mode=Enabled` 后自动把 USB 2.0 路由到 XHCI，注意看下方「安全提醒」 |
| **`Port 60/64 Emulation`** | 拍照记录 | 保持默认（通常 `Disabled`） | 一般无需改动 |
| **`USB Precondition`** | 拍照记录 | 保持默认 | 一般无需改动 |

> ### ⚠️ 修改 `xHCI Mode` 时的安全提醒
> - 目前你的键鼠、蓝牙、USB 喇叭和麦克风都挂在 `EHC1/EHC2` 上。
> - 如果把 `xHCI Mode` 改为 `Enabled`（或打开把 USB 2.0 路由到 XHCI 的开关），原先走 EHCI 的 USB 2.0 口可能会切到 XHCI 下的 `HSxx` 端口。
> - 本机 `USBMap.kext` 已经在 XHCI 下启用了 9 个 HS 口（`HS01/02/03/04/05/07/08/09/12`）和全部 6 个 SS 口（`SS01~SS06`）；如果进系统后**万一键盘/鼠标刚好插在未映射的 HS 口（如 HS06/10/11/13/14）上没反应**，**直接把键鼠换插到主板另一个 USB 口**即可恢复，无需慌张（后续进系统再按新拓扑微调 `USBMap.kext` 即可）。
> - 如果不确定某个隐藏的高级 PCH USB 开关含义，**只拍照片记下原值，先别乱改**，回 macOS 发给桌面 AI 一起分析后再决定。

---

## 五、推荐操作顺序（分两步最稳）

1. **开机狂按 `Del` 进 BIOS**；
2. 先完成 **目标一**：把 `Serial Port 1`（及可能存在的 `Serial Port 2`）设为 `Disabled`，确认 `Console Redirection` 为 `Disabled`；
3. 进入 **目标二** 的两个 USB 菜单，**先全部拍照留底**：
   - 如果一眼看到明显的 `XHCI Mode = Disabled/Auto`、`USB 3.0 Support = Disabled` 或 `XHCI Hand-off = Disabled`，在手机 Gemini 确认下直接改为目标值；
   - 如果页面选项非常复杂拿不准，**先只保存目标一退出**，把 USB 菜单照片带回桌面分析，零风险；
4. 按 `F4` 或 `F10` 选择 **`Save Changes and Reset`** 重启进入 macOS；
5. 回到 macOS 后：
   - 核对串口消失；
   - 把**金士顿 DT 3.0 U 盘**插进后置蓝口，检查 `ioreg -c AppleUSB30XHCIPort` 与裸盘测速是否突破 33 MB/s 达到 100 MB/s+（5 Gb/s）。

---

## 六、本次明确延后的事项（本次 BIOS 不用管）

- **S3 睡眠 / 唤醒测试**：延后处理；
- **开机 `-v` 跑码**：已按需求完整保留（仅已将 `Misc → Debug → Target` 降至 `3` 并清空 ESP 旧日志）。

---

## 七、实机调整记录与验收结案（2026-12-26 ✅ 全部通过）

实际操作未触发 `Load Optimized Defaults`，红线清单全部保持原样，共精准修改 **4 项**：

| 目标 | 实机 BIOS 路径 | 选项 | 改前 | 改后 |
|---|---|---|---|---|
| 目标一（串口） | `Advanced → NCT5532D SSIO Configuration → Serial Port 1 Configuration` | `Serial Port` | `Enabled` (`3F8h/IRQ4`) | **`Disabled`** |
| 目标一（串口） | `Advanced → Serial Port Console Redirection → Out-of-Band Management/EMS` | `Console Redirection` | `Enabled` | **`Disabled`** |
| 目标二（USB） | `Advanced → USB Configuration` | `EHCI Hand-off` | `Disabled` | **`Enabled`** |
| 目标二（USB） | `IntelRCSetup → PCH Configuration → USB Configuration` | `xHCI Mode` | `Auto` | **`Enabled`** |

**重启进 macOS 验收结果**：
- **串口关闭**：`networksetup` 不再出现 `serial0`，`IOACPIPlane` 中 `UAR1` 消失，ACPI `SPCR` 表消失（`false`）。
- **USB 3.0 满速**：`AppleUSBEHCIPCI` 归零，全外设精准归位至原 `USBMap` 的 XHCI 端口（`HS01/02/05/07/08` + `SS01`），无任何设备掉线；致态 `SPIRIT PREMIUM` 1 TB PSSD 在 `SS01` 以 **5 Gb/s UASP**（`900 mA`）工作，顺序只读实测 **`433 MB/s`（`413 MiB/s`）**（较之前 33 MB/s 提升 13 倍）。
- **红线复查**：28 线程、`XCPM mode=1`、SATA `TRIM Support: Yes`、`USBX` 5100/2100 mA、`en0`/`en1` `IOBuiltin=Yes` 全部零回归。
