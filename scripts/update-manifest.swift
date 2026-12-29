// Writes the signed update.json that installed apps check once a day.
// swift scripts/update-manifest.swift <key file> <tag or base URL> <dmg> <version> <build> <out>
import CryptoKit
import Foundation

let a = Array(CommandLine.arguments.dropFirst())
guard a.count == 6 else { fatalError("expected 6 arguments") }
let base = a[1].contains("://") ? a[1] : "https://github.com/parth-kp/winkclaude/releases/download/\(a[1])", dmg = URL(fileURLWithPath: a[2])
let sum = SHA256.hash(data: try Data(contentsOf: dmg)).map { String(format: "%02x", $0) }.joined()
let mac: [String: Any] = ["version": a[3], "build": Int(a[4])!, "url": "\(base)/\(dmg.lastPathComponent)", "sha256": sum]
let payload = try JSONSerialization.data(withJSONObject: ["mac": mac], options: [.sortedKeys, .withoutEscapingSlashes])
let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: String(contentsOfFile: a[0], encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))!)
let out = ["payload": String(decoding: payload, as: UTF8.self), "sig": try key.signature(for: payload).base64EncodedString()]
try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys, .withoutEscapingSlashes]).write(to: URL(fileURLWithPath: a[5]))
print(out["payload"]!)
