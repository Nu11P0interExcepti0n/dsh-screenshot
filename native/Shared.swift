// Shared model, text and output helpers for the DeepSeek Harness screenshot editor.
import AppKit

/// Interface language for the current capture; the daemon sets it per request.
var chinese = true
func tr(_ zh: String, _ en: String) -> String { chinese ? zh : en }

private let outputLock = NSLock()

/// Write one JSON object as a line on stdout; the Host reads these.
func emit(_ object: [String: Any]) {
  guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
  outputLock.lock()
  FileHandle.standardOutput.write(data + Data([0x0A]))
  outputLock.unlock()
}

func logError(_ message: String) {
  FileHandle.standardError.write(Data((message + "\n").utf8))
}

func fail(_ message: String, code: Int32 = 1) -> Never {
  logError(message)
  exit(code)
}

// MARK: - Model

enum Tool: String, CaseIterable {
  case rect, ellipse, arrow, pen, mosaic, text, marker
}

/// One annotation in global AppKit coordinates (points, origin at the main display's bottom-left).
struct Annotation: Equatable {
  var tool: Tool
  var a: CGPoint
  var b: CGPoint
  var color: NSColor
  /// Stroke width; the brush diameter for mosaic strokes; the radius for markers.
  var width: CGFloat
  var points: [CGPoint] = []
  var text = ""
  var fontSize: CGFloat = 20
  /// Mosaic only: a brush stroke along `points` (true) or the rectangle a–b (false).
  var brush = false
  /// Mosaic only: an opaque box instead of pixels, for passwords and keys (pixelation can be reversed).
  var solid = false
}

/// How the mosaic tool covers: a pixelating brush, a pixelated box, or an opaque box.
enum MosaicMode: String, CaseIterable {
  case brush, rect, solid
}

/// The opaque cover color: near-black, the same on light and dark content.
let coverColor = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.12, alpha: 1)

let palette: [NSColor] = [
  NSColor(srgbRed: 0.96, green: 0.26, blue: 0.21, alpha: 1),
  NSColor(srgbRed: 1.00, green: 0.76, blue: 0.03, alpha: 1),
  NSColor(srgbRed: 0.30, green: 0.69, blue: 0.31, alpha: 1),
  NSColor(srgbRed: 0.13, green: 0.59, blue: 0.95, alpha: 1),
  NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1),
  NSColor(srgbRed: 0.10, green: 0.10, blue: 0.10, alpha: 1),
]
let accent = NSColor(srgbRed: 0.04, green: 0.52, blue: 1.0, alpha: 1)

/// Three sizes per tool: stroke widths, mosaic brush diameters, marker radii and font sizes.
let strokeWidths: [CGFloat] = [2, 3, 5]
let brushSizes: [CGFloat] = [12, 22, 36]
let markerRadii: [CGFloat] = [9, 11, 14]
let fontSizes: [CGFloat] = [16, 20, 26]

func sizeValue(_ tool: Tool, _ index: Int) -> CGFloat {
  let i = min(max(index, 0), 2)
  switch tool {
  case .mosaic: return brushSizes[i]
  case .marker: return markerRadii[i]
  case .text: return fontSizes[i]
  default: return strokeWidths[i]
  }
}

/// The size index an annotation uses now, for highlighting the size buttons.
func sizeIndex(of item: Annotation) -> Int {
  let table: [CGFloat]
  let value: CGFloat
  switch item.tool {
  case .mosaic: table = brushSizes; value = item.width
  case .marker: table = markerRadii; value = item.width
  case .text: table = fontSizes; value = item.fontSize
  default: table = strokeWidths; value = item.width
  }
  return table.indices.min { abs(table[$0] - value) < abs(table[$1] - value) } ?? 1
}

// MARK: - Geometry

func normalized(_ a: CGPoint, _ b: CGPoint) -> CGRect {
  CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
}

func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
  let dx = b.x - a.x, dy = b.y - a.y
  let length2 = dx * dx + dy * dy
  guard length2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
  let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length2))
  return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
}

func distance(_ p: CGPoint, toPolyline points: [CGPoint]) -> CGFloat {
  guard let first = points.first else { return .infinity }
  if points.count == 1 { return hypot(p.x - first.x, p.y - first.y) }
  var best = CGFloat.infinity
  for i in 1..<points.count { best = min(best, distance(p, toSegment: points[i - 1], points[i])) }
  return best
}

func boundingBox(_ points: [CGPoint]) -> CGRect {
  guard let first = points.first else { return .zero }
  var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
  for p in points.dropFirst() {
    minX = min(minX, p.x); maxX = max(maxX, p.x)
    minY = min(minY, p.y); maxY = max(maxY, p.y)
  }
  return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
}

// MARK: - Text

/// Text annotations are anchored at their top-left corner; the box grows down and right.
func textAttributes(_ item: Annotation) -> [NSAttributedString.Key: Any] {
  [.font: NSFont.systemFont(ofSize: item.fontSize, weight: .medium), .foregroundColor: item.color]
}

func textRect(_ item: Annotation) -> CGRect {
  let size = (item.text as NSString).boundingRect(
    with: CGSize(width: 4000, height: 4000), options: [.usesLineFragmentOrigin],
    attributes: textAttributes(item)).size
  return CGRect(x: item.a.x, y: item.a.y - ceil(size.height), width: ceil(size.width), height: ceil(size.height))
}

// MARK: - Remembered choices

/// Color, sizes and mosaic mode, kept between captures.
enum Prefs {
  static let store = UserDefaults(suiteName: "local.dsh-screenshot.editor") ?? .standard

  static var colorIndex: Int {
    get { min(max(store.integer(forKey: "color"), 0), palette.count - 1) }
    set { store.set(newValue, forKey: "color") }
  }

  static func size(for tool: Tool) -> Int {
    let key = "size.\(tool.rawValue)"
    return store.object(forKey: key) == nil ? 1 : min(max(store.integer(forKey: key), 0), 2)
  }

  static func setSize(_ index: Int, for tool: Tool) {
    store.set(index, forKey: "size.\(tool.rawValue)")
  }

  /// Older versions kept only brush on/off; that choice carries over.
  static var mosaicMode: MosaicMode {
    get {
      if let raw = store.string(forKey: "mosaicMode"), let mode = MosaicMode(rawValue: raw) { return mode }
      return (store.object(forKey: "mosaicBrush") as? Bool ?? true) ? .brush : .rect
    }
    set { store.set(newValue.rawValue, forKey: "mosaicMode") }
  }
}
