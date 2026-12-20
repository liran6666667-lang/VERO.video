import SwiftUI
import AVFoundation

@main
struct StudioTest {
    @MainActor static func main() {
        let app = NSApplication.shared
        _ = app.setActivationPolicy(.accessory)
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let studio = Studio()
        studio.folder = "~/Movies"
        studio.options = Options()
        let host = NSHostingView(rootView: Workspace(studio: studio))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1360, height: 818),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        window.orderBack(nil)
        func snapshot(_ name: String) throws {
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])!.write(to: root.appendingPathComponent(name + ".png"))
        }
        func wait() async throws {
            while studio.busy { try await Task.sleep(nanoseconds: 50_000_000) }
            if let notice = studio.notice { throw Failure(notice) }
            try await Task.sleep(nanoseconds: 300_000_000)
        }
        Task { @MainActor in
            do {
                try await wait()
                try snapshot("empty")
                studio.settings = true
                try await wait()
                try snapshot("settings")
                studio.settings = false
                studio.folder = root.path
                studio.load(root.appendingPathComponent("彩色视频.mp4"))
                try await wait()
                guard studio.clip != nil else { throw Failure("open") }
                studio.options = Options(network: .light, resolution: .hd, container: .mp4)
                studio.seek(0.5)
                try await wait()
                studio.render(previewOnly: true)
                try await wait()
                guard studio.mode == .enhanced, studio.region != nil else { throw Failure("split") }
                studio.select(.split)
                try await wait()
                @MainActor func findScreen(_ node: NSView) -> Screen? {
                    if let screen = node as? Screen { return screen }
                    return node.subviews.compactMap { findScreen($0) }.first
                }
                guard let screen = findScreen(host), screen.after.isReadyForDisplay, screen.before.isReadyForDisplay,
                      !screen.after.isHidden, !screen.before.isHidden, screen.after.videoRect.width > 100,
                      abs(screen.crop.frame.width - screen.bounds.width/2) < 1 else { throw Failure("layers") }
                print("Video layers", screen.before.videoRect, screen.after.videoRect, screen.crop.frame)
                try snapshot("split")
                studio.toggle()
                try await Task.sleep(nanoseconds: 900_000_000)
                print("Playback", studio.position, studio.original.currentTime().seconds, studio.restored.currentTime().seconds)
                guard studio.position > 0.75,
                      abs(studio.original.currentTime().seconds - studio.restored.currentTime().seconds - 0.5) < 0.08
                else { throw Failure("playback") }
                studio.pause()
                let old = studio.result!
                studio.options.network = .standard
                guard studio.result == nil, !FileManager.default.fileExists(atPath: old.path) else { throw Failure("stale preview") }
                studio.render(previewOnly: false)
                try await Task.sleep(nanoseconds: 450_000_000)
                studio.stop()
                try await wait()
                guard studio.exported == nil else { throw Failure("cancel") }
                studio.options.network = .light
                studio.options.resolution = .original
                studio.render(previewOnly: false)
                try await wait()
                guard let file = studio.exported else { throw Failure("export") }
                print("OK", file.lastPathComponent)
                for ext in ["mkv", "avi"] {
                    let media = root.appendingPathComponent("demo." + ext)
                    if !FileManager.default.fileExists(atPath: media.path) { continue }
                    studio.load(media)
                    try await wait()
                    guard studio.clip?.frames == 36 else { throw Failure("remux") }
                    studio.options.hardwareOnly = true
                    studio.render(previewOnly: false)
                    try await wait()
                    guard let output = studio.exported else { throw Failure("remux export") }
                    print("OK", ext, output.lastPathComponent)
                }
                studio.close()
                exit(0)
            } catch {
                print("ERROR", error)
                exit(1)
            }
        }
        app.run()
    }
}
