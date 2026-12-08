// Toolbar controls drawn in code, so the editor needs no image assets.
import AppKit

class ToolButton: NSButton {
  var onPress: () -> Void = {}
  var active = false { didSet { needsDisplay = true } }
  var enabledLook = true { didSet { needsDisplay = true } }
  var glyph: (CGContext, CGRect) -> Void = { _, _ in }
  var swatch: NSColor?

  init(tip: String, width: CGFloat = 30) {
    super.init(frame: CGRect(x: 0, y: 0, width: width, height: 30))
    title = ""
    isBordered = false
    toolTip = tip
    setAccessibilityLabel(tip)
    target = self
    action = #selector(pressed)
  }
  required init?(coder: NSCoder) { fatalError() }
  @objc private func pressed() { if enabledLook { onPress() } }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  // NSButton is flipped; the glyphs are drawn in y-up coordinates.
  override var isFlipped: Bool { false }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    if active || (isHighlighted && enabledLook) {
      context.setFillColor(NSColor(white: 1, alpha: active ? 0.18 : 0.10).cgColor)
      context.addPath(CGPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), cornerWidth: 6, cornerHeight: 6, transform: nil))
      context.fillPath()
    }
    if let swatch {
      let dot = CGRect(x: bounds.midX - 7, y: bounds.midY - 7, width: 14, height: 14)
      context.setFillColor(swatch.cgColor)
      context.fillEllipse(in: dot)
      context.setStrokeColor(NSColor(white: 1, alpha: active ? 1 : 0.35).cgColor)
      context.setLineWidth(active ? 2 : 1)
      context.strokeEllipse(in: dot.insetBy(dx: -2.5, dy: -2.5))
      return
    }
    let ink = NSColor(white: 1, alpha: enabledLook ? 1 : 0.35).cgColor
    context.setStrokeColor(ink)
    context.setFillColor(ink)
    context.setLineWidth(1.6)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    glyph(context, bounds.insetBy(dx: 8, dy: 8))
  }
}

final class SendButton: ToolButton {
  let label: String
  init(title text: String, tip: String) {
    label = text
    super.init(tip: tip)
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
    frame.size = CGSize(width: ceil((text as NSString).size(withAttributes: attrs).width) + 22, height: 30)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 3), xRadius: 6, yRadius: 6)
    (isHighlighted ? accent.blended(withFraction: 0.2, of: .black)! : accent).setFill()
    path.fill()
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                .foregroundColor: NSColor.white]
    let size = (label as NSString).size(withAttributes: attrs)
    (label as NSString).draw(at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2), withAttributes: attrs)
  }
}

final class Panel: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
    NSColor(white: 0.12, alpha: 0.96).setFill()
    path.fill()
    NSColor(white: 1, alpha: 0.12).setStroke()
    path.lineWidth = 1
    path.stroke()
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

func separatorView() -> NSView {
  let v = NSView(frame: CGRect(x: 0, y: 0, width: 9, height: 30))
  let line = NSBox(frame: CGRect(x: 4, y: 7, width: 1, height: 16))
  line.boxType = .custom
  line.borderWidth = 0
  line.fillColor = NSColor(white: 1, alpha: 0.18)
  v.addSubview(line)
  return v
}

/// Lay out views left to right inside `panel` and size the panel to fit.
func pack(_ views: [NSView], into panel: Panel, leading: CGFloat = 4) {
  var x = leading
  for view in views {
    view.frame.origin = CGPoint(x: x, y: 4)
    panel.addSubview(view)
    x += view.frame.width + 2
  }
  panel.frame.size = CGSize(width: x + 2, height: 38)
}

// MARK: - Glyphs

enum Glyph {
  static func forTool(_ tool: Tool) -> (CGContext, CGRect) -> Void {
    switch tool {
    case .rect: return { c, r in c.stroke(r.insetBy(dx: 0.5, dy: 2)) }
    case .ellipse: return { c, r in c.strokeEllipse(in: r.insetBy(dx: 0.5, dy: 2)) }
    case .arrow: return { c, r in
      drawArrow(from: CGPoint(x: r.minX + 1, y: r.minY + 1), to: CGPoint(x: r.maxX - 1, y: r.maxY - 1),
                color: .white, width: 1.6, in: c) }
    case .pen: return { c, r in
      c.move(to: CGPoint(x: r.minX, y: r.minY + 3))
      c.addCurve(to: CGPoint(x: r.maxX, y: r.maxY - 3),
                 control1: CGPoint(x: r.minX + r.width * 0.45, y: r.maxY + 3),
                 control2: CGPoint(x: r.minX + r.width * 0.55, y: r.minY - 3))
      c.strokePath() }
    case .mosaic: return { c, r in
      let s = r.width / 3
      for i in 0..<3 { for j in 0..<3 where (i + j) % 2 == 0 {
        c.fill(CGRect(x: r.minX + CGFloat(i) * s, y: r.minY + CGFloat(j) * s, width: s, height: s)) } } }
    case .text: return { c, r in
      c.move(to: CGPoint(x: r.minX + 1, y: r.maxY - 1)); c.addLine(to: CGPoint(x: r.maxX - 1, y: r.maxY - 1))
      c.move(to: CGPoint(x: r.midX, y: r.maxY - 1)); c.addLine(to: CGPoint(x: r.midX, y: r.minY + 1))
      c.strokePath() }
    case .marker: return { c, r in
      c.strokeEllipse(in: r.insetBy(dx: 0.5, dy: 0.5))
      c.move(to: CGPoint(x: r.midX - 1.5, y: r.maxY - 4)); c.addLine(to: CGPoint(x: r.midX + 0.5, y: r.maxY - 3))
      c.addLine(to: CGPoint(x: r.midX + 0.5, y: r.minY + 3))
      c.strokePath() }
    }
  }

  static let undo: (CGContext, CGRect) -> Void = { c, r in
    c.addArc(center: CGPoint(x: r.midX + 1, y: r.midY - 1), radius: r.width * 0.38,
             startAngle: .pi * 0.95, endAngle: -.pi * 0.35, clockwise: true)
    c.strokePath()
    c.move(to: CGPoint(x: r.minX + 1, y: r.midY + 3)); c.addLine(to: CGPoint(x: r.minX + 2, y: r.midY - 2))
    c.addLine(to: CGPoint(x: r.minX + 6, y: r.midY)); c.strokePath()
  }

  static let redo: (CGContext, CGRect) -> Void = { c, r in
    c.addArc(center: CGPoint(x: r.midX - 1, y: r.midY - 1), radius: r.width * 0.38,
             startAngle: .pi * 0.05, endAngle: .pi * 1.35, clockwise: false)
    c.strokePath()
    c.move(to: CGPoint(x: r.maxX - 1, y: r.midY + 3)); c.addLine(to: CGPoint(x: r.maxX - 2, y: r.midY - 2))
    c.addLine(to: CGPoint(x: r.maxX - 6, y: r.midY)); c.strokePath()
  }

  static let save: (CGContext, CGRect) -> Void = { c, r in
    c.move(to: CGPoint(x: r.midX, y: r.maxY)); c.addLine(to: CGPoint(x: r.midX, y: r.minY + 4))
    c.move(to: CGPoint(x: r.midX - 4, y: r.minY + 8)); c.addLine(to: CGPoint(x: r.midX, y: r.minY + 4))
    c.addLine(to: CGPoint(x: r.midX + 4, y: r.minY + 8))
    c.move(to: CGPoint(x: r.minX, y: r.minY + 3)); c.addLine(to: CGPoint(x: r.minX, y: r.minY))
    c.addLine(to: CGPoint(x: r.maxX, y: r.minY)); c.addLine(to: CGPoint(x: r.maxX, y: r.minY + 3))
    c.strokePath()
  }

  static let copy: (CGContext, CGRect) -> Void = { c, r in
    c.stroke(CGRect(x: r.minX + 4, y: r.minY, width: r.width - 4, height: r.height - 4))
    c.move(to: CGPoint(x: r.minX, y: r.minY + 4)); c.addLine(to: CGPoint(x: r.minX, y: r.maxY))
    c.addLine(to: CGPoint(x: r.maxX - 4, y: r.maxY)); c.strokePath()
  }

  static let close: (CGContext, CGRect) -> Void = { c, r in
    let k = r.insetBy(dx: 2, dy: 2)
    c.move(to: CGPoint(x: k.minX, y: k.minY)); c.addLine(to: CGPoint(x: k.maxX, y: k.maxY))
    c.move(to: CGPoint(x: k.minX, y: k.maxY)); c.addLine(to: CGPoint(x: k.maxX, y: k.minY)); c.strokePath()
  }

  static let trash: (CGContext, CGRect) -> Void = { c, r in
    c.move(to: CGPoint(x: r.minX, y: r.maxY - 2)); c.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 2))
    c.move(to: CGPoint(x: r.midX - 2, y: r.maxY)); c.addLine(to: CGPoint(x: r.midX + 2, y: r.maxY))
    c.strokePath()
    c.stroke(CGRect(x: r.minX + 2, y: r.minY, width: r.width - 4, height: r.height - 4))
  }

  /// Mosaic mode: a round brush dab, or a dashed rectangle.
  static let brushMode: (CGContext, CGRect) -> Void = { c, r in
    c.fillEllipse(in: CGRect(x: r.midX - 5, y: r.midY - 5, width: 10, height: 10))
  }
  static let rectMode: (CGContext, CGRect) -> Void = { c, r in
    c.setLineDash(phase: 0, lengths: [2.5, 2])
    c.stroke(r.insetBy(dx: 0.5, dy: 2))
    c.setLineDash(phase: 0, lengths: [])
  }

  static func size(_ index: Int, tool: Tool) -> (CGContext, CGRect) -> Void {
    let d: CGFloat = tool == .mosaic ? [5, 8, 12][index] : [4.5, 6.5, 9.5][index]
    return { c, r in c.fillEllipse(in: CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)) }
  }
}
