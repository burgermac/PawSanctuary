// eventcatalog.swift — author and sign the downloadable event file
// (specs/Spec_RemoteEventData.md §8, task 7.2.7). Run from the project root:
//
//   swift scripts/eventcatalog.swift export   events.json [--revision N]
//   swift scripts/eventcatalog.swift validate events.json
//   swift scripts/eventcatalog.swift keygen   <private-key-file>
//   swift scripts/eventcatalog.swift sign     events.json <private-key-file>
//   swift scripts/eventcatalog.swift verify   events.json <public-key>
//
// `export` and `validate` use the app's own code through the test target, so
// they need Xcode and a Simulator and take a few minutes. The booted iPhone
// Simulator is used; set EVENT_CATALOG_DESTINATION to choose another.
//
// The signature is Ed25519 over the exact file bytes, written base64 to
// <file>.sig. Keys are the 32 raw bytes, base64. The private key stays on
// your Mac: never put it in a repository.

import CryptoKit
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func read(_ path: String) -> Data {
    guard let data = FileManager.default.contents(atPath: path) else { fail("cannot read \(path)") }
    return data
}

func decodeBase64(_ text: String, _ what: String) -> Data {
    guard let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else {
        fail("\(what) is not base64")
    }
    return data
}

func absolute(_ path: String) -> String {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL.path
}

func isInsideGitRepository(_ path: String) -> Bool {
    let file = URL(fileURLWithPath: path)
    // The folder as written, where that folder really is, and where the file
    // really is: a link can lead into a repository.
    let folders = [file.deletingLastPathComponent(),
                   file.deletingLastPathComponent().resolvingSymlinksInPath(),
                   file.resolvingSymlinksInPath().deletingLastPathComponent()]
    return folders.contains { start in
        var folder = start
        while folder.path != "/" {
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent(".git").path) { return true }
            folder.deleteLastPathComponent()
        }
        return false
    }
}

/// The booted iPhone Simulator, so a second one is not started; otherwise an
/// available iPhone on the newest iOS.
func defaultDestination() -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = ["simctl", "list", "devices", "available", "--json"]
    let pipe = Pipe()
    process.standardOutput = pipe
    do { try process.run() } catch { fail("could not start simctl: \(error)") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    struct List: Decodable { let devices: [String: [Device]] }
    struct Device: Decodable { let udid: String; let name: String; let state: String }
    guard let list = try? JSONDecoder().decode(List.self, from: data) else { fail("cannot read the Simulator list") }
    let phones = list.devices
        .filter { $0.key.contains("SimRuntime.iOS-") }
        .sorted { $0.key.compare($1.key, options: .numeric) == .orderedDescending }
        .flatMap { $0.value }
        .filter { $0.name.hasPrefix("iPhone") }
    guard let device = phones.first(where: { $0.state == "Booted" }) ?? phones.first else {
        fail("no iPhone Simulator is installed")
    }
    return "platform=iOS Simulator,id=\(device.udid)"
}

/// Runs one entry point in EventCatalogToolTests.
func runTool(test: String, environment: [String: String]) {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    let current = ProcessInfo.processInfo.environment
    let destination = current["EVENT_CATALOG_DESTINATION"] ?? defaultDestination()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = [
        "xcodebuild", "test",
        "-project", root.appendingPathComponent("PawSanctuary.xcodeproj").path,
        "-scheme", "PawSanctuary",
        "-destination", destination,
        // Outside the project folder: a synced folder breaks code signing.
        "-derivedDataPath", NSTemporaryDirectory() + "pawsanctuary-eventcatalog",
        "-only-testing:PawSanctuaryTests/EventCatalogToolTests/\(test)",
    ]
    // xcodebuild passes TEST_RUNNER_X to the tests as X.
    var variables = current
    for (key, value) in environment { variables["TEST_RUNNER_\(key)"] = value }
    process.environment = variables
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do { try process.run() } catch { fail("could not start xcodebuild: \(error)") }
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    // A test that was skipped or never found still exits 0.
    let passed = output.split(separator: "\n").contains { $0.contains(test) && $0.contains("passed (") }
    if process.terminationStatus != 0 || !passed {
        let useful = output.split(separator: "\n").filter {
            $0.contains("EVENT FILE REJECTED") || $0.contains("error:") || $0.contains("** TEST")
        }
        fail(useful.isEmpty ? String(output.suffix(3000)) : useful.joined(separator: "\n"))
    }
}

let usage = "usage: swift scripts/eventcatalog.swift export|validate|keygen|sign|verify <file> [...]  (see the top of the script)"
let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count >= 2 else { fail(usage) }
let command = arguments[0]
let path = absolute(arguments[1])

switch (command, arguments.count) {
case ("export", 2), ("export", 4):
    var revision = "1"
    if arguments.count == 4 {
        guard arguments[2] == "--revision", let number = Int(arguments[3]), number > 0 else { fail(usage) }
        revision = String(number)
    }
    runTool(test: "testScriptExport",
            environment: ["EVENT_CATALOG_EXPORT": path, "EVENT_CATALOG_REVISION": revision])
    print("wrote \(path) (revision \(revision))")

case ("validate", 2):
    let data = read(path)
    runTool(test: "testScriptValidate", environment: ["EVENT_CATALOG_VALIDATE": path])
    print("valid: \(path)")
    let file = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    if let build = file?["minAppBuild"] as? Int, build > 0 {
        print("note: minAppBuild is \(build), so app builds below \(build) ignore this file")
    }

case ("keygen", 2):
    guard !FileManager.default.fileExists(atPath: path) else { fail("\(path) exists; not overwriting a key") }
    guard !isInsideGitRepository(path) else { fail("\(path) is inside a git repository; keep the private key outside one") }
    let key = Curve25519.Signing.PrivateKey()
    let text = Data((key.rawRepresentation.base64EncodedString() + "\n").utf8)
    guard FileManager.default.createFile(atPath: path, contents: text,
                                         attributes: [.posixPermissions: 0o600]) else { fail("cannot write \(path)") }
    print("private key written to \(path) (keep it secret and keep a backup)")
    print("public key (goes into the app): \(key.publicKey.rawRepresentation.base64EncodedString())")

case ("sign", 3):
    let data = read(path)
    let keyPath = absolute(arguments[2])
    guard !isInsideGitRepository(keyPath) else {
        fail("\(keyPath) is inside a git repository; move the private key outside one")
    }
    let raw = decodeBase64(String(decoding: read(keyPath), as: UTF8.self), "private key")
    guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) else { fail("not an Ed25519 private key") }
    guard let signature = try? key.signature(for: data) else { fail("signing failed") }
    do { try Data((signature.base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: path + ".sig")) }
    catch { fail("cannot write \(path).sig: \(error)") }
    print("wrote \(path).sig")

case ("verify", 3):
    let data = read(path)
    let signature = decodeBase64(String(decoding: read(path + ".sig"), as: UTF8.self), "signature")
    let raw = decodeBase64(arguments[2], "public key")
    guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else { fail("not an Ed25519 public key") }
    guard key.isValidSignature(signature, for: data) else { fail("signature does NOT match \(path)") }
    print("signature matches \(path)")

default:
    fail(usage)
}
