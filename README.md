# DSH Screenshot · DeepSeek Harness 截图插件

在 [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) 的输入框里直接截图、标注，然后发送。不用先在别的软件里截图、保存，再上传。

[English](#english)

## 功能

- 输入框工具栏多一个剪刀按钮，点一下就开始截图；也可以在任何应用里按全局快捷键。
- 拖动框选区域，或单击直接选中某个窗口。选区边缘清晰，有 8 个手柄，支持放大镜、像素坐标和取色。
- 标注工具：矩形、椭圆、箭头、画笔、马赛克（涂抹或框选）、文字、序号 ①②③。
- 画好的标注可以再选中，然后移动、改颜色和大小，或删除；支持撤销和重做。
- 发送到输入框、复制到剪贴板、保存到“下载”文件夹。

## 功能截图

![截图编辑器](docs/images/editor.png)

*选区、工具栏和标注工具。*

![标注导出效果](docs/images/result.png)

*导出后的图片：文字被打码，带各种标注。*

## 环境要求

- macOS（在 macOS 26 上测试过）
- DeepSeek Harness 桌面版（在 0.2.2-rc.5 上测试过）
- Xcode 命令行工具：编辑器第一次运行时要在本机编译。没有的话，在终端执行 `xcode-select --install` 安装。
- 录屏权限：首次使用时，在 系统设置 › 隐私与安全性 › 录屏与系统录音 中允许 DeepSeek Harness。

## 安装

1. 打开 DeepSeek Harness，进入 **插件**，点 **添加插件**。
2. 填入本仓库地址 `https://github.com/Nu11P0interExcepti0n/dsh-screenshot`。也可以先 clone 到本地，再填本地目录路径。
3. 安装完成后刷新页面（Cmd+R）。输入框工具栏左侧会出现剪刀图标。

第一次点剪刀时，插件会在后台编译截图编辑器，大约需要几秒钟。编译结果缓存在 `~/Library/Caches/dsh-screenshot/`。

> 用本地目录安装时，DeepSeek Harness 会直接链接这个目录，而不是复制一份。所以装好以后不要删除或移动这个目录。

## 使用

### 开始截图

- 点输入框工具栏左侧的剪刀图标。
- 或者按全局快捷键。快捷键在剪刀旁的 ▾ 里设置，可选 ⌥A、⌃⌥A、⇧⌘X、F1，默认不开。截好的图会进最后点过的那个输入框。

### 选区

- 拖动框选，或单击选中鼠标下的窗口。
- 选区可以拖动、调整大小。方向键每次移动 1 像素，按住 Shift 每次 10 像素，按住 ⌥ 调整大小。
- 放大镜显示像素坐标和颜色值。框选前按 C 复制颜色值。
- 在选区外右键，可以重新框选。

### 标注

| 工具 | 快捷键 | 说明 |
|---|---|---|
| 矩形 | R | 按住 Shift 画正方形 |
| 椭圆 | O | 按住 Shift 画圆 |
| 箭头 | A | 按住 Shift 锁定 45° |
| 画笔 | P | 自由画线 |
| 马赛克 | M | 涂抹或框选，三种大小 |
| 文字 | T | 回车确认；双击已有文字可重新编辑 |
| 序号 | N | 点一下放一个序号，删除后自动重排 |

- 数字键 1–6 切换颜色。再按一次当前工具的快捷键，回到选择模式。
- 选择模式下点已画好的标注，可以拖动、改颜色和大小，按 Delete 删除。
- ⌘Z 撤销，⇧⌘Z 重做。颜色、大小和马赛克方式会被记住。

### 完成

| 操作 | 快捷键 |
|---|---|
| 发送到输入框 | 回车，或双击选区 |
| 复制到剪贴板 | ⌘C |
| 保存到“下载”文件夹 | ⌘S |
| 退出 | Esc |

### 截图时是否隐藏窗口

▾ 里可以选截图时隐藏还是保留 DeepSeek Harness 窗口，选择会被记住。按住 Shift 点剪刀，这一次不隐藏。用快捷键截图时窗口不会隐藏。

还没选过时，默认值来自 `cordis.patch.yml` 里的 `hideWindow`（默认 `true`，即隐藏）。

## 已知限制

- 只支持 macOS，截取的是运行 DeepSeek Harness 那台电脑的屏幕。从其他电脑打开网页版时，不会显示剪刀按钮。
- 一次只能在一块屏幕上框选。
- 编辑器 10 分钟没有操作会自动关闭。
- 没有 Xcode 命令行工具时，会退回系统自带的框选截图，不能标注，也不能用快捷键。
- 插件把图片送进输入框，用的是输入框的粘贴流程和页面上的 `data-composer-card` 属性。这两样都不是 DeepSeek Harness 公开承诺的接口，升级 DeepSeek Harness 后可能失效。

## 隐私

截图只在本机处理。只有你点“发送”，图片才会进入输入框；发送消息时，和普通图片附件一样提交给模型。插件只和本机的 DeepSeek Harness 后台通信，不连接任何外部服务器，也不收集任何数据。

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

# 测试抓屏：需要录屏权限，只打印屏幕尺寸和耗时，不保存图片
/tmp/dsh-screenshot-editor --probe
```

修改 `native/` 下的文件后，插件会自动重新编译。

## 许可证

[MIT](LICENSE)

---

<a id="english"></a>

## English

A [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) plugin that takes a screenshot from the composer, lets you annotate it, and adds it to the draft.

**Features:** a scissors button in the composer toolbar, plus an optional global hotkey. Select a region, or click a window to capture it. The editor has rectangle, ellipse, arrow, pen, mosaic (brush or rectangle), text and numbered markers. Placed annotations can be selected again and edited. Undo and redo are supported. Finish with send, copy or save.

**Requirements:** macOS, the DeepSeek Harness desktop app (tested with 0.2.2-rc.5), the Xcode Command Line Tools (`xcode-select --install`), and Screen Recording permission for DeepSeek Harness.

**Install:** in DeepSeek Harness, open **Plugins** › **Add plugin**, enter this repository's URL or a local clone's path, then reload the page. The editor is compiled on first use and cached in `~/Library/Caches/dsh-screenshot/`.

**Limits:** macOS only. One display per selection. The plugin reaches the composer through its paste path and the `data-composer-card` attribute, which DeepSeek Harness does not document as stable API, so a DeepSeek Harness update may break it.

**Privacy:** screenshots stay on your computer until you send the message. The plugin only talks to the local DeepSeek Harness Host and contacts no external server.

License: [MIT](LICENSE)
