import SwiftUI
import AVFoundation
import Metal
import UniformTypeIdentifiers

private func clock(_ value: Double) -> String {
    let t = max(0, Int(value))
    let prefix = t >= 3600 ? String(format: "%02d:", t / 3600) : ""
    return prefix + String(format: "%02d:%02d", t / 60 % 60, t % 60)
}

private struct Controls: View {
    @ObservedObject var studio: Studio
    @AppStorage("appearance") private var appearance = "浅色"
    @Environment(\.colorScheme) private var scheme
    let chip = MTLCreateSystemDefaultDevice()?.name ?? "Apple Silicon"
    var p: Palette { Palette(scheme) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if let url = Bundle.main.url(forResource: "logo", withExtension: "png"),
                   let logo = NSImage(contentsOf: url) {
                    Image(nsImage: logo).resizable().frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .circular))
                }
                Text("VERO").font(.system(size: 24, weight: .semibold)).padding(.leading, 12)
                Text("视频修复 1.0").font(.system(size: 11)).foregroundColor(p.muted)
                    .padding(.leading, 10).padding(.top, 5)
                Spacer()
            }.frame(height: 50)
            HStack(spacing: 0) {
                ForEach([false, true], id: \.self) { settings in
                    Button { studio.settings = settings } label: {
                        Text(settings ? "设置" : "修复").font(.system(size: 14, weight: .semibold))
                            .foregroundColor(studio.settings == settings ? p.text : p.muted)
                            .frame(width: 74, height: 34)
                            .background(studio.settings == settings ? p.card : .clear,
                                        in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(3).background(p.control, in: RoundedRectangle(cornerRadius: 13)).padding(.top, 4)
            ScrollView {
                if studio.settings { settings } else { repair }
            }.scrollIndicators(.never).padding(.top, 16).padding(.bottom, 8)
            rule.padding(.bottom, 12)
            Button("开始修复并导出") { studio.render(previewOnly: false) }
                .buttonStyle(VButton(selected: true, height: 46, stretch: true))
                .disabled(studio.clip == nil)
            HStack(spacing: 10) {
                Circle().fill(p.green).frame(width: 8, height: 8)
                Text("\(chip) · Core ML · H.264").font(.system(size: 12)).foregroundColor(p.muted)
                Spacer(minLength: 0)
            }.padding(.horizontal, 12).frame(height: 42)
                .background(p.control, in: RoundedRectangle(cornerRadius: 12)).padding(.top, 10)
        }.padding(.horizontal, 16).padding(.vertical, 14).frame(width: 341)
            .background(p.sidebar).disabled(studio.busy)
    }

    private var rule: some View { Rectangle().fill(p.border).frame(height: 1) }

    var level: String {
        switch studio.options.strength {
        case 90...: return "满强度"
        case 58...: return "强力"
        case 30...: return "普通"
        case 1...: return "轻修"
        default: return "关闭"
        }
    }

    var repair: some View {
        VStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Field(title: "修复模型", selection: $studio.options.network, choices: Network.allCases) { $0.label }
                    .help(studio.options.network == .standard ? "Real-ESRGAN x2plus：原生 2× 通用模型" : "Real-ESRGAN general-x4v3：原生 4× 紧凑模型")
                Text(studio.options.network == .standard ? "质量优先 · 通用视频模型" : "速度与显存优先 · 紧凑模型")
                    .font(.system(size: 12)).foregroundColor(p.muted).frame(height: 18)
            }.padding(14).panel(p)
            VStack(spacing: 0) {
                HStack {
                    Text("修复强度").fontWeight(.semibold)
                    Spacer()
                    Text(level).font(.system(size: 12, weight: .semibold)).padding(.vertical, 3).padding(.horizontal, 10)
                        .background(p.hover, in: RoundedRectangle(cornerRadius: 11))
                }
                HStack(spacing: 0) {
                    Track(value: Binding(get: { Double(studio.options.strength) },
                                         set: { studio.options.strength = Int($0.rounded()) }), maximum: 100, energy: true)
                        .accessibilityLabel("修复强度").help("AI 与普通缩放基线的真实混合比例")
                    Text("\(studio.options.strength)%").font(.system(size: 14)).frame(width: 48, alignment: .trailing)
                }.padding(.top, 6)
                rule.padding(.vertical, 12)
                HStack {
                    Text("锐化").fontWeight(.semibold)
                    Spacer()
                    Text(studio.options.sharpen == 0 ? "0 · 关闭" : "\(studio.options.sharpen)").font(.system(size: 12))
                }.padding(.bottom, 5)
                Track(value: Binding(get: { Double(studio.options.sharpen) },
                                     set: { studio.options.sharpen = Int($0.rounded()) }), maximum: 30)
                    .accessibilityLabel("锐化")
            }.padding(14).panel(p)
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Field(title: "输出分辨率", selection: $studio.options.resolution, choices: Resolution.allCases) {
                        $0 == .original ? "保持原分辨率" : $0.label
                    }.frame(width: 156).help(studio.outputLabel)
                    Field(title: "输出格式", selection: $studio.options.container, choices: Container.allCases) {
                        $0.rawValue.uppercased()
                    }.help("MP4 与 MOV 均使用 H.264 视频编码")
                }
                rule
                folder
            }.padding(14).panel(p)
        }
    }

    var settings: some View {
        VStack(spacing: 8) {
            Field(title: "外观主题", selection: $appearance, choices: ["浅色", "深色", "跟随系统"]) { $0 }
                .padding(13).panel(p)
            VStack(alignment: .leading, spacing: 10) {
                Field(title: "视频编码", selection: $studio.options.hardwareOnly, choices: [false, true]) {
                    $0 ? "Apple VideoToolbox H.264" : "自动"
                }
                Text("使用本机的 H.264 视频编码器。").font(.system(size: 12)).foregroundColor(p.muted)
                rule
                folder
            }.padding(13).panel(p)
            VStack(alignment: .leading, spacing: 7) {
                Text("设备信息").fontWeight(.semibold)
                VStack(alignment: .leading, spacing: 9) {
                    let v = ProcessInfo.processInfo.operatingSystemVersion
                    device("系统", "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)")
                    device("处理器", chip)
                    device("显卡", chip + " GPU")
                    device("内存", "\(ProcessInfo.processInfo.physicalMemory >> 30) GB")
                    if let space = try? studio.destination?.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage {
                        device("存储", "可用 " + ByteCountFormatter.string(fromByteCount: space, countStyle: .file))
                    }
                }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.control, in: RoundedRectangle(cornerRadius: 12))
            }.padding(13).panel(p)
        }
    }

    func device(_ name: String, _ value: String) -> some View {
        HStack(spacing: 0) {
            Text(name).foregroundColor(p.muted).frame(width: 52, alignment: .leading)
            Text(value)
        }.font(.system(size: 11))
    }

    var folder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(studio.settings ? "默认保存位置" : "保存位置").fontWeight(.semibold)
            HStack(spacing: 8) {
                Text((studio.folder as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle).help(studio.folder)
                    .padding(.horizontal, 11).frame(maxWidth: .infinity, alignment: .leading).frame(height: 42)
                    .background(p.control, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(p.border))
                Button("选择…") { studio.chooseFolder() }.buttonStyle(VButton(height: 42, width: 82))
            }
        }
    }
}

final class Screen: NSView {
    let before = AVPlayerLayer()
    let after = AVPlayerLayer()
    let crop = CALayer()
    var fraction = 0.5
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(before)
        layer?.addSublayer(after)
        crop.backgroundColor = NSColor.white.cgColor
        after.mask = crop
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        before.frame = bounds
        after.frame = bounds
        crop.frame = CGRect(x: bounds.width * fraction, y: 0, width: bounds.width * (1 - fraction), height: bounds.height)
        CATransaction.commit()
    }
}

private struct Movies: NSViewRepresentable {
    let original: AVPlayer
    let restored: AVPlayer
    let fraction: CGFloat
    let showResult: Bool
    func makeNSView(context: Context) -> Screen {
        let screen = Screen(frame: .zero)
        screen.before.player = original
        screen.after.player = restored
        return screen
    }
    func updateNSView(_ screen: Screen, context: Context) {
        screen.after.isHidden = !showResult
        screen.before.isHidden = fraction == 0
        screen.fraction = fraction
        screen.needsLayout = true
    }
}

private struct Viewer: View {
    @ObservedObject var studio: Studio
    let p: Palette
    let clip: Clip
    @State private var split: CGFloat = 0.5

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let scale = max(w, h) / 960
            ZStack {
                Movies(original: studio.original, restored: studio.restored,
                       fraction: studio.mode == .enhanced ? 0 : split, showResult: studio.comparing)
                    .allowsHitTesting(false)
                if studio.comparing && studio.mode == .split {
                    HStack {
                        badge("原片")
                        Spacer()
                        badge("修复")
                    }.padding(14).frame(maxHeight: .infinity, alignment: .top)
                    ZStack {
                        Rectangle().fill(.white).frame(width: 2 * scale)
                        Text("⋮").font(.system(size: 14)).foregroundColor(.white)
                            .frame(width: max(18, 28 * scale), height: max(34, 52 * scale))
                            .background(Color(rgb: 0x111315).opacity(0.87), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(0.67)))
                    }.frame(width: 40, height: h).contentShape(Rectangle())
                        .position(x: split * w, y: h / 2)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("viewer"))
                            .onChanged { split = min(1, max(0, $0.location.x / max(1, w))) })
                        .accessibilityLabel("拖动原片与修复分界线")
                } else if studio.mode != .original && !studio.comparing {
                    VStack(spacing: 5) {
                        Text("尚未生成修复预览").font(.system(size: 15, weight: .semibold))
                        Text("选择时间轴位置后点击“预览 2 秒”").font(.system(size: 12)).foregroundColor(p.muted)
                    }.padding(16).frame(maxWidth: 360).panel(p)
                }
            }.coordinateSpace(name: "viewer")
        }.aspectRatio(CGFloat(clip.size.w) / CGFloat(clip.size.h), contentMode: .fit).padding(10)
    }
    func badge(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5)
            .foregroundColor(.white).background(Color(rgb: 0x111315).opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct Workspace: View {
    @ObservedObject var studio: Studio
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    var p: Palette { Palette(scheme) }

    var body: some View {
        HStack(spacing: 0) {
            Controls(studio: studio)
            Rectangle().fill(p.border).frame(width: 1)
            VStack(spacing: 0) {
                header.disabled(studio.busy)
                if studio.clip != nil { comparison.disabled(studio.busy) }
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(p.preview)
                        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(hovering ? p.text : p.previewBorder))
                    if let clip = studio.clip {
                        Viewer(studio: studio, p: p, clip: clip).id(clip.url)
                    } else {
                        Button { studio.choose() } label: {
                            VStack(spacing: 7) {
                                Text("打开一个视频").font(.system(size: 25, weight: .semibold))
                                Text("拖放或点击选择 · MP4 MOV MKV M4V AVI")
                                    .font(.system(size: 14)).foregroundColor(p.muted)
                            }.frame(width: 410, height: 150).panel(p, 20)
                                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                    if let progress = studio.taskState { overlay(progress) }
                }.padding(.top, studio.clip == nil ? 14 : 8)
                if studio.clip != nil {
                    timeline.disabled(studio.busy)
                    if let text = studio.success {
                        HStack {
                            Text(text).lineLimit(2).truncationMode(.middle).foregroundColor(p.successText)
                            Spacer()
                            if let file = studio.exported {
                                Button("播放成片") { NSWorkspace.shared.open(file) }
                                Button("打开文件夹") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                            }
                        }.buttonStyle(VButton()).padding(.horizontal, 14).padding(.vertical, 10)
                            .background(p.success, in: RoundedRectangle(cornerRadius: 12)).padding(.top, 10)
                    }
                }
            }.padding(.top, 16).padding(.horizontal, 18).padding(.bottom, 18)
        }.font(.system(size: 13)).foregroundColor(p.text).background(p.app)
            .frame(minWidth: 1080, minHeight: 620)
            .onDrop(of: [UTType.fileURL], isTargeted: $hovering) { providers in
                guard let item = providers.first, !studio.busy else { return false }
                _ = item.loadObject(ofClass: URL.self) { url, _ in
                    if let url { Task { @MainActor in studio.load(url) } }
                }
                return true
            }
            .alert("VERO 视频修复", isPresented: Binding(get: { studio.notice != nil }, set: { if !$0 { studio.notice = nil } })) {
                Button("好") { studio.notice = nil }
            } message: { Text(studio.notice ?? "") }
    }

    var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(studio.clip?.url.lastPathComponent ?? "视频工作区").lineLimit(1).truncationMode(.tail)
                    .font(.system(size: studio.clip == nil ? 14 : 15, weight: .semibold))
                Group {
                    if let clip = studio.clip {
                        Text("原片 \(clip.size.label) · \(clip.fps.formatted(.number.precision(.fractionLength(0...3)))) fps · \(clock(clip.duration)) · yuv420p")
                    } else { Text("导入后在这里查看原片与修复结果") }
                }.font(.system(size: 12)).foregroundColor(p.muted).lineLimit(1)
            }
            Spacer()
            Button("重新选择") { studio.choose() }
            Button("重置") { studio.reset() }.disabled(studio.clip == nil)
        }.buttonStyle(VButton()).padding(.horizontal, 18).frame(height: studio.clip == nil ? 64 : 60).panel(p, 15)
    }

    var comparison: some View {
        HStack(spacing: 7) {
            ForEach(Comparison.allCases, id: \.self) { mode in
                Button(mode.rawValue) { studio.select(mode) }
                    .buttonStyle(VButton(selected: mode == studio.mode, pointSize: 13))
            }
            Spacer()
            Button("预览 2 秒") { studio.render(previewOnly: true) }.buttonStyle(VButton())
        }.padding(.horizontal, 11).padding(.vertical, 9).panel(p, 14).padding(.top, 10)
    }

    var timeline: some View {
        HStack(spacing: 12) {
            Button(studio.playing ? "Ⅱ" : "▶") { studio.toggle() }.buttonStyle(VButton(height: 40, width: 40))
                .accessibilityLabel("播放或暂停视频").keyboardShortcut(.space, modifiers: [])
            Track(value: Binding(get: { studio.position }, set: { studio.seek($0) }), maximum: max(studio.limit, 0.001))
                .accessibilityLabel("视频位置")
            Text("\(clock(studio.position)) / \(clock(studio.limit))")
                .font(.system(size: 13, design: .monospaced)).foregroundColor(p.muted)
        }.padding(.horizontal, 13).padding(.vertical, 9).panel(p, 14).padding(.top, 10)
    }

    func overlay(_ progress: JobProgress) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(rgb: 0x111315).opacity(0.85))
            VStack(spacing: 16) {
                Text("\(Int(progress.fraction * 100))% · \(studio.workingTitle)").font(.system(size: 18, weight: .semibold)).foregroundColor(.white)
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.33))
                    Capsule().fill(.white).frame(width: geo.size.width * progress.fraction)
                }.frame(height: 8)
                Text(progress.label).font(.system(size: 12)).foregroundColor(.white.opacity(0.85))
                Button("取消", role: .cancel) { studio.stop() }.buttonStyle(VButton(height: 40)).keyboardShortcut(.cancelAction)
            }.frame(width: 420)
        }.padding(10)
    }
}
