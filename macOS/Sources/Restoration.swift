import Accelerate
import CoreML
import CoreVideo
import Foundation

struct Failure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Network: String, CaseIterable {
    case standard, light
    var label: String { self == .standard ? "VERO 标准" : "VERO 轻量" }
    var factor: Int { self == .standard ? 2 : 4 }
    var side: Int { self == .standard ? 320 : 256 }
    var step: Int { self == .standard ? 224 : 192 }
}

struct Size: Equatable {
    let w, h: Int
    var label: String { "\(w) × \(h)" }
    init(_ w: Int, _ h: Int) { self.w = w; self.h = h }
}

enum Resolution: String, CaseIterable {
    case original, hd = "1080p", qhd = "2k", uhd = "4k"
    var label: String { self == .original ? "原分辨率" : rawValue.uppercased() }
    func fit(_ input: Size) -> Size {
        if self == .original { return input }
        let width = self == .hd ? 1920 : (self == .qhd ? 2560 : 3840)
        let height = width * 9 / 16
        let box = input.w >= input.h ? Size(width, height) : Size(height, width)
        let scale = min(Double(box.w) / Double(input.w), Double(box.h) / Double(input.h))
        func even(_ n: Int) -> Int { max(2, Int((Double(n) * scale / 2).rounded(.toNearestOrEven)) * 2) }
        return Size(even(input.w), even(input.h))
    }
}

enum Container: String, CaseIterable { case mp4, mov }

struct Options: Equatable {
    var network = Network.standard
    var resolution = Resolution.uhd
    var container = Container.mp4
    var strength = 100
    var sharpen = 0
    var hardwareOnly = false
}

// All images at the AVFoundation boundary are 8-bit BGRA, with explicit row strides.
final class Pixels {
    let size: Size
    let stride: Int
    let data: UnsafeMutablePointer<UInt8>
    private let owns: Bool

    init(_ size: Size) throws {
        self.size = size
        stride = size.w * 4
        guard let raw = malloc(stride * size.h) else { throw Failure("内存不足，请尝试更小的输入视频。") }
        data = raw.assumingMemoryBound(to: UInt8.self)
        owns = true
    }

    init(locked buffer: CVPixelBuffer) throws {
        size = Size(CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
        stride = CVPixelBufferGetBytesPerRow(buffer)
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
              let raw = CVPixelBufferGetBaseAddress(buffer) else { throw Failure("无法读取视频帧。") }
        data = raw.assumingMemoryBound(to: UInt8.self)
        owns = false
    }

    deinit { if owns { free(data) } }

    private var buffer: vImage_Buffer {
        vImage_Buffer(data: data, height: vImagePixelCount(size.h), width: vImagePixelCount(size.w), rowBytes: stride)
    }

    func scale(into dest: Pixels) throws {
        if size == dest.size {
            for y in 0..<size.h { memcpy(dest.data + y * dest.stride, data + y * stride, size.w * 4) }
            return
        }
        var src = buffer, dst = dest.buffer
        guard vImageScale_ARGB8888(&src, &dst, nil, vImage_Flags(kvImageHighQualityResampling)) == kvImageNoError
        else { throw Failure("画面缩放失败，请检查可用内存。") }
    }

    func mix(with baseline: Pixels, strength: Int) {
        for y in 0..<size.h {
            let a = data + y * stride, b = baseline.data + y * baseline.stride
            for i in 0..<(size.w * 4) {
                a[i] = UInt8((Int(a[i]) * strength + Int(b[i]) * (100 - strength) + 50) / 100)
            }
        }
    }

    func sharpen(_ amount: Int, using scratch: Pixels) throws {
        try scale(into: scratch)
        let s = scratch.stride
        if size.w < 3 || size.h < 3 { return }
        for y in 1..<(size.h - 1) {
            let src = scratch.data + y * s, dst = data + y * stride
            for i in 4..<(size.w * 4 - 4) {
                let sum = Int(src[i-4]) + Int(src[i+4]) + Int(src[i-s]) + Int(src[i+s])
                let center = Int(src[i])
                dst[i] = UInt8(clamping: center + (center - (sum + 2) / 4) * amount / 100)
            }
        }
    }
}

final class Restorer {
    let network: Network
    private let model: MLModel
    private let tensor: MLMultiArray
    private let provider: MLDictionaryFeatureProvider
    private var canvas: Pixels?
    private var scratch: Pixels?

    init(_ network: Network, models: URL) throws {
        self.network = network
        let config = MLModelConfiguration()
        config.computeUnits = .all
        model = try MLModel(contentsOf: models.appendingPathComponent(network.rawValue + ".mlmodelc"), configuration: config)
        let n = network.side / (network == .standard ? 2 : 1)
        let shape = [1, network == .standard ? 12 : 3, n, n].map { NSNumber(value: $0) }
        tensor = try MLMultiArray(shape: shape, dataType: .float32)
        provider = try MLDictionaryFeatureProvider(dictionary: ["input": tensor])
    }

    // Standard uses the same 2x pixel unshuffle as the Windows frame worker.
    func predict(_ image: Pixels, _ ox: Int, _ oy: Int) throws -> MLMultiArray {
        let packed = network == .standard
        let side = network.side, n = packed ? side/2 : side
        let dst = tensor.dataPointer.assumingMemoryBound(to: Float.self)
        let plane = n * n * (packed ? 4 : 1)
        for y in 0..<side {
            let row = image.data + mirrored(oy + y, image.size.h) * image.stride
            for x in 0..<side {
                let src = row + mirrored(ox + x, image.size.w) * 4
                let block = (y % 2) * 2 + (x % 2)
                let offset = packed ? (block * n + y/2) * n + x/2 : y * n + x
                dst[offset] = Float(src[2]) / 255
                dst[offset + plane] = Float(src[1]) / 255
                dst[offset + 2 * plane] = Float(src[0]) / 255
            }
        }
        let prediction = try model.prediction(from: provider)
        let out = network.side * network.factor
        guard let result = prediction.featureValue(for: "result")?.multiArrayValue,
              result.dataType == .float32, result.shape.map(\.intValue) == [1, 3, out, out],
              result.strides[3].intValue == 1 else { throw Failure("Core ML 返回的画面格式异常。") }
        return result
    }

    private func mirrored(_ coord: Int, _ length: Int) -> Int {
        if coord >= 0 && coord < length { return coord }
        let phase = abs(coord) % (2 * length - 2)
        return min(phase, 2 * length - 2 - phase)
    }

    private struct Span {
        let origin, start, end, overlap: Int
    }

    // Anchor outer tiles at the actual image edge. Feather only in the inner
    // overlap and discard the halo, keeping a full context on both sides.
    private func spans(_ length: Int) -> [Span] {
        let side = network.side, scale = network.factor, step = network.step
        if length <= side { return [Span(origin: 0, start: 0, end: length * scale, overlap: 0)] }
        let count = (length + step - 1) / step
        let halo = (side - step) / 2
        return (0..<count).map { i in
            let origin = min(length - side, max(0, i * step - halo))
            let lo = i == 0 ? 0 : i * step - 8
            let hi = i == count - 1 ? length : min(length, (i + 1) * step + 8)
            return Span(origin: origin, start: lo * scale, end: hi * scale,
                        overlap: i == 0 ? 0 : (min(length, i * step + 8) - lo) * scale)
        }
    }

    func process(_ input: Pixels, into output: Pixels, options: Options,
                 progress: (Double) -> Void = { _ in }) throws {
        let k = network.factor
        let size = Size(input.size.w * k, input.size.h * k)
        if canvas?.size != size { canvas = try Pixels(size) }
        guard let canvas else { throw Failure("无法分配修复画面。") }
        let xs = spans(input.size.w), ys = spans(input.size.h)
        // Blend horizontally in a strip, then vertically into the native-scale frame.
        let strip = try Pixels(Size(size.w, ys.map { $0.end - $0.start }.max()!))
        var done = 0
        for sy in ys {
            for sx in xs {
                try Task.checkCancellation()
                try autoreleasepool {
                    let result = try predict(input, sx.origin, sy.origin)
                    let ptr = result.dataPointer.assumingMemoryBound(to: Float.self)
                    let channel = result.strides[1].intValue, row = result.strides[2].intValue
                    for y in sy.start..<sy.end {
                        let src = ptr + (y - sy.origin * k) * row - sx.origin * k + sx.start
                        let dst = strip.data + (y - sy.start) * strip.stride + sx.start * 4
                        for i in 0..<(sx.end - sx.start) {
                            for c in 0..<3 {
                                let value = src[i + (2-c) * channel]
                                guard value.isFinite else { throw Failure("模型返回无效像素。") }
                                let byte = Int((min(1, max(0, value)) * 255).rounded())
                                let offset = i * 4 + c
                                dst[offset] = i >= sx.overlap ? UInt8(byte) :
                                    Self.blend(Int(dst[offset]), byte, i, sx.overlap)
                            }
                            dst[i * 4 + 3] = 255
                        }
                    }
                }
                done += 1
                progress(Double(done) / Double(xs.count * ys.count))
            }
            for y in sy.start..<sy.end {
                let i = y - sy.start
                let src = strip.data + i * strip.stride, dst = canvas.data + y * canvas.stride
                if i >= sy.overlap { memcpy(dst, src, size.w * 4) }
                else {
                    for x in 0..<(size.w * 4) {
                        dst[x] = Self.blend(Int(dst[x]), Int(src[x]), i, sy.overlap)
                    }
                }
            }
        }
        try Task.checkCancellation()
        try canvas.scale(into: output)
        if options.strength != 100 || options.sharpen > 0 {
            if scratch?.size != output.size { scratch = try Pixels(output.size) }
            guard let scratch else { throw Failure("无法分配临时画面。") }
            if options.strength != 100 {
                try input.scale(into: scratch)
                output.mix(with: scratch, strength: options.strength)
            }
            if options.sharpen > 0 { try output.sharpen(options.sharpen, using: scratch) }
        }
    }

    private static func blend(_ a: Int, _ b: Int, _ i: Int, _ count: Int) -> UInt8 {
        UInt8((a * (count - i) + b * i + count/2) / count)
    }
}
