import AVFoundation
import Foundation
import VideoToolbox

struct Clip {
    let url: URL
    let mediaURL: URL
    let size: Size
    let frames: Int
    let range: CMTimeRange
    let timescale: CMTimeScale
    let audioCount: Int
    var duration: Double { range.duration.seconds }
    var fps: Double { Double(frames) / duration }
    var summary: String {
        "\(size.label)   ·   \(String(format: "%.2f", fps)) fps   ·   \(audioCount) 条音轨"
    }

    static func open(_ url: URL, cache: URL) throws -> Clip {
        guard url.isFileURL else { throw Failure("请打开本地视频。") }
        guard ["mkv", "avi"].contains(url.pathExtension.lowercased()) else { return try inspect(url) }
        let fm = FileManager.default
        try fm.createDirectory(at: cache, withIntermediateDirectories: true)
        let temp = cache.appendingPathComponent(UUID().uuidString + ".mov")
        do {
            guard let ffmpeg = Bundle.main.url(forAuxiliaryExecutable: "ffmpeg") else { throw Failure("找不到格式转换工具。") }
            let process = Process()
            process.executableURL = ffmpeg
            process.arguments = ["-nostdin", "-v", "error", "-protocol_whitelist", "file", "-i", url.path,
                                 "-map", "0:v:0", "-map", "0:a?", "-c:v", "copy", "-c:a", "pcm_s16le", temp.path]
            process.standardError = FileHandle.nullDevice
            try process.run()
            while process.isRunning {
                if Task.isCancelled { process.terminate(); process.waitUntilExit(); throw CancellationError() }
                Thread.sleep(forTimeInterval: 0.05)
            }
            guard process.terminationStatus == 0 else { throw Failure("无法解封装视频，请先转为 H.264 MP4。") }
            return try inspect(temp, original: url)
        } catch {
            try? fm.removeItem(at: temp)
            throw error
        }
    }

    static func inspect(_ url: URL, original: URL? = nil) throws -> Clip {
        guard url.isFileURL, ["mp4", "mov", "m4v"].contains(url.pathExtension.lowercased())
        else { throw Failure("请打开本地 MP4、MOV 或 M4V 视频。") }
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = asset.tracks(withMediaType: .video).first, !asset.hasProtectedContent,
              let desc = track.formatDescriptions.first as! CMFormatDescription? else {
            throw Failure("没有找到可读取的视频轨道。请先导出为 H.264 MP4。")
        }
        let dims = CMVideoFormatDescriptionGetDimensions(desc)
        let size = Size(Int(dims.width), Int(dims.height))
        guard size.w >= 2, size.h >= 2, size.w % 2 == 0, size.h % 2 == 0,
              size.w * size.h <= 4096 * 2304 else {
            throw Failure("请选择宽高均为偶数、总像素不超过 4096 × 2304 的视频。")
        }
        guard track.preferredTransform.isIdentity else {
            throw Failure("检测到旋转或变换信息。请先按正确方向导出视频。")
        }
        let display = CMVideoFormatDescriptionGetPresentationDimensions(desc, usePixelAspectRatio: true, useCleanAperture: true)
        guard abs(display.width - CGFloat(size.w)) < 1, abs(display.height - CGFloat(size.h)) < 1 else {
            throw Failure("不支持非方形像素或额外裁切信息，请先导出为方形像素。")
        }
        let ext = CMFormatDescriptionGetExtensions(desc) as NSDictionary? ?? [:]
        let transfer = ext[kCMFormatDescriptionExtension_TransferFunction] as? String ?? ""
        let colors = ext[kCMFormatDescriptionExtension_ColorPrimaries] as? String ?? ""
        guard !track.hasMediaCharacteristic(.containsHDRVideo), !transfer.contains("2084"),
              !transfer.contains("HLG"), !colors.contains("2020") else {
            throw Failure("检测到 HDR 或广色域视频。请先导出为 8 位 SDR。")
        }
        let atoms = ext[kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms] as? [String: Data]
        let codec = CMFormatDescriptionGetMediaSubType(desc)
        let h264 = atoms?["avcC"], hevc = atoms?["hvcC"]
        let isAVC = codec == kCMVideoCodecType_H264 && (h264?.count ?? 0) >= 2 && [66, 77, 88, 100].contains(h264![1])
        let isHEVC = codec == kCMVideoCodecType_HEVC && (hevc?.count ?? 0) >= 19
            && hevc![16] & 3 == 1 && hevc![17] & 7 == 0 && hevc![18] & 7 == 0
        guard isAVC || isHEVC else {
            throw Failure("暂不支持该编码或位深。请选择 8 位 4:2:0 的 H.264 或 HEVC 素材。")
        }
        // Check actual presentation times, including out-of-order B frames, before running AI.
        let reader = try AVAssetReader(asset: asset)
        let packets = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        packets.alwaysCopiesSampleData = false
        guard reader.canAdd(packets) else { throw Failure("无法分析视频轨道。") }
        reader.add(packets)
        guard reader.startReading() else { throw reader.error ?? Failure("读取素材失败。") }
        var stamps = [Double]()
        while let buffer = packets.copyNextSampleBuffer() {
            if stamps.count % 500 == 0 { try Task.checkCancellation() }
            if buffer.numSamples == 0 || buffer.totalSampleSize == 0 { continue }
            let pts = buffer.outputPresentationTimeStamp
            if pts.isNumeric && track.timeRange.containsTime(pts) { stamps.append(pts.seconds) }
        }
        guard reader.status == .completed, !stamps.isEmpty, track.timeRange.duration.seconds > 0
        else { throw reader.error ?? Failure("视频为空或无法解码。") }
        stamps.sort()
        // Container edit lists can round the duration to whole milliseconds.
        var interval = stamps.count == 1 ? track.timeRange.duration.seconds
            : (stamps.last! - stamps.first!) / Double(stamps.count - 1)
        let isAVI = original?.pathExtension.lowercased() == "avi"
        let tolerance = max(1.1 / Double(track.naturalTimeScale), original == nil ? 0.0001 : 0.0012)
        let first = stamps[0]
        let span = track.timeRange.end.seconds - first
        if original != nil && !isAVI { interval = span / Double(stamps.count) }
        let duration = Double(stamps.count) * interval
        guard interval.isFinite, interval > 0,
              abs(duration - span) < max(isAVI ? interval : 0.002, tolerance * 2) else {
            throw Failure("视频帧时长不一致。请先按恒定帧率导出。")
        }
        for (index, pts) in stamps.enumerated() {
            if abs(pts - first - Double(index) * interval) > tolerance || (index > 0 && pts <= stamps[index-1]) {
                throw Failure("检测到可变帧率或不连续的时间戳。请先按恒定帧率导出。")
            }
        }
        return Clip(url: original ?? url, mediaURL: url, size: size, frames: stamps.count, range: CMTimeRange(start: CMTime(seconds: first, preferredTimescale: track.naturalTimeScale),
                        duration: CMTime(seconds: duration, preferredTimescale: track.naturalTimeScale)),
                    timescale: track.naturalTimeScale, audioCount: asset.tracks(withMediaType: .audio).count)
    }

    func section(at seconds: Double?) -> CMTimeRange {
        guard let seconds else { return range }
        let frame = max(0, min(Int((seconds * fps).rounded()), frames - 1))
        let offset = CMTime(seconds: Double(frame) / fps, preferredTimescale: timescale)
        let start = range.start + offset
        let end = min(range.end, start + CMTime(seconds: (fps * 2).rounded() / fps, preferredTimescale: timescale))
        return CMTimeRange(start: start, end: end)
    }
}

private final class AudioPipe {
    let source: AVAssetReaderTrackOutput
    let sink: AVAssetWriterInput
    var finished = false

    init(track: AVAssetTrack, reader: AVAssetReader, writer: AVAssetWriter, preview: Bool) throws {
        guard let format = track.formatDescriptions.first as! CMFormatDescription?,
              let stream = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee else {
            throw Failure("音轨格式不明，已停止以避免丢失声音。")
        }
        let copy = stream.mFormatID == kAudioFormatMPEG4AAC && !preview
        if copy {
            source = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            sink = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: format)
        } else {
            let channels = Int(stream.mChannelsPerFrame)
            guard (1...2).contains(channels) else { throw Failure("多声道音轨请先转为 AAC 或双声道。") }
            source = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
            sink = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: channels,
                AVSampleRateKey: 48000, AVEncoderBitRateKey: 96000 * channels
            ])
        }
        source.alwaysCopiesSampleData = false
        sink.extendedLanguageTag = track.extendedLanguageTag
        guard reader.canAdd(source), writer.canAdd(sink) else { throw Failure("音轨与输出格式不兼容。") }
        reader.add(source)
        writer.add(sink)
    }

    func pump() throws -> Bool {
        if finished || !sink.isReadyForMoreMediaData { return false }
        guard let sample = source.copyNextSampleBuffer() else {
            sink.markAsFinished()
            finished = true
            return true
        }
        guard sink.append(sample) else { throw Failure("音轨写入失败。") }
        return true
    }
}

struct JobProgress {
    let fraction: Double
    let label: String
}

struct VideoJob {
    let clip: Clip
    let options: Options
    let models: URL
    let directory: URL
    var previewAt: Double? = nil

    func run(progress: (JobProgress) -> Void) throws -> URL {
        try Task.checkCancellation()
        let fm = FileManager.default
        let suffix = options.container.rawValue
        let partial = directory.appendingPathComponent(".vero-\(UUID().uuidString).\(suffix)")
        defer { try? fm.removeItem(at: partial) }
        let section = clip.section(at: previewAt)
        let asset = AVURLAsset(url: clip.mediaURL, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = asset.tracks(withMediaType: .video).first else { throw Failure("无法打开原片。") }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = section
        let attrs: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        let video = AVAssetReaderTrackOutput(track: track, outputSettings: attrs)
        video.alwaysCopiesSampleData = false
        guard reader.canAdd(video) else { throw Failure("视频解码器不可用。") }
        reader.add(video)
        let writer = try AVAssetWriter(url: partial, fileType: options.container == .mp4 ? .mp4 : .mov)
        let target = options.resolution.fit(clip.size)
        let rate = max(1_000_000, min(140_000_000, Int(Double(target.w * target.h) * min(clip.fps, 240) * 0.23)))
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: target.w, AVVideoHeightKey: target.h,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: rate, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: clip.fps, AVVideoAllowFrameReorderingKey: false
            ]
        ]
        if options.hardwareOnly {
            settings[AVVideoEncoderSpecificationKey] = [
                kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true
            ]
        }
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw Failure("本机 H.264 编码器不支持目标分辨率。")
        }
        let sink = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        sink.mediaTimeScale = clip.timescale
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: sink, sourcePixelBufferAttributes: attrs)
        guard writer.canAdd(sink) else { throw Failure("无法创建视频编码器。") }
        writer.add(sink)
        let audio = try asset.tracks(withMediaType: .audio).map {
            try AudioPipe(track: $0, reader: reader, writer: writer, preview: previewAt != nil)
        }
        progress(JobProgress(fraction: 0, label: "正在载入 \(options.network.label)…"))
        let restorer = try Restorer(options.network, models: models)
        try Task.checkCancellation()
        guard writer.startWriting() else { throw writer.error ?? Failure("无法写入，请检查保存位置。") }
        defer {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
        }
        writer.startSession(atSourceTime: section.start)
        guard reader.startReading() else { throw reader.error ?? Failure("解码失败。") }
        let expected = max(1, Int((section.duration.seconds * clip.fps).rounded()))
        let start = Date()
        var frame = 0, finished = false
        var lastActivity = Date(), lastUpdate = Date.distantPast
        while !finished || audio.contains(where: { !$0.finished }) {
            try Task.checkCancellation()
            if reader.status == .failed || writer.status == .failed {
                throw reader.error ?? writer.error ?? Failure("导出中断。")
            }
            var advanced = false
            for pipe in audio where !pipe.finished {
                if try pipe.pump() { advanced = true }
            }
            if !finished && sink.isReadyForMoreMediaData {
                advanced = true
                try autoreleasepool {
                    guard let sample = video.copyNextSampleBuffer() else {
                        sink.markAsFinished()
                        finished = true
                        return
                    }
                    let pts = sample.presentationTimeStamp
                    guard section.containsTime(pts) else { return }
                    guard let input = sample.imageBuffer, let pool = adaptor.pixelBufferPool else {
                        throw Failure("视频帧读取失败。")
                    }
                    var candidate: CVPixelBuffer?
                    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &candidate) == kCVReturnSuccess,
                          let out = candidate else { throw Failure("无法创建输出帧，请检查可用内存。") }
                    try render(restorer, input, out) { fraction in
                        if -lastUpdate.timeIntervalSinceNow > 0.15 {
                            lastUpdate = Date()
                            let ratio = min(0.999, (Double(frame) + fraction) / Double(expected))
                            var label = "正在修复第 \(frame + 1) / \(expected) 帧"
                            if frame > 0 {
                                let left = Int(-start.timeIntervalSinceNow * (1 - ratio) / ratio)
                                label += "   ·   预计剩余 \(left / 60) 分 \(left % 60) 秒"
                            }
                            progress(JobProgress(fraction: ratio, label: label))
                        }
                    }
                    // The Matroska demuxer can quantize timestamps to milliseconds.
                    // After CFR validation put them back on the exact frame grid.
                    let stamp = clip.url == clip.mediaURL ? pts :
                        section.start + CMTime(seconds: Double(frame) / clip.fps, preferredTimescale: clip.timescale)
                    guard adaptor.append(out, withPresentationTime: stamp) else {
                        throw writer.error ?? Failure("H.264 编码失败。")
                    }
                    frame += 1
                }
            }
            if advanced { lastActivity = Date() }
            else if -lastActivity.timeIntervalSinceNow > 45 { throw Failure("编码器长时间无响应。") }
            else { Thread.sleep(forTimeInterval: 0.003) }
        }
        guard reader.status == .completed, frame > 0,
              previewAt == nil ? frame == clip.frames : abs(frame - expected) <= 1 else {
            throw reader.error ?? Failure("未读完全部视频帧，已停止导出。")
        }
        try Task.checkCancellation()
        progress(JobProgress(fraction: 0.999, label: "正在保存并检查成片…"))
        writer.endSession(atSourceTime: section.end)
        let completed = DispatchSemaphore(value: 0)
        writer.finishWriting { completed.signal() }
        completed.wait()
        guard writer.status == .completed else { throw writer.error ?? Failure("视频封装失败。") }
        try Task.checkCancellation()
        let result = AVURLAsset(url: partial)
        guard result.tracks(withMediaType: .audio).count == audio.count,
              let outTrack = result.tracks(withMediaType: .video).first,
              abs(outTrack.timeRange.duration.seconds - section.duration.seconds) < max(0.025, 1 / clip.fps),
              outTrack.naturalSize == CGSize(width: target.w, height: target.h)
        else { throw Failure("成片的画面、音轨或时长校验失败。") }
        let base = previewAt == nil ? clip.url.deletingPathExtension().lastPathComponent + "_VERO_" + options.resolution.rawValue
            : "Preview-" + UUID().uuidString
        for i in 1...10000 {
            let final = directory.appendingPathComponent(base + (i == 1 ? "" : "_\(i)") + "." + suffix)
            do { try fm.moveItem(at: partial, to: final); return final }
            catch CocoaError.fileWriteFileExists { continue }
        }
        throw Failure("同名文件过多，请更换保存位置。")
    }

    private func render(_ engine: Restorer, _ input: CVPixelBuffer, _ output: CVPixelBuffer,
                        progress: (Double) -> Void) throws {
        guard CVPixelBufferLockBaseAddress(input, .readOnly) == kCVReturnSuccess else { throw Failure("解码帧不可用。") }
        defer { CVPixelBufferUnlockBaseAddress(input, .readOnly) }
        guard CVPixelBufferLockBaseAddress(output, []) == kCVReturnSuccess else { throw Failure("编码帧不可用。") }
        defer { CVPixelBufferUnlockBaseAddress(output, []) }
        let src = try Pixels(locked: input), dest = try Pixels(locked: output)
        guard src.size == clip.size, dest.size == options.resolution.fit(clip.size) else {
            throw Failure("视频中途改变了分辨率。")
        }
        try engine.process(src, into: dest, options: options, progress: progress)
    }
}
