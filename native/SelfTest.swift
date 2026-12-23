// Offscreen check: renders the overlay and an export with every tool, and checks hit testing and history.
import AppKit

func runSelfTest(directory: String) {
  // A wide canvas so the toolbar, its second row and the selection all fit without clipping.
  let side = 640
  let pixelWidth = side * 2, pixelHeight = side * 2
  let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  // Synthetic screen, Quartz coordinates (y-up, origin bottom-left; the view shows
  // the same orientation): white top half (memory rows 0..640), dark bottom half.
  // With scale 2 and a 640pt-tall view, memory row r shows at view y = 640 - r/2.
  context.setFillColor(NSColor.white.cgColor); context.fill(CGRect(x: 0, y: side, width: pixelWidth, height: side))
  context.setFillColor(NSColor(white: 0.15, alpha: 1).cgColor); context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: side))
  // Draw the text in a flipped context with an explicit rect, so its position is exact:
  // memory rows 884..948, i.e. view y 166..198, x 80..380 (the dark strip the mosaic covers).
  // The flipped flag alone does not move the origin: flip the CTM too, or the text lands mirrored at the top.
  context.saveGState()
  context.translateBy(x: 0, y: CGFloat(pixelHeight))
  context.scaleBy(x: 1, y: -1)
  NSGraphicsContext.saveGraphicsState()
  let flipped = NSGraphicsContext(cgContext: context, flipped: true)
  NSGraphicsContext.current = flipped
  ("Sample text 0123456789 ABCDEFG" as NSString).draw(
    with: CGRect(x: 160, y: 884, width: 600, height: 64),
    options: [.usesLineFragmentOrigin],
    attributes: [.font: NSFont.systemFont(ofSize: 40, weight: .regular), .foregroundColor: NSColor.white])
  NSGraphicsContext.restoreGraphicsState()
  context.restoreGState()
  let image = context.makeImage()!
  guard let screen = NSScreen.main ?? NSScreen.screens.first else { fail("no screen") }
  let frozen = Frozen(screen: screen, frame: CGRect(x: 0, y: 0, width: side, height: side), image: image, scale: 2)
  let view = OverlayView(frozen: frozen, windows: [])
  view.frame = CGRect(x: 0, y: 0, width: side, height: side)
  // Selection covers the dark half's text strip and leaves room for the toolbars below.
  view.selection = CGRect(x: 70, y: 140, width: 500, height: 310)

  var label = Annotation(tool: .text, a: CGPoint(x: 110, y: 400), b: .zero, color: palette[0], width: 3)
  label.text = tr("标注文字 Abc", "Label text Abc")
  label.fontSize = 24
  // The three redaction treatments side by side across the text strip — a pixelated box, a
  // pixelated brush stroke, then an opaque cover — so the export shows what each one does.
  // Brush mosaic: a wavy dab between the box and the cover.
  var brush = Annotation(tool: .mosaic, a: .zero, b: .zero, color: palette[0], width: 26)
  brush.brush = true
  brush.points = (0..<20).map { i in CGPoint(x: 212 + CGFloat(i) * 5, y: 183 + 3 * sin(CGFloat(i) / 3)) }
  // Box mosaic: covers the left part of the text strip, so the exported image shows it blurred.
  var boxMosaic = Annotation(tool: .mosaic, a: CGPoint(x: 80, y: 168), b: CGPoint(x: 200, y: 198), color: palette[0], width: 26)
  boxMosaic.brush = false
  view.annotations = [
    Annotation(tool: .rect, a: CGPoint(x: 90, y: 200), b: CGPoint(x: 170, y: 245), color: palette[0], width: 3),
    Annotation(tool: .ellipse, a: CGPoint(x: 190, y: 200), b: CGPoint(x: 270, y: 248), color: palette[2], width: 3),
    Annotation(tool: .arrow, a: CGPoint(x: 290, y: 205), b: CGPoint(x: 365, y: 265), color: palette[3], width: 3),
    Annotation(tool: .pen, a: .zero, b: .zero, color: palette[1], width: 3,
               points: (0..<34).map { i in CGPoint(x: 90 + CGFloat(i) * 10, y: 430 + 12 * sin(CGFloat(i) / 3)) }),
    boxMosaic, brush,
    label,
  ]
  for (n, x) in [(1, 400.0), (2, 435.0)] {
    var marker = Annotation(tool: .marker, a: CGPoint(x: x, y: 440), b: .zero, color: palette[n == 1 ? 0 : 1], width: 11)
    marker.text = String(n)
    view.annotations.append(marker)
  }
  // Solid cover over the right end of the text strip (index 9), for the opaque-cover check below.
  var cover = Annotation(tool: .mosaic, a: CGPoint(x: 314, y: 168), b: CGPoint(x: 380, y: 198), color: palette[0], width: 26)
  cover.solid = true
  view.annotations.append(cover)
  view.enterEditing()
  // Select the arrow to show the edit box and endpoint handles.
  view.selected = 2
  view.rebuildOptions()
  view.layoutToolbar()
  // Show the hover tip of the redact tool.
  view.tipButton = view.toolButtons[.mosaic]

  guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fail("no rep") }
  view.cacheDisplay(in: view.bounds, to: rep)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: directory + "/overlay.png"))
  let export = renderSelection(view.selection, frozen: frozen, annotations: view.annotations)!
  try! pngData(export)!.write(to: URL(fileURLWithPath: directory + "/export.png"))

  // The redact tool's options (modes and sizes), without touching the saved preferences.
  view.selected = nil
  view.tool = .mosaic
  view.mosaicMode = .brush
  view.tipButton = nil
  view.rebuildOptions()
  view.layoutToolbar()
  view.tipButton = view.modeButtons.last
  if let rep2 = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
    view.cacheDisplay(in: view.bounds, to: rep2)
    try! rep2.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: directory + "/overlay-redact.png"))
  }
  view.tool = nil
  view.tipButton = nil
  view.selected = 2
  view.rebuildOptions()
  view.layoutToolbar()

  // Behavior checks (indices match the annotation order above).
  var problems: [String] = []
  func check(_ ok: Bool, _ name: String) { if !ok { problems.append(name) } }
  let items = view.annotations
  check(topAnnotation(at: CGPoint(x: 170, y: 222), in: items) == 0, "hit rect edge")
  check(topAnnotation(at: CGPoint(x: 130, y: 222), in: items) == nil, "miss rect interior")
  check(topAnnotation(at: CGPoint(x: 268, y: 224), in: items) == 1, "hit ellipse edge")
  check(topAnnotation(at: CGPoint(x: 327, y: 235), in: items) == 2, "hit arrow shaft")
  check(topAnnotation(at: CGPoint(x: 400, y: 440), in: items) == 7, "hit marker 1")
  check(topAnnotation(at: CGPoint(x: 115, y: 402), in: items) == 6, "hit text")
  check(topAnnotation(at: CGPoint(x: 255, y: 183), in: items) == 5, "hit mosaic brush")
  check(topAnnotation(at: CGPoint(x: 345, y: 183), in: items) == 9, "hit solid cover")
  // Covers paint above later mosaics, so a click on the visible cover must not select the mosaic.
  var laterMosaic = Annotation(tool: .mosaic, a: CGPoint(x: 300, y: 160), b: CGPoint(x: 400, y: 205), color: palette[0], width: 26)
  laterMosaic.brush = false
  check(topAnnotation(at: CGPoint(x: 345, y: 183), in: items + [laterMosaic]) == 9, "solid cover wins hit order")

  // The solid cover is opaque in the export: its center holds the cover color, not the white below.
  let coverHex = pixelHex(export, at: CGPoint(x: 345 - view.selection.minX, y: 183 - view.selection.minY),
                          scale: 2, viewHeight: view.selection.height) ?? "nil"
  let expected = coverColor.usingColorSpace(.sRGB)!
  let close = { (hex: String) -> Bool in
    guard hex.count == 7, let v = Int(hex.dropFirst(), radix: 16) else { return false }
    let parts = [(v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]
    let want = [expected.redComponent, expected.greenComponent, expected.blueComponent].map { Int(($0 * 255).rounded()) }
    return zip(parts, want).allSatisfy { abs($0 - $1) <= 2 }
  }
  check(close(coverHex), "solid cover color \(coverHex)")
  // The pixelated box mosaic hides the text: its blocks differ from the original pixels there.
  let original = pixelHex(image, at: CGPoint(x: 120, y: 182), scale: 2, viewHeight: CGFloat(side))
  let blurred = pixelHex(export, at: CGPoint(x: 120 - view.selection.minX, y: 182 - view.selection.minY),
                         scale: 2, viewHeight: view.selection.height)
  check(blurred != nil && original != blurred, "box mosaic changes pixels")
  // A mosaic placed over a cover later must not bring the covered pixels back.
  var overMosaic = Annotation(tool: .mosaic, a: CGPoint(x: 300, y: 160), b: CGPoint(x: 400, y: 205), color: palette[0], width: 26)
  overMosaic.brush = false
  if let layered = renderSelection(view.selection, frozen: frozen, annotations: view.annotations + [overMosaic]) {
    let layeredHex = pixelHex(layered, at: CGPoint(x: 345 - view.selection.minX, y: 183 - view.selection.minY),
                              scale: 2, viewHeight: view.selection.height) ?? "nil"
    check(close(layeredHex), "cover stays on top of a later mosaic \(layeredHex)")
  } else {
    check(false, "layered render")
  }

  view.snapshot()
  view.annotations.remove(at: 7) // delete marker 1, then renumber
  view.renumberMarkers()
  check(view.annotations.last(where: { $0.tool == .marker })?.text == "1", "renumber markers")
  check(view.nextMarkerNumber == 2, "next marker number")
  view.undo()
  check(view.annotations.count == items.count, "undo restores")
  view.redo()
  check(view.annotations.count == items.count - 1, "redo reapplies")

  // ⌥+arrows extend the edge in the arrow's direction; the opposite edge stays put.
  let before = view.selection
  view.nudge(123, step: 1, resize: true) // ←
  check(view.selection.minX == before.minX - 1 && view.selection.maxX == before.maxX, "resize left edge")
  view.nudge(125, step: 1, resize: true) // ↓
  check(view.selection.minY == before.minY - 1 && view.selection.maxY == before.maxY, "resize bottom edge")
  view.nudge(124, step: 1, resize: true) // →
  check(view.selection.maxX == before.maxX + 1, "resize right edge")
  view.nudge(126, step: 1, resize: true) // ↑
  check(view.selection.maxY == before.maxY + 1 && view.selection.minY == before.minY - 1, "resize top edge")
  view.selection = before

  // Clicking an annotation without moving it must keep the redo history.
  view.snapshot(); view.annotations.append(items[0]); view.undo()
  check(!view.future.isEmpty, "redo available")
  view.selected = nil
  let click = NSEvent.mouseEvent(with: .leftMouseDown, location: CGPoint(x: 170, y: 222), modifierFlags: [],
                                 timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
  let release = NSEvent.mouseEvent(with: .leftMouseUp, location: CGPoint(x: 170, y: 222), modifierFlags: [],
                                   timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
  view.tool = nil
  view.mouseDown(with: click)
  view.mouseUp(with: release)
  check(view.selected == 0, "click selects annotation")
  check(!view.future.isEmpty, "click keeps redo history")

  let moved = translated(items[0], dx: 10, dy: -5)
  check(moved.a == CGPoint(x: 100, y: 195) && moved.b == CGPoint(x: 180, y: 240), "translate")
  check(view.constrained(from: .zero, to: CGPoint(x: 10, y: 3), tool: .rect) == CGPoint(x: 10, y: 10), "shift square")

  let pixel = pixelHex(image, at: CGPoint(x: 10, y: 390), scale: 2, viewHeight: CGFloat(side))
  check(pixel == "#FFFFFF", "pixel color \(pixel ?? "nil")")

  // Text started at the bottom-right is moved onto the canvas, and committing keeps it there.
  view.openTextField(at: CGPoint(x: 635, y: 5), text: "Edge", color: palette[0], fontSize: 20)
  if let field = view.textField {
    check(view.bounds.contains(field.frame), "text field stays on screen")
  }
  view.commitText()
  if let last = view.annotations.last, last.tool == .text {
    check(view.bounds.contains(textRect(last)), "text anchor stays on screen")
  } else {
    check(false, "text anchor stays on screen")
  }

  let toggle = ToolButton(tip: "Test", keys: "T")
  check(toggle.isAccessibilityElement(), "tool button is an accessibility element")
  check(toggle.accessibilityLabel() == "Test (T)", "tool button accessibility label")
  toggle.active = true
  check(toggle.accessibilityValue() as? String == tr("已选择", "Selected"), "toggle accessibility value")
  toggle.enabledLook = false
  check(!toggle.isEnabled, "disabled button is inert")

  // Keyboard-only selection: Return picks the window under the pointer.
  let hoveredWindow = CGRect(x: 10, y: 20, width: 100, height: 120)
  let keyboardView = OverlayView(frozen: frozen, windows: [hoveredWindow])
  check(keyboardView.isAccessibilityElement(), "canvas is an accessibility element")
  check(keyboardView.accessibilityRole() == .group, "canvas accessibility role")
  keyboardView.pointer = CGPoint(x: 50, y: 60)
  keyboardView.selectHoveredOrDisplay()
  check(keyboardView.phase == .editing && keyboardView.selection == hoveredWindow, "keyboard selects hovered window")
  check(keyboardView.accessibilityValue() as? String == tr("已选区域 200×240 像素", "Selected region 200 by 240 pixels"), "canvas selection size")

  let hotkey = GlobalHotkey()
  check(!hotkey.register(key: "A", modifiers: []).ok, "plain letter refused")
  check(hotkey.register(key: "F13x", modifiers: ["option"]).ok == false, "unknown key refused")
  check(hotkey.register(key: "", modifiers: []).ok, "hotkey off")

  if problems.isEmpty {
    print("selftest: ok \(export.width)x\(export.height)")
  } else {
    fail("selftest failed: " + problems.joined(separator: ", "))
  }
}
