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
  var mosaicMode = Prefs.mosaicMode
  var mosaicBrush: Bool { mosaicMode == .brush }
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
  /// When a right-click last asked to confirm discarding the annotations; a second one within 2 s does it.
  var discardAskedAt = Date.distantPast
  /// The toolbar button under the pointer; its tip is drawn by this view.
  var tipButton: ToolButton?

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
    setAccessibilityRole(.group)
    // A plain NSView is not an accessibility element unless this is explicit.
    setAccessibilityElement(true)
    setAccessibilityLabel(tr("截图编辑区域", "Screenshot editor"))
    setAccessibilityHelp(tr(
      "拖动框选，或单击选择窗口；也可以按回车选中指针下的窗口，没有窗口时选中整个屏幕。方向键移动指针或选区，按住 Option 调整选区大小。R 矩形，O 椭圆，A 箭头，P 画笔，M 打码，T 文字，N 序号。Command Z 撤销，Command Shift Z 重做，编辑时 Return 添加，Command C 复制，Command S 保存，Escape 退出。",
      "Drag to select a region, or click to select a window. Return also selects the window under the pointer, or the whole display when there is none. Arrow keys move the pointer or selection; hold Option to resize the selection. R rectangle, O ellipse, A arrow, P pen, M redact, T text, N number. Command Z undo, Command Shift Z redo, Return adds while editing, Command C copy, Command S save, Escape cancel."))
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

  /// Hover tips come from this view: a system tooltip would open under the overlay window.
  func wire(_ button: ToolButton) {
    button.onHover = { [weak self] b, on in
      guard let self else { return }
      if on { self.tipButton = b } else if self.tipButton === b { self.tipButton = nil }
      self.needsDisplay = true
    }
  }

  func buildToolbar() {
    toolbar.isHidden = true
    addSubview(toolbar)
    let specs: [(Tool, String, String)] = [
      (.rect, tr("矩形", "Rectangle"), "R"), (.ellipse, tr("椭圆", "Ellipse"), "O"),
      (.arrow, tr("箭头", "Arrow"), "A"), (.pen, tr("画笔", "Pen"), "P"),
      (.mosaic, tr("打码", "Redact"), "M"), (.text, tr("文字", "Text"), "T"),
      (.marker, tr("序号", "Number"), "N"),
    ]
    var items: [NSView] = []
    for (kind, tip, keys) in specs {
      let button = ToolButton(tip: tip, keys: keys)
      button.glyph = Glyph.forTool(kind)
      button.activeFill = accent
      button.onPress = { [weak self] in self?.select(tool: kind) }
      toolButtons[kind] = button
      items.append(button)
    }
    items.append(separatorView())
    undoButton = ToolButton(tip: tr("撤销", "Undo"), keys: "⌘Z")
    undoButton.glyph = Glyph.undo
    undoButton.onPress = { [weak self] in self?.undo() }
    redoButton = ToolButton(tip: tr("重做", "Redo"), keys: "⇧⌘Z")
    redoButton.glyph = Glyph.redo
    redoButton.onPress = { [weak self] in self?.redo() }
    items.append(contentsOf: [undoButton, redoButton, separatorView()])
    let save = ToolButton(tip: tr("保存到“下载”文件夹", "Save to Downloads"), keys: "⌘S")
    save.glyph = Glyph.save
    save.onPress = { [weak self] in self?.complete("save") }
    let copy = ToolButton(tip: tr("复制到剪贴板", "Copy to the clipboard"), keys: "⌘C")
    copy.glyph = Glyph.copy
    copy.onPress = { [weak self] in self?.complete("copy") }
    let cancel = ToolButton(tip: tr("退出截图", "Cancel"), keys: "Esc")
    cancel.glyph = Glyph.close
    cancel.onPress = { [weak self] in self?.finish("cancel") }
    // The image goes into the message being written, not to the model: "Add", not "Send".
    let send = SendButton(title: tr("添加", "Add"), tip: tr("添加到输入框", "Add to the message"), keys: "↩")
    send.onPress = { [weak self] in self?.complete("send") }
    // A gap keeps Cancel, which drops the whole capture, from sitting flush against Add.
    items.append(contentsOf: [save, copy, cancel, separatorView(), send])
    for case let button as ToolButton in items { wire(button) }
    pack(items, into: toolbar)
    optionsRow.isHidden = true
    addSubview(optionsRow)
    rebuildOptions()
  }

  /// The second row depends on the tool: sizes (not for a solid cover), mosaic modes for mosaic,
  /// colors except for mosaic.
  func rebuildOptions() {
    optionsRow.subviews.forEach { $0.removeFromSuperview() }
    sizeButtons.removeAll(); swatches.removeAll(); modeButtons.removeAll()
    guard let kind = optionsTool else { return }
    let item = selected.flatMap { annotations.indices.contains($0) ? annotations[$0] : nil }
    var items: [NSView] = []
    if kind == .mosaic {
      // A placed mosaic keeps its kind; the modes choose what the next one is.
      if item == nil {
        let specs: [(MosaicMode, String, (CGContext, CGRect) -> Void)] = [
          (.brush, tr("涂抹马赛克", "Pixelate with a brush"), Glyph.brushMode),
          (.rect, tr("框选马赛克", "Pixelate a box"), Glyph.rectMode),
          (.solid, tr("不透明遮挡：遮密码、密钥用这个", "Solid cover: use this for passwords and keys"), Glyph.solidMode),
        ]
        for (mode, tip, glyph) in specs {
          let b = ToolButton(tip: tip)
          b.glyph = glyph
          b.onPress = { [weak self] in self?.setMosaicMode(mode) }
          modeButtons.append(b)
          items.append(b)
        }
      }
    }
    // A solid cover is a box: it has no size.
    let solid = kind == .mosaic && (item.map { $0.solid } ?? (mosaicMode == .solid))
    let pixelBox = kind == .mosaic && (item.map { !$0.brush && !$0.solid } ?? (mosaicMode == .rect))
    if !solid && !pixelBox {
      if !items.isEmpty { items.append(separatorView()) }
      let names = [tr("细", "Thin"), tr("中", "Medium"), tr("粗", "Thick")]
      for index in 0..<3 {
        let b = ToolButton(tip: names[index], width: 28)
        b.glyph = Glyph.size(index, tool: kind)
        b.onPress = { [weak self] in self?.select(size: index) }
        sizeButtons.append(b)
        items.append(b)
      }
    }
    if kind != .mosaic {
      items.append(separatorView())
      let colorNames = [tr("红", "Red"), tr("黄", "Yellow"), tr("绿", "Green"), tr("蓝", "Blue"), tr("白", "White"), tr("黑", "Black")]
      for (index, value) in palette.enumerated() {
        let b = ToolButton(tip: index < colorNames.count ? colorNames[index] : tr("颜色", "Color"), keys: "\(index + 1)", width: 28)
        b.swatch = value
        b.onPress = { [weak self] in self?.select(colorIndex: index) }
        swatches.append(b)
        items.append(b)
      }
    }
    if selected != nil {
      if !items.isEmpty { items.append(separatorView()) }
      deleteButton = ToolButton(tip: tr("删除", "Delete"), keys: "⌫")
      deleteButton.glyph = Glyph.trash
      deleteButton.onPress = { [weak self] in self?.deleteSelected() }
      items.append(deleteButton)
    }
    for case let button as ToolButton in items { wire(button) }
    pack(items, into: optionsRow)
    optionsRow.isHidden = items.isEmpty || !(phase == .editing)
  }

  func refreshToolbar() {
    for (kind, button) in toolButtons { button.active = kind == tool }
    let kind = optionsTool
    let item = selected.flatMap { annotations.indices.contains($0) ? annotations[$0] : nil }
    let activeSize = item.map(sizeIndex(of:)) ?? kind.map(Prefs.size(for:)) ?? 1
    for (index, b) in sizeButtons.enumerated() { b.active = index == activeSize }
    let activeColor = item.flatMap { found in palette.firstIndex { $0 == found.color } } ?? colorIndex
    for (index, b) in swatches.enumerated() { b.active = index == activeColor }
    for (index, b) in modeButtons.enumerated() { b.active = MosaicMode.allCases[index] == mosaicMode }
    undoButton.enabledLook = !history.isEmpty
    redoButton.enabledLook = !future.isEmpty
    optionsRow.isHidden = !(phase == .editing && kind != nil && !optionsRow.subviews.isEmpty)
  }

  func layoutToolbar() {
    guard phase == .editing else { toolbar.isHidden = true; optionsRow.isHidden = true; updateAccessibilityValue(); return }
    toolbar.isHidden = false
    let s = local(selection)
    let size = toolbar.frame.size
    var y = s.minY - size.height - 10
    if y < 8 { y = s.maxY + 10 }
    if y + size.height > bounds.height - 8 { y = max(8, s.minY + 8) }
    let x = min(max(8, s.maxX - size.width), bounds.width - size.width - 8)
    toolbar.frame.origin = CGPoint(x: x, y: y)
    let below = y < s.minY
    let ry = below ? y - optionsRow.frame.height - 6 : y + size.height + 6
    optionsRow.frame.origin = CGPoint(x: min(max(8, x), bounds.width - optionsRow.frame.width - 8),
                                      y: min(max(8, ry), bounds.height - optionsRow.frame.height - 8))
    refreshToolbar()
    updateAccessibilityValue()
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

  func setMosaicMode(_ mode: MosaicMode) {
    mosaicMode = mode
    Prefs.mosaicMode = mode
    rebuildOptions()
    layoutToolbar()
    needsDisplay = true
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
    updateAccessibilityValue()
    layoutToolbar()
    window?.makeFirstResponder(self)
  }

  /// Keyboard equivalent of clicking the hovered window, or the whole display when the pointer
  /// is over no window. Arrow keys position the pointer first, so the whole flow works without a mouse.
  func selectHoveredOrDisplay() {
    onStartSelection()
    updateHover()
    selection = hover ?? frozen.frame
    enterEditing()
  }

  /// The selection's pixel size, exposed when VoiceOver lands on the canvas.
  func updateAccessibilityValue() {
    guard phase == .editing else {
      setAccessibilityValue(nil)
      return
    }
    let w = Int((selection.width * frozen.scale).rounded())
    let h = Int((selection.height * frozen.scale).rounded())
    setAccessibilityValue(tr("已选区域 \(w)×\(h) 像素", "Selected region \(w) by \(h) pixels"))
  }

  func flash(_ text: String) {
    notice = (text, Date().addingTimeInterval(1.6))
    needsDisplay = true
    if window != nil {
      let info: [NSAccessibility.NotificationUserInfoKey: Any] = [
        .announcement: text,
        .priority: NSAccessibilityPriorityLevel.high.rawValue,
      ]
      NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: info)
    }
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
      // Same order as the export: solid covers above everything, so the preview shows what is saved.
      var shownItems = annotations.enumerated().filter { $0.offset != editingTextIndex }.map(\.element)
      if let current { shownItems.append(current) }
      for item in paintOrder(shownItems) { drawAnnotation(item, frozen: frozen, in: context) }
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
    drawPanelShadows(in: context)
    drawTip()
    drawNotice()
  }

  /// Soft shadows under the visible toolbar rows, which draw over them as subviews.
  func drawPanelShadows(in context: CGContext) {
    for panel in [toolbar, optionsRow] where !panel.isHidden {
      context.saveGState()
      context.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: NSColor(white: 0, alpha: 0.45).cgColor)
      context.addPath(CGPath(roundedRect: panel.frame.insetBy(dx: 1, dy: 1), cornerWidth: 10, cornerHeight: 10, transform: nil))
      context.setFillColor(Ink.panel.cgColor)
      context.fillPath()
      context.restoreGState()
    }
  }

  /// The hovered button's name and its shortcut as a keycap, like the app's own tooltips,
  /// beside its row and clear of the other row.
  func drawTip() {
    guard let button = tipButton, let row = button.superview, !row.isHidden, row.superview === self else { return }
    let font = NSFont.systemFont(ofSize: 13, weight: .regular)
    let keyFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    let text = NSAttributedString(string: button.tip, attributes: [.font: font, .foregroundColor: NSColor(white: 1, alpha: 0.95)])
    let keyText = button.keys.map { NSAttributedString(string: $0, attributes: [.font: keyFont, .foregroundColor: NSColor(white: 1, alpha: 0.9)]) }
    let size = text.size()
    let keySize = keyText?.size() ?? .zero
    let keyWidth = keyText == nil ? 0 : max(16, ceil(keySize.width) + 6)
    let frame = button.convert(button.bounds, to: self)
    let width = ceil(size.width) + 14 + (keyText == nil ? 0 : 8 + keyWidth), height: CGFloat = 26
    let x = min(max(8, frame.midX - width / 2), bounds.width - width - 8)
    let other = [toolbar, optionsRow].first { $0 !== row && !$0.isHidden }?.frame
    let candidates = [CGRect(x: x, y: row.frame.maxY + 6, width: width, height: height),
                      CGRect(x: x, y: row.frame.minY - 6 - height, width: width, height: height)]
    let fits = { (r: CGRect) in r.minY >= 4 && r.maxY <= self.bounds.height - 4 && !(other?.intersects(r.insetBy(dx: 0, dy: -2)) ?? false) }
    let box = candidates.first(where: fits) ?? candidates[0]
    drawPlate(box, radius: 8)
    text.draw(at: CGPoint(x: box.minX + 7, y: box.midY - size.height / 2))
    if let keyText {
      let cap = CGRect(x: box.maxX - 5 - keyWidth, y: box.midY - 8, width: keyWidth, height: 16)
      NSColor(white: 1, alpha: 0.14).setFill()
      NSBezierPath(roundedRect: cap, xRadius: 4, yRadius: 4).fill()
      keyText.draw(at: CGPoint(x: cap.midX - keySize.width / 2, y: cap.midY - keySize.height / 2))
    }
  }

  /// The dark label plate behind every overlay text, with a hairline so it reads on dark content.
  func drawPlate(_ box: CGRect, radius: CGFloat) {
    let path = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
    Ink.label.setFill()
    path.fill()
    NSColor(white: 1, alpha: 0.1).setStroke()
    path.lineWidth = 1
    path.stroke()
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

  func drawLabel(_ text: String, in box: CGRect, font: NSFont, radius: CGFloat = 6) {
    drawPlate(box, radius: radius)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
    let size = (text as NSString).size(withAttributes: attrs)
    (text as NSString).draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2), withAttributes: attrs)
  }

  func drawSizeLabel(for s: CGRect) {
    let w = Int((selection.width * frozen.scale).rounded()), h = Int((selection.height * frozen.scale).rounded())
    let text = "\(w) × \(h)"
    let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    let size = (text as NSString).size(withAttributes: [.font: font])
    var box = CGRect(x: s.minX, y: s.maxY + 8, width: ceil(size.width) + 14, height: 22)
    if box.maxY > bounds.height - 4 { box.origin = CGPoint(x: s.minX + 6, y: s.maxY - box.height - 6) }
    drawLabel(text, in: box, font: font)
  }

  func drawHint() {
    let text = tr("拖动框选 · 单击或回车选窗口 · C 复制颜色 · Esc 退出",
                  "Drag to select · Click or Return for a window · C copies color · Esc cancels")
    let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    let size = (text as NSString).size(withAttributes: [.font: font])
    let height: CGFloat = 32
    let box = CGRect(x: bounds.midX - size.width / 2 - 16, y: bounds.maxY - 76, width: ceil(size.width) + 32, height: height)
    drawLabel(text, in: box, font: font, radius: height / 2)
  }

  func drawNotice() {
    guard let notice, notice.until > Date() else { return }
    let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    let size = (notice.text as NSString).size(withAttributes: [.font: font])
    let box = CGRect(x: bounds.midX - size.width / 2 - 16, y: bounds.midY - 18, width: ceil(size.width) + 32, height: 36)
    drawLabel(notice.text, in: box, font: font, radius: 10)
  }

  /// A zoomed view of the pixels under the pointer, with crosshair, coordinates and color value,
  /// in one rounded card.
  func drawMagnifier(in context: CGContext) {
    guard bounds.contains(pointer) else { return }
    let zoom: CGFloat = 8, side: CGFloat = 120, info: CGFloat = 42
    var card = CGRect(x: pointer.x + 22, y: pointer.y - side - info - 22, width: side, height: side + info)
    if card.maxX > bounds.width - 8 { card.origin.x = pointer.x - side - 22 }
    if card.minY < 8 { card.origin.y = pointer.y + 22 }
    let lens = CGRect(x: card.minX, y: card.minY + info, width: side, height: side)
    let shape = CGPath(roundedRect: card, cornerWidth: 10, cornerHeight: 10, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -3), blur: 14, color: NSColor(white: 0, alpha: 0.45).cgColor)
    context.addPath(shape)
    context.setFillColor(Ink.panel.cgColor)
    context.fillPath()
    context.restoreGState()

    let sourceSide = side / zoom * frozen.scale
    let px = CGRect(x: pointer.x * frozen.scale - sourceSide / 2,
                    y: CGFloat(frozen.image.height) - pointer.y * frozen.scale - sourceSide / 2,
                    width: sourceSide, height: sourceSide).integral
    context.saveGState()
    context.addPath(shape)
    context.clip()
    context.setFillColor(NSColor.black.cgColor)
    context.fill(lens)
    if let crop = frozen.image.cropping(to: px) {
      context.interpolationQuality = .none
      context.draw(crop, in: lens)
    }
    // Crosshair through the center pixel, and a box around that pixel.
    let cell = side / (sourceSide.rounded())
    let center = CGRect(x: lens.midX - cell / 2, y: lens.midY - cell / 2, width: cell, height: cell)
    context.setStrokeColor(accent.withAlphaComponent(0.6).cgColor)
    context.setLineWidth(1)
    context.move(to: CGPoint(x: lens.midX, y: lens.minY)); context.addLine(to: CGPoint(x: lens.midX, y: center.minY))
    context.move(to: CGPoint(x: lens.midX, y: center.maxY)); context.addLine(to: CGPoint(x: lens.midX, y: lens.maxY))
    context.move(to: CGPoint(x: lens.minX, y: lens.midY)); context.addLine(to: CGPoint(x: center.minX, y: lens.midY))
    context.move(to: CGPoint(x: center.maxX, y: lens.midY)); context.addLine(to: CGPoint(x: lens.maxX, y: lens.midY))
    context.strokePath()
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(1.2)
    context.stroke(center.insetBy(dx: -0.6, dy: -0.6))
    // The divider between the lens and the info rows.
    context.setFillColor(NSColor(white: 1, alpha: 0.12).cgColor)
    context.fill(CGRect(x: card.minX, y: lens.minY - 0.5, width: side, height: 0.5))
    context.restoreGState()
    context.saveGState()
    context.addPath(shape)
    context.setStrokeColor(NSColor(white: 1, alpha: 0.16).cgColor)
    context.setLineWidth(1)
    context.strokePath()
    context.restoreGState()

    let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    let bright: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 1, alpha: 0.92)]
    let coords = "\(Int(pointer.x * frozen.scale)), \(Int((bounds.height - pointer.y) * frozen.scale))"
    (coords as NSString).draw(at: CGPoint(x: card.minX + 10, y: card.minY + 23), withAttributes: bright)
    if let hex = pixelHex(frozen.image, at: pointer, scale: frozen.scale, viewHeight: bounds.height) {
      if let swatch = NSColor(hex: hex) {
        swatch.setFill()
        let dot = NSBezierPath(roundedRect: CGRect(x: card.minX + 10, y: card.minY + 8, width: 11, height: 11), xRadius: 3, yRadius: 3)
        dot.fill()
        NSColor(white: 1, alpha: 0.3).setStroke()
        dot.lineWidth = 0.75
        dot.stroke()
      }
      (hex as NSString).draw(at: CGPoint(x: card.minX + 27, y: card.minY + 6), withAttributes: bright)
      let hint: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: 1, alpha: 0.45)]
      let keyText = "C" as NSString
      let keySize = keyText.size(withAttributes: hint)
      keyText.draw(at: CGPoint(x: card.maxX - 10 - keySize.width, y: card.minY + 6), withAttributes: hint)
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
