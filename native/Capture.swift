// Screen capture through ScreenCaptureKit, plus on-screen window frames for snapping.
import AppKit
import CoreGraphics
import ScreenCaptureKit

/// One display's frozen image, in global AppKit coordinates (origin bottom-left of the main display).
final class Frozen {
  let screen: NSScreen
  let frame: CGRect
  let image: CGImage
  let scale: CGFloat

  init(screen: NSScreen, frame: CGRect, image: CGImage, scale: CGFloat) {
    self.screen = screen
    self.frame = frame
    self.image = image
    self.scale = scale
  }

  /// The whole display pixelated once (9 pt blocks); mosaic strokes draw it through a clip.
  /// Every block is jittered a little: plain block averages of known-font text can be matched
  /// against rendered guesses. That only slows recovery down; the opaque cover is the safe choice.
  lazy var pixelated: CGImage? = {
    let block = 9 * scale
    let w = max(1, Int((CGFloat(image.width) / block).rounded(.up)))
    let h = max(1, Int((CGFloat(image.height) / block).rounded(.up)))
    guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    context.interpolationQuality = .medium
    // Scale so every block maps to exactly one pixel, keeping the grid aligned to the display origin.
    context.draw(image, in: CGRect(x: 0, y: CGFloat(h) - CGFloat(image.height) / block,
                                   width: CGFloat(image.width) / block, height: CGFloat(image.height) / block))
    if let data = context.data {
      let row = context.bytesPerRow
      let bytes = data.bindMemory(to: UInt8.self, capacity: row * h)
      for y in 0..<h {
        for x in 0..<w {
          let i = y * row + x * 4
          let alpha = Int(bytes[i + 3])
          // Mostly a brightness shift, so blocks keep their hue instead of turning colorful.
          let shift = Int.random(in: -14...14)
          for c in 0..<3 {
            // Premultiplied: a channel never exceeds alpha.
            bytes[i + c] = UInt8(min(max(Int(bytes[i + c]) + shift + Int.random(in: -3...3), 0), alpha))
          }
        }
      }
    }
    return context.makeImage()
  }()

  /// Where `pixelated` is drawn so its blocks line up with the display, in global points.
  var pixelatedFrame: CGRect {
    guard let pixelated else { return frame }
    let block: CGFloat = 9
    let height = CGFloat(pixelated.height) * block
    return CGRect(x: frame.minX, y: frame.maxY - height, width: CGFloat(pixelated.width) * block, height: height)
  }
}

func isPermissionError(_ error: Error) -> Bool {
  let ns = error as NSError
  return ns.domain == SCStreamErrorDomain && ns.code == SCStreamError.userDeclined.rawValue
}

enum CaptureFailure: Error {
  case permission
  case other(String)
}

/// Keeps the display list from ScreenCaptureKit warm, so a capture skips the slow discovery step.
final class DisplayCache {
  private var content: SCShareableContent?
  private var fetchedAt = Date.distantPast

  func refresh(_ done: (() -> Void)? = nil) {
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, _ in
      DispatchQueue.main.async {
        if let content { self?.content = content; self?.fetchedAt = Date() }
        done?()
      }
    }
  }

  /// Displays from a recent fetch, else a fresh one. Display changes invalidate the cache.
  func displays(_ completion: @escaping (Result<[SCDisplay], CaptureFailure>) -> Void) {
    if let content, Date().timeIntervalSince(fetchedAt) < 600, Self.matchesScreens(content) {
      completion(.success(content.displays))
      return
    }
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, error in
      DispatchQueue.main.async {
        guard let content else {
          if let error, isPermissionError(error) { completion(.failure(.permission)) }
          else { completion(.failure(.other(error?.localizedDescription ?? "unknown error"))) }
          return
        }
        self?.content = content
        self?.fetchedAt = Date()
        completion(.success(content.displays))
      }
    }
  }

  /// A display added or removed can leave the same count; compare identities too.
  private static func matchesScreens(_ content: SCShareableContent) -> Bool {
    let screens = NSScreen.screens
    let screenIDs = Set(screens.compactMap {
      ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    })
    let displayIDs = Set(content.displays.map(\.displayID))
    return screenIDs.count == screens.count && displayIDs == screenIDs
  }

  func invalidate() { content = nil }
}

/// One still image per display, taken before any overlay is shown; NSScreen order, main display first.
func freezeScreens(cache: DisplayCache, completion: @escaping (Result<[Frozen], CaptureFailure>) -> Void) {
  cache.displays { result in
    let displays: [SCDisplay]
    switch result {
    case .failure(let failure): completion(.failure(failure)); return
    case .success(let value): displays = value
    }
    let screens = NSScreen.screens
    let group = DispatchGroup()
    let lock = NSLock()
    var frozen: [Frozen] = []
    var denied = false
    for display in displays {
      guard let screen = screens.first(where: {
        ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display.displayID
      }) else { continue }
      let scale = screen.backingScaleFactor
      let config = SCStreamConfiguration()
      config.width = Int(screen.frame.width * scale)
      config.height = Int(screen.frame.height * scale)
      config.showsCursor = false
      config.colorSpaceName = CGColorSpace.sRGB
      let filter = SCContentFilter(display: display, excludingWindows: [])
      group.enter()
      SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
        lock.lock()
        if let image {
          frozen.append(Frozen(screen: screen, frame: screen.frame, image: image,
                               scale: CGFloat(image.width) / screen.frame.width))
        } else if let error {
          if isPermissionError(error) { denied = true }
          logError("display \(display.displayID): \(error.localizedDescription)")
        }
        lock.unlock()
        group.leave()
      }
    }
    group.notify(queue: .main) {
      if frozen.isEmpty {
        // A stale display list can name displays that no longer exist; the next try fetches again.
        cache.invalidate()
        completion(.failure(denied ? .permission : .other("No display could be captured.")))
        return
      }
      completion(.success(frozen.sorted { a, b in
        (screens.firstIndex(of: a.screen) ?? 0) < (screens.firstIndex(of: b.screen) ?? 0)
      }))
    }
  }
}

/// On-screen windows of other apps, frontmost first, in global AppKit coordinates.
func windowFrames(excluding pid: pid_t) -> [CGRect] {
  guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
          as? [[String: Any]],
        let primary = NSScreen.screens.first else { return [] }
  let mainHeight = primary.frame.height
  var out: [CGRect] = []
  for info in list {
    guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
          let owner = info[kCGWindowOwnerPID as String] as? Int, pid_t(owner) != pid,
          let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.01,
          let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
          let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"],
          w >= 40, h >= 40 else { continue }
    out.append(CGRect(x: x, y: mainHeight - y - h, width: w, height: h))
  }
  return out
}

/// The sRGB color of one pixel of `image` at view point `p` (y-up), as #RRGGBB.
func pixelHex(_ image: CGImage, at p: CGPoint, scale: CGFloat, viewHeight: CGFloat) -> String? {
  let x = Int(p.x * scale), y = Int((viewHeight - p.y) * scale)
  guard x >= 0, y >= 0, x < image.width, y < image.height,
        let crop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }
  var pixel = [UInt8](repeating: 0, count: 4)
  guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
  context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
  return String(format: "#%02X%02X%02X", pixel[0], pixel[1], pixel[2])
}
