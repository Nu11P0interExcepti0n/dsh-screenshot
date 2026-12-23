# DSH Screenshot · DeepSeek Harness 截图插件

在 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) 的输入框里直接截图、标注，然后发送。不用先在别的软件里截图、保存，再上传。

[English](#english)

## 功能

- 输入框工具栏多一个剪刀按钮，点一下就开始截图；也可以在任何应用里按全局快捷键。
- 拖动框选区域，或单击直接选中某个窗口。选区边缘清晰，有 8 个手柄，支持放大镜、像素坐标和取色。
- 标注工具：矩形、椭圆、箭头、画笔、打码（涂抹马赛克、框选马赛克、不透明遮挡）、文字、序号 ①②③。
- 画好的标注可以再选中，然后移动、改颜色和大小，或删除；支持撤销和重做。
- 点击命中顺序和绘制顺序一致：不透明遮挡上再画马赛克时，不会误选中被遮住的那一层。
- 添加到输入框、复制到剪贴板、保存到“下载”文件夹；保存后可以直接“在访达中显示”。
- 工具栏和画布支持 VoiceOver；系统开启“增强对比度”时，工具栏和文字标签更清晰。页面控件跟随 DeepSeek Harness 主题。

## 功能截图

![截图编辑器](docs/images/editor.png)

*选区、工具栏和标注工具。鼠标停在按钮上会显示名称和快捷键。*

![标注导出效果](docs/images/result.png)

*导出后的图片：一行文字上从左到右是框选马赛克、涂抹马赛克和不透明遮挡，三种打码效果的区别一目了然。*

## 环境要求

- macOS（在 macOS 26 上测试过）
- DeepSeek Harness 桌面版（在 0.2.2-rc.5 上测试过）
- Xcode 命令行工具：编辑器第一次运行时要在本机编译。没有的话，在终端执行 `xcode-select --install` 安装。
- 录屏权限：首次使用时，在 系统设置 › 隐私与安全性 › 录屏与系统录音 中允许 DeepSeek Harness。

## 安装

1. 打开 DeepSeek Harness，进入 **插件**，点 **添加插件**。
2. 填入本仓库地址 `https://github.com/Nu11P0interExcepti0n/dsh-screenshot`。也可以先 clone 到本地，再填本地目录路径。
3. 安装完成后刷新页面（Cmd+R）。输入框工具栏左侧会出现剪刀图标。

第一次点剪刀时，插件会在后台编译截图编辑器，通常十几秒到半分钟，期间会提示“正在准备截图编辑器”，准备好后自动打开。编译结果缓存在 `~/Library/Caches/dsh-screenshot/`。

> 用本地目录安装时，DeepSeek Harness 会直接链接这个目录，而不是复制一份。所以装好以后不要删除或移动这个目录。

## 使用

### 开始截图

- 点输入框工具栏左侧的剪刀图标。
- 或者按全局快捷键。快捷键在剪刀旁的 ▾ 里设置，可选 ⌥A、⌃⌥A、⇧⌘X、F1，默认不开。截好的图会进最后点过的那个输入框。

### 选区

- 拖动框选，或单击选中鼠标下的窗口。
- 选区可以拖动、调整大小。方向键每次移动 1 像素，按住 Shift 每次 10 像素，按住 ⌥ 调整大小。
- 只用键盘时，方向键移动放大镜指针，回车或空格选中指针下的窗口；指针不在窗口上时选中整块屏幕。进入编辑后，方向键移动选区，按住 ⌥ 调整大小。
- 放大镜显示像素坐标和颜色值。框选前按 C 复制颜色值。
- 右键可以重新框选。已经画了标注时要连按两次右键（2 秒内），第一次只提示，避免误清掉标注。

### 标注

| 工具 | 快捷键 | 说明 |
|---|---|---|
| 矩形 | R | 按住 Shift 画正方形 |
| 椭圆 | O | 按住 Shift 画圆 |
| 箭头 | A | 按住 Shift 锁定 45° |
| 画笔 | P | 自由画线 |
| 打码 | M | 涂抹马赛克、框选马赛克，或不透明遮挡。遮密码、密钥请用不透明遮挡：马赛克有被还原的可能 |
| 文字 | T | 回车或 Esc 确认；双击已有文字可重新编辑，这时 Esc 放弃修改。输入时可用 ⌘C ⌘V ⌘X ⌘A ⌘Z |
| 序号 | N | 点一下放一个序号，删除后自动重排 |

- 文字输入框靠近屏幕边缘时会自动移到可见区域，提交后也在这个位置落字。
- 数字键 1–6 切换颜色。再按一次当前工具的快捷键，回到选择模式。
- 选择模式下点已画好的标注，可以拖动、改颜色和大小，按 Delete 删除。
- ⌘Z 撤销，⇧⌘Z 重做。颜色、大小和打码方式会被记住。
- 鼠标停在工具栏按钮上会显示名称和快捷键。

### 完成

| 操作 | 快捷键 |
|---|---|
| 添加到输入框 | 回车，或双击选区 |
| 复制到剪贴板 | ⌘C |
| 保存到“下载”文件夹 | ⌘S |
| 退出 | Esc |

图片只是放进输入框，消息要你自己点发送才会发出。用全局快捷键截图并添加后，DeepSeek Harness 窗口会自动回到前台。输入框暂时不能加图片时，提示里可以“重新添加”或“复制图片”，图不会丢。

### 截图时是否隐藏窗口

▾ 里可以选截图时隐藏还是保留 DeepSeek Harness 窗口，选择会被记住。按住 Shift 点剪刀，这一次不隐藏。用快捷键截图时窗口不会隐藏。

还没选过时，默认值来自 `cordis.patch.yml` 里的 `hideWindow`（默认 `true`，即隐藏）。

同时开着 Desktop 窗口和浏览器页面时，在任一处改快捷键，另一处会跟着更新，不会来回覆盖。

### 无障碍和主题

- 编辑器工具按钮会向 VoiceOver 朗读名称、快捷键、选中和禁用状态；画布会朗读选区像素尺寸，临时提示会作为公告朗读。
- 工具按钮有键盘焦点环。系统开启“增强对比度”后，工具栏使用更实的底色和更清晰的边框。
- 页面里的按钮、菜单和提示使用 DeepSeek Harness 主题变量，并支持“减少动态效果”“增强对比度”和强制颜色模式。

## 已知限制

- 只支持 macOS，截取的是运行 DeepSeek Harness 那台电脑的屏幕。从其他电脑打开网页版时，不会显示剪刀按钮。
- 一次只能在一块屏幕上框选。
- 编辑器 10 分钟没有操作会自动关闭，页面会提示。一次截图最长 30 分钟，超时自动结束。
- 没有 Xcode 命令行工具时，会退回系统自带的框选截图，不能标注，也不能用快捷键。
- 插件把图片送进输入框，用的是输入框的粘贴流程和页面上的 `data-composer-card` 属性。这两样都不是 DeepSeek Harness 公开承诺的接口，升级 DeepSeek Harness 后可能失效。

## 隐私

截图只在本机处理。只有你点“发送”，图片才会进入输入框；发送消息时，和普通图片附件一样提交给模型。插件只和本机的 DeepSeek Harness 后台通信，不连接任何外部服务器，也不收集任何数据。

## 安全

- **打码不等于安全脱敏。** 马赛克是把屏幕缩小再放大，网格位置可以推算，短文本（密码、token）理论上存在被还原的可能。遮密码、密钥、身份证号这类内容，请用「打码」里的**不透明遮挡**：它画出的是实心色块，不可还原。
- 不透明遮挡总是画在最上层。即使之后又在同一块区域加了马赛克，导出的图里遮挡也不会被马赛克重新露出原文。预览和导出用同一顺序。
- 编译好的编辑器缓存在 `~/Library/Caches/dsh-screenshot/`，目录权限是 `0700`，只有你的账户能读写；缓存的程序只有属于你、且别人改不了时才会复用，否则重新编译。
- 编辑器进程，以及编译它的 `xcode-select`、`xcrun`、`swiftc` 和 `screencapture`、`open`，都不继承 DeepSeek Harness 的环境变量，拿不到 API Key 之类的令牌。
- 截图交给输入框后，后台立即丢掉图片数据，不会在内存里留着等别人再取。
- “在访达中显示”只接受本插件刚保存的文件，而且必须仍是普通文件。
- 编辑器卡死时会自动重启，不会留下盖住整个屏幕的遮罩；编辑器崩溃后，被隐藏的窗口会重新显示出来。
- 保存到「下载」时只创建新文件，不会覆盖已有文件，也不会顺着符号链接写到别处。
- “复制”会把图片放进系统剪贴板；开着剪贴板管理器或“通用剪贴板”时，图片也会被它们记录或同步到其他设备。

## 项目结构

| 路径 | 作用 |
|---|---|
| `client.js` | 输入框里的剪刀按钮、▾ 菜单和提示 |
| `index.js` | 插件后台：截图任务、快捷键、权限 |
| `daemon.js` | 编译截图编辑器并管理常驻进程 |
| `native/*.swift` | 截图编辑器（Swift / AppKit） |
| `cordis.patch.yml` | 插件注册和默认配置 |
| `locale/` | 插件管理页里显示的名称和说明 |

### 开发

```sh
# 编译编辑器
xcrun swiftc -O -swift-version 5 -o /tmp/dsh-screenshot-editor native/*.swift

# 离线自测：不弹界面，生成 overlay.png 和 export.png 并检查标注逻辑
mkdir -p /tmp/selftest && /tmp/dsh-screenshot-editor --selftest /tmp/selftest

# 生成 README 配图（英文界面）：overlay.png 作 editor.png，export.png 作 result.png
mkdir -p /tmp/selftest-en && /tmp/dsh-screenshot-editor --selftest /tmp/selftest-en --lang en

# 测试抓屏：需要录屏权限，只打印屏幕尺寸和耗时，不保存图片
/tmp/dsh-screenshot-editor --probe
```

修改 `native/` 下的文件后，插件会自动重新编译。

## 更新记录

### 1.2.2

- 修复：系统框选截图命令启动失败又没有错误输出时，显示失败原因，不再误报为“已取消”。
- 修复：不透明遮挡与之后添加的马赛克重叠时，点击和指针命中遵循最终绘制顺序，不会选中被遮住的一层。
- 修复：文字标注靠近屏幕边缘时，输入框和提交后的文字都保持在可见区域。
- 可靠性：显示器缓存同时核对显示器身份，避免数量相同但换过屏幕后仍用旧列表；屏幕抓取 20 秒没有回应就结束并恢复窗口，不再等待 30 分钟总超时。
- 无障碍：工具按钮提供选中/禁用状态和焦点环，画布朗读选区尺寸，临时提示通过 VoiceOver 公告；选窗口和整屏可只用键盘完成；支持系统“增强对比度”。
- 页面：修复插件重载后快捷键轮询失效、旧轮询可能串入新会话的问题；打开系统设置或“在访达中显示”失败时会显示原因；截图进行中不能重复点击；补充高对比度和强制颜色样式。

### 1.2.1

- 修复：启用插件时，DeepSeek Harness 桌面端更新会报 “desktop update: task inspection timed out”。快捷键和截图结果的长轮询从每次最长 25 秒缩短为 5 秒，低于桌面端安装更新前等待请求结束的 10 秒上限。

### 1.2.0

- 安全：不透明遮挡始终画在马赛克之上；编译和系统工具不再继承环境变量；图片交付后立即从内存丢弃；截图有 30 分钟总超时，页面放弃等待时会关掉编辑器。
- 体验：主按钮改为“添加”，和取消按钮之间留出间隔；有标注时右键要按两次才清空；文字输入支持 ⌘C/⌘V 等快捷键，Esc 不再丢掉刚输入的文字；首次编译时有提示；保存后可“在访达中显示”；输入框不能加图时可以复制图片；快捷键截图添加后窗口回到前台；空闲关闭有提示；权限和缺少 Xcode 工具的提示写清楚了下一步；▾ 菜单的快捷键选项有读屏名称；多个页面之间快捷键不再互相覆盖。

## 许可证

[MIT](LICENSE)

---

<a id="english"></a>

## English

A [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) plugin that takes a screenshot from the composer, lets you annotate it, and adds it to the draft.

**Features:** a scissors button in the composer toolbar, plus an optional global hotkey. Select a region, or click a window to capture it. The editor has rectangle, ellipse, arrow, pen, redaction (pixelate with a brush or a box, or a solid cover), text and numbered markers. Use the solid cover for passwords and keys: pixelation can sometimes be reversed. Placed annotations can be selected again and edited. Hit testing follows the final drawing order, so a cover added before a later mosaic stays the clickable top layer. Undo and redo are supported. Finish with Add (into the message you are writing; you still send it yourself), copy or save; a saved file can be shown in Finder. With annotations placed, reselecting takes two right-clicks. Text fields near a screen edge move into view, and the text is committed there. For keyboard-only selection, the arrow keys move the magnifier pointer and Return or Space selects the window under it, or the whole display when there is no window. Toolbar buttons and the canvas work with VoiceOver, including selected/disabled states and the selection size; the editor honors Increase Contrast. Page controls use the DeepSeek Harness theme and support reduced motion, increased contrast and forced colors.

**Requirements:** macOS, the DeepSeek Harness desktop app (tested with 0.2.2-rc.5), the Xcode Command Line Tools (`xcode-select --install`), and Screen Recording permission for DeepSeek Harness.

**Install:** in DeepSeek Harness, open **Plugins** › **Add plugin**, enter this repository's URL or a local clone's path, then reload the page. The editor is compiled on first use (usually under half a minute, with a notice while it runs) and cached in `~/Library/Caches/dsh-screenshot/`.

**Limits:** macOS only. One display per selection. The plugin reaches the composer through its paste path and the `data-composer-card` attribute, which DeepSeek Harness does not document as stable API, so a DeepSeek Harness update may break it.

**Privacy:** screenshots stay on your computer until you send the message. The plugin only talks to the local DeepSeek Harness Host and contacts no external server.

**Security:** redaction is not the same as removing content. Pixelation is a downscale-and-upscale, and its grid can be recovered, so short text such as a password or a token may be reversible; use the **solid cover** in the redaction tool for anything secret, because it paints an opaque block. Solid covers are always drawn last, so a mosaic added over one later cannot bring the covered text back. The compiled editor lives in `~/Library/Caches/dsh-screenshot/` with mode `0700` and is only reused when the file belongs to your account and nobody else can write it. Neither the editor nor the compiler and system tools inherit DeepSeek Harness's environment variables. The image is dropped from memory once the composer receives it, and a capture ends after 30 minutes at most. A hung editor is restarted instead of leaving a screen-covering overlay behind, and a crash shows the hidden window again. Saving to Downloads never overwrites or writes through a link, and Show in Finder only accepts a file this plugin just saved. Copy puts the image on the system clipboard, where clipboard managers and Universal Clipboard can see it.

**1.2.2:** fixes error reporting when the system capture helper cannot start, keeps hit testing consistent with covers painted above later mosaics, and keeps edge-placed text visible. Display caching checks identities as well as count, and a screen capture that never answers times out after 20 s instead of 30 minutes. Adds VoiceOver state and announcements, visible focus rings, keyboard-only window/full-screen selection, Increase Contrast support, and themed high-contrast/forced-colors styles. Fixes hotkey polling across plugin reloads, stale poll isolation, repeat clicks during capture, and missing failure feedback for opening settings or Finder.

**1.2.1:** fixes DeepSeek Harness desktop updates failing with "desktop update: task inspection timed out" while the plugin is on. Hotkey and capture-result polls now wait at most 5 s instead of 25 s, below the 10 s Desktop allows open requests to finish before it installs an update.

**1.2.0:** covers stay above mosaics; restricted environment for build tools; the image leaves memory after delivery; a 30-minute capture bound. The editor's main button reads Add, set apart from Cancel; reselecting with annotations takes two right-clicks; ⌘C/⌘V work while typing text and Esc keeps new text; first-use, idle and permission notices say what to do; Show in Finder after saving; Copy image when the composer refuses; a hotkey capture brings the window forward; screen-reader names for hotkey options; open pages no longer fight over the hotkey.

License: [MIT](LICENSE)
