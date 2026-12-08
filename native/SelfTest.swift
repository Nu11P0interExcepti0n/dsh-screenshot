// Offscreen check: renders the overlay and an export with every tool, and checks hit testing and history.
import AppKit

func runSelfTest(directory: String) {
  let side = 400
  let context = CGContext(data: nil, width: side * 2, height: side * 2, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  // Synthetic screen: white top half with black text (to show the mosaic), dark bottom half.
  context.setFillColor(NSColor.white.cgColor); context.fill(CGRect(x: 0, y: side, width: side * 2, height: side))
  context.setFillColor(NSColor(white: 0.15, alpha: 1).cgColor); context.fill(CGRect(x: 0, y: 0, width: side * 2, height: side))
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  ("Sample text 0123456789 ABCDEFG" as NSString).draw(
    at: CGPoint(x: 150, y: 450),
    withAttributes: [.font: NSFont.systemFont(ofSize: 34, weight: .regular), .foregroundColor: NSColor.black])
  NSGraphicsContext.restoreGraphicsState()
  let image = context.makeImage()!
  guard let screen = NSScreen.main ?? NSScreen.screens.first else { fail("no screen") }
  let frozen = Frozen(screen: screen, frame: CGRect(x: 0, y: 0, width: side, height: side), image: image, scale: 2)
  let view = OverlayView(frozen: frozen, windows: [])
  view.frame = CGRect(x: 0, y: 0, width: side, height: side)
  view.selection = CGRect(x: 40, y: 110, width: 320, height: 250)

  var label = Annotation(tool: .text, a: CGPoint(x: 60, y: 345), b: .zero, color: palette[0], width: 3)
  label.text = tr("标注文字 Abc", "Label text Abc")
  label.fontSize = 22
  var brush = Annotation(tool: .mosaic, a: .zero, b: .zero, color: palette[0], width: 22)
  brush.brush = true
  brush.points = (0..<40).map { i in CGPoint(x: 175 + CGFloat(i) * 4, y: 230 + 3 * sin(CGFloat(i) / 4)) }
  var boxMosaic = Annotation(tool: .mosaic, a: CGPoint(x: 70, y: 220), b: CGPoint(x: 160, y: 242), color: palette[0], width: 22)
  boxMosaic.brush = false
  view.annotations = [
    brush, boxMosaic,
    Annotation(tool: .rect, a: CGPoint(x: 60, y: 130), b: CGPoint(x: 140, y: 175), color: palette[0], width: 3),
    Annotation(tool: .ellipse, a: CGPoint(x: 160, y: 130), b: CGPoint(x: 240, y: 178), color: palette[2], width: 3),
    Annotation(tool: .arrow, a: CGPoint(x: 260, y: 135), b: CGPoint(x: 335, y: 195), color: palette[3], width: 3),
    Annotation(tool: .pen, a: .zero, b: .zero, color: palette[1], width: 3,
               points: (0..<34).map { i in CGPoint(x: 60 + CGFloat(i) * 8, y: 290 + 12 * sin(CGFloat(i) / 3)) }),
    label,
  ]
  for (n, x) in [(1, 300.0), (2, 330.0)] {
    var marker = Annotation(tool: .marker, a: CGPoint(x: x, y: 330), b: .zero, color: palette[n == 1 ? 0 : 1], width: 11)
    marker.text = String(n)
    view.annotations.append(marker)
  }
  view.enterEditing()
  // Select the arrow to show the edit box and endpoint handles.
  view.selected = 4
  view.rebuildOptions()
  view.layoutToolbar()

  guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fail("no rep") }
  view.cacheDisplay(in: view.bounds, to: rep)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: directory + "/overlay.png"))
  let export = renderSelection(view.selection, frozen: frozen, annotations: view.annotations)!
  try! pngData(export)!.write(to: URL(fileURLWithPath: directory + "/export.png"))

  // Behavior checks.
  var problems: [String] = []
  func check(_ ok: Bool, _ name: String) { if !ok { problems.append(name) } }
  let items = view.annotations
  check(topAnnotation(at: CGPoint(x: 100, y: 130), in: items) == 2, "hit rect edge")
  check(topAnnotation(at: CGPoint(x: 100, y: 152), in: items) == nil, "miss rect interior")
  check(topAnnotation(at: CGPoint(x: 200, y: 130), in: items) == 3, "hit ellipse edge")
  check(topAnnotation(at: CGPoint(x: 297, y: 165), in: items) == 4, "hit arrow shaft")
  check(topAnnotation(at: CGPoint(x: 300, y: 330), in: items) == 7, "hit marker 1")
  check(topAnnotation(at: CGPoint(x: 80, y: 335), in: items) == 6, "hit text")
  check(topAnnotation(at: CGPoint(x: 200, y: 231), in: items) == 0, "hit mosaic brush")

  view.snapshot()
  view.annotations.remove(at: 7) // delete marker 1, then renumber
  view.renumberMarkers()
  check(view.annotations.last?.text == "1", "renumber markers")
  check(view.nextMarkerNumber == 2, "next marker number")
  view.undo()
  check(view.annotations.count == items.count, "undo restores")
  view.redo()
  check(view.annotations.count == items.count - 1, "redo reapplies")

  let moved = translated(items[2], dx: 10, dy: -5)
  check(moved.a == CGPoint(x: 70, y: 125) && moved.b == CGPoint(x: 150, y: 170), "translate")
  check(view.constrained(from: .zero, to: CGPoint(x: 10, y: 3), tool: .rect) == CGPoint(x: 10, y: 10), "shift square")

  let pixel = pixelHex(image, at: CGPoint(x: 10, y: 390), scale: 2, viewHeight: CGFloat(side))
  check(pixel == "#FFFFFF", "pixel color \(pixel ?? "nil")")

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
