#!/usr/bin/env swift
import Foundation

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/shutter.wav"
let sampleRate = 44_100
let duration = 0.14
let sampleCount = Int(Double(sampleRate) * duration)

var samples = [Int16](repeating: 0, count: sampleCount)

// Deterministic PRNG so generated audio is reproducible across builds
var seed: UInt64 = 0xA1AC_4A1C_2026_0001
func nextNoise() -> Double {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    let unit = Double((seed >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
    return unit * 2.0 - 1.0
}

for i in 0..<sampleCount {
    let t = Double(i) / Double(sampleRate)

    // First curtain click at t = 0.002s
    let env1 = t >= 0.002 ? exp(-(t - 0.002) * 190.0) : 0.0
    let tone1 = sin(2.0 * .pi * 1_850.0 * t) * 0.45 + sin(2.0 * .pi * 3_400.0 * t) * 0.25
    let burst1 = (nextNoise() * 0.55 + tone1) * env1

    // Second curtain click at t = 0.048s
    let env2 = t >= 0.048 ? exp(-(t - 0.048) * 155.0) : 0.0
    let tone2 = sin(2.0 * .pi * 1_420.0 * (t - 0.048)) * 0.50 + sin(2.0 * .pi * 2_760.0 * (t - 0.048)) * 0.20
    let burst2 = (nextNoise() * 0.45 + tone2) * env2

    let combined = max(-0.95, min(0.95, (burst1 * 0.85 + burst2 * 0.72)))
    samples[i] = Int16(combined * Double(Int16.max))
}

let byteRate = UInt32(sampleRate * 2)
let dataSize = UInt32(sampleCount * 2)
let chunkSize = 36 + dataSize

var wav = Data()
func appendASCII(_ s: String) { wav.append(contentsOf: s.utf8) }
func appendU32(_ v: UInt32) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
}
func appendU16(_ v: UInt16) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
}

appendASCII("RIFF")
appendU32(chunkSize)
appendASCII("WAVE")
appendASCII("fmt ")
appendU32(16)          // PCM fmt chunk length
appendU16(1)           // Linear PCM
appendU16(1)           // Mono
appendU32(UInt32(sampleRate))
appendU32(byteRate)
appendU16(2)           // Block align
appendU16(16)          // Bits per sample
appendASCII("data")
appendU32(dataSize)

for s in samples {
    var le = s.littleEndian
    withUnsafeBytes(of: &le) { wav.append(contentsOf: $0) }
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try wav.write(to: outURL, options: .atomic)
