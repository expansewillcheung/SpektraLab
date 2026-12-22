// cull_model_check.swift — Resources/SFace.mlpackage gives the numbers its source does (run by the self-tests, on a Mac).
//
//     cull_model_check Resources/SFace.mlpackage
//
// The picture is drawn here, not a face: what is held is the arithmetic and the order of the channels, against the same
// picture through face_recognition_sface_2021dec.onnx in onnxruntime (2026-12-22). With red and blue changed places the
// source's own cosine is 0.786, so a swap is caught. On the CPU, the one unit every runner has.

import CoreGraphics
import CoreML
import CoreVideo
import Foundation

let reference: [Float] = [
    0.06467, 0.12184, -0.06719, 0.01517, -0.00168, 0.00502, -0.01417, -0.05893, 0.08759, -0.07844, -0.01680, 0.01760,
    0.00644, 0.00019, 0.13489, -0.07875, 0.05705, -0.02514, -0.06144, 0.14662, -0.12153, -0.04841, 0.03574, 0.01116,
    0.07338, 0.15251, 0.04158, 0.16751, -0.07514, 0.01443, 0.03874, 0.04167, -0.02536, -0.04471, 0.01962, -0.09113,
    0.08758, 0.14085, -0.09023, 0.23633, -0.05805, -0.10872, 0.08995, -0.02386, -0.06357, 0.18914, -0.12203, 0.09159,
    0.11379, -0.15039, 0.01763, 0.01359, 0.07713, -0.01200, -0.09612, 0.08445, -0.03738, 0.24412, -0.03564, 0.10005,
    0.00086, -0.01648, -0.06084, -0.09745, 0.07207, 0.15067, -0.05666, 0.02093, 0.07966, -0.04347, 0.08886, -0.18285,
    -0.15261, -0.07050, 0.02905, 0.05010, 0.10017, 0.03800, -0.01158, 0.18420, 0.04267, 0.04909, 0.03688, -0.03410,
    -0.00897, 0.05164, 0.18704, 0.00207, 0.04473, -0.08010, -0.04716, 0.09873, 0.08650, 0.18570, -0.00567, -0.00796,
    -0.15732, 0.00243, 0.08939, 0.09365, 0.01934, -0.08335, 0.14338, -0.10133, 0.07349, -0.02770, -0.00578, 0.08409,
    0.08567, -0.11750, -0.04442, -0.10437, 0.17580, -0.04274, -0.08391, 0.00290, 0.06041, -0.08181, -0.02991, -0.09854,
    -0.05208, -0.05460, 0.03461, 0.02924, 0.10725, -0.10764, 0.01398, 0.02285
]

@main enum CullModelCheck {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { print("cull_model_check MODEL.mlpackage"); exit(2) }
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .cpuOnly
        let model = try MLModel(contentsOf: MLModel.compileModel(at: URL(fileURLWithPath: CommandLine.arguments[1])), configuration: configuration)
        let side = 112
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        for y in 0..<side {
            for x in 0..<side {
                let i = (y * side + x) * 4
                pixels[i] = UInt8((x * 2 + y) % 256); pixels[i + 1] = UInt8((x + y * 2) % 256); pixels[i + 2] = UInt8((x * y / 16) % 256)
            }
        }
        let image = pixels.withUnsafeMutableBytes { p in
            CGContext(data: p.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
        }
        let input = try MLFeatureValue(cgImage: image, pixelsWide: side, pixelsHigh: side, pixelFormatType: kCVPixelFormatType_32BGRA, options: nil)
        let answer = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["face": input]))
        guard let v = answer.featureValue(for: "embedding")?.multiArrayValue, v.count == reference.count else { print("cull_model_check: no embedding of 128"); exit(1) }
        let found = (0..<v.count).map { v[$0].floatValue }
        let cosine = zip(found, reference).reduce(Float(0)) { $0 + $1.0 * $1.1 }
        let length = found.reduce(Float(0)) { $0 + $1 * $1 }.squareRoot()
        print("cull_model_check: cosine \(cosine), length \(length)")
        exit(cosine > 0.995 && abs(length - 1) < 0.01 ? 0 : 1)
    }
}
