X99 黑苹果 · 显卡 VBIOS 刷写（6FDF -> 67DF）
==========================================
位置：金士顿 U 盘 Ventoy 分区 \X99-Windows\FLASH\
生成：2026-12-25

一、这个文件夹里有什么
----------------------
  vbios-67DF-FLASH.rom          要刷入的补丁 ROM（524288 字节）
                                来源 = 你卡自己的双份一致 dump，只改 3 个字节：
                                  0x00021: 43 -> CB  (legacy 校验和)
                                  0x000D5: FD -> 7D  (strap，让卡真实上报 67DF)
                                  0x0025F: 6F -> 67  (PCIR device ID 6FDF -> 67DF)
                                SHA256 = 8800764358ADA7A58525764A36611BA17C39EBD052394D28EE833417391B239C
  vbios-6FDF-STOCK-BACKUP.rom   你卡原始 dump（回滚/救砖用）
                                SHA256 = 756E645C47AC2C19AD1A7BF039AD0B7F5EFAE33E2294ED17C5D95869573EF094
  Flash-VBIOS.cmd               执行刷写（右键 -> 以管理员身份运行）
  Restore-STOCK-VBIOS.cmd       把原版 6FDF 刷回（出问题/以后想回退时用）

二、刷写步骤（Windows 11）
--------------------------
  1. 插着金士顿 U 盘（原 USB 口），进 Windows。
  2. 打开 U 盘 \X99-Windows\FLASH\ 文件夹。
  3. 右键 Flash-VBIOS.cmd -> 以管理员身份运行。
     脚本会自动：
       - 校验目标 ROM 的 SHA256 是否与上面一致（不一致就不刷）
       - 显示适配器信息
       - 先读一遍卡内当前 VBIOS，与 STOCK 备份逐字节比对（不一致就停止）
       - 提示你输入 FLASH 确认后才开始写
       - 解锁 ROM -> 刷写 -> 回读 -> 与目标 ROM 逐字节比对
       - 全部日志写到 \X99-Windows\from-Windows\flash-result\
  4. 屏幕显示 [OK] FLASH SUCCESS 后：
       **点"关机"（完全关机，不要用"重启"）**，等 10 秒再开机。
       （断电重新上电才会让新的 strap 生效，PCI ID 才会变成 67DF）
  5. 开机进 macOS（U 盘 OpenCore 照常引导），回来告诉我结果，
     我来改 config.plist 去掉 device-id 伪装并验证 Metal。

三、如果刷写中途提示失败
------------------------
  * 脚本会停在 [STOP]，**不要关机/断电**。
  * 按提示输入 RESTORE 回车，脚本会立刻把 STOCK 原版刷回去并校验。
  * 或者之后单独运行 Restore-STOCK-VBIOS.cmd 也可以回滚。
  * 把 from-Windows\flash-result\ 整个文件夹带回给我看。

四、刷完后可能遇到的情况
------------------------
  * 刷完断电重启后，Windows 里显卡名字会变成 RX 570，这是预期（卡真身为 Polaris 20）。
  * 回 macOS 后如果还显示 RX 570 但没有 Metal：先告诉我，检查是否需要删掉
    EFI 里 PciRoot(0x0)/Pci(0x3,0x0)/Pci(0x0,0x0) 的 device-id 注入。
  * 如果开机黑屏/点不亮：把显示器接到主板其他口（如有）或另一张卡进 Windows 安全模式，
    运行 Restore-STOCK-VBIOS.cmd 刷回原版。刷 VBIOS 有风险，备份已做双份，但请务必
    刷写过程中不要断电、不要运行其他刷写工具。
