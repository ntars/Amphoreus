# 解包产物全量清点

> 由 `tools/inventory_extract.mjs` 生成，2026-11-29 11:56:01
> 源：`/Users/ntars/Temp/hsr-ui-extract`；机读清单：`docs/EXTRACT_INVENTORY.json`

## 1. 总量

| 判定 | 文件数 | 体积 | 含义 |
|---|---:|---:|---|
| IN_SUBSET | 2335 | 19.3MB | 已在最小子集里（按文件名+字节数对齐） |
| REFERENCED | 559 | 18.2MB | 被 dump/编译产物直接引用 |
| TAROT_NAME | 7380 | 250.5MB | 名字属于塔罗书域，未被直接引用但同域留存 |
| OTHER | 117141 | 73.46GB | 其它模块/整包地图，与本书无关 |
| **合计** | **127415** | **73.74GB** | |

## 2. 前 40 个目录（按体积）

| 目录 | 文件 | 体积 | 子集内 | 引用 | 塔罗名 | 其它 |
|---|---:|---:|---:|---:|---:|---:|
| `exports/convert-all/assets` | 99369 | 66239.8MB | 1560 | 413 | 357 | 97039 |
| `hsr_all_assets.sqlite3` | 1 | 5212MB | 0 | 0 | 0 | 1 |
| `animestudio/out-fullmap/hsr_all.json` | 1 | 3508.6MB | 0 | 0 | 0 | 1 |
| `exports/tarot-ui-all-blocks/assets` | 4350 | 193.9MB | 406 | 49 | 3895 | 0 |
| `animestudio/out-hitmap/hsr_hits.json` | 1 | 138.9MB | 0 | 0 | 0 | 1 |
| `source-dump/block-9497e32c47e859c8911353a82d0eca3e/assets` | 177 | 74.5MB | 7 | 0 | 47 | 123 |
| `source-dump/probe-prefab-json/assets` | 13638 | 16.4MB | 0 | 0 | 1155 | 12483 |
| `source-dump/block-346e1042a7f55e1526f23bb56a4e20a7/assets` | 6398 | 15.5MB | 152 | 65 | 0 | 6181 |
| `animestudio/out-sample/assets` | 64 | 12.7MB | 12 | 10 | 0 | 42 |
| `animestudio/out-sample2/assets` | 64 | 12.7MB | 12 | 10 | 0 | 42 |
| `fonts/RPG_CN.ttf` | 1 | 11.6MB | 1 | 0 | 0 | 0 |
| `source-dump/tarot-source/assets` | 93 | 10.8MB | 27 | 0 | 66 | 0 |
| `source-dump/block-5fa305fde9c53665a4caceadb445129d/assets` | 145 | 9.9MB | 49 | 0 | 59 | 37 |
| `source-dump/block-5320cb981bb270df4950407fb5853c71/assets` | 438 | 9MB | 36 | 0 | 25 | 377 |
| `source-dump/block-2cabdd8d8b3e3dbfd368341818e9f273/assets` | 85 | 9MB | 0 | 3 | 81 | 1 |
| `source-dump/block-155723e1b94605486a3c3f599568447f/assets` | 53 | 7.1MB | 0 | 1 | 32 | 20 |
| `source-dump/tarot-main-json/assets` | 353 | 5.8MB | 0 | 0 | 353 | 0 |
| `source-dump/block-4b78db73eb66512cfadfd06432fe2c54/assets` | 663 | 3.8MB | 0 | 0 | 12 | 651 |
| `source-dump/block-1bfedad375bc80397becdb804409dd1b/assets` | 207 | 3MB | 67 | 6 | 85 | 49 |
| `tarot-export-full/038c6854d2620fd3622a4f5469e36ee3.block/assets` | 60 | 3MB | 0 | 0 | 60 | 0 |
| `tarot-out/assets/asbres` | 60 | 3MB | 0 | 0 | 60 | 0 |
| `tarot-export-full/02fc0e6f5fdfad3a4aaf41eee33e0649.block/assets` | 21 | 2.9MB | 0 | 0 | 21 | 0 |
| `tarot-export-full/079e578abbb1400366308a11a9504d2f.block/assets` | 23 | 0.7MB | 0 | 0 | 23 | 0 |
| `tarot-export-full/09cae973350acd1061df72ee6b8e13f1.block/assets` | 1 | 0.5MB | 0 | 0 | 1 | 0 |
| `dump/starpanelpage-probe/assets` | 261 | 0.5MB | 3 | 0 | 258 | 0 |
| `dump/starpanelpage-fulljson/assets` | 265 | 0.3MB | 3 | 0 | 262 | 0 |
| `dump/blk_0_146640.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_141818.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_141379.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_140563.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_139219.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_138928.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_138741.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_138110.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_138009.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_137637.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_137615.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_136528.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_135470.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |
| `dump/blk_0_135323.dec` | 1 | 0.1MB | 0 | 0 | 0 | 1 |

## 3. 引用来源分布

- clip 源：481
- textureContainer：72
- spine 图集：6

## 4. textureContainer 解析率

dump 树里出现 97 个唯一 `source.textureContainer`：

| 状态 | 数量 | 含义 |
|---|---:|---|
| in-extract | 53 | 原始路径在解包里存在，镜像后 1:1 可复原 |
| renamed | 1 | 同名字节以别的容器路径存在（导出时改了目录） |
| absent | 43 | 解包内全盘无此文件——像素只活在 `app/assets/sprites/<Name>.png` |

解包内无源的容器（删解包不影响渲染，因为导出 PNG 已在子集 `textures/` 中）：

- `assets/asbres/ui/tarotbook/_autogen/tarotbookbookletpage.spriteatlas`
- `assets/asbres/ui/ui_texture/noise/ui_noise_57.tga`
- `assets/asbres/spriteoutput/tabicon/activity/tarotbookicon.png`
- `assets/asbres/ui/ui_texture/frame/ui_whitebg.png`
- `assets/asbres/ui/ui_texture/special/ui_scanline.png`
- `assets/asbres/ui/ui_texture/glow/ui_hintlightline_01.png`
- `assets/asbres/spriteoutput/ui/decopattens/patterndot2px48.png`
- `assets/asbres/ui/tarotbook/_autogen/tarotbookrealmainpage.spriteatlas`
- `assets/asbres/ui/ui_texture/frame/outlineglow_02.png`
- `assets/asbres/ui/ui_texture/noise/ui_noise_70_lines.png`
- `assets/asbres/spriteoutput/ui/decopattens/patterncrossline2px84.png`
- `assets/asbres/spriteoutput/ui/mask_texture/comcircle30.png`
- `assets/asbres/spriteoutput/ui/decopattens/pattencomline1px.png`
- `assets/asbres/spriteoutput/tabicon/common/commontabicon.png`
- `assets/asbres/spriteoutput/tabicon/common/commonreward2.png`
- `assets/asbres/ui/tarotbook/_autogen/tarotbookmainentrancepage.spriteatlas`
- `assets/asbres/spriteoutput/ui/rogue/dlc/roguemagic/roguemagicmainpagecustomentryselectoutline.png`
- `assets/asbres/spriteoutput/ui/decopattens/commonbgpatterncross.png`
- `assets/asbres/ui/ui_texture/noise/ui_noise_10_withmask.tga.png`
- `assets/asbres/spriteoutput/avatardrawcard/8007.png`
- `assets/asbres/spriteoutput/avatardrawcard/8008.png`
- `assets/asbres/spriteoutput/ui/nature/iconattribute/iconattributeice.png`
- `assets/asbres/spriteoutput/professioniconmiddle/iconprofessionmagemiddle.png`
- `assets/asbres/spriteoutput/ui/mask_texture/comcircle36r.png`
- `assets/asbres/spriteoutput/ui/mask_texture/comcircle22.png`
- `assets/asbres/ui/ui_texture/frame/circleglow_06_sliced.png`
- `assets/asbres/ui/tarotbook/_autogen/tarotbookquestrewardpage.spriteatlas`
- `assets/asbres/ui/ui_texture/glow/ui_star_05.png`
- `assets/asbres/spriteoutput/ui/maze/cursor/curcorcircle.png`
- `assets/asbres/spriteoutput/ui/maze/cursor/curcorarrow.png`
- `assets/asbres/spriteoutput/ui/maze/cursor/curcorchange.png`
- `assets/asbres/spriteoutput/ui/maze/cursor/curcordot.png`
- `assets/asbres/spriteoutput/ui/quest/drinkmaker/effect/dmcircleglow.png`
- `assets/asbres/spriteoutput/ui/quest/drinkmaker/effect/dmcircleoutglow.png`
- `assets/asbres/ui/tarotbook/_autogen/tarotbookmimitalkpage.spriteatlas`
- `assets/asbres/spriteoutput/ui/decopattens/linedot5pxh.png`
- `assets/asbres/ui/ui_texture/glow/ui_glow_06.png`
- `assets/asbres/ui/ui_texture/frame/circleglow_01.png`
- `assets/asbres/ui/ui_texture/glow/ui_glow_05.png`
- `assets/asbres/spriteoutput/ui/decopattens/warningpattern26h.png`
- `assets/asbres/spriteoutput/ui/decopattens/pattencharrot.png`
- `assets/asbres/spriteoutput/ui/maze/warningprogresshint.png`
- `assets/asbres/spriteoutput/ui/decopattens/dotlinegridpattern.png`
- clip 源：481
- textureContainer：72
- spine 图集：6
