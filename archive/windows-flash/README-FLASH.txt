X99 黑苹果 · 显卡 VBIOS 刷写（6FDF -> 67DF）
==========================================
位置（作者实录示例）：U 盘工作目录 \X99-Windows\FLASH\（按你的 U 盘或本地目录调整）
生成：2026-12-25（2026-12-30 补充通用适用边界与 STOCK 哈希校验说明）

【重要提示】
  * 本仓库不包含任何 VBIOS ROM 二进制文件；以下文件名、字节偏移与 SHA-256 均为作者
    实机单卡的实录值。
  * 复现其他同型号卡时，必须先备份你自己卡的双份原厂 dump，用 scripts/vbios_patch.py
    生成补丁 ROM，并修改脚本顶部的 T315 / TARGET / STOCK / EXPECT / EXPECT_STOCK 变量
    （或通过环境变量覆盖）后再执行；切勿混用他人显卡的 ROM。

一、工作目录需要准备的文件
--------------------------
  vbios-67DF-FLASH.rom          要刷入的补丁 ROM（作者卡实录 524288 字节，需自行生成）
                                来源 = 本卡自己的双份一致 dump，只改 3 个字节：
                                  0x00021: 43 -> CB  (legacy 校验和)
                                  0x000D5: FD -> 7D  (strap，让卡真实上报 67DF)
                                  0x0025F: 6F -> 67  (PCIR device ID 6FDF -> 67DF)
                                作者卡 SHA256 = 8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C
  vbios-6FDF-STOCK-BACKUP.rom   你卡自己的原始 dump（回滚/救砖用，需自行备份留存）
                                作者卡 SHA256 = 756E645C47AC2C19AD1A7BF039AD0B7F5EAFE33E2294ED17C5D95869573EF094
  Flash-VBIOS.cmd               执行刷写（右键 -> 以管理员身份运行）
  Restore-STOCK-VBIOS.cmd       把原版 6FDF 刷回（刷前会校验 EXPECT_STOCK 的 SHA256）

二、刷写步骤（Windows 11）
--------------------------
  1. 确认已安装 amdvbflash 刷写驱动（AMDVBFlashDriverInstaller.exe），并把两份 ROM、
     两个批处理与 amdvbflash.exe 按脚本顶部路径放好；如非作者同卡，务必先改好脚本里的
     EXPECT 与 EXPECT_STOCK 哈希。
  2. 进入 Windows，打开刷写工作目录（作者实录位于 U 盘 \X99-Windows\FLASH\）。
  3. 右键 Flash-VBIOS.cmd -> 以管理员身份运行。
     脚本会自动：
       - 校验目标 ROM 的 SHA256 是否与 EXPECT 一致（不一致就不刷）
       - 显示适配器信息
       - 先读一遍卡内当前 VBIOS，与 STOCK 备份逐字节比对（不一致就停止）
       - 提示你输入 FLASH 确认后才开始写
       - 解锁 ROM -> 刷写 -> 回读 -> 与目标 ROM 逐字节比对
       - 全部日志写到 OUT 目录（默认 ..\from-Windows\flash-result\）
  4. 屏幕显示 [OK] FLASH SUCCESS 后：
       **点"关机"（完全关机，不要用"重启"）**，等 10 秒再开机。
       （断电重新上电才会让新的 strap 生效，PCI ID 才会变成 67DF）
  5. 开机进 macOS（内置盘 ESP 或应急 U 盘 OpenCore 引导），用
     scripts/remove_deviceid_inject.py <你的 config.plist 路径> 去掉显卡 device-id 伪装，
     ocvalidate 校验后重启，再跑 Metal 压测验证。

三、如果刷写中途提示失败
------------------------
  * 脚本会停在 [STOP]，**不要关机/断电**。
  * 按提示输入 RESTORE 回车，脚本会立刻把 STOCK 原版刷回去并校验。
  * 或者之后单独运行 Restore-STOCK-VBIOS.cmd 也可以回滚（会先核对 EXPECT_STOCK 哈希）。
  * 保留 from-Windows\flash-result\ 下的全部日志与回读文件以便排查。

四、刷完后可能遇到的情况
------------------------
  * 刷完断电重启后，Windows 里显卡名字会变成 RX 570（AMD 官方驱动报 Code 43 属预期，
    因签名校验不通过，见 docs/03 §3.4）。
  * 回 macOS 后如果仍显示无 Metal：检查系统是否真实识别为 0x67df，并确认已删掉
    EFI 中显卡节点（本机为 PciRoot(0x0)/Pci(0x3,0x0)/Pci(0x0,0x0)）的 device-id 注入。
  * 如果开机黑屏/点不亮：把显示器接到核显或另一张卡进 Windows 安全模式，确认
    EXPECT_STOCK 哈希正确后运行 Restore-STOCK-VBIOS.cmd 刷回原版。刷 VBIOS 有风险，
    请务必先做好双份原厂备份，且刷写过程中不要断电、不要运行其他刷写工具。
