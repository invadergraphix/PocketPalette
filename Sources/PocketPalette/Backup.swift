import Foundation
import CryptoKit
import PadMIDI

enum Backup {
    static let size = 2931
    static func snapshot(_ p: Int) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: size)
        guard pad_snapshot(Int32(p), &bytes, Int32(size)) == size else {
            throw Failure.read
        }
        return bytes
    }

    enum Failure: Error { case read, invalid, verify, partial, uncertain, changed }
    static func valid(_ bytes: [UInt8]) -> Bool {
        bytes.count == size && pad_valid(bytes, Int32(size)) == 1
    }

    static func archive(_ presets: [[UInt8]], in folder: URL) throws {
        guard presets.count == 4 else { throw Failure.read }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        var hashes = ""
        for (i, bytes) in presets.enumerated() {
            let name = "Preset-\(i+1).spp"
            let url = folder.appendingPathComponent(name)
            let data = Data(bytes)
            guard data.count == size else { throw Failure.read }
            try data.write(to: url, options: .withoutOverwriting)
            guard try Data(contentsOf: url) == data else { throw Failure.verify }
            hashes += SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() + "  \(name)\n"
        }
        try hashes.write(to: folder.appendingPathComponent("SHA256SUMS"), atomically: true, encoding: .utf8)
    }

    static func persist(_ archived: [[UInt8]]) throws {
        guard try (0..<4).map(snapshot) == archived else { throw Failure.changed }
        guard pad_persist() == 0 else { throw Failure.uncertain }
        guard (try? (0..<4).map(snapshot)) == archived else { throw Failure.uncertain }
    }
}
