# ROM 本地存档（默认不入库）

本目录仅作本机存档，**已被仓库根目录的 `.gitignore` 排除**，不会随 `git push` 发布。
原因：VBIOS 属于板卡厂商固件，公开分发存在版权/合规风险；而且补丁应当基于**你自己卡读出的 dump** 生成，照搬他人 ROM 有风险。

| 文件 | 大小 | SHA-256 | 说明 |
|---|---|---|---|
| `vbios-6FDF-STOCK.rom` | 524,288 B | `756e645c47ac2c19ad1a7bf039ad0b7f5eafe33e2294ed17c5d95869573ef094` | 本卡原始 6FDF dump（回滚用；仅本机存档，公开仓库不含此文件） |
| `vbios-67DF-PATCHED.rom` | 524,288 B | `8800764358ada7a58525764a36611ba17c39ebd052394d28ee833417391b239c` | 由上面 dump 经 `scripts/vbios_patch.py` 改 3 字节得到（仅本机存档，公开仓库不含此文件） |

生成方式：

```bash
python3 ../../scripts/vbios_patch.py vbios-6FDF-STOCK.rom vbios-67DF-PATCHED.rom
```
