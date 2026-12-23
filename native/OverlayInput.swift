// Mouse, keyboard and text input for the overlay view.
import AppKit

extension OverlayView {
  func cursor(at p: CGPoint) -> NSCursor {
    switch drag {
    case .move, .moveItem: return .closedHand
    default: break
    }
    if phase == .selecting { return .crosshair }
    if let i = handle(at: p) { return [1, 5].contains(i) ? .resizeUpDown : [3, 7].contains(i) ? .resizeLeftRight : .crosshair }
    if endpoint(at: p) != nil { return .crosshair }
    guard local(selection).contains(p) else { return .arrow }
    if let tool { return tool == .text ? .iBeam : .crosshair }
    if topAnnotation(at: global(p), in: annotations) != nil { return .pointingHand }
    return .openHand
  }

  // MARK: Tracking

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(NSTrackingArea(rect: .zero,
                                   options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate, .mouseEnteredAndExited],
                                   owner: self, userInfo: nil))
  }

  override func cursorUpdate(with event: NSEvent) { cursor(at: convert(event.locationInWindow, from: nil)).set() }

  override func mouseExited(with event: NSEvent) {
    pointer = CGPoint(x: -10_000, y: -10_000)
    if phase == .selecting { hover = nil }
    needsDisplay = true
  }

  override func mouseMoved(with event: NSEvent) {
    pointer = convert(event.locationInWindow, from: nil)
    if phase == .selecting && selection.width == 0 { updateHover() }
    if phase == .selecting || tool == .mosaic { needsDisplay = true }
    cursor(at: pointer).set()
  }

  // MARK: Mouse

  override func mouseDown(with event: NSEvent) {
    // Multi-display: make the overlay being clicked the key window, so keyboard events
    // (Return, Esc, tool shortcuts, arrows) act on this screen's selection, not the first one.
    if let window, window !== NSApp.keyWindow { window.makeKey() }
    let p = convert(event.locationInWindow, from: nil)
    pointer = p
    let g = global(p)
    guard phase == .editing else {
      onStartSelection()
      updateHover()
      selection = .zero
      drag = .select(g)
      needsDisplay = true
      return
    }
    let typing = textField != nil
    if let field = textField, !field.frame.contains(p) { commitText() }
    let inside = local(selection).contains(p)
    if let index = endpoint(at: p) { drag = .endpoint(index, annotations); return }
    if let index = handle(at: p) { drag = .resize(index, selection); return }

    if let kind = tool {
      guard inside else { return }
      // With a tool active, clicking a placed text still re-edits it.
      if kind == .text, let hit = topAnnotation(at: g, in: annotations), annotations[hit].tool == .text {
        beginText(editing: hit)
        return
      }
      switch kind {
      case .text:
        beginText(at: g)
      case .marker:
        snapshot()
        var item = Annotation(tool: .marker, a: g, b: g, color: color, width: sizeValue(.marker, Prefs.size(for: .marker)))
        item.text = String(nextMarkerNumber)
        annotations.append(item)
        needsDisplay = true
      default:
        let size = sizeValue(kind, Prefs.size(for: kind))
        var item = Annotation(tool: kind, a: g, b: g, color: color, width: size)
        if kind == .pen || (kind == .mosaic && mosaicBrush) { item.points = [g]; item.brush = kind == .mosaic }
        if kind == .mosaic && mosaicMode == .solid { item.solid = true }
        current = item
        drag = .draw
      }
      return
    }

    // Pointer mode: pick an annotation to edit, else move the selection.
    if inside, let hit = topAnnotation(at: g, in: annotations) {
      if event.clickCount == 2, annotations[hit].tool == .text { beginText(editing: hit); return }
      if selected != hit { selected = hit; rebuildOptions(); layoutToolbar() }
      // History is recorded on mouse-up, only if the annotation moved, so a click keeps redo.
      drag = .moveItem(g, annotations[hit])
      needsDisplay = true
      return
    }
    if selected != nil { selected = nil; rebuildOptions(); layoutToolbar(); needsDisplay = true }
    if inside {
      if event.clickCount == 2 { complete("send"); return }
      drag = .move(g, selection)
      NSCursor.closedHand.set()
      return
    }
    // Starting over outside the selection would discard annotations; right-click resets instead.
    guard annotations.isEmpty else {
      // A click that only finished typing needs no hint.
      if !typing { flash(tr("要重新框选，请右键两次（会清除标注）", "To reselect, right-click twice (this discards annotations)")) }
      return
    }
    reset()
    onStartSelection()
    drag = .select(g)
  }

  override func mouseDragged(with event: NSEvent) {
    let p = convert(event.locationInWindow, from: nil)
    pointer = p
    let g = global(CGPoint(x: min(max(p.x, 0), bounds.width), y: min(max(p.y, 0), bounds.height)))
    switch drag {
    case .select(let start):
      selection = clampToScreen(normalized(start, g))
    case .move(let start, let original):
      var moved = original.offsetBy(dx: g.x - start.x, dy: g.y - start.y)
      moved.origin.x = min(max(moved.minX, frozen.frame.minX), frozen.frame.maxX - moved.width)
      moved.origin.y = min(max(moved.minY, frozen.frame.minY), frozen.frame.maxY - moved.height)
      selection = moved
      layoutToolbar()
    case .resize(let index, let original):
      selection = clampToScreen(resized(original, handle: index, to: g))
      layoutToolbar()
    case .draw:
      guard var item = current else { break }
      if item.tool == .pen || item.brush {
        if let last = item.points.last, hypot(g.x - last.x, g.y - last.y) >= 1.5 { item.points.append(g) }
      } else {
        item.b = g
        // Shift keeps rectangles and ellipses square and arrows at 45° steps.
        if event.modifierFlags.contains(.shift) { item.b = constrained(from: item.a, to: g, tool: item.tool) }
      }
      current = item
    case .moveItem(let start, let original):
      guard let i = selected, annotations.indices.contains(i) else { break }
      annotations[i] = translated(original, dx: g.x - start.x, dy: g.y - start.y)
    case .endpoint(let index, _):
      guard let i = selected, annotations.indices.contains(i) else { break }
      if index == 0 { annotations[i].a = g } else { annotations[i].b = g }
    case .none:
      break
    }
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    defer { drag = .none; needsDisplay = true; cursor(at: pointer).set() }
    switch drag {
    case .select:
      if selection.width < 4 || selection.height < 4 {
        // A click without a drag takes the window under the pointer, else the whole display.
        selection = hover ?? frozen.frame
      }
      enterEditing()
    case .resize(_, let original):
      if selection.width < 4 || selection.height < 4 { selection = original; layoutToolbar() }
    case .draw:
      guard let item = current else { break }
      let r = normalized(item.a, item.b)
      let keep: Bool
      switch item.tool {
      case .pen: keep = item.points.count >= 2
      case .mosaic: keep = item.brush ? !item.points.isEmpty : (r.width >= 4 && r.height >= 4)
      default: keep = hypot(r.width, r.height) >= 4
      }
      if keep { snapshot(); annotations.append(item) }
      current = nil
      refreshToolbar()
    case .moveItem(_, let original):
      // A click without movement is a selection, not an edit: it records nothing.
      if let i = selected, annotations.indices.contains(i), annotations[i] != original {
        var before = annotations
        before[i] = original
        record(before)
      }
      refreshToolbar()
    case .endpoint(_, let before):
      if annotations != before { record(before) }
      refreshToolbar()
    default:
      break
    }
  }

  override func rightMouseDown(with event: NSEvent) {
    guard phase == .editing else { finish("cancel"); return }
    // Reselecting drops every annotation and its undo history, so with annotations it takes a second right-click.
    if annotations.isEmpty || Date().timeIntervalSince(discardAskedAt) < 2 {
      discardAskedAt = .distantPast
      reset()
      return
    }
    discardAskedAt = Date()
    flash(tr("再次右键将清除标注并重新框选", "Right-click again to discard annotations and reselect"))
  }

  func constrained(from a: CGPoint, to b: CGPoint, tool: Tool) -> CGPoint {
    let dx = b.x - a.x, dy = b.y - a.y
    if tool == .arrow {
      let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
      let length = hypot(dx, dy)
      return CGPoint(x: a.x + cos(angle) * length, y: a.y + sin(angle) * length)
    }
    let side = max(abs(dx), abs(dy))
    return CGPoint(x: a.x + (dx < 0 ? -side : side), y: a.y + (dy < 0 ? -side : side))
  }

  // MARK: Text

  func beginText(at g: CGPoint) {
    commitText()
    editingTextIndex = nil
    openTextField(at: g, text: "", color: color, fontSize: sizeValue(.text, Prefs.size(for: .text)))
  }

  /// Re-open a placed text for editing; committing replaces it, an empty commit deletes it.
  func beginText(editing index: Int) {
    commitText()
    guard annotations.indices.contains(index) else { return }
    let item = annotations[index]
    selected = nil
    editingTextIndex = index
    openTextField(at: item.a, text: item.text, color: item.color, fontSize: item.fontSize)
    needsDisplay = true
  }

  func openTextField(at g: CGPoint, text: String, color: NSColor, fontSize: CGFloat) {
    let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
    let height = ceil(font.ascender - font.descender + font.leading) + 4
    let width = min(160, max(60, bounds.width - 8))
    let margin: CGFloat = 4
    let x = min(max(margin, g.x - origin.x - 2), max(margin, bounds.width - width - margin))
    let y = min(max(margin, g.y - origin.y - height + 2), max(margin, bounds.height - height - margin))
    let field = NSTextField(frame: CGRect(x: x, y: y, width: width, height: height))
    // The annotation keeps the field's top-left as its anchor when the field had to move
    // away from a screen edge, so committing does not put the text off-screen again.
    textAnchor = CGPoint(x: origin.x + x + 2, y: origin.y + y + height - 2)
    field.font = font
    field.textColor = color
    field.stringValue = text
    field.backgroundColor = NSColor(white: 0, alpha: 0.25)
    field.drawsBackground = true
    field.isBordered = false
    field.focusRingType = .none
    field.placeholderString = tr("输入文字，回车确认", "Type, then press Return")
    field.delegate = self
    addSubview(field)
    window?.makeFirstResponder(field)
    textField = field
    fitTextField()
  }

  func fitTextField() {
    guard let field = textField, let font = field.font else { return }
    let text = field.stringValue.isEmpty ? (field.placeholderString ?? "") : field.stringValue
    let wanted = ceil((text as NSString).size(withAttributes: [.font: font]).width) + 16
    let available = max(1, bounds.width - field.frame.minX - 8)
    let minimum = min(60, available)
    field.frame.size.width = min(max(minimum, wanted), available)
  }

  func controlTextDidChange(_ obj: Notification) { fitTextField() }

  func commitText() {
    guard let field = textField else { return }
    let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    let editing = editingTextIndex.flatMap { annotations.indices.contains($0) ? $0 : nil }
    if let index = editing {
      if text != annotations[index].text || field.textColor != annotations[index].color
          || field.font?.pointSize != annotations[index].fontSize {
        snapshot()
        if text.isEmpty { annotations.remove(at: index) } else {
          annotations[index].text = text
          annotations[index].color = field.textColor ?? annotations[index].color
          annotations[index].fontSize = field.font?.pointSize ?? annotations[index].fontSize
        }
      }
    } else if !text.isEmpty {
      snapshot()
      var item = Annotation(tool: .text, a: textAnchor, b: textAnchor, color: field.textColor ?? color, width: 3)
      item.text = text
      item.fontSize = field.font?.pointSize ?? 20
      annotations.append(item)
    }
    field.removeFromSuperview()
    textField = nil
    editingTextIndex = nil
    window?.makeFirstResponder(self)
    refreshToolbar()
    needsDisplay = true
  }

  func cancelText() {
    textField?.removeFromSuperview()
    textField = nil
    editingTextIndex = nil
    window?.makeFirstResponder(self)
    needsDisplay = true
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    if selector == #selector(NSResponder.insertNewline(_:)) { commitText(); return true }
    // Esc keeps new text (it usually means "done typing"); for a placed text it drops the edit.
    if selector == #selector(NSResponder.cancelOperation(_:)) {
      if editingTextIndex == nil { commitText() } else { cancelText() }
      return true
    }
    return false
  }

  // MARK: Keyboard

  override func keyDown(with event: NSEvent) {
    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
    let command = flags.contains(.command), shift = flags.contains(.shift)
    let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

    switch event.keyCode {
    case 53: // Esc: leave the tool or selection first, then cancel
      if selected != nil { selected = nil; rebuildOptions(); layoutToolbar(); needsDisplay = true; return }
      if phase == .editing && tool != nil { select(tool: nil); return }
      finish("cancel"); return
    case 36, 76:
      if phase == .selecting { selectHoveredOrDisplay() } else { complete("send") }
      return
    case 49 where phase == .selecting: // Space
      selectHoveredOrDisplay(); return
    case 51, 117: if selected != nil { deleteSelected() }; return // Delete, Forward delete
    case 123, 124, 125, 126: nudge(event.keyCode, step: shift ? 10 : 1, resize: flags.contains(.option)); return
    default: break
    }

    if command {
      switch key {
      case "z": shift ? redo() : undo()
      case "y": redo()
      case "c": phase == .editing ? complete("copy") : copyColor()
      case "s": complete("save")
      default: super.keyDown(with: event)
      }
      return
    }

    if phase == .selecting {
      if key == "c" { copyColor() } else { super.keyDown(with: event) }
      return
    }
    let shortcuts: [String: Tool] = ["r": .rect, "o": .ellipse, "a": .arrow, "p": .pen, "m": .mosaic, "t": .text, "n": .marker]
    if let kind = shortcuts[key] { select(tool: kind); return }
    if let digit = Int(key), (1...palette.count).contains(digit) { select(colorIndex: digit - 1); return }
    super.keyDown(with: event)
  }

  /// Arrow keys move the selected annotation, else the selection; ⌥ extends the edge in the arrow's direction.
  func nudge(_ keyCode: UInt16, step: CGFloat, resize: Bool) {
    let (dx, dy): (CGFloat, CGFloat) = switch keyCode {
    case 123: (-step, 0)
    case 124: (step, 0)
    case 125: (0, -step)
    default: (0, step)
    }
    if phase == .selecting {
      // Before a selection exists, arrows move the magnifier's pointer by whole points.
      pointer = CGPoint(x: pointer.x + dx, y: pointer.y + dy)
      // Keep the window highlight under the keyboard-moved pointer, not the old mouse location.
      updateHover()
      needsDisplay = true
      return
    }
    if let i = selected, annotations.indices.contains(i) {
      snapshot()
      annotations[i] = translated(annotations[i], dx: dx, dy: dy)
    } else if resize {
      // ⌥+arrows extend the edge in the pressed direction: Right the right edge,
      // Left the left edge, Up the top edge, Down the bottom edge. Never out of the screen.
      // Moving the left or bottom edge changes the size too, so the opposite edge stays put.
      var minX = selection.minX, maxX = selection.maxX, minY = selection.minY, maxY = selection.maxY
      switch keyCode {
      case 124: maxX = min(maxX + step, frozen.frame.maxX)
      case 123: minX = max(minX - step, frozen.frame.minX)
      case 126: maxY = min(maxY + step, frozen.frame.maxY)
      default:  minY = max(minY - step, frozen.frame.minY)
      }
      selection = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    } else {
      var moved = selection.offsetBy(dx: dx, dy: dy)
      moved.origin.x = min(max(moved.minX, frozen.frame.minX), frozen.frame.maxX - moved.width)
      moved.origin.y = min(max(moved.minY, frozen.frame.minY), frozen.frame.maxY - moved.height)
      selection = moved
    }
    layoutToolbar()
    needsDisplay = true
  }

  func copyColor() {
    guard let hex = pixelHex(frozen.image, at: pointer, scale: frozen.scale, viewHeight: bounds.height) else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(hex, forType: .string)
    flash(tr("已复制颜色 \(hex)", "Copied color \(hex)"))
  }
}
