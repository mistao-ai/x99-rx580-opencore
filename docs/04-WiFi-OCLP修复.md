# 04 · Wi-Fi 复活：BCM4360 在 macOS Sequoia 上的 OCLP Modern Wireless

> 症状：蓝牙正常、Wi-Fi 完全没有接口。
> 原因：macOS 15 Sequoia 移除了系统自带的旧博通 Wi-Fi 驱动。
> 方案：OpenCore Legacy Patcher 2.5.1 的 **Modern Wireless** 根补丁 + 一份改好的 OpenCore EFI。

---

## 一、诊断

| 项目 | 结果 |
|---|---|
| 无线网卡 | Broadcom **BCM4360**（PCI `14e4:43a0`，子系统 `106b:0117`，属于 BCM94360CD 一类白苹果卡） |
| 蓝牙 | Broadcom BCM20702，走 USB（`05AC:828F`），正常 |
| 系统 | 初测于 macOS 15.7.5 Sequoia（内核 24.x）；2026-12-26 OTA 升级至 **15.8.5 (24H350)** 后重打 OCLP 2.5.1 根补丁零回归 |
| 现象 | `system_profiler SPAirPortDataType` 无 Wi-Fi 硬件；`ifconfig` 看不到无线接口 |

原因很明确：Sequoia 的 `IO80211Family` 体系里已经不再包含 `AirPortBrcmNIC`（老 BCM4360/BCM94360 系列用的驱动）。只剩新的 `IO80211Family` / `IOSkywalkFamily` 架构，而它们不认识这张卡。

蓝牙正常说明**网卡本体、USB 通道都在**，纯软件层问题。

---

## 二、方案选择

| 方案 | 结论 |
|---|---|
| OCLP Modern Wireless | 原生驱动栈，支持 5 GHz ac / AirDrop / 接力；**采用** |
| itlwm + HeliPort | 需要用户态客户端，非原生栈，能力受限；不选 |
| USB Wi-Fi 网卡 | 治标不治本；不选 |

---

## 三、改 EFI：四类改动

### 3.1 新增 kext（`EFI/OC/Kexts/`）

| Bundle | 版本 | 作用 |
|---|---|---|
| `IOSkywalkFamily.kext` | OCLP 1.2.0（`Info.plist` 1.0） | Sequoia 新网络驱动栈的前置 |
| `IO80211FamilyLegacy.kext` | OCLP 1.0.0（`Info.plist` 12.0 / `1200.12.2b1`） | 带有 `PlugIns/AirPortBrcmNIC.kext`（14.0）的旧 Wi-Fi 驱动家族 |
| `AMFIPass.kext` | 1.4.1 | 配合 `-amfipassbeta` 让部分需要 AMFI 豁免的驱动在部分禁用 SIP 下加载 |

### 3.2 `Kernel → Add`

在列表末尾按依赖顺序追加（`MinKernel=24.0.0`，`MaxKernel=24.99.99`）：

1. `IOSkywalkFamily.kext`
2. `IO80211FamilyLegacy.kext`
3. `AirPortBrcmNIC.kext`（位于 `IO80211FamilyLegacy.kext/Contents/PlugIns/`）
4. `AMFIPass.kext`

### 3.3 `Kernel → Block`

```
Identifier: com.apple.iokit.IOSkywalkFamily
Enabled:    true
Strategy:   Exclude
MinKernel:  24.0.0
MaxKernel:  24.99.99
```

目的：屏蔽系统自带的 `IOSkywalkFamily`，确保加载的是 OCLP 配套版本，避免版本冲突。

### 3.4 NVRAM 与安全设置

| 项 | 值 | 说明 |
|---|---|---|
| `csr-active-config` | `03080000` | SIP 部分关闭（`csrutil status` 显示 Custom Configuration），OCLP 根补丁的前提 |
| `boot-args` | 追加 `ipc_control_port_options=0 -amfipassbeta` | 最终为 `npci=0x2000 revpatch=sbvmm ipc_control_port_options=0 -amfipassbeta` |
| `SecureBootModel` | `Disabled` | 原本即为 Disabled，未改 |

改完用 **ocvalidate 1.0.7** 校验：`No issues found`。

---

## 四、VTOYEFI 分区的坑：macOS 认不出这个小分区

这台机器当时用金士顿 U 盘的 Ventoy 小分区（卷名 `VTOYEFI`）放 EFI。问题：

- 该分区原始文件系统 macOS 无法识别，`diskutil mount` 直接失败；
- 解决：在 Windows 下把 **VTOYEFI 重新格式化为 FAT16**（分区大小 33.6 MB、卷名与 MBR 分区表不动），并删掉其中未使用的 Ventoy 残留（`grub/`、`ventoy/`、`tool/` 等，腾出约 18 MB）再写入新的 EFI；
- macOS 可正常读写 FAT16 后，拷贝/替换 EFI 才可控；
- 拷贝后记得清理 `._*`（AppleDouble）、`.Spotlight-V100`、`.Trashes`、`.fseventsd` 等隐藏文件，避免污染 FAT 分区。

> 现在 EFI 已迁入内置硬盘的 800 MB ESP（见文档 05），U 盘的 VTOYEFI 保留作回退（12-25 已同步为最新版，含 `layout-id=99` + `SSDT-HPET`）。

---

## 五、根补丁：OCLP 的事

改 EFI 只让驱动「有机会加载」，真正补系统文件还得靠 OCLP：

1. 重启进系统（此时网络靠有线上网）；
2. 打开 **OpenCore-Patcher.app**（本机 2.5.1）；
3. **Post-Install Root Patch** → 列表会出现 **Networking: Modern Wireless**；
4. **Start Root Patching** → 输密码 → 等待完成 → **重启**。

CLI 等价命令（本机日志见 `wifi-fix/oclp-patch-cli.log`）：

```bash
OpenCore-Patcher.app/Contents/MacOS/OpenCore-Patcher --patch_sys_vol
```

OCLP 会做这些事：

- 替换 `wifip2pd`；
- 安装 `IO80211.framework` 与 `WiFiPeerToPeer.framework`；
- 重建并强制启用 **Auxiliary Kernel Collection**（这样根补丁对 kext 缓存的修改才会生效）。

---

## 六、验收

重启后检查（按顺序）：

```bash
csrutil status
# → Custom Configuration（Apple Internal: disabled, Kext Signing: disabled, ...）

kmutil showloaded | grep -iE 'skywalk|brcm|IO80211|AMFIPass'
# → IOSkywalkFamily (1.0)、AMFIPass (1.4.1)、
#   IO80211FamilyLegacy (1200.12.2b1)、AirPort.BrcmNIC (1400.1.1)

system_profiler SPAirPortDataType
# → 出现 BCM4360 / 43a0 无线硬件

ifconfig
# → en1 出现并拿到 DHCP 地址
```

实测结果：`en1` 连上 5 GHz 802.11ac（157 信道，WPA2），拿到 `192.168.31.x`，ping 网关与公网正常；网速与系统升级前一致。

---

## 七、日常注意

- **每次 macOS 系统更新后，根补丁会失效，需要重新打开 OCLP 打一次**（EFI 不动）。这是 OCLP 根补丁方案的固有代价。
- Safari / App Store 等功能在部分 SIP 关闭状态下可能有限制，本机到目前未发现影响日常使用的问题。
- `SecureBootModel=Disabled`、`csr-active-config=03080000` 是为根补丁准备的，**不要随手改回全开**；改之前先确认根补丁已经完成并备份 EFI。
- 打补丁期间保持联网（有线），不要中途断电。
- **回退**：把 U 盘/内盘 EFI 换回 `X99-EFI-backup-2026-12-24/EFI-original`，重装系统或 OCLP「Revert Root Patches」即可回到无 Wi-Fi 状态。
- 如果在 Sequoia 之后升级到更高版本，OCLP 版本也要跟着升级到支持该版本的版本；先看 OCLP 的兼容性说明，别急着点更新。
