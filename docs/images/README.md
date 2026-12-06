# 文档图片

| 文件 | 用途 | 怎么重新生成 |
| --- | --- | --- |
| `hero.png` | README 顶部的主图：中文面板 + 英文面板并列 | 见下面 |
| `panel-zh.png` | 中文面板 | `"dist/Battery Limiter.app/Contents/MacOS/BatteryLimiter" --snapshot docs/images/panel-zh.png --language zh` |
| `panel-en.png` | 英文面板 | 同上，把 `--language zh` 换成 `--language en` |

`hero.png` 由两张面板拼成：

```sh
uv run --with pillow python - <<'PY'
from PIL import Image
zh = Image.open('docs/images/panel-zh.png').convert('RGB')
en = Image.open('docs/images/panel-en.png').convert('RGB')
gap = 24
h = max(zh.height, en.height)
out = Image.new('RGB', (zh.width + gap + en.width, h), (33, 33, 33))
out.paste(zh, (0, 0)); out.paste(en, (zh.width + gap, 0))
out.save('docs/images/hero.png')
PY
```

面板截图由 App **自己渲染自己的窗口**（`cacheDisplay(in:to:)`），所以不需要「屏幕录制」
权限，也不受锁屏影响。

快照模式会隐藏「引擎仍指向旧路径」这条提示：它取决于 App 装在哪个目录，而不是 App
本身的行为，留在文档图里会让同一份代码在不同机器上拍出不同的图。实测从 `dist/` 和
`/Applications/` 两处渲染，输出的图片像素完全一致。

## 猫的动图

猫的 12 帧由 `Sources/BatteryLimiterCore/CatRenderer.swift` 用 CoreGraphics 现场画，
没有单独的素材文件。想换造型就改那个文件里的 `drawCat`。

## 工具

```sh
# 单独看各档位动画（开发用）
swift run battery-limiter-preview
```
