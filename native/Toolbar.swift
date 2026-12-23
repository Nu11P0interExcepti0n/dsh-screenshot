// Toolbar controls drawn in code, so the editor needs no image assets.
import AppKit

/// Fills and inks of the dark toolbar; one place, so every control matches.
enum Ink {
  private static var highContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
  static var panel: NSColor {
    highContrast ? NSColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1)
      : NSColor(srgbRed: 0.12, green: 0.12, blue: 0.13, alpha: 0.97)
  }
  static var panelEdge: NSColor { NSColor(white: 1, alpha: highContrast ? 0.42 : 0.11) }
  static let hover = NSColor(white: 1, alpha: 0.08)
  static let pressed = NSColor(white: 1, alpha: 0.14)
  static let chosen = NSColor(white: 1, alpha: 0.17)
  static let glyph = NSColor(white: 1, alpha: 0.92)
  static var glyphOff: NSColor { NSColor(white: 1, alpha: highContrast ? 0.5 : 0.3) }
  static var label: NSColor { NSColor(white: 0.07, alpha: highContrast ? 0.96 : 0.86) }
}

class ToolButton: NSButton {
  var onPress: () -> Void = {}
  /// Hover in and out, for the overlay's own tooltip: a system tooltip would open under the
  /// screen-saver-level overlay window and never show.
  var onHover: (ToolButton, Bool) -> Void = { _, _ in }
  let tip: String
  /// The shortcut shown beside the tip, dimmer.
  let keys: String?
  var active = false {
    didSet {
      needsDisplay = true
      if active != oldValue { setAccessibilityValue(active ? tr("已选择", "Selected") : nil) }
    }
  }
  /// Dimmed and inert; VoiceOver hears it as unavailable too.
  var enabledLook = true {
    didSet {
      needsDisplay = true
      isEnabled = enabledLook
      setAccessibilityEnabled(enabledLook)
    }
  }
  var hovered = false { didSet { if hovered != oldValue { needsDisplay = true } } }
  /// The fill of the chosen state: the accent for tools, a light fill for options.
  var activeFill = Ink.chosen
  var glyph: (CGContext, CGRect) -> Void = { _, _ in }
  var swatch: NSColor?

  init(tip: String, keys: String? = nil, width: CGFloat = 30) {
    self.tip = tip
    self.keys = keys
    super.init(frame: CGRect(x: 0, y: 0, width: width, height: 30))
    title = ""
    isBordered = false
    // Custom-drawn buttons must be present in the accessibility tree themselves; the
    // empty title and custom cell would otherwise leave VoiceOver without a named control.
    setAccessibilityElement(true)
    focusRingType = .exterior
    setAccessibilityLabel(keys.map { "\(tip) (\($0))" } ?? tip)
    target = self
    action = #selector(pressed)
  }
  required init?(coder: NSCoder) { fatalError() }
  @objc private func pressed() { if enabledLook { onPress() } }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  // NSButton is flipped; the glyphs are drawn in y-up coordinates.
  override var isFlipped: Bool { false }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil))
  }
  override func mouseEntered(with event: NSEvent) { hovered = true; onHover(self, true) }
  override func mouseExited(with event: NSEvent) { hovered = false; onHover(self, false) }
  override func viewWillMove(toSuperview newSuperview: NSView?) {
    if newSuperview == nil, hovered { hovered = false; onHover(self, false) }
    super.viewWillMove(toSuperview: newSuperview)
  }

  func fillPlate(_ color: NSColor, in context: CGContext) {
    context.setFillColor(color.cgColor)
    context.addPath(CGPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), cornerWidth: 7, cornerHeight: 7, transform: nil))
    context.fillPath()
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    if let swatch {
      if hovered && !active { fillPlate(Ink.hover, in: context) }
      let dot = CGRect(x: bounds.midX - 6.5, y: bounds.midY - 6.5, width: 13, height: 13)
      context.setFillColor(swatch.cgColor)
      context.fillEllipse(in: dot)
      // A hairline keeps the black swatch visible on the dark panel.
      context.setStrokeColor(NSColor(white: 1, alpha: 0.28).cgColor)
      context.setLineWidth(1)
      context.strokeEllipse(in: dot.insetBy(dx: 0.5, dy: 0.5))
      if active {
        context.setStrokeColor(NSColor.white.cgColor)
        context.setLineWidth(2)
        context.strokeEllipse(in: dot.insetBy(dx: -3, dy: -3))
      }
      return
    }
    if active { fillPlate(activeFill, in: context) }
    else if enabledLook && isHighlighted { fillPlate(Ink.pressed, in: context) }
    else if enabledLook && hovered { fillPlate(Ink.hover, in: context) }
    let ink = (enabledLook ? (active ? NSColor.white : Ink.glyph) : Ink.glyphOff).cgColor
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
  init(title text: String, tip: String, keys: String?) {
    label = text
    super.init(tip: tip, keys: keys)
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
    frame.size = CGSize(width: ceil((text as NSString).size(withAttributes: attrs).width) + 40, height: 30)
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 7, yRadius: 7)
    let fill = isHighlighted ? accent.blended(withFraction: 0.2, of: .black)!
      : hovered ? accent.blended(withFraction: 0.12, of: .white)! : accent
    fill.setFill()
    path.fill()
    let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                .foregroundColor: NSColor.white]
    let size = (label as NSString).size(withAttributes: attrs)
    // A check mark, then the label, centered together.
    let mark: CGFloat = 11, gap: CGFloat = 5
    let start = bounds.midX - (mark + gap + size.width) / 2
    if let context = NSGraphicsContext.current?.cgContext {
      context.saveGState()
      context.setStrokeColor(NSColor.white.cgColor)
      context.setLineWidth(1.8)
      context.setLineCap(.round)
      context.setLineJoin(.round)
      context.move(to: CGPoint(x: start, y: bounds.midY))
      context.addLine(to: CGPoint(x: start + 3.8, y: bounds.midY - 3.6))
      context.addLine(to: CGPoint(x: start + mark, y: bounds.midY + 3.8))
      context.strokePath()
      context.restoreGState()
    }
    (label as NSString).draw(at: CGPoint(x: start + mark + gap, y: bounds.midY - size.height / 2), withAttributes: attrs)
  }
}

/// One toolbar row. The overlay paints its drop shadow, so it shows in self-test renders too.
final class Panel: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
    Ink.panel.setFill()
    path.fill()
    Ink.panelEdge.setStroke()
    path.lineWidth = 1
    path.stroke()
  }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

func separatorView() -> NSView {
  let v = NSView(frame: CGRect(x: 0, y: 0, width: 11, height: 30))
  let line = NSBox(frame: CGRect(x: 5, y: 8, width: 1, height: 14))
  line.boxType = .custom
  line.borderWidth = 0
  line.fillColor = NSColor(white: 1, alpha: 0.14)
  v.addSubview(line)
  return v
}

/// Lay out views left to right inside `panel` and size the panel to fit.
func pack(_ views: [NSView], into panel: Panel, leading: CGFloat = 5) {
  var x = leading
  for view in views {
    view.frame.origin = CGPoint(x: x, y: 5)
    panel.addSubview(view)
    x += view.frame.width + 1
  }
  panel.frame.size = CGSize(width: x - 1 + leading, height: 40)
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

  /// Mosaic mode: a stroke of pixel blocks, a dashed rectangle, or a solid cover. The brush is
  /// drawn as blocks so it never looks like the round size buttons beside it.
  static let brushMode: (CGContext, CGRect) -> Void = { c, r in
    let s = r.width / 4
    for (i, j) in [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2), (3, 2), (3, 3)] {
      c.fill(CGRect(x: r.minX + CGFloat(i) * s + 0.4, y: r.minY + CGFloat(j) * s + 0.4, width: s - 0.8, height: s - 0.8))
    }
  }
  static let rectMode: (CGContext, CGRect) -> Void = { c, r in
    c.setLineDash(phase: 0, lengths: [2.5, 2])
    c.stroke(r.insetBy(dx: 0.5, dy: 2))
    c.setLineDash(phase: 0, lengths: [])
  }
  static let solidMode: (CGContext, CGRect) -> Void = { c, r in
    c.addPath(CGPath(roundedRect: r.insetBy(dx: 0.5, dy: 2.5), cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
    c.fillPath()
  }

  static func size(_ index: Int, tool: Tool) -> (CGContext, CGRect) -> Void {
    let d: CGFloat = tool == .mosaic ? [5, 8, 12][index] : [4.5, 6.5, 9.5][index]
    return { c, r in c.fillEllipse(in: CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)) }
  }
}
