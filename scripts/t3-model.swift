import AppKit
import ApplicationServices

// The desktop app routes saved threads to t3code://app/#/<environment>/<thread>.
// Drafts and linked machines have different routes. Never guess a thread from recency.
func threadID(_ url: URL, local: String) -> String? {
    guard url.scheme == "t3code", url.host == "app", url.path == "/",
          let route = url.fragment?.components(separatedBy: "?").first else { return nil }
    let parts = route.components(separatedBy: "/")
    guard parts.count == 3, parts[0].isEmpty, parts[1] == local,
          let id = parts[2].removingPercentEncoding,
          id.range(of: #"^[a-zA-Z0-9][a-zA-Z0-9:._-]*$"#, options: .regularExpression) != nil
    else { return nil }
    return id
}

extension AXUIElement {
    func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(self, name as CFString, &value)
        return value
    }

    func element(_ name: String) -> AXUIElement? {
        guard let value = attribute(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}

// Side chats share the main thread's URL. Check the composer title as well.
func focusedThread(_ app: AXUIElement, local: String) -> String? {
    guard let focus = app.element("AXFocusedUIElement"),
          focus.attribute("AXRole") as? String == "AXTextArea",
          let label = (focus.attribute("AXDescription") ?? focus.attribute("AXTitle")) as? String,
          label.hasPrefix("Message ") else { return nil }
    let title = String(label.dropFirst("Message ".count))
    var current: AXUIElement? = focus
    for _ in 0..<40 {
        guard let node = current else { break }
        if node.attribute("AXRole") as? String == "AXWebArea" {
            guard let url = node.attribute("AXURL") as? URL,
                  let window = node.attribute("AXTitle") as? String,
                  window == title || window.hasSuffix(" / " + title) else { return nil }
            return threadID(url, local: local)
        }
        current = node.element("AXParent")
    }
    return nil
}

typealias JSON = [String: Any]
enum Failure: Error { case noComposer, login, protocolError, rejected, focusChanged, pendingPick }

let highest = ["gpt-6.3-astra": 6, "gpt-6.2-sol": 5, "claude-opus-5-6": 4, "gemini-4-neon": 3]

// Caps+M can leave an unsent provider change in the composer. Its model button
// sits beside Attach and includes the effort, e.g. "Claude Opus 5.6, High".
func displayedFavorite(_ app: AXUIElement) -> String? {
    func normalized(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }
    guard let controls = app.element("AXFocusedUIElement")?.element("AXParent")?.element("AXParent"),
          let children = controls.attribute("AXChildren") as? [AXUIElement] else { return nil }
    for button in children where button.attribute("AXRole") as? String == "AXPopUpButton" {
        guard let label = (button.attribute("AXDescription") ?? button.attribute("AXTitle")) as? String,
              let name = label.components(separatedBy: ",").first else { continue }
        if let model = highest.keys.first(where: { normalized($0) == normalized(name) }) { return model }
    }
    return nil
}

// Translate effort across providers, retaining other options only on the same provider.
func selection(from current: JSON, provider: String, model: String) -> JSON {
    let keys = ["codex": "reasoningEffort", "claudeAgent": "effort", "antigravity-proxy": "thought_level"]
    let levels = ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"]
    let previous = current["instanceId"] as? String ?? ""
    let options = (current["options"] as? [JSON] ?? []).compactMap { option -> JSON? in
        if let sourceKey = keys[previous], option["id"] as? String == sourceKey,
           let key = keys[provider], let value = option["value"] as? String,
           let level = levels.firstIndex(of: value), let limit = highest[model] {
            return ["id": key, "value": levels[min(level, limit)]]
        }
        return previous == provider ? option : nil
    }
    return ["instanceId": provider, "model": model, "options": options]
}

// Only the first press needs the CLI. Keep the token private, short-lived and
// scoped to this server run. Never put it in a command line or URL.
struct Runtime: Decodable {
    let port: UInt16
    let pid: Int32
    let startedAt: String

    static func running(in home: URL) throws -> Runtime {
        let data = try Data(contentsOf: home.appendingPathComponent("userdata/server-runtime.json"))
        let server = try JSONDecoder().decode(Runtime.self, from: data)
        guard server.pid > 0, kill(server.pid, 0) == 0 else { throw Failure.login }
        return server
    }
}

struct Login: Codable {
    let token: String
    let startedAt: String
    let port: UInt16
    let expires: Date

    static func load(home: URL, server: Runtime, cache: URL) throws -> Login {
        // F starts authentication while the model key is still on its way.
        // Share the result even if the second key arrives before login finishes.
        let lock = open(cache.appendingPathExtension("lock").path, O_CREAT | O_RDWR | O_EXLOCK, 0o600)
        guard lock >= 0 else { throw Failure.login }
        defer { close(lock) }
        if let data = try? Data(contentsOf: cache),
           let saved = try? JSONDecoder().decode(Login.self, from: data),
           saved.port == server.port, saved.startedAt == server.startedAt, saved.expires > Date() {
            return saved
        }

        let process = Process()
        process.executableURL = home.appendingPathComponent("bin/t3")
        process.arguments = ["auth", "session", "issue", "--base-dir", home.path,
                             "--scope", "orchestration:read", "--scope", "orchestration:operate",
                             "--label", "Karabiner model shortcuts", "--ttl", "15m", "--token-only"]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let token = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0, !token.isEmpty else { throw Failure.login }
        let login = Login(token: token, startedAt: server.startedAt, port: server.port,
                          expires: Date().addingTimeInterval(890))
        try JSONEncoder().encode(login).write(to: cache, options: .atomic)
        return login
    }
}

// Use the same two orchestration RPCs as the desktop client, over loopback only.
func rpc(_ socket: URLSessionWebSocketTask, _ name: String, _ payload: JSON) async throws -> JSON {
    let id = UUID().uuidString
    let request: JSON = ["_tag": "Request", "id": id, "tag": "orchestration." + name,
                         "headers": [], "payload": payload]
    let data = try JSONSerialization.data(withJSONObject: request)
    try await socket.send(.string(String(decoding: data, as: UTF8.self)))
    guard case let .string(text) = try await socket.receive(),
          let message = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? JSON,
          message["requestId"] as? String == id, let exit = message["exit"] as? JSON
    else { throw Failure.protocolError }
    guard exit["_tag"] as? String == "Success", let value = exit["value"] as? JSON
    else { throw Failure.rejected }
    return value
}

@MainActor
func pick(home: URL, cache: URL, thread: String, provider: String, model: String,
          verifyComposer: (String) async throws -> Void) async throws {
    // Serialize only after capturing the target. Recheck it before committing.
    let lock = open(cache.deletingLastPathComponent().appendingPathComponent("lock").path,
                    O_CREAT | O_RDWR | O_EXLOCK, 0o600)
    guard lock >= 0 else { throw Failure.login }
    defer { close(lock) }
    let server = try Runtime.running(in: home)
    let login = try Login.load(home: home, server: server, cache: cache)
    let url = URL(string: "ws://127.0.0.1:\(server.port)/ws?orchestrationProtocol=2")!
    var request = URLRequest(url: url, timeoutInterval: 3)
    request.setValue("Bearer " + login.token, forHTTPHeaderField: "Authorization")
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    let session = URLSession(configuration: config)
    let socket = session.webSocketTask(with: request)
    socket.resume()
    defer {
        socket.cancel(with: .normalClosure, reason: nil)
        session.invalidateAndCancel()
    }

    // No transcript or other record slices. Read fresh effort after J/K.
    let projection: JSON
    do {
        projection = try await rpc(socket, "getThreadProjection", ["threadId": thread, "fields": []])
    } catch {
        if (socket.response as? HTTPURLResponse)?.statusCode == 401 {
            try? FileManager.default.removeItem(at: cache)
        }
        throw error
    }
    guard let record = projection["thread"] as? JSON, record["id"] as? String == thread,
          let instance = record["providerInstanceId"] as? String,
          let current = record["modelSelection"] as? JSON,
          let saved = current["model"] as? String else { throw Failure.protocolError }
    try await verifyComposer(saved)
    if current["instanceId"] as? String == provider && saved == model { return }
    let command = instance == provider ? "thread.model-selection.set" : "provider.switch"
    _ = try await rpc(socket, "dispatchCommand", [
        "commandId": UUID().uuidString, "threadId": thread, "type": command,
        "modelSelection": selection(from: current, provider: provider, model: model),
    ])
}

@MainActor
func run() async throws {
    umask(0o077)
    alarm(6)
    let cache = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        .appendingPathComponent("session.json")
    let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".t3")
    if CommandLine.arguments.dropFirst().elementsEqual(["--prepare"]) {
        _ = try Login.load(home: home, server: Runtime.running(in: home), cache: cache)
        return
    }
    guard CommandLine.arguments.count == 3, AXIsProcessTrusted(),
          let front = NSWorkspace.shared.frontmostApplication,
          front.bundleIdentifier == "com.adamhalama.t3code.fork" else { throw Failure.noComposer }
    let local = try String(contentsOf: home.appendingPathComponent("userdata/environment-id"), encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    let app = AXUIElementCreateApplication(front.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.3)
    let manual = "AXManualAccessibility" as CFString
    let enabledHere = app.attribute("AXManualAccessibility") as? Bool != true
        && AXUIElementSetAttributeValue(app, manual, kCFBooleanTrue) == .success
    defer {
        if enabledHere { AXUIElementSetAttributeValue(app, manual, kCFBooleanFalse) }
    }
    for _ in 0..<10 {
        if let thread = focusedThread(app, local: local) {
            try await pick(home: home, cache: cache, thread: thread,
                           provider: CommandLine.arguments[1], model: CommandLine.arguments[2]) { saved in
                // Give a previous shortcut one repaint before treating a mismatch as a local pick.
                if let visible = displayedFavorite(app), visible != saved {
                    try await Task.sleep(nanoseconds: 25_000_000)
                    guard displayedFavorite(app) == saved else { throw Failure.pendingPick }
                }
                guard front.isActive, focusedThread(app, local: local) == thread else { throw Failure.focusChanged }
            }
            return
        }
        try await Task.sleep(nanoseconds: 25_000_000)
    }
    throw Failure.noComposer
}

do {
    try await run()
} catch {
    fputs("T3 Favorites: \(error)\n", stderr)
    if !CommandLine.arguments.contains("--prepare") { NSSound.beep() }
    exit(1)
}
