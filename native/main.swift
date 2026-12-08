// DeepSeek Harness screenshot editor.
//
// Daemon mode (used by the Host plugin):  dsh-screenshot-editor --daemon
//   The process stays running, so a capture starts without launching anything.
//   It reads one JSON command per line on stdin and writes one JSON event per line on stdout:
//     {"cmd":"capture","id":"…","output":"/tmp/…png","lang":"zh","hidePid":123,"hideBundle":"/Applications/…app"}
//     {"cmd":"cancel","id":"…"}
//     {"cmd":"hotkey","key":"A","modifiers":["option"]}     (key "" turns the hotkey off)
//     {"cmd":"ping"}
//   Events: {"event":"ready"} · {"event":"result","id":…,"action":"send|copy|save|cancel|permission|failed",…}
//           {"event":"hotkey"} · {"event":"hotkeyStatus","ok":true|false,"message":…} · {"event":"pong"}
//   Closing stdin (the Host exiting) ends the process.
//
// Offscreen check (no UI): dsh-screenshot-editor --selftest <dir> [--lang zh|en]
// Capture check (no UI):   dsh-screenshot-editor --probe
import AppKit

let arguments = CommandLine.arguments
func option(_ name: String) -> String? {
  guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
  return arguments[index + 1]
}
chinese = (option("--lang") ?? "zh").hasPrefix("zh")

final class Daemon {
  let cache = DisplayCache()
  let hotkey = GlobalHotkey()
  var session: CaptureSession?

  func start() {
    hotkey.onPress = { emit(["event": "hotkey"]) }
    cache.refresh()
    readCommands()
    emit(["event": "ready", "permission": CGPreflightScreenCaptureAccess()])
  }

  private func readCommands() {
    let input = FileHandle.standardInput
    var buffer = Data()
    input.readabilityHandler = { [weak self] handle in
      let chunk = handle.availableData
      if chunk.isEmpty {
        // The Host closed the pipe: restore any hidden app, then leave.
        handle.readabilityHandler = nil
        DispatchQueue.main.async { self?.session?.cancel(); exit(0) }
        return
      }
      buffer.append(chunk)
      while let newline = buffer.firstIndex(of: 0x0A) {
        let line = buffer[buffer.startIndex..<newline]
        buffer.removeSubrange(buffer.startIndex...newline)
        guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any] else { continue }
        DispatchQueue.main.async { self?.handle(object) }
      }
    }
  }

  private func handle(_ command: [String: Any]) {
    switch command["cmd"] as? String {
    case "capture":
      let id = command["id"] as? String ?? UUID().uuidString
      guard session == nil else { emit(["event": "result", "id": id, "action": "busy"]); return }
      guard let output = command["output"] as? String else {
        emit(["event": "result", "id": id, "action": "failed", "message": "missing output path"])
        return
      }
      chinese = (command["lang"] as? String ?? "zh").hasPrefix("zh")
      let request = CaptureRequest(id: id, output: output,
                                   hidePid: (command["hidePid"] as? NSNumber).map { pid_t($0.int32Value) },
                                   hideBundle: command["hideBundle"] as? String)
      let session = CaptureSession(request: request, cache: cache) { [weak self] result in
        var event = result
        event["event"] = "result"
        emit(event)
        self?.session = nil
      }
      self.session = session
      session.start()
    case "cancel":
      if let id = command["id"] as? String, session?.request.id == id { session?.cancel() }
    case "hotkey":
      let key = command["key"] as? String ?? ""
      let modifiers = command["modifiers"] as? [String] ?? []
      let status = hotkey.register(key: key, modifiers: modifiers)
      emit(["event": "hotkeyStatus", "ok": status.ok, "message": status.message])
    case "ping":
      emit(["event": "pong"])
    default:
      break
    }
  }
}

// MARK: - Entry

if let directory = option("--selftest") {
  _ = NSApplication.shared
  runSelfTest(directory: directory)
  exit(0)
}

if arguments.contains("--probe") {
  _ = NSApplication.shared
  if !CGPreflightScreenCaptureAccess() { fail("Screen Recording permission is required.", code: 3) }
  let cache = DisplayCache()
  let started = Date()
  freezeScreens(cache: cache) { result in
    switch result {
    case .success(let frozen):
      for item in frozen {
        print("display: \(Int(item.frame.width))x\(Int(item.frame.height)) pt -> \(item.image.width)x\(item.image.height) px")
      }
      print("windows: \(windowFrames(excluding: ProcessInfo.processInfo.processIdentifier).count)")
      print(String(format: "cold capture: %.0f ms", Date().timeIntervalSince(started) * 1000))
      let warm = Date()
      freezeScreens(cache: cache) { _ in
        print(String(format: "warm capture: %.0f ms", Date().timeIntervalSince(warm) * 1000))
        exit(0)
      }
    case .failure(let failure):
      fail("capture failed: \(failure)")
    }
  }
  RunLoop.main.run(until: Date(timeIntervalSinceNow: 15))
  fail("probe timed out")
}

guard arguments.contains("--daemon") else {
  fail("usage: dsh-screenshot-editor --daemon | --probe | --selftest <dir>")
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
signal(SIGPIPE, SIG_IGN)
let daemon = Daemon()
daemon.start()
app.run()
