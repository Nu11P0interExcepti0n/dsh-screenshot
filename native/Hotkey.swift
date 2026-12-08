// System-wide hotkey through Carbon's RegisterEventHotKey, which needs no Accessibility permission.
import AppKit
import Carbon.HIToolbox

final class GlobalHotkey {
  var onPress: () -> Void = {}
  private var reference: EventHotKeyRef?
  private var handler: EventHandlerRef?

  /// Virtual key codes for the keys a hotkey may use.
  static let keyCodes: [String: Int] = [
    "A": kVK_ANSI_A, "B": kVK_ANSI_B, "C": kVK_ANSI_C, "D": kVK_ANSI_D, "E": kVK_ANSI_E, "F": kVK_ANSI_F,
    "G": kVK_ANSI_G, "H": kVK_ANSI_H, "I": kVK_ANSI_I, "J": kVK_ANSI_J, "K": kVK_ANSI_K, "L": kVK_ANSI_L,
    "M": kVK_ANSI_M, "N": kVK_ANSI_N, "O": kVK_ANSI_O, "P": kVK_ANSI_P, "Q": kVK_ANSI_Q, "R": kVK_ANSI_R,
    "S": kVK_ANSI_S, "T": kVK_ANSI_T, "U": kVK_ANSI_U, "V": kVK_ANSI_V, "W": kVK_ANSI_W, "X": kVK_ANSI_X,
    "Y": kVK_ANSI_Y, "Z": kVK_ANSI_Z,
    "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
    "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
    "F1": kVK_F1, "F2": kVK_F2, "F3": kVK_F3, "F4": kVK_F4, "F5": kVK_F5, "F6": kVK_F6,
    "F7": kVK_F7, "F8": kVK_F8, "F9": kVK_F9, "F10": kVK_F10, "F11": kVK_F11, "F12": kVK_F12,
  ]

  /// Replace the current hotkey; an empty key only removes it.
  func register(key: String, modifiers: [String]) -> (ok: Bool, message: String) {
    unregister()
    let name = key.uppercased()
    guard !name.isEmpty else { return (true, "off") }
    guard let code = GlobalHotkey.keyCodes[name] else { return (false, "unsupported key \(key)") }
    var flags: UInt32 = 0
    for modifier in modifiers {
      switch modifier.lowercased() {
      case "command", "cmd": flags |= UInt32(cmdKey)
      case "option", "alt": flags |= UInt32(optionKey)
      case "control", "ctrl": flags |= UInt32(controlKey)
      case "shift": flags |= UInt32(shiftKey)
      default: return (false, "unsupported modifier \(modifier)")
      }
    }
    // A plain letter or digit would fire while typing anywhere, so it needs Command, Option or Control.
    // Function keys (F1–F12) may be used alone.
    let functionKey = name.count >= 2 && name.hasPrefix("F")
    if !functionKey && flags & UInt32(cmdKey | optionKey | controlKey) == 0 {
      return (false, "a hotkey needs Command, Option or Control")
    }
    installHandler()
    let id = EventHotKeyID(signature: OSType(0x4453_4853), id: 1) // "DSHS"
    var ref: EventHotKeyRef?
    let status = RegisterEventHotKey(UInt32(code), flags, id, GetApplicationEventTarget(), 0, &ref)
    guard status == noErr, let ref else {
      // eventHotKeyExistsErr: another app already owns this combination.
      return (false, status == OSStatus(eventHotKeyExistsErr) ? "taken" : "error \(status)")
    }
    reference = ref
    return (true, "registered")
  }

  func unregister() {
    if let reference { UnregisterEventHotKey(reference) }
    reference = nil
  }

  private func installHandler() {
    guard handler == nil else { return }
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let context = Unmanaged.passUnretained(self).toOpaque()
    InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
      guard let userData else { return noErr }
      let hotkey = Unmanaged<GlobalHotkey>.fromOpaque(userData).takeUnretainedValue()
      DispatchQueue.main.async { hotkey.onPress() }
      return noErr
    }, 1, &spec, context, &handler)
  }
}
