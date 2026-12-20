# VERO 视频修复

| 平台 | 下载 | 使用说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 13.3+ | [Mac 安装包 DMG](https://github.com/liran6666667-lang/VERO.video/releases/download/v1.0/VERO-Video-1.0-Mac-Apple-Silicon.dmg) | [Mac 使用说明与源码](macOS/README.md) |
| Windows 10/11 x64 | [Windows 安装包 EXE](https://github.com/liran6666667-lang/VERO.video/releases/download/v1.0/VERO-1.0-x64.exe) | [Windows 源码包](VERO_1.0_Source.zip) |

Mac 版使用 Core ML 在本机运行标准和轻量两套模型，沿用原版操作界面。打开 DMG 后将「VERO 视频修复」拖入「应用程序」。当前为本地签名构建，未经 Apple 公证。

## Windows 版

一款 Windows 本地AI视频修复工具。支持任意输入分辨率，
可把素材输出为 1080P、2K、4K 或保持原分辨率，保持
原帧率输出 H.264 MP4 或 MOV。固定档按画面横竖方向等比适配，不拉伸、不裁切；
不插帧、不上传素材。

软件产品名为 **VERO**，发布者为 **吟年**，版本为 **1.0**。品牌拼写为 VERO，
界面图标来自用户提供的 V 标。

## 交付与运行

- 安装版：`release/VERO_1.0_Setup_x64.exe`
- 便携版：`release/VERO_1.0_Portable_x64.zip`
- GitHub 源码包：`release/VERO_1.0_Source.zip`
- 免压缩运行目录：`dist/VERO-1.0/VERO.exe`

安装版与便携版包含 .NET、FFmpeg/FFprobe、Real-ESRGAN x2plus 与
general-x4v3 紧凑 ONNX、
ONNX Runtime DirectML、DirectML 与 Python 运行时，不需要另装开发环境。
支持 Windows 10/11 x64。AI 档需要支持 DirectX 12 且安装正常驱动的
NVIDIA、AMD 或 Intel 显卡。

## 使用

1. 打开 `VERO 视频修复`，把导出的视频拖进窗口，或点击“打开一个视频”。
2. 修复模型可选“VERO 标准”（默认）或“VERO 轻量”；
   不存在普通缩放导出档。
3. 输出分辨率选择“保持原分辨率 / 1080P / 2K / 4K”；2K 按 2560×1440，
   4K 按 3840×2160，竖屏会按横竖方向交换适配框。
4. 可调修复强度（AI 与普通目标分辨率基线的真实混合）和独立锐化；默认强度 100%、
   锐化 0，不额外加塑料感。
5. 拖动时间轴选位置，点击“预览 2 秒”。预览由正式导出链生成；未生成时
   “修复”区不会拿原片冒充结果。
6. 点击“开始修复并导出”。成功后可直接播放成片或打开文件夹。

“设置”中可切换浅色、深色、跟随系统，选择已通过本机探测的 H.264 编码器、
默认保存位置，并查看系统、处理器、显卡、内存和固定存储信息。AI 自动使用
首个可用的 DirectML 显卡，不提供跨显卡手选。输出永远采用新文件名，不覆盖
原视频；取消或失败会删除临时文件。

## 哪些素材可以开始

分辨率不再设 1080p 或 16:9 门槛。固定档只规定输出适配框，素材仍保持原
宽高比：例如 4:3 输入选择 1080P 输出 1440×1080，9:16 竖屏选择 4K 输出
2160×3840；普通基线仅用于修复强度混合，不提供非 AI 缩放导出档。首版仍只放行
8-bit `yuv420p` 或 `yuvj420p`、
SDR、恒定帧率视频；HDR、可变帧率、旋转元数据、10-bit、4:2:2 等未验证格式
会给出可读原因并停止，不会静默改色、改帧率或丢音轨。超大分辨率受本机内存、
显存和处理时间限制，失败会明确报错。

所选封装兼容的音轨直接复制；其他音轨转 AAC。硬件编码在任务开始前做一帧真实探测。
自动模式可在 AMF、NVENC、Quick Sync 与软件 H.264 之间选择，编码器与 AI
后端分开检测。

## AI 后端与诚实边界

- 默认模型为 Real-ESRGAN 官方 `RealESRGAN_x2plus` 转换的 opset 17 ONNX，
  原生 2×。轻量可选档为官方 `realesr-general-x4v3`，原生 4×；它先完成 4×
  推理，再缩放到用户选择的输出尺寸，界面明确区分，不冒充原生 2×。
- ONNX Runtime 只以 DirectML 作为 AI 主后端。启动时用模型探针检查全部可分析
  节点均落在 `DmlExecutionProvider`；不会静默切到 CPU，也不会静默把 AI 换成
  普通放大。
- 显存不足时依次从 384 降到 320、256、192、128、64 像素核心分块，并用扩大
  上下文加线性重叠融合；仍失败则停止并提示检查显卡与显存。
- `X2plus` 是通用 Real-ESRGAN 模型，不是二次元专用模型。首版没有把 Topaz
  Video AI 当作质量背书，也没有宣称达到同等水准。
- 当前未集成 DPIR/去块、TensorRT/Maxine、HDR 或插帧。

面向 RTX 4060–5080 的模型调研见
[docs/模型调研.md](docs/模型调研.md)；未实机通过前不替换 x2plus。

## 命令行与验收

便携目录内 `tools/cli/vero-cli.exe` 可独立复跑：

```powershell
.\tools\cli\vero-cli.exe detect
.\tools\cli\vero-cli.exe probe .\clip.mp4
.\tools\cli\vero-cli.exe process .\clip.mp4 -o .\clip_VERO_4k.mp4 `
  --mode ai --resolution 4k --strength 100 --sharpen 0 --gpu 0 --encoder auto `
  --report .\ai-report.json
```

输出档使用 `--resolution original|1080p|2k|4k`。短预览使用
`--preview-start 秒 --preview-duration 秒`。源码目录中的完整验收脚本为
`scripts/acceptance.ps1`（打包后位于 `acceptance/acceptance.ps1`），会校验
模型数值、输入、目标尺寸、输出流和音画时长；提供 `-TopazVideo` 时还会抽取
同一时间点的对照帧。

完整样片 AI 档可能很慢。先用默认 1 秒脚本检查链路，确认要跑 1200 帧时再传
`-FullAi`。不要把短预览结果标成 20 秒完整验收。

## 当前真实结果摘要

本机为 Windows 10、AMD RX 580 2048SP、Xeon E3-1231 v3，不是目标
RTX 4060。20 秒合成 1080p60 测试片可经命令行完整跑普通 2× 基线到 4K60，但 RX 580 的 AI 链
单帧实测约 15.8–21.4 秒；所以本机没有伪造 20 秒全片 AI 结果，也不能据此承诺
RTX 4060 能在 600 秒内完成。完整实测、模型一致性和未测项目见
[docs/验收记录.md](docs/验收记录.md)，复跑方法见
[docs/验收方案.md](docs/验收方案.md)。

没有取得用户真实的 20 秒 3D 国漫剪映样片和同段 Topaz 成片，因此本交付不包含
脸、发丝、布料、正常播放闪烁或“相对 Topaz 画质”的主观结论。

## 源码与重新打包

源码为 C#/WPF，处理核心与界面分离：

```text
src/VeroVideo.Core     FFprobe、验证、FFmpeg 流管线、DirectML 子进程控制
src/VeroVideo.App      WPF 界面、预览对比、设置和任务状态
src/VeroVideo.Cli      可复跑命令行样片工具
tools/vero_worker.py   常驻 DirectML 帧推理进程
tests/VeroVideo.SelfTest  分块、混合、锐化、命名与 DirectML 自检
```

安装 .NET 8 SDK 并把第三方运行环境放入 `Dependencies` 后，运行
`scripts/package.ps1` 可重建便携目录、便携 ZIP、GitHub 源码 ZIP 和 NSIS
安装包。模型、FFmpeg 构建、运行库版本及分发许可见
[MODELS.md](MODELS.md) 与 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
