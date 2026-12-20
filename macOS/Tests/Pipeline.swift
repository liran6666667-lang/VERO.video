import Foundation

@main
struct Pipeline {
    static func main() {
        do {
            let args = CommandLine.arguments
            let clip = try Clip.inspect(URL(fileURLWithPath: args[2]))
            print(clip.summary, clip.frames, clip.duration)
            if args.count < 4 { return }
            let opts = Options(network: Network(rawValue: args[3])!, resolution: Resolution(rawValue: args[4])!,
                               container: Container(rawValue: args[5])!, strength: Int(args[6])!, sharpen: Int(args[7])!)
            let root = URL(fileURLWithPath: args[1], isDirectory: true)
            let job = VideoJob(clip: clip, options: opts, models: root.appendingPathComponent("Models"),
                               directory: root, previewAt: args.count > 8 ? Double(args[8]) : nil)
            let start = Date()
            let out = try job.run { state in print(state.label) }
            print("OK", out.lastPathComponent, -start.timeIntervalSinceNow)
        } catch { print("ERROR", error.localizedDescription, error); exit(1) }
    }
}
