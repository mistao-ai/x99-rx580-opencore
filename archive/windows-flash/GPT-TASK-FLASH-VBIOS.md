# 任务说明：Windows 侧执行 VBIOS 刷写（6FDF → 67DF）

> 给 Windows 上的 GPT / 操作人：按本文照做即可，不需要额外查资料。
> 目标只有一件事：把这块 RX 580 2048SP 的 VBIOS 刷成补丁版本，让显卡真实上报 `67DF`，
> 然后再也不碰刷写工具，**完全关机**，把机器交回 macOS。

---

## 一、背景与当前状态

- 机器：HUANANZHI X99-4MF PLUS，Xeon E5-2680 v4，Windows 11 企业版 LTSC（10.0.26100）。
- 显卡：`PCI\VEN_1002&DEV_6FDF&SUBSYS_0B311002&REV_EF`，AMD Radeon RX 580 2048SP。
- 卡内 VBIOS：512 KB Flash（`M25P40/c`），当前 Device ID `6FDF`，BIOS `015.050.002.001.000000`。
- 已用 `amdvbflash 3.15` 做过**两份完全一致**的 dump（SHA256 `756e645c…ef094`）。
- 补丁 ROM 已由 macOS 端生成：以这份 dump 为底，**只改 3 个字节**，其余全部一致。
- 刷写工具：`..\tools\amdvbflash_win_3.15\amdvbflash.exe`（已验证能读卡）。

本文件所在目录：U 盘 Ventoy 分区 `\X99-Windows\FLASH\`（Windows 里盘符可能是 E:/F:/G: 等，
用资源管理器找到 **Ventoy** 这个卷即可）。

---

## 二、文件清单（本目录）

| 文件 | 用途 | SHA256（前 16 位） |
|---|---|---|
| `vbios-67DF-FLASH.rom` | **要刷入的补丁 ROM**（524288 字节） | `88007643…b239c` |
| `vbios-6FDF-STOCK-BACKUP.rom` | 原版备份（回滚用，524288 字节） | `756e645c…ef094` |
| `Flash-VBIOS.cmd` | 一键刷写脚本（已包含全部校验与失败回滚） | — |
| `Restore-STOCK-VBIOS.cmd` | 单独刷回原版 | — |

补丁 ROM 完整 SHA256：
`8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C`

原版备份完整 SHA256：
`756E645C47AC2C19AD1A7BF039AD0B7F5EFAE33E2294ED17C5D95869573EF094`

三个改动字节（供核对，**不要自己再改 ROM**）：

| 偏移 | 原值 → 新值 | 含义 |
|---|---|---|
| `0x00021` | `43 → CB` | legacy 校验和 |
| `0x000D5` | `FD → 7D` | strap，让卡真实报 67DF |
| `0x0025F` | `6F → 67` | PCIR 设备 ID |

---

## 三、执行方式（二选一）

### 方式 A（推荐，最省事）：运行现成脚本

1. 插着金士顿 U 盘（原来的 USB 口，不要换口）。
2. 打开 U 盘 `\X99-Windows\FLASH\` 文件夹。
3. **右键 `Flash-VBIOS.cmd` → 以管理员身份运行**。
4. 脚本会依次自动执行：校验目标 ROM SHA → 显示适配器 → 预读卡内 VBIOS 与备份逐字节比对
   → 提示输入 `FLASH` → 解锁 → 刷写 → 回读比对。
5. 在提示 `Type FLASH and press Enter to write the patched ROM:` 时，输入 `FLASH` 回车。
6. 等待出现：

   ```
   [OK] FLASH SUCCESS - readback matches the patched ROM.
   ```

7. 然后直接执行本文件「五、成功后的动作」。

> 若脚本提示权限不足：确认是“以管理员身份运行”，不是双击。

### 方式 B（GPT 自己逐条执行命令时用）

在 **管理员身份的 PowerShell**（或管理员 cmd）里做，每个命令都在 `FLASH` 目录下执行。
先定位目录（示例；以实际盘符为准）：

```powershell
# 找到 Ventoy 分区的盘符
Get-Volume | Where-Object FileSystemLabel -eq 'Ventoy'
# 假设是 E:，进入 FLASH 目录（把 E: 换成实际盘符）
Set-Location 'E:\X99-Windows\FLASH'
```

**B-1. 校验文件哈希（两个都必须匹配，否则停止）**

```powershell
Get-FileHash -Algorithm SHA256 .\vbios-67DF-FLASH.rom
# 必须 = 8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C
Get-FileHash -Algorithm SHA256 .\vbios-6FDF-STOCK-BACKUP.rom
# 必须 = 756E645C47AC2C19AD1A7BF039AD0B7F5EFAE33E2294ED17C5D95869573EF094
```

**B-2. 确认适配器编号**

```powershell
..\tools\amdvbflash_win_3.15\amdvbflash.exe -i
```

预期：`adapter 0` 的 `dID` 为 `6FDF`，`flash` 为 `M25P40/c`，`romsize` 为 `512 KB`。
若不是 adapter 0 或看不到卡，停止并汇报（不要继续）。

**B-3. 刷前预读一次，和原版备份比对**

```powershell
..\tools\amdvbflash_win_3.15\amdvbflash.exe -s 0 .\preflash.rom
fc.exe /b .\preflash.rom .\vbios-6FDF-STOCK-BACKUP.rom
```

预期：`fc` 退出码 0（提示“找不到差异 / no differences”）。有差异 → 立即停止，汇报。

**B-4. 解锁并刷入**

```powershell
..\tools\amdvbflash_win_3.15\amdvbflash.exe -unlockrom 0
..\tools\amdvbflash_win_3.15\amdvbflash.exe -p 0 .\vbios-67DF-FLASH.rom -fa -fp
```

预期输出包含 `bytes programmed` 和 `bytes verified` 字样（例如 `80000/80000h bytes verified`），
且命令成功返回。

> 若这一条命令直接报参数错误且**没有任何 programmed 字样**，可以再试一次参数顺序：
> `amdvbflash.exe -p -fa -fp 0 .\vbios-67DF-FLASH.rom`
> 但如果输出里已经出现部分 `programmed` 后报错，**不要再刷第二次**，直接跳到「失败处理」。

**B-5. 回读并比对**

```powershell
..\tools\amdvbflash_win_3.15\amdvbflash.exe -s 0 .\readback.rom
fc.exe /b .\readback.rom .\vbios-67DF-FLASH.rom
Get-FileHash -Algorithm SHA256 .\readback.rom
```

预期：`fc` 退出码 0，且回读 SHA256 =
`8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C`。

**只有 B-1 到 B-5 全部满足，才算成功。**

---

## 四、失败处理（任何一步不符合预期时）

1. **不要关机、不要重启、不要拔电源。**
2. **不要运行 `amdvbflashWin.exe`（GUI），不要换别的刷写工具，不要刷任何其它 ROM。**
3. 如果 B-4 之后出现失败，或 B-5 回读不一致：立刻回滚原版并校验：

   ```powershell
   ..\tools\amdvbflash_win_3.15\amdvbflash.exe -p 0 .\vbios-6FDF-STOCK-BACKUP.rom -fa -fp
   ..\tools\amdvbflash_win_3.15\amdvbflash.exe -s 0 .\restore-readback.rom
   fc.exe /b .\restore-readback.rom .\vbios-6FDF-STOCK-BACKUP.rom
   ```

   （或直接右键管理员运行 `Restore-STOCK-VBIOS.cmd`。）
4. 把**所有原始输出/报错原文**（中文的请原样保留）和 `preflash.rom`、`readback.rom` 等日志
   复制到 `..\from-Windows\flash-result\`，汇报给 macOS 端分析。

---

## 五、成功后的动作

1. 看到 `[OK] FLASH SUCCESS`（或 B 系列全部通过）后，**立刻完全关机**：

   ```powershell
   shutdown /s /t 0
   ```

   > 必须“关机”而不是“重启”。新型号 PCI ID 只有在**断电重新上电**后才生效。
2. 等 10 秒，再按电源键开机。
3. 开机后照常从 U 盘 OpenCore 菜单进 **macOS**（不要动 BIOS 设置）。
4. 把以下文件留在 U 盘 `..\from-Windows\flash-result\`（如有）：
   所有 `*.log`、`*.txt`、`readback.rom`、`preflash.rom`。
5. 到 macOS 后告诉 macOS 端“刷完了”，由 macOS 端删除 EFI 里旧的 `device-id` 伪装并验证 Metal。

---

## 六、红线（必须遵守）

- 只允许刷本目录里的 `vbios-67DF-FLASH.rom`，只允许刷到 adapter 0。
- 不修改、不替换、不重新生成 ROM；不修改 SSID/子系统 ID。
- 刷写过程中不能断电、不能睡眠、不能重启、不能拔 U 盘。
- 不运行 GUI 版刷写工具，不安装/卸载显卡驱动，不改 BIOS 设置。
- 若任何一步拿不准：停下来，原样汇报输出，不要自行“重试到成功”。

---

## 七、给 Windows 端 GPT 的汇报模板

```
1. 方式：A / B
2. 哈希校验：目标 ROM [OK/FAIL]，原版备份 [OK/FAIL]
3. amdvbflash -i 输出摘要：（adapter/ dID / flash / romsize）
4. 预读与备份比对：[一致/不一致]
5. unlockrom 输出：
6. 刷写命令原文 + 完整输出：
7. 回读哈希：_______（期望 88007643…b239c）
8. 回读 fc 比对：[一致/不一致]
9. 结论：SUCCESS / FAILED（若 FAILED，是否已刷回原版及结果）
10. 关机时间：______
```
