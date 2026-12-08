// The overlay view: state, toolbar wiring, history and drawing. Input handling is in OverlayInput.swift.
import AppKit

final class OverlayView: NSView, NSTextFieldDelegate {
  enum Phase { case selecting, editing }
  enum Drag {
    case none
    case select(CGPoint)
    case move(CGPoint, CGRect)
    case resize(Int, CGRect)
    case draw
    case moveItem(CGPoint, Annotation)
    /// Dragging one endpoint; the annotations as they were before the drag, for undo.
    case endpoint(Int, [Annotation])
  }

  let frozen: Frozen
  let windows: [CGRect]
  var phase = Phase.selecting
  var selection = CGRect.zero
  var hover: CGRect?
  var drag = Drag.none
  var pointer = CGPoint(x: -10_000, y: -10_000)
  /// nil means the select/move pointer: click a placed annotation to edit it.
  var tool: Tool?
  var colorIndex = Prefs.colorIndex
  var mosaicBrush = Prefs.mosaicBrush
  var annotations: [Annotation] = []
  var current: Annotation?
  /// The placed annotation being edited (moved, resized, recolored or deleted).
  var selected: Int?
  var history: [[Annotation]] = []
  var future: [[Annotation]] = []
  var textField: NSTextField?
  var textAnchor = CGPoint.zero
  /// When editing an existing text, its index; committing replaces it.
  var editingTextIndex: Int?
  var notice: (text: String, until: Date)?

  let toolbar = Panel()
  let optionsRow = Panel()
  var toolButtons: [Tool: ToolButton] = [:]
  var swatches: [ToolButton] = []
  var sizeButtons: [ToolButton] = []
  var modeButtons: [ToolButton] = []
  var undoButton: ToolButton!
  var redoButton: ToolButton!
  var deleteButton: ToolButton!
  var finish: (String) -> Void = { _ in }
  var onStartSelection: () -> Void = {}

  init(frozen: Frozen, windows: [CGRect]) {
    self.frozen = frozen
    self.windows = windows
    super.init(frame: CGRect(origin: .zero, size: frozen.frame.size))
    buildToolbar()
  }
  required init?(coder: NSCoder) { fatalError() }

  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var isFlipped: Bool { false }

  var origin: CGPoint { frozen.frame.origin }
  var color: NSColor { palette[colorIndex] }
  func local(_ global: CGRect) -> CGRect { global.offsetBy(dx: -origin.x, dy: -origin.y) }
  func localPoint(_ global: CGPoint) -> CGPoint { CGPoint(x: global.x - origin.x, y: global.y - origin.y) }
  func global(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + origin.x, y: p.y + origin.y) }
  func clampToScreen(_ r: CGRect) -> CGRect { r.intersection(frozen.frame) }

  /// The tool whose options the second row shows: the selected annotation's, else the active tool.
  var optionsTool: Tool? {
    if let i = selected, annotations.indices.contains(i) { return annotations[i].tool }
    return tool
  }

  // MARK: Toolbar

  func buildToolbar() {
    toolbar.isHidden = true
    addSubview(toolbar)
    let specs: [(Tool, String)] = [
      (.rect, tr("矩形 (R)", "Rectangle (R)")), (.ellipse, tr("椭圆 (O)", "Ellipse (O)")),
      (.arrow, tr("箭头 (A)", "Arrow (A)")), (.pen, tr("画笔 (P)", "Pen (P)")),
      (.mosaic, tr("马赛克 (M)", "Mosaic (M)")), (.text, tr("文字 (T)", "Text (T)")),
      (.marker, tr("序号 (N)", "Number (N)")),
    ]
    var items: [NSView] = []
    for (kind, tip) in specs {
      let button = ToolButton(tip: tip)
      button.glyph = Glyph.forTool(kind)
      button.onPress = { [weak self] in self?.select(tool: kind) }
      toolButtons[kind] = button
      items.append(button)
    }
    items.append(separatorView())
    undoButton = ToolButton(tip: tr("撤销 (⌘Z)", "Undo (⌘Z)"))
    undoButton.glyph = Glyph.undo
    undoButton.onPress = { [weak self] in self?.undo() }
    redoButton = ToolButton(tip: tr("重做 (⇧⌘Z)", "Redo (⇧⌘Z)"))
    redoButton.glyph = Glyph.redo
    redoButton.onPress = { [weak self] in self?.redo() }
    items.append(contentsOf: [undoButton, redoButton, separatorView()])
    let save = ToolButton(tip: tr("保存到“下载”文件夹 (⌘S)", "Save to Downloads (⌘S)"))
    save.glyph = Glyph.save
    save.onPress = { [weak self] in self?.complete("save") }
    let copy = ToolButton(tip: tr("复制到剪贴板 (⌘C)", "Copy to clipboard (⌘C)"))
    copy.glyph = Glyph.copy
    copy.onPress = { [weak self] in self?.complete("copy") }
    let cancel = ToolButton(tip: tr("退出截图 (Esc)", "Cancel (Esc)"))
    cancel.glyph = Glyph.close
    cancel.onPress = { [weak self] in self?.finish("cancel") }
    let send = SendButton(title: tr("发送", "Send"), tip: tr("添加到输入框 (Enter)", "Add to the composer (Enter)"))
    send.onPress = { [weak self] in self?.complete("send") }
    items.append(contentsOf: [save, copy, cancel, send])
    pack(items, into: toolbar)
    optionsRow.isHidden = true
    addSubview(optionsRow)
    rebuildOptions()
  }

  /// The second row depends on the tool: sizes always, mosaic mode for mosaic, colors except for mosaic.
  func rebuildOptions() {
    optionsRow.subviews.forEach { $0.removeFromSuperview() }
    sizeButtons.removeAll(); swatches.removeAll(); modeButtons.removeAll()
    guard let kind = optionsTool else { return }
    var items: [NSView] = []
    if kind == .mosaic {
      let brush = ToolButton(tip: tr("涂抹", "Brush"))
      brush.glyph = Glyph.brushMode
      brush.onPress = { [weak self] in self?.setMosaicBrush(true) }
      let rect = ToolButton(tip: tr("框选", "Rectangle"))
      rect.glyph = Glyph.rectMode
      rect.onPress = { [weak self] in self?.setMosaicBrush(false) }
      modeButtons = [brush, rect]
      items.append(contentsOf: [brush, rect, separatorView()])
    }
    let names = [tr("小", "Small"), tr("中", "Medium"), tr("大", "Large")]
    for index in 0..<3 {
      let b = ToolButton(tip: names[index], width: 28)
      b.glyph = Glyph.size(index, tool: kind)
      b.onPress = { [weak self] in self?.select(size: index) }
      sizeButtons.append(b)
      items.append(b)
    }
    if kind != .mosaic {
      items.append(separatorView())
      for (index, value) in palette.enumerated() {
        let b = ToolButton(tip: tr("颜色", "Color"), width: 28)
        b.swatch = value
        b.onPress = { [weak self] in self?.select(colorIndex: index) }
        swatches.append(b)
        items.append(b)
      }
    }
    if selected != nil {
      items.append(separatorView())
      deleteButton = ToolButton(tip: tr("删除 (Delete)", "Delete (Delete)"))
      deleteButton.glyph = Glyph.trash
      deleteButton.onPress = { [weak self] in self?.deleteSelected() }
      items.append(deleteButton)
    }
    pack(items, into: optionsRow, leading: 6)
  }

  func refreshToolbar() {
    for (kind, button) in toolButtons { button.active = kind == tool }
    let kind = optionsTool
    let item = selected.flatMap { annotations.indices.contains($0) ? annotations[$0] : nil }
    let activeSize = item.map(sizeIndex(of:)) ?? kind.map(Prefs.size(for:)) ?? 1
    for (index, b) in sizeButtons.enumerated() { b.active = index == activeSize }
    let activeColor = item.flatMap { found in palette.firstIndex { $0 == found.color } } ?? colorIndex
    for (index, b) in swatches.enumerated() { b.active = index == activeColor }
    let brush = item?.tool == .mosaic ? item!.brush : mosaicBrush
    if modeButtons.count == 2 { modeButtons[0].active = brush; modeButtons[1].active = !brush }
    undoButton.enabledLook = !history.isEmpty
    redoButton.enabledLook = !future.isEmpty
    optionsRow.isHidden = !(phase == .editing && kind != nil)
  }

  func layoutToolbar() {
    guard phase == .editing else { toolbar.isHidden = true; optionsRow.isHidden = true; return }
    toolbar.isHidden = false
    let s = local(selection)
    let size = toolbar.frame.size
    var y = s.minY - size.height - 8
    if y < 8 { y = s.maxY + 8 }
    if y + size.height > bounds.height - 8 { y = max(8, s.minY + 8) }
    let x = min(max(8, s.maxX - size.width), bounds.width - size.width - 8)
    toolbar.frame.origin = CGPoint(x: x, y: y)
    let below = y < s.minY
    let ry = below ? y - optionsRow.frame.height - 6 : y + size.height + 6
    optionsRow.frame.origin = CGPoint(x: min(max(8, x), bounds.width - optionsRow.frame.width - 8),
                                      y: min(max(8, ry), bounds.height - optionsRow.frame.height - 8))
    refreshToolbar()
  }

  // MARK: Tool and option changes

  func select(tool kind: Tool?) {
    commitText()
    selected = nil
    tool = (kind == tool) ? nil : kind
    rebuildOptions()
    layoutToolbar()
    needsDisplay = true
  }

  func select(colorIndex index: Int) {
    colorIndex = index
    Prefs.colorIndex = index
    if let i = selected, annotations.indices.contains(i), annotations[i].tool != .mosaic {
      mutateSelected { $0.color = palette[index] }
    }
    textField?.textColor = palette[index]
    refreshToolbar()
  }

  func select(size index: Int) {
    if let i = selected, annotations.indices.contains(i) {
      let kind = annotations[i].tool
      mutateSelected { item in
        if kind == .text { item.fontSize = sizeValue(.text, index) } else { item.width = sizeValue(kind, index) }
      }
      Prefs.setSize(index, for: kind)
    } else if let kind = tool {
      Prefs.setSize(index, for: kind)
      if kind == .text, let field = textField {
        field.font = NSFont.systemFont(ofSize: sizeValue(.text, index), weight: .medium)
        fitTextField()
      }
    }
    refreshToolbar()
  }

  func setMosaicBrush(_ brush: Bool) {
    mosaicBrush = brush
    Prefs.mosaicBrush = brush
    refreshToolbar()
  }

  // MARK: History

  /// Record the current annotations before a change, so ⌘Z can restore them.
  func snapshot() { record(annotations) }

  /// Record a state from before a change that already happened (a finished drag).
  func record(_ state: [Annotation]) {
    history.append(state)
    if history.count > 100 { history.removeFirst() }
    future.removeAll()
  }

  func mutateSelected(_ change: (inout Annotation) -> Void) {
    guard let i = selected, annotations.indices.contains(i) else { return }
    snapshot()
    change(&annotations[i])
    needsDisplay = true
  }

  func undo() {
    if textField != nil { cancelText(); return }
    guard let previous = history.popLast() else { return }
    future.append(annotations)
    annotations = previous
    selected = nil
    rebuildOptions(); layoutToolbar(); needsDisplay = true
  }

  func redo() {
    guard let next = future.popLast() else { return }
    history.append(annotations)
    annotations = next
    selected = nil
    rebuildOptions(); layoutToolbar(); needsDisplay = true
  }

  func deleteSelected() {
    guard let i = selected, annotations.indices.contains(i) else { return }
    snapshot()
    annotations.remove(at: i)
    selected = nil
    renumberMarkers()
    rebuildOptions(); layoutToolbar(); needsDisplay = true
  }

  /// Markers stay 1, 2, 3… in placement order after a deletion.
  func renumberMarkers() {
    var n = 1
    for i in annotations.indices where annotations[i].tool == .marker {
      annotations[i].text = String(n)
      n += 1
    }
  }

  var nextMarkerNumber: Int { annotations.filter { $0.tool == .marker }.count + 1 }

  func complete(_ action: String) {
    commitText()
    guard phase == .editing, selection.width >= 2, selection.height >= 2 else { return }
    finish(action)
  }

  func reset() {
    cancelText()
    phase = .selecting
    selection = .zero
    annotations.removeAll(); history.removeAll(); future.removeAll()
    current = nil; selected = nil; tool = nil
    drag = .none
    rebuildOptions()
    layoutToolbar()
    needsDisplay = true
  }

  func enterEditing() {
    phase = .editing
    hover = nil
    layoutToolbar()
    window?.makeFirstResponder(self)
  }

  func flash(_ text: String) {
    notice = (text, Date().addingTimeInterval(1.6))
    needsDisplay = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in self?.needsDisplay = true }
  }

  // MARK: Handles

  func handleRects() -> [CGRect] {
    let s = local(selection)
    let points = [
      CGPoint(x: s.minX, y: s.minY), CGPoint(x: s.midX, y: s.minY), CGPoint(x: s.maxX, y: s.minY),
      CGPoint(x: s.maxX, y: s.midY), CGPoint(x: s.maxX, y: s.maxY), CGPoint(x: s.midX, y: s.maxY),
      CGPoint(x: s.minX, y: s.maxY), CGPoint(x: s.minX, y: s.midY),
    ]
    return points.map { CGRect(x: $0.x - 4, y: $0.y - 4, width: 8, height: 8) }
  }

  func handle(at point: CGPoint) -> Int? {
    guard phase == .editing else { return nil }
    return handleRects().firstIndex { $0.insetBy(dx: -5, dy: -5).contains(point) }
  }

  /// Endpoint handle of the selected annotation under `p` (view points).
  func endpoint(at p: CGPoint) -> Int? {
    guard let i = selected, annotations.indices.contains(i), let points = endpointHandles(annotations[i]) else { return nil }
    return points.firstIndex { hypot(localPoint($0).x - p.x, localPoint($0).y - p.y) <= 8 }
  }

  func resized(_ start: CGRect, handle: Int, to p: CGPoint) -> CGRect {
    var minX = start.minX, maxX = start.maxX, minY = start.minY, maxY = start.maxY
    switch handle {
    case 0: minX = p.x; minY = p.y
    case 1: minY = p.y
    case 2: maxX = p.x; minY = p.y
    case 3: maxX = p.x
    case 4: maxX = p.x; maxY = p.y
    case 5: maxY = p.y
    case 6: minX = p.x; maxY = p.y
    default: minX = p.x
    }
    return normalized(CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: maxY))
  }

  func updateHover() {
    let g = global(pointer)
    hover = windows.first { $0.contains(g) }.map(clampToScreen).flatMap { $0.isEmpty ? nil : $0 }
  }

  // MARK: Drawing

  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    context.interpolationQuality = .high
    context.draw(frozen.image, in: bounds)

    let chosen = phase == .editing || selection.width > 0
    let shown: CGRect? = chosen ? local(selection) : hover.map { local($0) }
    context.saveGState()
    context.setFillColor(NSColor(white: 0, alpha: 0.45).cgColor)
    context.addRect(bounds)
    if let s = shown, s.width > 0, s.height > 0 { context.addRect(s) }
    context.fillPath(using: .evenOdd)
    context.restoreGState()

    if phase == .editing {
      context.saveGState()
      context.clip(to: local(selection))
      context.translateBy(x: -origin.x, y: -origin.y)
      for (index, item) in annotations.enumerated() where index != editingTextIndex {
        drawAnnotation(item, frozen: frozen, in: context)
      }
      if let current { drawAnnotation(current, frozen: frozen, in: context) }
      context.restoreGState()
      drawSelectedAnnotation(in: context)
      drawBrushCursor(in: context)
    }

    if let s = shown, s.width > 0, s.height > 0 {
      // Two-tone edge: a dark outline keeps the accent line visible on light and dark content.
      context.setStrokeColor(NSColor(white: 0, alpha: 0.55).cgColor)
      context.setLineWidth(4)
      context.stroke(s.insetBy(dx: -2, dy: -2))
      context.setStrokeColor(accent.cgColor)
      context.setLineWidth(2)
      context.stroke(s.insetBy(dx: -1, dy: -1))
      if chosen {
        for r in handleRects() {
          context.setFillColor(NSColor.white.cgColor)
          context.fill(r)
          context.setStrokeColor(accent.cgColor)
          context.setLineWidth(1.5)
          context.stroke(r)
        }
        drawSizeLabel(for: s)
      }
    }

    var resizing = false
    if case .resize = drag { resizing = true }
    if phase == .selecting && selection.width == 0 { drawHint() }
    if phase == .selecting || resizing { drawMagnifier(in: context) }
    drawNotice()
  }

  /// Dashed box and endpoint handles around the annotation being edited.
  func drawSelectedAnnotation(in context: CGContext) {
    guard let i = selected, annotations.indices.contains(i) else { return }
    let item = annotations[i]
    let pad = item.tool == .text || item.tool == .marker ? 4 : 4 + item.width / 2
    let box = local(annotationBounds(item)).insetBy(dx: -pad, dy: -pad)
    context.saveGState()
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(1)
    context.setLineDash(phase: 0, lengths: [4, 3])
    context.stroke(box)
    context.setStrokeColor(accent.cgColor)
    context.setLineDash(phase: 3.5, lengths: [4, 3])
    context.stroke(box)
    context.restoreGState()
    for p in endpointHandles(item) ?? [] {
      let q = localPoint(p)
      let r = CGRect(x: q.x - 5, y: q.y - 5, width: 10, height: 10)
      context.setFillColor(NSColor.white.cgColor)
      context.fillEllipse(in: r)
      context.setStrokeColor(accent.cgColor)
      context.setLineWidth(1.5)
      context.strokeEllipse(in: r)
    }
  }

  /// The mosaic brush shows its footprint under the pointer.
  func drawBrushCursor(in context: CGContext) {
    guard tool == .mosaic, mosaicBrush, selected == nil, local(selection).contains(pointer) else { return }
    let d = sizeValue(.mosaic, Prefs.size(for: .mosaic))
    let r = CGRect(x: pointer.x - d / 2, y: pointer.y - d / 2, width: d, height: d)
    context.setStrokeColor(NSColor(white: 0, alpha: 0.6).cgColor)
    context.setLineWidth(3)
    context.strokeEllipse(in: r)
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(1.2)
    context.strokeEllipse(in: r)
  }

  func drawLabel(_ text: String, in box: CGRect, font: NSFont, radius: CGFloat = 4) {
    NSColor(white: 0, alpha: 0.75).setFill()
    NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
    let size = (text as NSString).size(withAttributes: attrs)
    (text as NSString).draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2), withAttributes: attrs)
  }

  func drawSizeLabel(for s: CGRect) {
    let w = Int((selection.width * frozen.scale).rounded()), h = Int((selection.height * frozen.scale).rounded())
    let text = "\(w) × \(h)"
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let size = (text as NSString).size(withAttributes: [.font: font])
    var box = CGRect(x: s.minX, y: s.maxY + 6, width: size.width + 12, height: size.height + 6)
    if box.maxY > bounds.height - 4 { box.origin = CGPoint(x: s.minX + 6, y: s.maxY - box.height - 6) }
    drawLabel(text, in: box, font: font)
  }

  func drawHint() {
    let text = tr("拖动选择区域 · 单击选中窗口 · 放大镜里按 C 复制颜色 · Esc 退出",
                  "Drag to select · Click a window · Press C to copy the color · Esc to cancel")
    let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    let size = (text as NSString).size(withAttributes: [.font: font])
    let box = CGRect(x: bounds.midX - size.width / 2 - 12, y: bounds.maxY - 72, width: size.width + 24, height: size.height + 12)
    drawLabel(text, in: box, font: font, radius: 8)
  }

  func drawNotice() {
    guard let notice, notice.until > Date() else { return }
    let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    let size = (notice.text as NSString).size(withAttributes: [.font: font])
    let box = CGRect(x: bounds.midX - size.width / 2 - 14, y: bounds.midY - size.height / 2 - 8,
                     width: size.width + 28, height: size.height + 16)
    drawLabel(notice.text, in: box, font: font, radius: 8)
  }

  /// A zoomed view of the pixels under the pointer, with crosshair, coordinates and color value.
  func drawMagnifier(in context: CGContext) {
    guard bounds.contains(pointer) else { return }
    let zoom: CGFloat = 8, side: CGFloat = 112
    var box = CGRect(x: pointer.x + 22, y: pointer.y - side - 62, width: side, height: side)
    if box.maxX > bounds.width - 8 { box.origin.x = pointer.x - side - 22 }
    if box.minY < 48 { box.origin.y = pointer.y + 22 }
    let sourceSide = side / zoom * frozen.scale
    let px = CGRect(x: pointer.x * frozen.scale - sourceSide / 2,
                    y: CGFloat(frozen.image.height) - pointer.y * frozen.scale - sourceSide / 2,
                    width: sourceSide, height: sourceSide).integral
    context.saveGState()
    context.setFillColor(NSColor.black.cgColor)
    context.fill(box)
    if let crop = frozen.image.cropping(to: px) {
      context.interpolationQuality = .none
      context.draw(crop, in: box)
    }
    context.setStrokeColor(accent.withAlphaComponent(0.85).cgColor)
    context.setLineWidth(1)
    context.move(to: CGPoint(x: box.midX, y: box.minY)); context.addLine(to: CGPoint(x: box.midX, y: box.maxY))
    context.move(to: CGPoint(x: box.minX, y: box.midY)); context.addLine(to: CGPoint(x: box.maxX, y: box.midY))
    context.strokePath()
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(2)
    context.stroke(box)
    context.restoreGState()
    let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    let coords = "\(Int(pointer.x * frozen.scale)), \(Int((bounds.height - pointer.y) * frozen.scale))"
    drawLabel(coords, in: CGRect(x: box.minX, y: box.minY - 20, width: side, height: 18), font: font, radius: 0)
    if let hex = pixelHex(frozen.image, at: pointer, scale: frozen.scale, viewHeight: bounds.height) {
      let row = CGRect(x: box.minX, y: box.minY - 40, width: side, height: 18)
      drawLabel("   \(hex)", in: row, font: font, radius: 0)
      if let swatch = NSColor(hex: hex) {
        swatch.setFill()
        NSBezierPath(rect: CGRect(x: row.minX + 6, y: row.minY + 4, width: 10, height: 10)).fill()
      }
    }
  }
}

extension NSColor {
  convenience init?(hex: String) {
    guard hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
    self.init(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
              blue: CGFloat(value & 0xFF) / 255, alpha: 1)
  }
}
