import Foundation
import CoreML

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let folder = root.appendingPathComponent("Models")
let fm = FileManager.default
try fm.createDirectory(at: folder, withIntermediateDirectories: true)
for model in ["standard", "light"] {
    let source = root.appendingPathComponent(model + ".mlpackage")
    let compiled = try MLModel.compileModel(at: source)
    let target = folder.appendingPathComponent(model + ".mlmodelc")
    if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
    try fm.copyItem(at: compiled, to: target)
    try fm.removeItem(at: compiled)
}
