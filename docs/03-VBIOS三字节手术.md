# 03 · VBIOS 三字节手术：把 6FDF 变成 67DF

> 这是整件事里技术含量最高、风险也最大的部分：
> **不改 ROM 参数，不改频率电压，只改 3 个字节，让 macOS 原生驱动这张 2048SP。**
>
> 脚本：[`scripts/vbios_patch.py`](../scripts/vbios_patch.py)
> 思路来源：[Kemerd/rx580-2048sp-mac-egpu](https://github.com/Kemerd/rx580-2048sp-mac-egpu)

---

## 一、为什么需要动 VBIOS

我们的卡是 **RX 580 2048SP**（中国市场特供型号），Device ID 是 `1002:6FDF`。macOS 的 `AMDRadeonX4000` 驱动认的是 `67DF` 家族，原生列表里没有 6FDF。

- 只靠 EFI 的 `DeviceProperties → device-id=df670000` 注入（我们最早的做法）：
  - framebuffer 能加载、显示器能亮；
  - 但 `AMDEllesmereGraphicsAccelerator` 实例数 = **0**，`MTLCreateSystemDefaultDevice()` 返回 **nil**；
  - 俗称「半成功」——有画面、没 Metal。
- **唯一可靠解法：让显卡在 PCI 总线上真实上报 67DF。** 这需要改 VBIOS 里决定「上报哪个 ID」的字节，而不是改驱动。

改完之后系统看到的是一张 RX 570，WhateverGreen 和 Apple 驱动照常工作，不再需要任何设备伪装。

---

## 二、改哪三个字节

对象：**你自己卡 dump 出来的 512 KB ROM**（`vbios-6FDF-STOCK.rom`，SHA-256 `756E645C…EF094`）。

| 偏移 | 原始值 | 修改后 | 含义 |
|---|---|---|---|
| `0x00021` | `43` | `CB` | Legacy 镜像校验字节（8 位累加和归零） |
| `0x000D5` | `FD` | `7D` | strap：4 字节 `F0 FD E6 0F` → `F0 7D E6 0F`，决定 PCI 总线实际上报的 Device ID |
| `0x0025F` | `6F` | `67` | PCIR 头里的 Device ID 高位字节：`DF 6F` → `DF 67` |

补充说明：

- **PCIR 头在 `0x258`**，Device ID 字段位于 `0x25E`（小端 `DF 6F`），所以真正改的是 `0x25F`；
- 这份 ROM 只有**一个** legacy 镜像（镜像长度 `0xEE00`，Code Type `0x00`，标志 `0x80`，**没有 UEFI GOP 段**），所以只有一处 PCIR；脚本用镜像链遍历所有 PCIR，支持「Legacy（`0x00`）+ 可选 UEFI/GOP（`0x03`）」双镜像 ROM（按 PCI Firmware Spec / EDK II 规范，UEFI/GOP 镜像不使用 8 位累加校验和，脚本只更新其 PCIR Device ID、绝不覆写其 `+0x21` 字节；若遇到非 `0x03` 的第二镜像则直接 `ABORT`）；
- **校验和是算出来的，不是背出来的**：  
  strap 字节 `FD→7D` 使总和 −`0x80`，Device ID 高位 `6F→67` 使总和 −`0x08`，合计 −`0x88`；  
  因此校验字节 `43→CB`（+`0x88`），整个 legacy 镜像的 8 位检查和重新为 0。
- **不要照抄偏移到别的卡。** 三星 FB / FC / 海力士颗粒、不同 PCB 的白牌 2048SP 可能用不同 ROM。`vbios_patch.py` 会先核对 `0xD4` 处的原始 strap 是否为 `F0 FD E6 0F`，以及 PCIR 里的原 Device ID 是否为 `6FDF`，不符就 `ABORT`，不做「盲改」。

### 补丁脚本做了什么

`scripts/vbios_patch.py` 的流程：

1. 读取传入的 dump，绝不修改原文件；校验文件大小、签章、原始 strap（`F0 FD E6 0F`）及**输入 legacy 校验和必须为 0**（校验和损坏则直接 `ABORT`，拒绝在疑似损坏的 dump 上继续修改）；
2. 按 option ROM 镜像链（`55 AA` + 镜像大小 + 最后镜像标志）遍历每个镜像，检查 `Code Type`（首镜像必须为 Legacy `0x00`，附加镜像仅放行带 `0x00000EF1` 签名的 UEFI/GOP `0x03`，其他类型一律 `ABORT`），找到 PCIR 头；
3. 校验每个 PCIR 的 Vendor=`1002`、Device=`6FDF`，把 Device 改成 `67DF`；
4. 将 `0xD5` 处的 strap 字节从 `FD` 改成 `7D`；
5. 仅对首镜像（Legacy `0x00`）重算 `0x21` 校验字节使其 8 位和归零（不触碰 UEFI/GOP 镜像的 `+0x21`）；
6. 审计改动字节数无误后输出新文件并打印改动清单与 SHA-256。

我们这张卡的真实改动结果（改完恰好只差 3 个字节）：

```
$ cmp -l vbios-6FDF-STOCK.rom vbios-67DF.rom
       34  103  313      # 0x21: 0x43 -> 0xCB
      214  375  175      # 0xD5: 0xFD -> 0x7D
      608  157  147      # 0x25F: 0x6F -> 0x67
```

- 原始 dump：524,288 字节，SHA-256 `756e645c47ac2c19ad1a7bf039ad0b7f5eafe33e2294ed17c5d95869573ef094`
- 补丁 ROM：524,288 字节，SHA-256 `8800764358ada7a58525764a36611ba17c39ebd052394d28ee833417391b239c`
- 两次独立 dump（`vbios-dump-1.rom` / `vbios-dump-2.rom`）逐字节一致，确认读到的不是随机噪声。

---

## 三、刷写实录（Windows）

### 3.1 准备

- 工具：`amdvbflash.exe` 3.15（Windows 版）。**先运行 `AMDVBFlashDriverInstaller.exe` 安装刷写驱动**，否则会报读不到卡。
- 脚本与说明：[`archive/windows-flash/`](../archive/windows-flash/) 里的 `Flash-VBIOS.cmd`、`Restore-STOCK-VBIOS.cmd`、`README-FLASH.txt`。（注：脚本顶部的路径与 SHA-256 默认为作者本卡实录值，复现其他卡时须修改 `T315`、`EXPECT`、`EXPECT_STOCK` 等变量或改用文末通用命令。）
- 两份 ROM（需自行 dump 与生成，仓库不含）：`vbios-6FDF-STOCK-BACKUP.rom`（原版）与 `vbios-67DF-FLASH.rom`（补丁版）。

### 3.2 流程（脚本内置安全校验）

1. 校验补丁 ROM 的 SHA-256 是否等于 `EXPECT`（作者本卡为 `88007643…B239C`），不一致直接退出；`Restore-STOCK-VBIOS.cmd` 在写回前同样会校验 `EXPECT_STOCK`；
2. `amdvbflash -i` 列出适配器，确认 adapter 0 是目标卡；
3. 先读一遍卡内现状（`-s 0 preflash-check.rom`），与 STOCK 备份 `fc /b` 逐字节比对，**不一致就停**；
4. 人工确认：输入 `FLASH` 才开始写；
5. `amdvbflash -unlockrom 0` → `amdvbflash -p 0 vbios-67DF-FLASH.rom -fa -fp`；
6. 回读 `-s 0 readback.rom`，与目标 ROM `fc /b` 逐字节比对；
7. 中途任何一步失败：脚本停在 `[STOP]`，**不要断电**，输入 `RESTORE` 立即把 STOCK 刷回去并校验。

### 3.3 关键收尾：**必须完全关机**

刷完显示 `[OK] FLASH SUCCESS` 后：

> **点「关机」，等 10 秒再开机。不要点「重启」。**

原因是 strap 在显卡上电初始化（POST）时锁存。软重启不等于重新上电，卡可能仍旧上报 6FDF。这一点当初也写进了任务书，实测有效。

### 3.4 刷完后的现象

| 平台 | 结果 |
|---|---|
| macOS | 认作 **AMD Radeon RX 570**，8 GB，Metal 2 正常 |
| Windows | 显卡型号变成 RX 570，但 AMD 驱动装不上，报 **Code 43** |
| Linux | 按驱动设计 `amdgpu` 原生同时支持 6FDF / 67DF，Mesa radeonsi/RADV 无白名单，**预期无需任何补丁**（本次未实际安装 Linux 验证） |

**关于 Windows Code 43**：不是硬件坏了，是 AMD 官方驱动会校验 VBIOS 签名；改过 3 个字节的 ROM 过不了签名检查，于是把设备判为异常。黑苹果与 Linux 都没有这道校验。如果将来要把卡还给 Windows 用，运行 `Restore-STOCK-VBIOS.cmd` 刷回原厂即可。

---

## 四、刷完后的两步验证

### 4.1 删掉 device-id 注入

EFI 的 `DeviceProperties → Add` 里原先有：

```
PciRoot(0x0)/Pci(0x3,0x0)/Pci(0x0,0x0) → device-id = df670000
```

这段是伪装用的，现在应该删掉，让系统凭真实 VBIOS 认卡。挂载内置盘 ESP（或应急 U 盘 EFI）后，可用 [`scripts/remove_deviceid_inject.py`](../scripts/remove_deviceid_inject.py)（支持 `--dry-run`，修改前自动生成 `.bak` 备份）：

```bash
python3 scripts/remove_deviceid_inject.py /Volumes/ESP/EFI/OC/config.plist
```

或手工编辑 `config.plist`；改完用对应版本的 `ocvalidate` 跑一遍。

删注入并重启后复测：

- Metal 设备仍是 **AMD Radeon RX 570**，最大工作集 8192 MB；
- `ioreg -r -c AMDRadeonX4000_AMDEllesmereGraphicsAccelerator`（或 `ioreg -r -c IOAccelerator`）仍能看到加速器实例；
- 压测仍然全过（见下）。

说明驱动不再依赖任何伪装。

### 4.2 压测数据（删注入后复测）

```
COMPUTE_SECONDS: 20.00
COMPUTE_DISPATCHES: 495
COMPUTE_TFLOPS: 3.401
COMPUTE_ERRORS: 0
VRAM_COPIES: 605 (4.00s)
VRAM_BANDWIDTH_GBPS: 162.2
FINAL_RESULT_ALL_FINITE: true
```

| 传感器 | 数值 |
|---|---|
| 温度 | 26 °C → 峰值 51 °C → 回落到 40 °C |
| 核心频率 | 全程 1284 MHz（个别采样 1272~1273） |
| 风扇 | 1560 → 1752 RPM，自动调速 |
| 功耗（IOAccelerator 读数） | 空载 37 W，负载 235~306 W（软件估算值偏高，仅看相对变化） |

完整原始输出：[`data/metal_stress_result.txt`](../data/metal_stress_result.txt)。  
对比：删注入前首测 3.13 TFLOPS / 160 GB/s；删注入后 3.401 TFLOPS / 162.2 GB/s，二者一致，说明注入本来就只起「心理作用」，真正干活的是 VBIOS。

---

## 五、风险与回滚

- **变砖风险**：刷错 ROM、刷写中断电、偏移不匹配都可能导致不亮机，需要 SPI 编程器（CH341A 等）+ 夹子救砖。本卡 Flash 为 M25P40/c（512 KB）。
- **回滚与前置红线**：**公开仓库不包含任何 VBIOS ROM 二进制**（作者的原版 ROM 仅保存在个人 U 盘、工作盘及已被 `.gitignore` 排除的本机 `archive/roms/` 目录）。**没有拿到你自己显卡的双份一致 stock dump 并留存 SHA-256 前，切勿开始刷写。** 回滚时，在 Windows 下确认 `Restore-STOCK-VBIOS.cmd` 里的 `EXPECT_STOCK` 为你自己的原厂 ROM 哈希后运行，即可校验并写回原版 6FDF。
- **备份三份原则**：卡读出的 stock dump、修改前的配置备份、刷完的回读文件，各自留 SHA-256。

---

## 六、参考命令

```bash
# macOS 侧：生成补丁 ROM（只读原 dump，输出新文件）
python3 scripts/vbios_patch.py vbios-6FDF-STOCK.rom vbios-67DF.rom

# Windows 侧（管理员 CMD，位于 ROM 与 amdvbflash.exe 同目录）
amdvbflash -i
amdvbflash -s 0 check.rom
fc /b check.rom vbios-6FDF-STOCK-BACKUP.rom
amdvbflash -unlockrom 0
amdvbflash -p 0 vbios-67DF-FLASH.rom -fa -fp
amdvbflash -s 0 readback.rom
fc /b readback.rom vbios-67DF-FLASH.rom
```

> 不同版本的 `amdvbflash` 参数略有差异：本机使用 3.15。老版本或 DOS 版（4.71）可作为备选；若 `cannot load driver`，参考 8 月排查的经验，优先检查杀毒软件是否拦截了刷写驱动。
