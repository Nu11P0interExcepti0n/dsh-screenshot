// One capture: freeze the displays, show the overlay on each, and report the chosen action.
import AppKit

/// Non-activating, so keyboard input reaches the overlay even while another app stays active.
final class OverlayWindow: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }

  /// The editor has no menu bar, so ⌘X ⌘C ⌘V ⌘A ⌘Z inside a text annotation would only beep:
  /// while the field editor has focus they go to it here. Elsewhere the overlay's own shortcuts apply.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.type == .keyDown, firstResponder is NSTextView {
      let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
      let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
      var action: Selector?
      if flags == .command {
        switch key {
        case "x": action = #selector(NSText.cut(_:))
        case "c": action = #selector(NSText.copy(_:))
        case "v": action = #selector(NSText.paste(_:))
        case "a": action = #selector(NSText.selectAll(_:))
        case "z": action = Selector(("undo:"))
        default: break
        }
      } else if flags == [.command, .shift], key == "z" {
        action = Selector(("redo:"))
      }
      if let action, NSApp.sendAction(action, to: nil, from: self) { return true }
    }
    return super.performKeyEquivalent(with: event)
  }
}

/// What the Host asks for: where a sent PNG goes, and which app to hide while selecting.
struct CaptureRequest {
  var id: String
  var output: String
  var hidePid: pid_t?
  var hideBundle: String?
}

/// The running app to hide, found by process id and confirmed by its bundle path.
func findApp(pid: pid_t?, bundle: String?) -> NSRunningApplication? {
  guard let bundle else { return nil }
  if let pid, let app = NSRunningApplication(processIdentifier: pid), app.bundleURL?.path == bundle { return app }
  return NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == bundle }
}

final class CaptureSession {
  let request: CaptureRequest
  let cache: DisplayCache
  let done: ([String: Any]) -> Void
  var windows: [OverlayWindow] = []
  var views: [OverlayView] = []
  var hiddenApp: NSRunningApplication?
  /// The app in front when the capture started; it gets keyboard focus back afterwards.
  var previousApp: NSRunningApplication?
  var finished = false
  var lastInput = Date()
  var monitor: Any?
  var idleTimer: Timer?
  var freezeTimer: DispatchWorkItem?

  init(request: CaptureRequest, cache: DisplayCache, done: @escaping ([String: Any]) -> Void) {
    self.request = request
    self.cache = cache
    self.done = done
  }

  func start() {
    let front = NSWorkspace.shared.frontmostApplication
    if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
    guard CGPreflightScreenCaptureAccess() else {
      CGRequestScreenCaptureAccess()
      report(["action": "permission"])
      return
    }
    if let app = findApp(pid: request.hidePid, bundle: request.hideBundle), !app.isHidden {
      app.hide()
      hiddenApp = app
      // Wait for the hide animation so the frozen image does not contain the window.
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.freeze() }
    } else {
      freeze()
    }
  }

  private func freeze() {
    // Window frames are read before any overlay exists.
    let others = windowFrames(excluding: ProcessInfo.processInfo.processIdentifier)
    var completed = false
    // ScreenCaptureKit normally answers in well under a second. Do not leave a full-screen
    // overlay (or the hidden app) waiting until the Host's 30-minute outer bound if it does not.
    let timeout = DispatchWorkItem { [weak self] in
      guard !completed else { return }
      completed = true
      self?.freezeTimer = nil
      self?.report(["action": "failed", "message": tr("无法获取屏幕画面，请重试。", "Could not capture the screen. Try again.")])
    }
    freezeTimer = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
    freezeScreens(cache: cache) { [weak self] result in
      guard !completed else { return }
      completed = true
      timeout.cancel()
      self?.freezeTimer = nil
      guard let self, !self.finished else { return }
      switch result {
      case .failure(.permission): self.report(["action": "permission"])
      case .failure(.other(let message)): self.report(["action": "failed", "message": message])
      case .success(let frozen): self.present(frozen, others: others)
      }
    }
  }

  private func present(_ frozen: [Frozen], others: [CGRect]) {
    let mouse = NSEvent.mouseLocation
    for item in frozen {
      let window = OverlayWindow(contentRect: item.frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
      window.level = .screenSaver
      window.isFloatingPanel = true
      window.hidesOnDeactivate = false
      window.becomesKeyOnlyIfNeeded = false
      window.isOpaque = true
      window.hasShadow = false
      window.backgroundColor = .black
      window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
      window.acceptsMouseMovedEvents = true
      window.isReleasedWhenClosed = false
      window.title = tr("截图编辑", "Screenshot editor")
      window.setAccessibilityLabel(tr("截图编辑", "Screenshot editor"))
      let view = OverlayView(frozen: item, windows: others)
      view.finish = { [weak self, unowned view] action in self?.finish(action, from: view) }
      view.onStartSelection = { [weak self, unowned view] in
        // One selection at a time across displays.
        self?.views.forEach { if $0 !== view && ($0.phase == .editing || $0.selection.width > 0) { $0.reset() } }
      }
      window.contentView = view
      window.setFrame(item.frame, display: false)
      if item.frame.contains(mouse) {
        view.pointer = CGPoint(x: mouse.x - item.frame.minX, y: mouse.y - item.frame.minY)
        view.updateHover()
      }
      windows.append(window)
      views.append(view)
      window.orderFrontRegardless()
    }
    let keyIndex = frozen.firstIndex { $0.frame.contains(mouse) } ?? 0
    windows[keyIndex].makeKeyAndOrderFront(nil)
    windows[keyIndex].makeFirstResponder(views[keyIndex])
    NSApp.activate()
    NSCursor.crosshair.set()
    // The overlay covers every display, so a capture left alone closes itself after 10 minutes.
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseDragged,
                                                          .rightMouseDown, .keyDown, .scrollWheel]) { [weak self] event in
      self?.lastInput = Date()
      return event
    }
    idleTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
      guard let self, Date().timeIntervalSince(self.lastInput) > 600 else { return }
      self.report(["action": "cancel", "reason": "idle"])
    }
    // Refresh the display list in the background for the next capture.
    cache.refresh()
  }

  /// Stop without a result (Host cancel or plugin unload).
  func cancel() { report(["action": "cancel"]) }

  private func finish(_ action: String, from view: OverlayView) {
    guard !finished else { return }
    if action == "cancel" { report(["action": "cancel"]); return }
    guard let image = renderSelection(view.selection, frozen: view.frozen, annotations: view.annotations),
          let data = pngData(image) else {
      report(["action": "failed", "message": "Could not render the screenshot."])
      return
    }
    switch action {
    case "copy":
      let board = NSPasteboard.general
      board.clearContents()
      board.setData(data, forType: .png)
      if let tiff = NSBitmapImageRep(cgImage: image).tiffRepresentation { board.setData(tiff, forType: .tiff) }
      report(["action": "copy"])
    case "save":
      do { report(["action": "save", "path": try saveToDownloads(data)]) }
      catch { report(["action": "failed", "message": "Could not save: \(error.localizedDescription)"]) }
    default:
      do {
        // The Host gives a fresh private folder; never replace (or follow a link to) an existing file.
        try data.write(to: URL(fileURLWithPath: request.output), options: .withoutOverwriting)
        report(["action": "send", "width": image.width, "height": image.height])
      } catch {
        report(["action": "failed", "message": "Could not write: \(error.localizedDescription)"])
      }
    }
  }

  /// A new file in Downloads; an existing name (or a link left under that name) gets the next number.
  private func saveToDownloads(_ data: Data) throws -> String {
    let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory())
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = "yyyyMMdd-HHmmss"
    let stamp = formatter.string(from: Date())
    for n in 1...999 {
      let suffix = n == 1 ? "" : "-\(n)"
      let url = folder.appendingPathComponent(tr("截图-\(stamp)\(suffix).png", "Screenshot-\(stamp)\(suffix).png"))
      // O_CREAT | O_EXCL: fails on any existing entry, links included, instead of writing through it.
      do {
        try data.write(to: url, options: .withoutOverwriting)
        return url.path
      } catch let error as CocoaError where error.code == .fileWriteFileExists {
        continue
      }
    }
    throw CocoaError(.fileWriteFileExists)
  }

  /// Close the overlay, restore the hidden app, and hand the result to the caller once.
  private func report(_ result: [String: Any]) {
    guard !finished else { return }
    finished = true
    for window in windows { window.orderOut(nil); window.close() }
    windows.removeAll()
    views.removeAll()
    if let monitor { NSEvent.removeMonitor(monitor) }
    monitor = nil
    idleTimer?.invalidate()
    idleTimer = nil
    freezeTimer?.cancel()
    freezeTimer = nil
    var out = result
    out["id"] = request.id
    if let app = hiddenApp {
      // The Host brings the unhidden app to the front.
      app.unhide()
      out["restored"] = true
    } else if let app = previousApp, !app.isTerminated {
      // The overlay took keyboard focus; without this it would land on an unrelated app.
      app.activate()
    }
    hiddenApp = nil
    previousApp = nil
    done(out)
  }
}
