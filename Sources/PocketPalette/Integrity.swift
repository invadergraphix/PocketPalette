import Foundation
import CryptoKit

enum Integrity {
    enum Failure: Error { case mismatch }

    // Standalone exports have no manifest. Never ignore an unreadable manifest.
    static func check(_ data: Data, at url: URL) throws {
        let manifest = url.deletingLastPathComponent().appendingPathComponent("SHA256SUMS")
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: manifest.path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue <= 65536 else {
            throw Failure.mismatch
        }
        let lines = try String(contentsOf: manifest, encoding: .utf8).split(whereSeparator: \.isNewline)
        let suffix = "  " + url.lastPathComponent
        let matches = lines.filter { $0.hasSuffix(suffix) }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard matches.count == 1, matches.first.map(String.init) == digest + suffix else {
            throw Failure.mismatch
        }
    }
}
