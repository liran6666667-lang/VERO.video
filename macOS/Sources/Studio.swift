import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

enum Comparison: String, CaseIterable {
    case original = "原片", enhanced = "修复", split = "分割对比"
}

@MainActor
final class Studio: ObservableObject {
    @Published var clip: Clip?
    @Published var options = Options() {
        didSet { if options != oldValue {
            UserDefaults.standard.set(options.network.rawValue, forKey: "network")
            UserDefaults.standard.set(options.container.rawValue, forKey: "container")
            UserDefaults.standard.set(options.hardwareOnly, forKey: "hardware")
            invalidateResult()
        } }
    }
    @Published var folder = UserDefaults.standard.string(forKey: "destination") ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask)[0].path {
        didSet { UserDefaults.standard.set(folder, forKey: "destination") }
    }
    @Published var mode = Comparison.original
    @Published var position = 0.0
    @Published var playing = false
    @Published var taskState: JobProgress?
    @Published var notice: String?
    @Published var result: URL?
    @Published var exported: URL?
    @Published var success: String?
    @Published var workingTitle = "正在修复"
    @Published var settings = false

    let original = AVPlayer()
    let restored = AVPlayer()
    private var resultRange = 0.0...0.0
    private var preview: URL?
    private var worker: Task<URL, Error>?
    private var probe: Task<Clip, Error>?
    private var observer: Any?
    private var seekID = 0
    private var starting = false
    private let temporary = FileManager.default.temporaryDirectory
        .appendingPathComponent("VERO-Video-\(UUID().uuidString)", isDirectory: true)

    var busy: Bool { taskState != nil }
    var limit: Double { clip?.duration ?? 0 }
    var comparing: Bool { mode != .original && result != nil }
    var region: ClosedRange<Double>? { preview == nil ? nil : resultRange }
    var destination: URL? {
        folder.isEmpty ? clip?.url.deletingLastPathComponent() : URL(fileURLWithPath: folder, isDirectory: true)
    }
    var outputLabel: String {
        if let clip { return options.resolution.fit(clip.size).label + "  ·  H.264" }
        return "H.264  ·  保持原帧率"
    }

    init() {
        let defaults = UserDefaults.standard
        options = Options(network: Network(rawValue: defaults.string(forKey: "network") ?? "") ?? .standard,
                          container: Container(rawValue: defaults.string(forKey: "container") ?? "") ?? .mp4,
                          hardwareOnly: defaults.bool(forKey: "hardware"))
        restored.isMuted = true
        original.automaticallyWaitsToMinimizeStalling = false
        restored.automaticallyWaitsToMinimizeStalling = false
        observer = original.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) {
            [weak self] time in
            Task { @MainActor in self?.tick(time.seconds) }
        }
    }

    func choose() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["mp4", "mov", "m4v", "mkv", "avi"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        panel.prompt = "打开视频"
        if panel.runModal() == .OK, let url = panel.url { load(url) }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = destination
        panel.prompt = "保存到这里"
        if panel.runModal() == .OK, let url = panel.url { folder = url.path }
    }

    func load(_ url: URL) {
        guard !busy else { return }
        pause()
        workingTitle = "正在读取视频"
        taskState = JobProgress(fraction: 0, label: "正在检查视频格式与帧率…")
        let cache = temporary
        let task = Task.detached(priority: .userInitiated) { try Clip.open(url, cache: cache) }
        probe = task
        Task {
            defer { taskState = nil; probe = nil }
            do {
                let info = try await task.value
                if task.isCancelled {
                    if info.url != info.mediaURL { try? FileManager.default.removeItem(at: info.mediaURL) }
                    return
                }
                reset()
                clip = info
                original.replaceCurrentItem(with: AVPlayerItem(url: info.mediaURL))
                seek(0)
            } catch { if !task.isCancelled { notice = error.localizedDescription } }
        }
    }

    func reset() {
        invalidateResult()
        original.replaceCurrentItem(with: nil)
        if let clip, clip.mediaURL != clip.url { try? FileManager.default.removeItem(at: clip.mediaURL) }
        clip = nil
        position = 0
    }

    private func removePreview() {
        restored.replaceCurrentItem(with: nil)
        if let preview { try? FileManager.default.removeItem(at: preview) }
        preview = nil
    }

    private func invalidateResult() {
        pause()
        removePreview()
        mode = .original
        original.isMuted = false
        result = nil
        exported = nil
        success = nil
    }

    func stop() {
        worker?.cancel()
        probe?.cancel()
        if busy { taskState = JobProgress(fraction: taskState?.fraction ?? 0, label: "正在取消…") }
    }

    func close() {
        stop()
        reset()
        try? FileManager.default.removeItem(at: temporary)
    }

    func render(previewOnly: Bool) {
        guard let clip, !busy, let destination, let bundle = Bundle.main.resourceURL else { return }
        pause()
        if previewOnly && limit - position < 0.1 {
            notice = "时间轴已到片尾，请先把播放位置向前拖动。"
            return
        }
        let startTime = Date()
        workingTitle = previewOnly ? "正在生成预览" : "正在修复"
        let directory = previewOnly ? temporary : destination
        do {
            if previewOnly { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
            if !FileManager.default.isWritableFile(atPath: directory.path) {
                throw Failure("当前文件夹不可写，请重新选择保存位置。")
            }
        } catch { notice = error.localizedDescription; return }
        let job = VideoJob(clip: clip, options: options, models: bundle.appendingPathComponent("Models"),
                           directory: directory, previewAt: previewOnly ? position : nil)
        let range = clip.section(at: job.previewAt)
        taskState = JobProgress(fraction: 0, label: "正在准备…")
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            try job.run { state in
                DispatchQueue.main.async { [weak self] in
                    if let active = self?.worker, !active.isCancelled { self?.taskState = state }
                }
            }
        }
        worker = task
        Task {
            defer { taskState = nil; worker = nil }
            do {
                let output = try await task.value
                removePreview()
                let start = (range.start - clip.range.start).seconds
                resultRange = start...(start + range.duration.seconds)
                result = output
                if previewOnly {
                    preview = output
                    exported = nil
                    success = String(format: "预览已完成：%.2f 秒，Core ML，H.264，耗时 %.1f 秒。", range.duration.seconds, -startTime.timeIntervalSinceNow)
                } else {
                    exported = output
                    success = String(format: "已导出 %d 帧 · Core ML · H.264 · %.1f 秒", clip.frames, -startTime.timeIntervalSinceNow)
                }
                restored.replaceCurrentItem(with: AVPlayerItem(url: output))
                mode = .enhanced
                seek(start)
            } catch {
                if !task.isCancelled { notice = error.localizedDescription }
            }
        }
    }

    private func tick(_ seconds: Double) {
        guard playing, !starting, seconds.isFinite, let clip else { return }
        let value = seconds - clip.range.start.seconds
        let end = comparing ? resultRange.upperBound : limit
        if value >= end - 0.008 || original.rate == 0 && value >= end - 0.05 {
            pause()
            seek(max(0, end - 1 / clip.fps))
        } else {
            position = max(0, min(limit, value))
            if comparing {
                let local = value - resultRange.lowerBound
                if abs(restored.currentTime().seconds - local) > 0.085 {
                    restored.seek(to: CMTime(seconds: local, preferredTimescale: 60000),
                                  toleranceBefore: .zero, toleranceAfter: .zero)
                }
            }
        }
    }

    func pause() {
        seekID += 1
        original.pause()
        restored.pause()
        playing = false
        starting = false
    }

    func select(_ value: Comparison) {

        mode = value
        seek(comparing && !resultRange.contains(position) ? resultRange.lowerBound : position)
    }

    func seek(_ seconds: Double, play: Bool = false) {
        guard let clip else { return }
        pause()
        position = max(0, min(seconds, max(0, limit - 1 / clip.fps)))
        if comparing && (position < resultRange.lowerBound || position >= resultRange.upperBound) {
            mode = .original
        }
        original.isMuted = mode == .enhanced && result == nil
        let id = seekID
        let stamp = CMTime(seconds: position, preferredTimescale: clip.timescale)
        let local = CMTime(seconds: max(0, position - resultRange.lowerBound), preferredTimescale: clip.timescale)
        let compare = comparing
        starting = play
        let group = DispatchGroup()
        group.enter()
        original.seek(to: stamp + clip.range.start, toleranceBefore: .zero, toleranceAfter: .zero) { _ in group.leave() }
        if compare {
            group.enter()
            restored.seek(to: local, toleranceBefore: .zero, toleranceAfter: .zero) { _ in group.leave() }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self, self.seekID == id, play else { return }
            let host = CMClockGetTime(CMClockGetHostTimeClock()) + CMTime(value: 8, timescale: 100)
            self.original.setRate(1, time: stamp + clip.range.start, atHostTime: host)
            if compare { self.restored.setRate(1, time: local, atHostTime: host) }
            self.starting = false
            self.playing = true
        }
    }

    func toggle() {
        guard !busy, let clip else { return }
        if playing || starting { pause(); return }
        let bounds = comparing ? resultRange : 0...limit
        seek(position >= bounds.upperBound - 1.01 / clip.fps ? bounds.lowerBound : position, play: true)
    }
}
