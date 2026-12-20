# VERO 视频修复 1.0 · Mac

[下载 Apple 芯片版 DMG](https://github.com/liran6666667-lang/VERO.video/releases/download/v1.0/VERO-1.0-Mac.dmg) · [SHA-256 校验文件](VERO-1.0-Mac.dmg.sha256) · [查看全部附件](https://github.com/liran6666667-lang/VERO.video/releases/tag/v1.0)

支持 Apple 芯片 Mac，部署目标为 macOS 13.3 或更高版本。实测环境为 Apple M4、16 GB 内存、macOS 15.7.3。

打开 DMG，把「VERO 视频修复」拖到右侧的「应用程序」文件夹。视频版与 VERO 图片版使用独立的名称和应用标识，可同时安装。本构建采用本地临时签名，未经 Apple Developer ID 签名或公证。若系统拦截，请核对文件来源和 SHA-256，确认可信后按系统提示操作。

### 检查安装包

DMG 约 35.5 MiB。应用内的标准模型约 32.63 MiB，轻量模型约 2.39 MiB，均为完整的 Core ML 模型。安装后无需联网下载权重。终端中可运行以下命令核对安装包，预期 SHA-256 为 `04a54ff75180d471e7afcfa87c1dceb3209ae1202ce66e4400bafd5fdb47c588`。

```bash
shasum -a 256 ~/Downloads/VERO-1.0-Mac.dmg
```

## 使用

1. 点击「打开一个视频」、按 ⌘O 或将文件拖入窗口。支持 MP4、MOV、M4V，以及可无损转封装的部分 MKV 和 AVI。
2. 选择「VERO 标准」或「VERO 轻量」。可拖动粒子条设置修复强度，锐化独立调节。初始强度 100%，锐化 0。
3. 选择保持原分辨率、1080P、2K 或 4K。固定档按横竖方向等比适配，鼠标悬停在输出分辨率上可以查看成片尺寸。
4. 拖动时间轴并点击「预览 2 秒」。接近片尾时使用剩余片段。预览与正式导出走相同的 AI 和视频处理流程。「分割对比」左侧为原片，右侧为修复结果，拖动分界线查看差异。
5. 点击「开始修复并导出」或按 ⌘E。默认保存在用户的「影片」目录，可在「修复」或「设置」更改。导出为 H.264 MP4 或 MOV。同名自动编号，取消时清理未完成的输出。

## 兼容范围

- 适用于偶数宽高、方形像素、8 位 4:2:0 SDR、恒定帧率的 H.264 或 HEVC 视频。总像素上限为 4096 × 2304。HDR、10 位、旋转元数据、变帧率等未经支持的素材请先转为上述格式。
- MKV 和 AVI 在本机先转封装为临时 MOV，保留原视频编码，音轨解码为 PCM，需要额外磁盘空间。含不兼容编码或异常时间戳的文件可能无法打开。
- 输出采用 Rec.709。完整导出直接保留兼容的 AAC 音轨，其他支持的单声道或双声道音轨转 AAC。预览重新编码音频。字幕、章节、附件及额外视频流不会写入成片。
- UI 依据原版 MainWindow.xaml、App.xaml 与 EnergySlider.cs 移植，沿用原版的布局、配色、粒子运动和中文文案。系统标题栏、文件选择器、字体和编码器选项采用 macOS 实现。
- 两个模型在本机运行，无需另装 Python、FFmpeg 或下载模型。Core ML 自动调度计算单元。应用分块推理并融合重叠区域，最后按目标尺寸缩放和混合。高分辨率长片可能需要较长时间和较多统一内存，建议先做短预览。

## 模型和第三方组件

- 标准档为 Real-ESRGAN x2plus，原生 2×。轻量档为 general-x4v3，原生 4×。从与 [原版清单](../MODELS.md) SHA-256 一致的官方权重生成 FP16 Core ML 模型，使用原版源码包中的网络定义和测试数据校验。模型遵循 BSD-3-Clause。
- 使用 AVFoundation、VideoToolbox、Core ML 和 Accelerate。独立的 FFmpeg 8.0.1 仅用于对 MKV、AVI 做本地格式转换，构建禁用网络、GPL 和 nonfree 组件。[FFmpeg 原始源码](https://ffmpeg.org/releases/ffmpeg-8.0.1.tar.xz) 与 [构建选项](Tools/ffmpeg.sh) 也包含在 Mac 源码附件中。授权文本位于应用菜单「开源许可」及应用包 Contents/Resources/Licenses.txt。
- 图标与磁盘映像布局工具沿用同作者 [VERO 图片项目](https://github.com/liran6666667-lang/VERO/tree/main/macOS/Tools) 的 MIT 许可代码，图标内容读取原视频项目的 V 标。

## 从源码构建

在 Apple 芯片 Mac 上安装 Apple 命令行开发工具及 uv。进入仓库根目录，保留原版 VERO_1.0_Source.zip。首次构建需要网络，权重和 FFmpeg 源码均会校验 SHA-256。若使用 Mac 源码附件，可先把附带的 ffmpeg-8.0.1.tar.xz 复制到构建目录中。

```bash
d="$(mktemp -d /private/tmp/vero-video.XXXXXX)"
bash macOS/prepare.sh "$d"
bash macOS/build.sh "$d"
bash macOS/package.sh "$d"
```

构建结果位于 `$d/release/VERO 视频修复.app`，安装包与校验文件位于 `dist/`。构建不会上传文件或发布版本。

## 验证

构建脚本先将两个网络与源码包的参考数据对照，再把完整图块经过 Swift 预处理和 Core ML 推理，与 PyTorch 的输出比对。M4 上标准档平均绝对误差约 0.00111，轻量档约 0.00039，按归一化通道值计算。

如需复跑视频与界面测试，另行准备带 lavfi、libx264 和 AAC 的测试用 FFmpeg 以及 FFprobe，在上述构建完成后运行以下命令。

```bash
bash macOS/Tests/run.sh "$d"
```

已验证双音轨短片、非零起点预览、同步播放、取消清理、同名保护、MKV 和 AVI 导入、竖屏 2K 以及 1080p 到 4K 的 3 帧测试。未进行整部长片、其他 M 系列机型或不同 macOS 版本的测试。
