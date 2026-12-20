# 模型与依赖版本清单

## 随产品分发的 AI 模型

| 文件 | 来源 | 转换 | 大小 | SHA256 |
| --- | --- | --- | ---: | --- |
| `Dependencies/models/realesrgan-x2plus.onnx` | Real-ESRGAN 官方 `RealESRGAN_x2plus.pth` v0.1.0 | RRDBNet 23 blocks，`pixel_unshuffle(2)` 后 12 通道输入，opset 17，原生 2× 输出 | 67,049,676 | `7ED34BBD25764A1EC1C52F494A3CB5CD836D964C86BA8074EBF8F0719E596E51` |
| `Dependencies/models/realesr-general-x4v3.onnx` | Real-ESRGAN 官方 `realesr-general-x4v3.pth` v0.2.5.0 | SRVGGNetCompact 32 层，3 通道输入，opset 17，原生 4× 输出 | 4,866,396 | `0FFA1FB93EBFEDDA383E31FF9013D40B1ABDFA86CB0E8276E6FEC190CAE39120` |

原 `.pth` SHA256：
`49fafd45f8fd7aa8d31ab2a22d14d91b536c34494a5cfe31eb5d89c2fa266abb`。
Real-ESRGAN 项目和官方 x2plus 权重按 BSD-3-Clause 分发，许可文本位于
`Dependencies/licenses/real-esrgan/LICENSE.txt`。ONNX 是同一权重的格式转换，
不含其他训练数据或旁路模型。

网络轻量模型的官方 `.pth` SHA256：
`8DC7EDB9AC80CCDC30C3A5DCA6616509367F05FBC184AD95B731F05BECE96292`。
它来自 Real-ESRGAN v0.2.5.0，同为 BSD-3-Clause；ONNX 是同一官方权重的格式
转换。它是原生 4×通用紧凑模型，只在用户选择“轻量快速”时使用，不冒充原生
2×模型。

模型不是“动漫二次元专用”权重；首版没有加入 GFPGAN、CodeFormer 等脸部
生成模型，也没有用生成模型补画脸部。

## 推理运行时

| 组件 | 固定版本 | 来源 | 许可 |
| --- | --- | --- | --- |
| ONNX Runtime DirectML | 1.24.4 | Microsoft NuGet / Python wheel | MIT |
| Microsoft.AI.DirectML | 1.15.4 | Microsoft NuGet | Microsoft 分发许可；随附原文 |
| NumPy | 2.5.5 | NumPy 2.5.5 | BSD-3-Clause 及随附第三方许可 |
| Python embeddable | 3.12.10 x64 | python.org | PSF License |

`tools/verify_reference.py` 会在 DirectML 上先做模型探针，要求分析到的节点全部为
`DmlExecutionProvider`，然后与官方 PyTorch 网络生成、随产品附带的
`tests/fixtures/x2plus_reference.npz` 比较。

## 视频工具

| 组件 | 版本与构建 | 许可 |
| --- | --- | --- |
| Gyan.dev FFmpeg Essentials | 9.0.1，`--enable-gpl --enable-version3`，含 libx264、NVENC、AMF、QSV 封装支持 | GPL-3.0-or-later；构建说明和源码链接见 `Dependencies/ffmpeg/README.txt`，完整 GPL 文本见 `Dependencies/ffmpeg/LICENSE.txt` |
| FFprobe | 与 FFmpeg 同一次 9.0.1 构建 | GPL-3.0-or-later |

未随包分发 ffplay。FFmpeg 的对应源码可从 Gyan.dev 该 9.0.1 Essentials 构建页
和 FFmpeg 官方 Git 仓库获得；分发者修改 FFmpeg 后必须按 GPL 提供对应源码。

## .NET 应用依赖

应用固定为 .NET 8 WPF、x64：

- `Microsoft.ML.OnnxRuntime.DirectML 1.24.4`
- `Microsoft.AI.DirectML 1.15.4`
- `System.Drawing.Common 8.0.8`
- `System.Management 8.0.0`
- Windows `Win32_PerfFormattedData_GPUPerformanceCounters_GPUProcessMemory`（显存报告）

这些包和 .NET 运行时的完整第三方声明随自包含发布目录中的
`ThirdPartyNotices` 文件及本仓库 `THIRD_PARTY_NOTICES.md` 保留。
