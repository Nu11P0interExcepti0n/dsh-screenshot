// Drawing, hit testing and export for annotations.
import AppKit
import CoreGraphics

// MARK: - Mosaic

/// Mosaic over a rectangle or along a brush path, using the display's pre-pixelated image;
/// or an opaque cover over a rectangle.
func drawMosaic(_ item: Annotation, frozen: Frozen, in context: CGContext) {
  if item.solid {
    let r = normalized(item.a, item.b)
    guard r.width >= 2, r.height >= 2 else { return }
    context.saveGState()
    context.setShouldAntialias(false)
    context.setFillColor(coverColor.cgColor)
    context.fill(r.integral)
    context.restoreGState()
    return
  }
  guard let pixelated = frozen.pixelated else { return }
  if item.brush {
    guard let first = item.points.first else { return }
    // Paint the stroke opaque in a layer, then keep the pixelated image only where it painted.
    // A stroked-outline clip would cancel out where the path overlaps itself.
    // Without antialiasing, the stroke's edge holds no partly blended original pixels.
    context.saveGState()
    context.setShouldAntialias(false)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.setStrokeColor(CGColor(gray: 0, alpha: 1))
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.setLineWidth(item.width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    if item.points.count == 1 {
      let r = item.width / 2
      context.fillEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: item.width, height: item.width))
    } else {
      context.addLines(between: item.points)
      context.strokePath()
    }
    context.setBlendMode(.sourceIn)
    context.interpolationQuality = .none
    context.draw(pixelated, in: frozen.pixelatedFrame)
    context.endTransparencyLayer()
    context.restoreGState()
    return
  }
  let r = normalized(item.a, item.b)
  guard r.width >= 2, r.height >= 2 else { return }
  context.saveGState()
  context.clip(to: r)
  context.interpolationQuality = .none
  context.draw(pixelated, in: frozen.pixelatedFrame)
  context.restoreGState()
}

// MARK: - Shapes

func drawArrow(from a: CGPoint, to b: CGPoint, color: NSColor, width: CGFloat, in context: CGContext) {
  let dx = b.x - a.x, dy = b.y - a.y
  let length = hypot(dx, dy)
  guard length > 2 else { return }
  let ux = dx / length, uy = dy / length
  let head = min(max(width * 5, 12), length * 0.6)
  let spread = head * 0.55
  let base = CGPoint(x: b.x - ux * head, y: b.y - uy * head)
  context.saveGState()
  context.setStrokeColor(color.cgColor)
  context.setFillColor(color.cgColor)
  context.setLineWidth(width)
  context.setLineCap(.round)
  context.move(to: a)
  context.addLine(to: CGPoint(x: b.x - ux * head * 0.7, y: b.y - uy * head * 0.7))
  context.strokePath()
  context.move(to: b)
  context.addLine(to: CGPoint(x: base.x - uy * spread, y: base.y + ux * spread))
  context.addLine(to: CGPoint(x: base.x + uy * spread, y: base.y - ux * spread))
  context.closePath()
  context.fillPath()
  context.restoreGState()
}

/// A filled circle with its number; dark digits on light fills, white digits otherwise.
func drawMarker(_ item: Annotation, in context: CGContext) {
  let r = item.width
  let circle = CGRect(x: item.a.x - r, y: item.a.y - r, width: r * 2, height: r * 2)
  context.saveGState()
  context.setFillColor(item.color.cgColor)
  context.fillEllipse(in: circle)
  context.setStrokeColor(NSColor(white: 1, alpha: 0.9).cgColor)
  context.setLineWidth(1.5)
  context.strokeEllipse(in: circle.insetBy(dx: 0.75, dy: 0.75))
  context.restoreGState()
  let rgb = item.color.usingColorSpace(.sRGB) ?? item.color
  let light = 0.299 * rgb.redComponent + 0.587 * rgb.greenComponent + 0.114 * rgb.blueComponent > 0.7
  let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: r * 1.15, weight: .bold),
    .foregroundColor: light ? NSColor(white: 0.1, alpha: 1) : NSColor.white,
  ]
  let label = item.text as NSString
  let size = label.size(withAttributes: attrs)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  label.draw(at: CGPoint(x: item.a.x - size.width / 2, y: item.a.y - size.height / 2), withAttributes: attrs)
  NSGraphicsContext.restoreGraphicsState()
}

func drawAnnotation(_ item: Annotation, frozen: Frozen, in context: CGContext) {
  switch item.tool {
  case .rect, .ellipse:
    let r = normalized(item.a, item.b)
    guard r.width > 1 || r.height > 1 else { return }
    context.saveGState()
    context.setStrokeColor(item.color.cgColor)
    context.setLineWidth(item.width)
    context.setLineJoin(.round)
    let inset = r.insetBy(dx: item.width / 2, dy: item.width / 2)
    if item.tool == .rect { context.stroke(inset) } else { context.strokeEllipse(in: inset) }
    context.restoreGState()
  case .arrow:
    drawArrow(from: item.a, to: item.b, color: item.color, width: item.width, in: context)
  case .pen:
    guard item.points.count > 1 else { return }
    context.saveGState()
    context.setStrokeColor(item.color.cgColor)
    context.setLineWidth(item.width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.addLines(between: item.points)
    context.strokePath()
    context.restoreGState()
  case .mosaic:
    drawMosaic(item, frozen: frozen, in: context)
  case .marker:
    drawMarker(item, in: context)
  case .text:
    guard !item.text.isEmpty else { return }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    (item.text as NSString).draw(with: textRect(item), options: [.usesLineFragmentOrigin], attributes: textAttributes(item))
    NSGraphicsContext.restoreGraphicsState()
  }
}

// MARK: - Hit testing and editing geometry

/// The box shown around a selected annotation, in global points.
func annotationBounds(_ item: Annotation) -> CGRect {
  switch item.tool {
  case .rect, .ellipse, .arrow: return normalized(item.a, item.b)
  case .pen: return boundingBox(item.points)
  case .mosaic: return item.brush ? boundingBox(item.points).insetBy(dx: -item.width / 2, dy: -item.width / 2) : normalized(item.a, item.b)
  case .marker: return CGRect(x: item.a.x - item.width, y: item.a.y - item.width, width: item.width * 2, height: item.width * 2)
  case .text: return textRect(item)
  }
}

/// Whether `p` (global points) touches the annotation; `slop` widens thin strokes.
func hits(_ item: Annotation, _ p: CGPoint, slop: CGFloat = 5) -> Bool {
  let reach = item.width / 2 + slop
  switch item.tool {
  case .rect:
    let r = normalized(item.a, item.b)
    return r.insetBy(dx: -reach, dy: -reach).contains(p) && !r.insetBy(dx: reach, dy: reach).contains(p)
  case .ellipse:
    let r = normalized(item.a, item.b)
    guard r.width > 0, r.height > 0 else { return false }
    let nx = (p.x - r.midX) / (r.width / 2), ny = (p.y - r.midY) / (r.height / 2)
    let d = sqrt(nx * nx + ny * ny)
    return abs(d - 1) * min(r.width, r.height) / 2 <= reach
  case .arrow: return distance(p, toSegment: item.a, item.b) <= reach + 2
  case .pen: return distance(p, toPolyline: item.points) <= reach
  case .mosaic:
    return item.brush ? distance(p, toPolyline: item.points) <= item.width / 2 + 2 : normalized(item.a, item.b).contains(p)
  case .marker: return hypot(p.x - item.a.x, p.y - item.a.y) <= item.width + 3
  case .text: return textRect(item).insetBy(dx: -4, dy: -4).contains(p)
  }
}

/// Index of the topmost annotation under `p`, or nil.
func topAnnotation(at p: CGPoint, in items: [Annotation]) -> Int? {
  // Solid covers are painted last, so they also receive clicks first.
  paintOrderIndices(items).reversed().first { hits(items[$0], p) }
}

func translated(_ item: Annotation, dx: CGFloat, dy: CGFloat) -> Annotation {
  var copy = item
  copy.a.x += dx; copy.a.y += dy
  copy.b.x += dx; copy.b.y += dy
  copy.points = copy.points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
  return copy
}

/// Annotations with two defining points expose them as drag handles.
func endpointHandles(_ item: Annotation) -> [CGPoint]? {
  switch item.tool {
  case .rect, .ellipse, .arrow: return [item.a, item.b]
  case .mosaic: return item.brush ? nil : [item.a, item.b]
  default: return nil
  }
}

// MARK: - Export

/**
 * Annotations in drawing order: solid covers last. A pixelated mosaic is drawn from the original
 * pixels, so one placed over a cover later would bring the covered text back as a recoverable mosaic.
 */
func paintOrderIndices(_ annotations: [Annotation]) -> [Int] {
  annotations.indices.filter { !(annotations[$0].tool == .mosaic && annotations[$0].solid) }
    + annotations.indices.filter { annotations[$0].tool == .mosaic && annotations[$0].solid }
}

func paintOrder(_ annotations: [Annotation]) -> [Annotation] {
  paintOrderIndices(annotations).map { annotations[$0] }
}

/// The selected region with annotations, at the display's full pixel resolution.
func renderSelection(_ selection: CGRect, frozen: Frozen, annotations: [Annotation]) -> CGImage? {
  let scale = frozen.scale
  let width = Int((selection.width * scale).rounded()), height = Int((selection.height * scale).rounded())
  guard width > 0, height > 0,
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: frozen.image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
  context.scaleBy(x: scale, y: scale)
  context.translateBy(x: -selection.minX, y: -selection.minY)
  context.interpolationQuality = .high
  context.draw(frozen.image, in: frozen.frame)
  context.clip(to: selection)
  for item in paintOrder(annotations) { drawAnnotation(item, frozen: frozen, in: context) }
  return context.makeImage()
}

func pngData(_ image: CGImage) -> Data? {
  NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
}
