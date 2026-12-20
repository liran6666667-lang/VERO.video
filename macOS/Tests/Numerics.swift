import Foundation

@main
struct Numerics {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        for kind in Network.allCases {
            let engine = try Restorer(kind, models: root.appendingPathComponent("Models"))
            let n = kind.side
            let source = try Pixels(Size(n, n))
            let bytes = try Data(contentsOf: root.appendingPathComponent(kind.rawValue + ".rgb"))
            for i in 0..<(n*n) {
                for c in 0..<3 { source.data[4*i+c] = bytes[3*i+2-c] }
                source.data[4*i+3] = 255
            }
            let expected = try Data(contentsOf: root.appendingPathComponent(kind.rawValue + ".reference"))
            let result = try engine.predict(source, 0, 0)
            let ptr = result.dataPointer.assumingMemoryBound(to: Float.self)
            precondition(result.count * 4 == expected.count)
            var error = 0.0, peak = 0.0
            expected.withUnsafeBytes { raw in
                let reference = raw.bindMemory(to: Float.self)
                for i in 0..<result.count {
                    let diff = Double(abs(reference[i] - ptr[i]))
                    error += diff
                    peak = max(peak, diff)
                }
            }
            let mean = error / Double(result.count)
            print(kind.rawValue, result.shape, "MAE", mean, "max", peak)
            guard mean < 0.005, peak < 0.12 else { throw Failure("模型精度超出限制") }
        }
    }
}
