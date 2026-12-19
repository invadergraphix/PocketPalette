import Foundation
import CryptoKit

@main
struct IntegrityCheck {
    static func main() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Preset-1.spp")
        let manifest = folder.appendingPathComponent("SHA256SUMS")
        var bytes = Data(repeating: 0, count: 2931)
        try Integrity.check(bytes, at: file)
        let line = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() + "  Preset-1.spp\n"
        try Data(line.utf8).write(to: manifest)
        try Integrity.check(bytes, at: file)
        bytes[5] = 1
        precondition((try? Integrity.check(bytes, at: file)) == nil)
        bytes[5] = 0
        for bad in ["", line + line, line.replacingOccurrences(of: "1.spp", with: "2.spp")] {
            try Data(bad.utf8).write(to: manifest)
            precondition((try? Integrity.check(bytes, at: file)) == nil)
        }
        print("PASS standalone, matching, changed, empty, duplicate, missing entry")
    }
}
