# Third-party notices

VERO 视频修复的应用源码按根目录 `LICENSE`（MIT）分发。第三方组件和模型保持
各自许可；本文件不改变其条款。

| 组件 | 用途 | 许可/分发说明 |
| --- | --- | --- |
| Real-ESRGAN x2plus | 2× AI 模型 | BSD-3-Clause，原文在 `Dependencies/licenses/real-esrgan/` |
| ONNX Runtime | 推理引擎 | MIT，原文和第三方声明在 `Dependencies/licenses/onnxruntime/` |
| DirectML | Windows GPU 执行后端 | Microsoft 分发许可，原文在 `Dependencies/licenses/directml/` |
| Python 3.12.10 | 常驻 DirectML 帧进程 | PSF License，原文在 `Dependencies/licenses/python/` |
| NumPy 2.5.5 | 帧张量与重叠融合 | BSD-3-Clause 及其第三方许可，全文在 `Dependencies/licenses/numpy/` |
| FFmpeg 9.0.1 Essentials | 解码、缩放、编码、封装 | GPL-3.0-or-later；文本在 `Dependencies/ffmpeg/LICENSE.txt` |
| .NET 8 / WPF | 桌面应用运行时 | MIT 与 Microsoft 运行时分发条款；发布目录随附第三方声明 |
| System.Drawing.Common | 显式“非 AI”基线与强度混合 | MIT |
| Vortice.DXGI | 未用于最终后端的开发期显卡探测尝试 | MIT；最终包不依赖该包 |
| NSIS 3 | 安装包构建工具 | zlib/libpng-style 及例外条款；仅开发期使用 |

FFmpeg 包是启用了 GPL 与 version3 的静态构建。若再分发安装包或便携包，必须
一并保留 GPL 文本、构建来源和对应源码获取方式，不能把 FFmpeg 宣称为 MIT。
本产品调用 FFmpeg 作为独立进程，没有把 FFmpeg 代码链接进自有 C# 源码。

模型权重只在真实用户素材上运行，不上传、不建立账号，也不接入任何云端 API。
