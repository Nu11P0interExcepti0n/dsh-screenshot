window.__ModuleLoader__.load({
  id: '@local/dsh-screenshot',
  factory(require) {
    const React = require('react')
    const { createPortal } = require('react-dom')
    const h = React.createElement
    const { useCallback, useEffect, useId, useLayoutEffect, useRef, useState, useSyncExternalStore } = React

    const NS = 'local-screenshot'
    const ROUTE = 'api/local-screenshot'
    const zh = {
      label: '截图',
      tooltip: '截图并添加到输入框',
      tooltipKeys: '拖动框选或单击选中窗口，可标注、打码、加序号。回车添加，Esc 退出。',
      tooltipFallback: '框选时按空格可截取窗口，Esc 取消。要用标注、打码和快捷键，请在终端运行 xcode-select --install，装好后刷新页面（⌘R）。',
      tooltipBuilding: '首次使用需要先准备截图编辑器，约半分钟',
      building: '正在准备截图编辑器（仅首次），准备好后会自动打开。',
      hotkeyGroup: '全局快捷键（在任何应用里截图到这里）',
      hotkeyOff: '不使用快捷键',
      hotkeyTaken: '这个快捷键已被其他应用占用，请换一个。',
      hotkeyFailed: '快捷键设置失败：{message}',
      hotkeyStale: '插件后台还是旧版本，没有快捷键功能。请完全退出并重新打开 DeepSeek Harness。',
      hotkeyName: '快捷键 {keys}',
      windowGroup: '截图时',
      tooltipHotkey: '快捷键 {key}',
      copied: '截图已复制到剪贴板。',
      saved: '截图已保存到“下载”文件夹。',
      reveal: '在访达中显示',
      revealFailed: '无法在访达中显示：{message}',
      settingsFailed: '无法打开系统设置：{message}',
      idle: '截图 10 分钟没有操作，已自动关闭。',
      lost: '截图结果已失效，请重新截图。',
      tooltipHiding: '截图时隐藏本窗口（按住 Shift 点击则保留）',
      tooltipKeeping: '截图时保留本窗口',
      options: '截图选项',
      hideWindow: '隐藏本窗口',
      keepWindow: '保留本窗口',
      capturing: '正在截图…',
      permission: '截图需要“录屏与系统录音”权限。请在 系统设置 › 隐私与安全性 › 录屏与系统录音 中打开 DeepSeek Harness，然后退出并重新打开 DeepSeek Harness。',
      openSettings: '打开系统设置',
      busy: '已有一个截图正在进行。',
      refused: '截图已完成，但输入框现在不能添加图片。可以稍后重新添加，或先复制图片。',
      retry: '重新添加',
      copyImage: '复制图片',
      copyFailed: '无法复制图片：{message}',
      timeout: '截图等待超时，已取消。',
      unloading: '截图插件正在重新加载，请稍后再试。',
      failed: '截图失败：{message}',
      dismiss: '关闭',
    }
    const en = {
      label: 'Screenshot',
      tooltip: 'Take a screenshot and add it to the message',
      tooltipKeys: 'Drag to select or click a window. Annotate, redact, add numbers. Return adds it, Esc cancels.',
      tooltipFallback: 'Press Space for a window, Esc to cancel. For annotation, redaction and the hotkey, run xcode-select --install in Terminal, then reload (⌘R).',
      tooltipBuilding: 'The screenshot editor is being prepared for first use (about half a minute)',
      building: 'Preparing the screenshot editor (first use only). It opens when ready.',
      hotkeyGroup: 'Global hotkey (capture from any app into here)',
      hotkeyOff: 'No hotkey',
      hotkeyTaken: 'Another app already uses this hotkey. Pick another one.',
      hotkeyFailed: 'Could not set the hotkey: {message}',
      hotkeyStale: 'The plugin\'s background service is out of date and has no hotkey. Quit DeepSeek Harness completely and reopen it.',
      hotkeyName: 'Hotkey {keys}',
      windowGroup: 'While capturing',
      tooltipHotkey: 'Hotkey {key}',
      copied: 'Screenshot copied to the clipboard.',
      saved: 'Screenshot saved to Downloads.',
      reveal: 'Show in Finder',
      revealFailed: 'Could not show the file in Finder: {message}',
      settingsFailed: 'Could not open System Settings: {message}',
      idle: 'The screenshot closed after 10 idle minutes.',
      lost: 'The screenshot result expired. Take it again.',
      tooltipHiding: 'This window hides while you select (Shift-click keeps it)',
      tooltipKeeping: 'This window stays visible while you select',
      options: 'Screenshot options',
      hideWindow: 'Hide this window',
      keepWindow: 'Keep this window visible',
      capturing: 'Taking screenshot…',
      permission: 'Screenshots need Screen & System Audio Recording permission. Turn on DeepSeek Harness in System Settings › Privacy & Security › Screen & System Audio Recording, then quit and reopen DeepSeek Harness.',
      openSettings: 'Open System Settings',
      busy: 'A screenshot is already in progress.',
      refused: 'The screenshot was taken, but the composer cannot add images right now. Add it again later, or copy it first.',
      retry: 'Add again',
      copyImage: 'Copy image',
      copyFailed: 'Could not copy the image: {message}',
      timeout: 'The screenshot timed out and was cancelled.',
      unloading: 'The screenshot plugin is reloading. Try again in a moment.',
      failed: 'Screenshot failed: {message}',
      dismiss: 'Close',
    }

    const CSS = `
.dsh-shot-btn{display:inline-grid;place-items:center;flex:none;box-sizing:border-box;width:28px;height:28px;padding:0;border:none;border-radius:var(--dsw-radius-sm);background:transparent;color:var(--dsw-alias-label-secondary);cursor:pointer;transition:color 120ms ease}
.dsh-shot-btn:active:not(:disabled){background:var(--dsw-alias-interactive-bg-active)}
.dsh-shot-btn[aria-busy=true]{color:var(--dsw-alias-label-primary);cursor:progress}
.dsh-shot-btn:disabled{color:var(--dsw-alias-label-dimmed,var(--dsw-alias-label-tertiary));cursor:default}
.dsh-shot-btn[aria-busy=true]:disabled{color:var(--dsw-alias-label-primary);cursor:progress}
.dsh-shot-btn:focus-visible,.dsh-shot-action:focus-visible{outline:var(--dsw-focus-ring-width,2px) solid var(--dsw-focus-ring-color,var(--dsw-alias-state-business-primary));outline-offset:2px}
@media (hover:hover){.dsh-shot-btn:hover:not(:disabled){background:var(--dsw-alias-interactive-bg-hover);color:var(--dsw-alias-label-primary)}}
/* One chip like the access-mode and preset chips beside it: 28px, 12px leading inset, the
   secondary ink, and a chevron in the caption ink. Hovering either half lights the whole chip;
   the half under the pointer takes the pressed fill. */
.dsh-shot-split{display:inline-flex;align-items:center;flex:none;border-radius:var(--dsw-radius-sm)}
.dsh-shot-split[data-split] .dsh-shot-btn:first-child{width:32px;justify-items:end;padding:0 2px 0 12px;border-start-end-radius:0;border-end-end-radius:0}
.dsh-shot-btn.dsh-shot-caret{width:22px;justify-items:start;padding:0 4px 0 4px;border-start-start-radius:0;border-end-start-radius:0;color:var(--dsw-alias-label-caption)}
.dsh-shot-caret svg{transition:transform 120ms ease}
.dsh-shot-btn.dsh-shot-caret[aria-expanded=true]{background:var(--dsw-alias-interactive-bg-hover)}
.dsh-shot-split:has(.dsh-shot-caret[aria-expanded=true]) .dsh-shot-btn{background:var(--dsw-alias-interactive-bg-hover)}
.dsh-shot-btn.dsh-shot-caret[aria-expanded=true] svg{transform:rotate(180deg)}
.dsh-shot-split[data-busy] .dsh-shot-btn{background:var(--dsw-alias-interactive-bg-hover)}
@media (hover:hover){.dsh-shot-split[data-split]:hover:not(:has(:disabled)) .dsh-shot-btn{background:var(--dsw-alias-interactive-bg-hover);color:var(--dsw-alias-label-primary)}.dsh-shot-split[data-split]:hover:not(:has(:disabled)) .dsh-shot-caret{color:var(--dsw-alias-label-secondary)}.dsh-shot-split[data-split] .dsh-shot-btn:hover:not(:disabled){background:var(--dsw-alias-interactive-bg-active)}}
.dsh-shot-menu{position:fixed;z-index:1100;box-sizing:border-box;display:flex;flex-direction:column;min-width:min(200px,calc(100vw - 24px));max-width:min(320px,calc(100vw - 24px));padding:4px;border-radius:var(--dsw-radius-lg);background:var(--dsw-menu-surface-fill,var(--dsw-alias-bg-overlay));backdrop-filter:var(--dsw-menu-backdrop-filter);--dsw-elevation-stroke-color:var(--dsw-alias-border-l1);box-shadow:var(--dsw-elevation-prominent);overflow-y:auto;overscroll-behavior:contain;animation:dsh-shot-in .12s ease-out}
.dsh-shot-item{display:flex;align-items:center;gap:6px;width:100%;min-height:34px;padding:6px 8px;border:none;border-radius:var(--dsw-radius-md);background:transparent;color:var(--dsw-alias-label-primary);font:inherit;font-size:13px;line-height:20px;text-align:left;cursor:pointer}
@media (hover:hover){.dsh-shot-item:hover{background:var(--dsw-alias-interactive-bg-hover)}}
.dsh-shot-item:focus-visible{background:var(--dsw-alias-interactive-bg-hover);outline:none}
.dsh-shot-item-icon{display:inline-flex;flex:none;align-items:center;justify-content:center;width:14px;height:14px;color:var(--dsw-alias-menu-icon,var(--dsw-alias-label-secondary))}
.dsh-shot-item-label{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.dsh-shot-check{display:inline-flex;flex:none;width:14px;height:14px;margin-inline-start:6px;color:var(--dsw-alias-label-primary)}
.dsh-shot-group{padding:4px 7px 2px;font-size:11px;line-height:16px;font-weight:500;color:color-mix(in srgb,var(--dsw-alias-label-secondary) 82%,var(--dsw-alias-label-primary))}
.dsh-shot-sep{height:.5px;margin:3px 8px;background:var(--dsw-alias-border-l2)}
.dsh-shot-keys{display:inline-flex;flex:none;align-items:center;gap:3px;margin-inline-start:12px;font-size:11px;line-height:16px;color:var(--dsw-alias-label-caption);white-space:nowrap}
.dsh-shot-warn{display:flex;align-items:flex-start;gap:6px;margin:4px 4px 2px;padding:6px 8px;border-radius:var(--dsw-radius-md);background:color-mix(in srgb,var(--dsw-alias-state-error-primary) 10%,transparent);font-size:12px;line-height:18px;color:color-mix(in srgb,var(--dsw-alias-state-error-primary) 82%,var(--dsw-alias-label-primary));max-width:280px}
.dsh-shot-warn svg{flex:none;margin-top:2px}
.dsh-shot-spin{animation:dsh-shot-spin .9s linear infinite;transform-origin:50% 50%}
@keyframes dsh-shot-spin{to{transform:rotate(360deg)}}
.dsh-shot-tip{position:fixed;z-index:1100;box-sizing:border-box;display:flex;flex-direction:column;gap:2px;width:max-content;max-width:min(320px,calc(100vw - 24px));padding:3px 7px 4px;border-radius:var(--dsw-radius-sm);background:var(--dsw-alias-tooltip-bg);color:var(--dsw-alias-tooltip-label);font-size:13px;line-height:20px;pointer-events:none;overflow-y:auto;overscroll-behavior:contain;animation:dsh-shot-in .15s ease-in-out}
.dsh-shot-tip-head{display:flex;align-items:center;justify-content:space-between;gap:12px}
.dsh-shot-tip small{display:block;font-size:11px;line-height:16px;opacity:.72}
.dsh-shot-tip .dsh-shot-keys{margin:0;color:inherit;gap:2px}
.dsh-shot-kbd{box-sizing:border-box;display:inline-flex;align-items:center;justify-content:center;min-width:16px;height:16px;padding:0 3px;border-radius:4px;background:var(--dsw-alias-tooltip-key-bg);font:inherit;font-size:11px;line-height:14px}
.dsh-shot-item-label .dsh-shot-keys{margin:0;gap:3px;color:var(--dsw-alias-label-primary)}
.dsh-shot-menu .dsh-shot-kbd{min-width:20px;height:20px;padding:0 5px;border-radius:5px;background:var(--dsw-alias-interactive-bg-hover);box-shadow:inset 0 0 0 .5px var(--dsw-alias-border-l2);font-size:12px;line-height:18px}
.dsh-shot-notice{position:fixed;z-index:1100;box-sizing:border-box;display:flex;flex-direction:column;gap:12px;width:max-content;max-width:min(360px,calc(100vw - 24px));padding:12px 14px;border-radius:var(--dsw-radius-lg);background:var(--dsw-alias-bg-overlay);color:var(--dsw-alias-label-primary);--dsw-elevation-stroke-color:var(--dsw-alias-border-l1);box-shadow:var(--dsw-elevation-prominent);font-size:13px;line-height:20px;overflow-y:auto;overscroll-behavior:contain;animation:dsh-shot-in .15s ease-in-out}
.dsh-shot-menu>*,.dsh-shot-notice>*,.dsh-shot-tip>*{flex-shrink:0}
.dsh-shot-notice-body{display:flex;align-items:flex-start;gap:8px}
.dsh-shot-notice-icon{display:inline-flex;flex:none;margin-top:2px;color:var(--dsw-alias-label-secondary)}
.dsh-shot-notice[data-level=success] .dsh-shot-notice-icon{color:var(--dsw-alias-state-success-primary)}
.dsh-shot-notice[data-level=warn] .dsh-shot-notice-icon{color:var(--dsw-alias-state-warn-primary)}
.dsh-shot-notice[data-level=error] .dsh-shot-notice-icon{color:var(--dsw-alias-state-error-primary)}
.dsh-shot-notice p{margin:0;min-width:0;overflow-wrap:anywhere}
.dsh-shot-notice code{font-family:var(--ds-font-family-code,ui-monospace,monospace);font-size:12px;color:var(--dsw-alias-label-secondary)}
.dsh-shot-actions{display:flex;justify-content:flex-end;gap:8px}
.dsh-shot-action{box-sizing:border-box;height:28px;padding:0 10px;border:.5px solid transparent;border-radius:var(--dsw-radius-sm);background:transparent;color:var(--dsw-alias-label-primary);font:inherit;font-size:12px;line-height:18px;cursor:pointer;box-shadow:inset 0 0 0 var(--dsh-hairline-width,.5px) var(--dsw-alias-border-l3,var(--dsw-alias-border-l2))}
.dsh-shot-action[data-primary]{background:var(--dsw-alias-button-primary-fill);color:var(--dsw-alias-label-primary-foreground);box-shadow:none}
.dsh-shot-action[data-ghost]{box-shadow:none}
@media (hover:hover){.dsh-shot-action:not([data-primary]):hover{background:var(--dsw-alias-interactive-bg-hover)}.dsh-shot-action[data-primary]:hover{background:var(--dsw-alias-button-primary-hover)}}
.dsh-shot-hidden{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
:where(html[data-platform=darwin]) .dsh-shot-tip,:where(html[data-platform=darwin]) .dsh-shot-notice,:where(html[data-platform=darwin]) .dsh-shot-menu{-webkit-app-region:no-drag}
@keyframes dsh-shot-in{from{opacity:0}}
@media (prefers-reduced-motion:reduce){.dsh-shot-spin,.dsh-shot-tip,.dsh-shot-notice,.dsh-shot-menu{animation:none}.dsh-shot-btn,.dsh-shot-caret svg{transition:none}}
@media (prefers-contrast:more){.dsh-shot-menu,.dsh-shot-notice,.dsh-shot-tip{outline:1px solid var(--dsw-alias-border-l1)}.dsh-shot-item:focus-visible{outline:2px solid var(--dsw-focus-ring-color,var(--dsw-alias-state-business-primary));outline-offset:-2px}.dsh-shot-kbd{box-shadow:inset 0 0 0 1px var(--dsw-alias-border-l2)}}
@media (forced-colors:active){.dsh-shot-menu,.dsh-shot-notice,.dsh-shot-tip{border:1px solid ButtonText}.dsh-shot-btn:focus-visible,.dsh-shot-action:focus-visible,.dsh-shot-item:focus-visible{outline-color:Highlight}}
`

    /** The Host captures its own screen, so only a page running on that machine offers the button. */
    function pageOnHostMachine() {
      const { protocol, hostname } = window.location
      if (protocol !== 'http:' && protocol !== 'https:') return true // Desktop app scheme
      return hostname === '127.0.0.1' || hostname === 'localhost' || hostname === '[::1]' || hostname === '::1'
    }

    /** Hiding only makes sense for the Desktop window; a browser on the same Mac stays in front. */
    function inDesktopWindow() {
      return window.location.protocol === 'dsh-app:' || typeof window.dshDesktop === 'object'
    }

    /** Host support, read once per page after the first success; failures retry with back-off. */
    const support = {
      value: undefined,
      listeners: new Set(),
      pending: false,
      attempts: 0,
      timer: undefined,
      generation: 0,
      load() {
        if (support.value !== undefined || support.pending) return
        if (!pageOnHostMachine()) { support.set({ supported: false }); return }
        const generation = support.generation
        support.pending = true
        fetch(`${ROUTE}/status`, { cache: 'no-store' })
          .then(response => response.ok ? response.json() : Promise.reject(new Error(`HTTP ${response.status}`)))
          .then((value) => {
            if (generation !== support.generation) return
            support.pending = false
            support.set(value)
            if (value?.supported === true) hotkeys.start()
            // While the editor compiles, check again so the tooltip switches from the fallback hint.
            if (value?.editor === 'building' && support.attempts < 60) {
              support.attempts += 1
              support.timer = setTimeout(() => {
                if (generation !== support.generation) return
                support.timer = undefined
                support.value = undefined
                support.load()
              }, 3000)
            }
          }, () => {
            if (generation !== support.generation) return
            // The Host route can register after the Client half; try again instead of hiding the button for good.
            support.pending = false
            support.attempts += 1
            if (support.attempts > 20) return
            support.timer = setTimeout(() => {
              if (generation !== support.generation) return
              support.timer = undefined
              support.load()
            }, Math.min(1000 * support.attempts, 10_000))
          })
      },
      set(value) { support.value = value; for (const listener of support.listeners) listener() },
      subscribe(listener) { support.listeners.add(listener); return () => { support.listeners.delete(listener) } },
      snapshot() { return support.value },
      dispose() {
        support.generation += 1
        if (support.timer !== undefined) clearTimeout(support.timer)
        support.timer = undefined
        support.pending = false
        support.attempts = 0
        support.value = undefined
        for (const listener of support.listeners) listener()
        hotkeys.stop()
      },
    }

    /**
     * The global hotkey, saved in this browser and sent to the Host whenever a page loads, so it
     * survives restarts. Presses arrive as a counter the page long-polls; the most recently
     * focused (else first) screenshot button takes them.
     */
    const HOTKEY_KEY = 'dsh-screenshot:hotkey'
    const HOTKEY_CHOICES = [
      { id: 'off', key: '', modifiers: [] },
      { id: 'option-a', key: 'A', modifiers: ['option'] },
      { id: 'control-option-a', key: 'A', modifiers: ['control', 'option'] },
      { id: 'shift-command-x', key: 'X', modifiers: ['shift', 'command'] },
      { id: 'f1', key: 'F1', modifiers: [] },
    ]
    const MOD_SYMBOLS = { control: '⌃', option: '⌥', shift: '⇧', command: '⌘' }
    /** The keys of a hotkey in macOS order: ⌃⌥⇧⌘, then the key. */
    const hotkeyParts = choice => choice.key === '' ? [] : [...['control', 'option', 'shift', 'command']
      .filter(m => choice.modifiers.includes(m)).map(m => MOD_SYMBOLS[m]), choice.key]
    const hotkeyLabel = choice => hotkeyParts(choice).join('')
    const MOD_NAMES = { control: 'Control', option: 'Option', shift: 'Shift', command: 'Command' }
    /** "Control-Option-A", for screen readers: the keycap symbols are hidden from them. */
    const hotkeySpoken = choice => [...['control', 'option', 'shift', 'command']
      .filter(m => choice.modifiers.includes(m)).map(m => MOD_NAMES[m]), choice.key].join('-')

    const hotkeys = {
      choice: (() => {
        try { return HOTKEY_CHOICES.find(c => c.id === window.localStorage.getItem(HOTKEY_KEY)) ?? HOTKEY_CHOICES[0] } catch { return HOTKEY_CHOICES[0] }
      })(),
      status: { ok: true, message: 'off' },
      listeners: new Set(),
      sent: false,
      seq: undefined,
      polling: false,
      stopped: false,
      generation: 0,
      takers: [],
      notify() { for (const listener of hotkeys.listeners) listener() },
      subscribe(listener) { hotkeys.listeners.add(listener); return () => { hotkeys.listeners.delete(listener) } },
      snapshot() { return hotkeys.status },
      async apply(choice) {
        hotkeys.choice = choice
        try { window.localStorage.setItem(HOTKEY_KEY, choice.id) } catch {}
        hotkeys.status = { ok: true, message: 'pending' }
        hotkeys.notify()
        const attempt = hotkeys.attempt = (hotkeys.attempt ?? 0) + 1
        // While the plugin reloads, the page can briefly run ahead of its Host half and get 404;
        // a few retries cover that before the page reports an outdated Host.
        for (let tries = 0; ; tries++) {
          let status
          try {
            const response = await fetch(`${ROUTE}/hotkey`, {
              method: 'POST', cache: 'no-store', headers: { 'content-type': 'application/json' },
              body: JSON.stringify({ key: choice.key, modifiers: choice.modifiers }),
            })
            const body = await response.json().catch(() => ({}))
            if (body.hotkey !== undefined) status = body.hotkey
            else if (response.status === 404 && tries < 4) status = undefined
            else status = { ok: false, message: response.status === 404 ? 'stale' : `HTTP ${String(response.status)}` }
          } catch (error) {
            status = tries < 4 ? undefined : { ok: false, message: error instanceof Error ? error.message : String(error) }
          }
          if (attempt !== hotkeys.attempt) return // a newer choice replaced this one
          if (status !== undefined) {
            // With no hotkey chosen, a failed call registers nothing, so there is nothing to warn about.
            hotkeys.status = choice.key === '' && !status.ok ? { ok: true, message: 'off' } : status
            break
          }
          await new Promise(resolve => setTimeout(resolve, 1500 * (tries + 1)))
        }
        hotkeys.notify()
      },
      /** Called once the Host answers status: re-send the saved choice and start listening. */
      start() {
        // A disposed page module can be applied again without reloading the window.
        if (hotkeys.stopped) {
          hotkeys.stopped = false
          hotkeys.generation += 1
          hotkeys.polling = false
          hotkeys.sent = false
          hotkeys.seq = undefined
          hotkeys.instance = undefined
        }
        if (!hotkeys.sent) { hotkeys.sent = true; void hotkeys.apply(hotkeys.choice) }
        if (!hotkeys.polling) {
          hotkeys.polling = true
          void hotkeys.poll(hotkeys.generation)
        }
      },
      /** Invalidate an in-flight poll, so a later start cannot leave two listeners behind. */
      stop() {
        hotkeys.stopped = true
        hotkeys.generation += 1
        hotkeys.polling = false
        hotkeys.sent = false
        hotkeys.seq = undefined
        hotkeys.instance = undefined
        hotkeys.takers = []
      },
      async poll(generation) {
        let failures = 0
        while (!hotkeys.stopped && generation === hotkeys.generation) {
          try {
            const after = hotkeys.seq === undefined ? -1 : hotkeys.seq
            const response = await fetch(`${ROUTE}/events?after=${String(after)}`, { cache: 'no-store' })
            if (!response.ok) throw new Error(`HTTP ${String(response.status)}`)
            const { seq, hotkey: hostKey, instance } = await response.json()
            if (generation !== hotkeys.generation) return
            // A restarted Host starts over at 0 with no hotkey: take its counter and re-send the choice.
            const restarted = typeof instance === 'string' && hotkeys.instance !== undefined && instance !== hotkeys.instance
            if (typeof instance === 'string') hotkeys.instance = instance
            if (restarted || (hotkeys.seq !== undefined && seq < hotkeys.seq)) hotkeys.seq = undefined
            if (hotkeys.seq !== undefined && seq > hotkeys.seq) {
              // Every open page hears the press and the Host gives it to the first claim;
              // each background page waits a little so a visible page wins.
              const taker = hotkeys.takers[0]
              if (taker !== undefined) taker(seq)
            }
            hotkeys.seq = seq
            failures = 0
            const wanted = hotkeys.choice
            const same = hostKey !== undefined && hostKey.key === wanted.key
              && [...hostKey.modifiers].sort().join() === [...wanted.modifiers].sort().join()
            if (hostKey !== undefined && !same && hotkeys.status.message !== 'pending' && hotkeys.status.ok) {
              // After a restart this page restores its choice. Otherwise another page (another tab,
              // or the Desktop window beside a browser) changed it: follow, instead of fighting over it.
              if (restarted || typeof instance !== 'string') void hotkeys.apply(wanted)
              else hotkeys.adopt(hostKey)
            }
          } catch {
            if (generation !== hotkeys.generation) return
            failures += 1
            await new Promise(resolve => setTimeout(resolve, Math.min(2000 * failures, 30_000)))
          }
        }
        if (generation === hotkeys.generation) hotkeys.polling = false
      },
      /** The most recently registered (focused) taker gets presses. */
      take(handler) {
        hotkeys.takers = [handler, ...hotkeys.takers.filter(h => h !== handler)]
        return () => { hotkeys.takers = hotkeys.takers.filter(h => h !== handler) }
      },
      /** Show and save the hotkey another page registered, without sending it again. */
      adopt(hostKey) {
        const sameKeys = c => c.key === hostKey.key && [...c.modifiers].sort().join() === [...(hostKey.modifiers ?? [])].sort().join()
        const choice = HOTKEY_CHOICES.find(sameKeys) ?? HOTKEY_CHOICES[0]
        hotkeys.choice = choice
        try { window.localStorage.setItem(HOTKEY_KEY, choice.id) } catch {}
        hotkeys.status = { ok: true, message: choice.key === '' ? 'off' : 'ok' }
        hotkeys.notify()
      },
    }
    // Another tab of this page saved a new choice: show it here too.
    const onStorage = (event) => {
      if (event.key !== HOTKEY_KEY) return
      const choice = HOTKEY_CHOICES.find(c => c.id === event.newValue)
      if (choice !== undefined && choice !== hotkeys.choice) { hotkeys.choice = choice; hotkeys.notify() }
    }

    /**
     * Whether the window hides during capture: the user's dropdown choice, saved in this browser
     * (localStorage), else the Host's `hideWindow` default. Shared by every composer on the page.
     */
    const PREF_KEY = 'dsh-screenshot:window'
    const windowPref = {
      value: (() => { try { const v = window.localStorage.getItem(PREF_KEY); return v === 'hide' || v === 'keep' ? v : null } catch { return null } })(),
      listeners: new Set(),
      set(value) {
        windowPref.value = value
        try { window.localStorage.setItem(PREF_KEY, value) } catch {}
        for (const listener of windowPref.listeners) listener()
      },
      subscribe(listener) { windowPref.listeners.add(listener); return () => { windowPref.listeners.delete(listener) } },
      snapshot() { return windowPref.value },
    }

    /** /Users/name/Downloads/x.png → ~/Downloads/x.png, for display only. */
    function shortPath(path) {
      return path.replace(/^\/Users\/[^/]+(?=\/)/u, '~')
    }

    /** Put the image on the clipboard, for when the composer cannot take it right now. */
    async function copyImage(file) {
      await navigator.clipboard.write([new ClipboardItem({ [file.type || 'image/png']: file })])
    }

    function screenshotName() {
      const d = new Date()
      const p = n => String(n).padStart(2, '0')
      return `screenshot-${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}-${p(d.getHours())}${p(d.getMinutes())}${p(d.getSeconds())}.png`
    }

    /**
     * Hand the image to the composer through its document paste route, which applies the
     * same validation, limits and upload as pasting an image with Cmd+V. The route picks
     * the composer that last held focus, so the caller first makes sure that is its own.
     * @returns whether a composer accepted the paste.
     */
    function addToComposer(file) {
      const data = new DataTransfer()
      data.items.add(file)
      const event = new ClipboardEvent('paste', { clipboardData: data, bubbles: true, cancelable: true })
      document.body.dispatchEvent(event)
      return event.defaultPrevented
    }

    function ScissorsIcon({ busy }) {
      if (busy) {
        return h('svg', { width: 16, height: 16, viewBox: '0 0 16 16', fill: 'none', 'aria-hidden': true },
          h('circle', { cx: 8, cy: 8, r: 5.5, stroke: 'currentColor', strokeOpacity: 0.25, strokeWidth: 1.5 }),
          h('path', { className: 'dsh-shot-spin', d: 'M8 2.5a5.5 5.5 0 0 1 5.5 5.5', stroke: 'currentColor', strokeWidth: 1.5, strokeLinecap: 'round' }))
      }
      return h('svg', {
        width: 16, height: 16, viewBox: '0 0 16 16', fill: 'none', stroke: 'currentColor',
        strokeWidth: 1.3, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true,
      },
      h('circle', { cx: 4.25, cy: 4.5, r: 2 }),
      h('circle', { cx: 4.25, cy: 11.5, r: 2 }),
      h('path', { d: 'M5.9 5.65 13.5 11.9' }),
      h('path', { d: 'M5.9 10.35 13.5 4.1' }))
    }

    /** Same glyph, size and stroke as the permission chip's chevron (14px box, 16-unit outline). */
    function CaretIcon() {
      return h('svg', { width: 14, height: 14, viewBox: '0 0 16 16', fill: 'none', strokeWidth: 1, 'aria-hidden': true },
        h('path', { d: 'M4 6L7.29289 9.29289C7.68342 9.68342 8.31658 9.68342 8.70711 9.29289L12 6', stroke: 'currentColor' }))
    }

    function CheckIcon() {
      return h('svg', { width: 14, height: 14, viewBox: '0 0 14 14', fill: 'none', 'aria-hidden': true },
        h('path', { d: 'M3 7.25 5.75 10 11 4.5', stroke: 'currentColor', strokeWidth: 1.4, strokeLinecap: 'round', strokeLinejoin: 'round' }))
    }

    /** 14px line icons for the menu rows and notices, in the host's outline style. */
    const GLYPHS = {
      hide: ['M2.2 8s2.1-4 5.8-4c1.1 0 2 .3 2.9.8M13.8 8s-2.1 4-5.8 4c-1.1 0-2-.3-2.9-.8', 'M2.5 2.5l11 11', 'M6.6 6.6a2 2 0 0 0 2.8 2.8'],
      show: ['M2.2 8s2.1-4 5.8-4 5.8 4 5.8 4-2.1 4-5.8 4-5.8-4-5.8-4Z', 'M8 9.9a1.9 1.9 0 1 0 0-3.8 1.9 1.9 0 0 0 0 3.8Z'],
      info: ['M8 13.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11Z', 'M8 7.4v3.3M8 5.3h.01'],
      success: ['M8 13.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11Z', 'M5.6 8.1l1.7 1.7 3.1-3.4'],
      warn: ['M7.1 2.9 1.9 12a1 1 0 0 0 .9 1.5h10.4a1 1 0 0 0 .9-1.5L8.9 2.9a1 1 0 0 0-1.8 0Z', 'M8 6.3v3M8 11.3h.01'],
      error: ['M8 13.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11Z', 'M8 5.2v3.4M8 10.8h.01'],
    }
    function Glyph({ name, size = 14 }) {
      return h('svg', {
        width: size, height: size, viewBox: '0 0 16 16', fill: 'none', stroke: 'currentColor', strokeWidth: 1.3,
        strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true,
      }, (GLYPHS[name] ?? []).map((d, i) => h('path', { key: i, d })))
    }

    /** A hotkey as keycaps, like the host's tooltip shortcuts. */
    function Keys({ choice }) {
      return h('span', { className: 'dsh-shot-keys', 'aria-hidden': true },
        hotkeyParts(choice).map((part, i) => h('kbd', { key: i, className: 'dsh-shot-kbd' }, part)))
    }

    /**
     * Place a fixed-size floating box next to its anchor. Prefer the space above,
     * like the composer's other popovers, but use whichever side fits (or has more
     * room) and never let the box cross the viewport's 12px safe inset.
     */
    function floatingPosition({ anchor, width, height, viewportWidth, viewportHeight, align }) {
      const margin = 12
      const gap = 8
      const maxEdge = Math.max(margin, viewportHeight - margin)
      const anchorTop = Math.min(Math.max(anchor.top, margin), maxEdge)
      const anchorBottom = Math.min(Math.max(anchor.bottom, anchorTop), maxEdge)
      const above = Math.max(0, anchorTop - margin - gap)
      const below = Math.max(0, viewportHeight - margin - anchorBottom - gap)
      const wantedHeight = Math.min(height, Math.max(0, viewportHeight - margin * 2))
      const side = above >= wantedHeight || above >= below ? 'above' : 'below'
      const maxHeight = Math.max(0, Math.floor(side === 'above' ? above : below))
      const shownHeight = Math.min(height, maxHeight)
      const wantedTop = side === 'above' ? anchorTop - gap - shownHeight : anchorBottom + gap
      const maxTop = Math.max(margin, viewportHeight - margin - shownHeight)
      const top = Math.min(Math.max(wantedTop, margin), maxTop)
      const wantedLeft = align === 'center' ? anchor.left + anchor.width / 2 - width / 2 : anchor.left - 4
      const maxLeft = Math.max(margin, viewportWidth - margin - width)
      const left = Math.min(Math.max(wantedLeft, margin), maxLeft)
      return { left, top, maxHeight, side }
    }

    /** Focus a control in a fixed popover without scrolling the page behind it. */
    function focusFloatingControl(node) {
      if (!node) return
      const focus = () => {
        if (!node.isConnected || getComputedStyle(node).visibility === 'hidden') return
        node.focus({ preventScroll: true })
        // The popover may be height-limited, so keyboard focus must also bring the
        // control into view inside its own scroll container.
        node.scrollIntoView({ block: 'nearest', inline: 'nearest' })
      }
      // Floating renders its first pass hidden while it measures. Parent effects
      // can run before that pass has made the popover visible, so retry next task.
      if (getComputedStyle(node).visibility === 'hidden') setTimeout(focus, 0)
      else focus()
    }

    /** A fixed element next to `anchor`, portaled to the body and kept inside the viewport. */
    function Floating({ anchor, align, nodeRef, className, children, ...rest }) {
      const ownRef = useRef(null)
      const ref = nodeRef ?? ownRef
      const [pos, setPos] = useState(null)
      useLayoutEffect(() => {
        const place = () => {
          const target = anchor.current
          const node = ref.current
          if (target === null || node === null) return
          const r = target.getBoundingClientRect()
          const next = floatingPosition({
            anchor: r,
            width: node.offsetWidth,
            // scrollHeight keeps the natural content height after maxHeight constrains the box.
            height: Math.max(node.offsetHeight, node.scrollHeight),
            viewportWidth: window.innerWidth,
            viewportHeight: window.innerHeight,
            align,
          })
          setPos(prev => prev !== null && prev.left === next.left && prev.top === next.top
            && prev.maxHeight === next.maxHeight && prev.side === next.side ? prev : next)
        }
        place()
        window.addEventListener('resize', place)
        window.addEventListener('scroll', place, true)
        // A notice can grow after it opens (long errors, font loading), and a menu can
        // gain a warning. Re-measure when either the popup or its anchor changes size.
        const resizeObserver = typeof ResizeObserver === 'function' ? new ResizeObserver(place) : null
        const node = ref.current
        if (resizeObserver !== null && node !== null) {
          resizeObserver.observe(node)
          if (anchor.current !== null) resizeObserver.observe(anchor.current)
        }
        // Text/child updates can change scroll height before a resize frame arrives.
        // The mutation pass also covers renderers where ResizeObserver is throttled.
        const mutationObserver = typeof MutationObserver === 'function' ? new MutationObserver(place) : null
        if (mutationObserver !== null && node !== null) {
          mutationObserver.observe(node, { childList: true, subtree: true, characterData: true })
        }
        return () => {
          window.removeEventListener('resize', place)
          window.removeEventListener('scroll', place, true)
          resizeObserver?.disconnect()
          mutationObserver?.disconnect()
        }
      }, [anchor, align, ref])
      const style = pos === null
        ? { left: 0, top: 0, visibility: 'hidden' }
        : { left: `${pos.left}px`, top: `${pos.top}px`, maxHeight: `${pos.maxHeight}px` }
      return createPortal(h('div', { ref, className, style, ...rest }, children), document.body)
    }

    function ScreenshotButton({ t, useAccess, useInput, useSession }) {
      const status = useSyncExternalStore(support.subscribe, support.snapshot)
      useEffect(() => { support.load() }, [])
      const uploadDenied = useAccess('fileUploads/upload') === false
      const phase = useInput(state => state.phase)
      const subagentMode = useSession(s => s.subagent === null ? 'none' : s.subagent.address.mode)
      const removed = useSession(s => s.removed) === true
      // Same intake gate as the composer's own file paths (canAcceptDrop), minus states this slot cannot see.
      const inputBusy = phase === 'adjudicating' || phase === 'submitting' || phase === 'sending'
      const disabled = inputBusy || removed || (subagentMode !== 'none' && subagentMode !== 'continuable')

      const [capturing, setCapturing] = useState(false)
      const [hover, setHover] = useState(false)
      const [notice, setNotice] = useState(null)
      const [menuOpen, setMenuOpen] = useState(false)
      const savedPref = useSyncExternalStore(windowPref.subscribe, windowPref.snapshot)
      const buttonRef = useRef(null)
      const caretRef = useRef(null)
      const splitRef = useRef(null)
      const menuRef = useRef(null)
      const noticeRef = useRef(null)
      const primaryRef = useRef(null)
      const mounted = useRef(true)
      const jobRef = useRef(undefined)
      const descriptionId = useId()
      const menuId = useId()
      useEffect(() => {
        mounted.current = true
        return () => {
          mounted.current = false
          // Nobody is left to receive the image, so the editor is closed instead of left on screen.
          const id = jobRef.current
          if (id !== undefined) fetch(`${ROUTE}/cancel?id=${encodeURIComponent(id)}`, { method: 'POST', keepalive: true }).catch(() => {})
        }
      }, [])

      // Window hiding only applies inside the Desktop window; a browser page never hides anything.
      // The system fallback (no Swift compiler) never hides the window, so it offers no choice.
      const canChoose = inDesktopWindow() && status?.canHideWindow === true && status?.editor !== 'fallback'
      const hides = canChoose && (savedPref ?? (status?.hideWindow === false ? 'keep' : 'hide')) === 'hide'
      // The hotkey needs the editor, not the system fallback.
      const canHotkey = status?.editor !== 'fallback'
      const hotkeyStatus = useSyncExternalStore(hotkeys.subscribe, hotkeys.snapshot)
      const hotkeyChoice = hotkeys.choice
      const hasMenu = canChoose || canHotkey

      // Hover or keyboard focus opens the tooltip after the host's 500ms delay.
      const [tipOpen, setTipOpen] = useState(false)
      useEffect(() => {
        if (!hover || capturing || disabled || notice !== null || menuOpen) { setTipOpen(false); return }
        const timer = setTimeout(() => { setTipOpen(true) }, 500)
        return () => { clearTimeout(timer) }
      }, [hover, capturing, disabled, notice, menuOpen])

      const closeMenu = useCallback((refocus) => {
        setMenuOpen(false)
        if (refocus) caretRef.current?.focus({ preventScroll: true })
      }, [])

      // Menu keyboard and dismissal: arrows move between options, Escape closes (consumed so the
      // composer's Esc-Esc stop does not see it), Tab or a click elsewhere closes.
      useEffect(() => {
        if (!menuOpen) return
        const items = () => [...(menuRef.current?.querySelectorAll('[role=menuitemradio]') ?? [])]
        const checked = items().find(item => item.getAttribute('aria-checked') === 'true') ?? items()[0]
        focusFloatingControl(checked)
        const onKey = (event) => {
          if (event.isComposing) return
          const list = items()
          const index = list.indexOf(document.activeElement)
          if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); closeMenu(true); return }
          if (event.key === 'Tab') { closeMenu(false); return }
          let next
          if (event.key === 'ArrowDown') next = list[(index + 1) % list.length]
          else if (event.key === 'ArrowUp') next = list[(index - 1 + list.length) % list.length]
          else if (event.key === 'Home') next = list[0]
          else if (event.key === 'End') next = list[list.length - 1]
          if (next !== undefined) { event.preventDefault(); focusFloatingControl(next) }
        }
        const onPointer = (event) => {
          if (menuRef.current?.contains(event.target) || caretRef.current?.contains(event.target)) return
          setMenuOpen(false)
        }
        document.addEventListener('keydown', onKey, true)
        document.addEventListener('pointerdown', onPointer, true)
        return () => {
          document.removeEventListener('keydown', onKey, true)
          document.removeEventListener('pointerdown', onPointer, true)
        }
      }, [menuOpen, closeMenu])

      useEffect(() => { if (capturing || disabled) setMenuOpen(false) }, [capturing, disabled])

      const choose = useCallback((value) => {
        windowPref.set(value)
        closeMenu(true)
      }, [closeMenu])

      const chooseHotkey = useCallback((choice) => {
        void hotkeys.apply(choice)
        closeMenu(true)
      }, [closeMenu])

      const closeNotice = useCallback(() => {
        const node = noticeRef.current
        const hadFocus = node !== null && node.contains(document.activeElement)
        setNotice(null)
        if (hadFocus) buttonRef.current?.focus({ preventScroll: true })
      }, [])

      // An actionable notice takes keyboard focus; informational ones close by themselves.
      // Escape (consumed, so the composer's Esc-Esc stop does not see it) or a click elsewhere closes any notice.
      useEffect(() => {
        if (notice === null) return
        if (notice.action !== undefined && notice.action !== 'reveal') focusFloatingControl(primaryRef.current)
        const timer = notice.action === undefined || notice.action === 'reveal' ? setTimeout(() => { setNotice(null) }, 8000) : undefined
        const onKey = (event) => {
          if (event.key !== 'Escape' || event.isComposing) return
          event.preventDefault()
          event.stopPropagation()
          closeNotice()
        }
        const onPointer = (event) => {
          if (noticeRef.current?.contains(event.target) || buttonRef.current?.contains(event.target)) return
          setNotice(null)
        }
        document.addEventListener('keydown', onKey, true)
        document.addEventListener('pointerdown', onPointer, true)
        return () => {
          if (timer !== undefined) clearTimeout(timer)
          document.removeEventListener('keydown', onKey, true)
          document.removeEventListener('pointerdown', onPointer, true)
        }
      }, [notice, closeNotice])

      const show = useCallback((next) => { if (mounted.current) setNotice({ ...next, seq: Date.now() }) }, [])

      /**
       * Make this composer the paste route's target: the route follows focusin, so focus moves
       * to this button unless focus is already inside this composer (the editor keeps its caret).
       */
      const claimPasteRoute = useCallback(() => {
        const button = buttonRef.current
        if (button === null) return
        const card = button.closest('[data-composer-card]')
        const focused = document.activeElement
        if (card === null || !(focused instanceof Node) || !card.contains(focused)) button.focus({ preventScroll: true })
      }, [])

      const deliver = useCallback((file) => {
        const button = buttonRef.current
        if (!mounted.current || button === null || !button.isConnected) return
        claimPasteRoute()
        if (addToComposer(file)) {
          setNotice(null)
          // claimPasteRoute may have moved focus to this button; typing goes on in the editor.
          if (document.activeElement === button) {
            const editor = button.closest('[data-composer-card]')?.querySelector('[contenteditable="true"], textarea')
            if (editor instanceof HTMLElement) editor.focus({ preventScroll: true })
          }
          return
        }
        show({ level: 'error', text: t('refused'), action: 'retry', file })
      }, [claimPasteRoute, show, t])

      const openSettings = useCallback(() => {
        void (async () => {
          try {
            const response = await fetch(`${ROUTE}/permission`, { method: 'POST', cache: 'no-store' })
            if (!response.ok) {
              const body = await response.json().catch(() => ({}))
              throw new Error(typeof body.message === 'string' ? body.message : `HTTP ${String(response.status)}`)
            }
            closeNotice()
          } catch (error) {
            show({ level: 'error', text: t('settingsFailed', { message: error instanceof Error ? error.message : String(error) }), action: 'settings' })
          }
        })()
      }, [closeNotice, show, t])

      /** Show the outcome of a non-image job state. */
      const report = useCallback((body, status) => {
        const state = body.state ?? body.code
        if (state === 'cancelled') return
        if (state === 'permission') show({ level: 'warn', text: t('permission'), action: 'settings' })
        else if (state === 'copied') show({ level: 'success', text: t('copied') })
        else if (state === 'saved') {
          const path = typeof body.path === 'string' ? body.path : undefined
          show({ level: 'success', text: t('saved'), detail: path === undefined ? undefined : shortPath(path), action: path === undefined ? undefined : 'reveal', path })
        }
        else if (state === 'idle') show({ level: 'info', text: t('idle') })
        else if (state === 'busy') show({ level: 'info', text: t('busy') })
        else if (state === 'timeout') show({ level: 'info', text: t('timeout') })
        else if (state === 'unloading') show({ level: 'info', text: t('unloading') })
        else if (state === 'unknown' || state === 'delivered') show({ level: 'info', text: t('lost') })
        else show({ level: 'error', text: t('failed', { message: body.message ?? `HTTP ${String(status)}` }) })
      }, [show, t])

      const capture = useCallback(async (event) => {
        if (!mounted.current || capturing || disabled) return
        // Shift-click keeps the window for this one capture; a hotkey press never hides it,
        // because the user is in another app and this window is not in the way.
        const hide = hides && !event.shiftKey && event.type !== 'hotkey'
        // Claim the route now, while this window still has system focus.
        claimPasteRoute()
        setNotice(null)
        setHover(false)
        setMenuOpen(false)
        setCapturing(true)
        // The first capture waits for the editor to compile; say so instead of a silent spinner.
        if (status?.editor === 'building') show({ level: 'info', text: t('building') })
        try {
          const lang = String(document.documentElement.lang || navigator.language).toLowerCase().startsWith('zh') ? 'zh' : 'en'
          const pressQuery = event.type === 'hotkey' ? `&press=${String(event.press)}` : ''
          // In the Desktop window, an added image brings this window to the front, also after a hotkey press in another app.
          const frontQuery = inDesktopWindow() ? '&front=1' : ''
          const query = `?window=${hide ? 'hide' : 'keep'}${hide ? '' : '&keepWindow=1'}&lang=${lang}${pressQuery}${frontQuery}`
          const started = await fetch(`${ROUTE}/capture${query}`, { method: 'POST', cache: 'no-store' })
          const startBody = await started.json().catch(() => ({}))
          // Another open page took this hotkey press; it shows the result, this page says nothing.
          if (startBody.code === 'claimed') return
          if (started.status !== 202 || typeof startBody.id !== 'string') { report(startBody, started.status); return }
          jobRef.current = startBody.id
          // The editor can stay open for minutes; each poll waits up to 5 s on the Host.
          for (let attempt = 0; attempt < 1000; attempt++) {
            const response = await fetch(`${ROUTE}/result?id=${encodeURIComponent(startBody.id)}`, { cache: 'no-store' })
            const type = response.headers.get('content-type') ?? ''
            if (response.ok && type.startsWith('image/')) {
              const blob = await response.blob()
              deliver(new File([blob], screenshotName(), { type: 'image/png', lastModified: Date.now() }))
              return
            }
            const body = await response.json().catch(() => ({}))
            if (response.ok && body.state === 'pending') continue
            report(body, response.status)
            return
          }
          // The page stops waiting; the editor is closed too instead of being left on screen.
          fetch(`${ROUTE}/cancel?id=${encodeURIComponent(startBody.id)}`, { method: 'POST', cache: 'no-store' }).catch(() => {})
          show({ level: 'info', text: t('timeout') })
        } catch (error) {
          show({ level: 'error', text: t('failed', { message: error instanceof Error ? error.message : String(error) }) })
        } finally {
          jobRef.current = undefined
          if (mounted.current) setCapturing(false)
        }
      }, [capturing, disabled, hides, status, claimPasteRoute, deliver, report, show, t])

      // Hotkey presses go to the composer that last had focus (else the first one mounted).
      const captureRef = useRef(capture)
      captureRef.current = capture
      const ready = status?.supported === true && !uploadDenied
      useEffect(() => {
        if (!ready) return
        let delayed
        const taker = (press) => {
          if (delayed !== undefined) clearTimeout(delayed)
          const fire = () => {
            delayed = undefined
            if (mounted.current) void captureRef.current({ type: 'hotkey', shiftKey: false, press })
          }
          if (document.visibilityState === 'visible') fire()
          else delayed = setTimeout(fire, 400)
        }
        const release = hotkeys.take(taker)
        // Join at the back so an already focused composer keeps the hotkey.
        hotkeys.takers = [...hotkeys.takers.filter(h => h !== taker), taker]
        const card = buttonRef.current?.closest('[data-composer-card]')
        const onFocus = () => { hotkeys.take(taker) }
        card?.addEventListener('focusin', onFocus)
        return () => {
          if (delayed !== undefined) clearTimeout(delayed)
          card?.removeEventListener('focusin', onFocus)
          release()
        }
      }, [ready])

      if (!ready) return null
      const label = capturing ? t('capturing') : t('label')
      const windowHint = canChoose ? t(hides ? 'tooltipHiding' : 'tooltipKeeping') : null
      const keysHint = t(status.editor === 'fallback' ? 'tooltipFallback' : 'tooltipKeys')
      const buildingHint = status.editor === 'building' ? t('tooltipBuilding') : null
      const activeHotkey = canHotkey && hotkeyStatus.ok && hotkeyChoice.key !== '' ? hotkeyLabel(hotkeyChoice) : ''
      const hotkeyHint = activeHotkey === '' ? null : t('tooltipHotkey', { key: activeHotkey })
      const description = [t('tooltip'), buildingHint, keysHint, windowHint, hotkeyHint].filter(Boolean).join('. ')
      let hotkeyWarning = null
      if (canHotkey && !hotkeyStatus.ok) {
        hotkeyWarning = hotkeyStatus.message === 'taken' ? t('hotkeyTaken')
          : hotkeyStatus.message === 'stale' ? t('hotkeyStale')
            : t('hotkeyFailed', { message: hotkeyStatus.message })
      }

      const menuItem = (key, checked, text, onSelect, { icon, trailing, label } = {}) => h('button', {
        key,
        type: 'button',
        role: 'menuitemradio',
        'aria-label': label,
        className: 'dsh-shot-item',
        'aria-checked': checked,
        tabIndex: -1,
        onClick: onSelect,
      },
      icon ? h('span', { className: 'dsh-shot-item-icon' }, h(Glyph, { name: icon })) : null,
      h('span', { className: 'dsh-shot-item-label' }, text),
      trailing ?? null,
      h('span', { className: 'dsh-shot-check' }, checked ? h(CheckIcon) : null))

      let action = null
      let secondary = null
      if (notice?.action === 'reveal') {
        action = h('button', {
          ref: primaryRef, type: 'button', className: 'dsh-shot-action', onClick: () => {
            const path = notice.path
            closeNotice()
            void (async () => {
              try {
                const response = await fetch(`${ROUTE}/reveal`, {
                  method: 'POST', cache: 'no-store', headers: { 'content-type': 'application/json' },
                  body: JSON.stringify({ path }),
                })
                if (!response.ok) throw new Error(`HTTP ${String(response.status)}`)
              } catch (error) {
                show({ level: 'error', text: t('revealFailed', { message: error instanceof Error ? error.message : String(error) }) })
              }
            })()
          },
        }, t('reveal'))
      } else if (notice?.action === 'settings') {
        action = h('button', { ref: primaryRef, type: 'button', className: 'dsh-shot-action', 'data-primary': '', onClick: openSettings }, t('openSettings'))
      } else if (notice?.action === 'retry') {
        action = h('button', { ref: primaryRef, type: 'button', className: 'dsh-shot-action', 'data-primary': '', onClick: () => { deliver(notice.file) } }, t('retry'))
        secondary = h('button', {
          type: 'button', className: 'dsh-shot-action', onClick: () => {
            const file = notice.file
            copyImage(file).then(() => { show({ level: 'success', text: t('copied') }) },
              (error) => { show({ level: 'error', text: t('copyFailed', { message: error instanceof Error ? error.message : String(error) }), action: 'retry', file }) })
          },
        }, t('copyImage'))
      }

      // Keep the editor's focus and caret, as the host's own composer buttons do.
      const keepFocus = (event) => { if (event.button === 0) event.preventDefault() }

      return h(React.Fragment, null,
        h('span', { ref: splitRef, className: 'dsh-shot-split', 'data-split': hasMenu ? '' : undefined, 'data-busy': capturing ? '' : undefined },
          h('button', {
            ref: buttonRef,
            type: 'button',
            className: 'dsh-shot-btn',
            'aria-label': label,
            'aria-describedby': descriptionId,
            'aria-busy': capturing,
            disabled: disabled || capturing,
            onMouseDown: keepFocus,
            onClick: capture,
            onMouseEnter: () => { setHover(true) },
            onMouseLeave: () => { setHover(false) },
            onFocus: (event) => { if (event.currentTarget.matches(':focus-visible')) setHover(true) },
            onBlur: () => { setHover(false) },
          }, h(ScissorsIcon, { busy: capturing }), h('span', { id: descriptionId, className: 'dsh-shot-hidden' }, description)),
          hasMenu && h('button', {
            ref: caretRef,
            type: 'button',
            className: 'dsh-shot-btn dsh-shot-caret',
            'aria-label': t('options'),
            'aria-haspopup': 'menu',
            'aria-expanded': menuOpen,
            'aria-controls': menuOpen ? menuId : undefined,
            disabled: disabled || capturing,
            onMouseDown: keepFocus,
            onClick: () => { setMenuOpen(open => !open) },
            onKeyDown: (event) => {
              if (event.key === 'ArrowDown' || event.key === 'ArrowUp') { event.preventDefault(); setMenuOpen(true) }
            },
          }, h(CaretIcon))),
        tipOpen && h(Floating, { anchor: splitRef, align: 'center', className: 'dsh-shot-tip', role: 'tooltip', 'aria-hidden': true },
          h('span', { className: 'dsh-shot-tip-head' }, t('tooltip'), activeHotkey !== '' ? h(Keys, { choice: hotkeyChoice }) : null),
          buildingHint !== null ? h('small', null, buildingHint) : null,
          h('small', null, keysHint),
          windowHint !== null ? h('small', null, windowHint) : null),
        menuOpen && h(Floating, {
          anchor: splitRef, align: 'start', nodeRef: menuRef, className: 'dsh-shot-menu',
          id: menuId, role: 'menu', 'aria-label': t('options'),
        },
        canChoose && h('div', { className: 'dsh-shot-group', role: 'presentation' }, t('windowGroup')),
        canChoose && menuItem('hide', hides, t('hideWindow'), () => { choose('hide') }, { icon: 'hide' }),
        canChoose && menuItem('keep', !hides, t('keepWindow'), () => { choose('keep') }, { icon: 'show' }),
        canChoose && canHotkey && h('div', { className: 'dsh-shot-sep', role: 'separator' }),
        canHotkey && h('div', { className: 'dsh-shot-group', role: 'presentation' }, t('hotkeyGroup')),
        ...(canHotkey ? HOTKEY_CHOICES.map(choice => menuItem(
          'hotkey-' + choice.id, hotkeyChoice.id === choice.id,
          choice.key === '' ? t('hotkeyOff') : h(Keys, { choice }),
          () => { chooseHotkey(choice) },
          { label: choice.key === '' ? undefined : t('hotkeyName', { keys: hotkeySpoken(choice) }) },
        )) : []),
        hotkeyWarning !== null && h('div', { className: 'dsh-shot-warn', role: 'alert' }, h(Glyph, { name: 'error', size: 14 }), h('span', null, hotkeyWarning))),
        notice !== null && h(Floating, {
          key: notice.seq, anchor: buttonRef, align: 'start', nodeRef: noticeRef, className: 'dsh-shot-notice',
          role: notice.action === undefined ? 'status' : 'alert', 'data-level': notice.level,
        },
        h('div', { className: 'dsh-shot-notice-body' },
          h('span', { className: 'dsh-shot-notice-icon' }, h(Glyph, { name: notice.level, size: 16 })),
          h('p', null, notice.text, notice.detail ? h(React.Fragment, null, h('br'), h('code', null, notice.detail)) : null)),
        h('div', { className: 'dsh-shot-actions' },
          // Beside a main action, Close only dismisses, so it drops its outline.
          h('button', { type: 'button', className: 'dsh-shot-action', 'data-ghost': action !== null ? '' : undefined, onClick: closeNotice }, t('dismiss')),
          secondary,
          action)))
    }

    return {
      inject: ['slots', 'locale'],
      apply(ctx) {
        ctx.effect(() => ctx.locale.register(NS, 'zh', zh), 'screenshot: zh dictionary')
        ctx.effect(() => ctx.locale.register(NS, 'en', en), 'screenshot: en dictionary')
        ctx.effect(() => {
          const style = document.createElement('style')
          style.dataset.plugin = '@local/dsh-screenshot'
          style.textContent = CSS
          document.head.appendChild(style)
          return () => { style.remove() }
        }, 'screenshot: styles')
        ctx.effect(() => () => { support.dispose() }, 'screenshot: status retry')
        ctx.effect(() => {
          window.addEventListener('storage', onStorage)
          return () => { window.removeEventListener('storage', onStorage) }
        }, 'screenshot: hotkey choice from other tabs')
        ctx.slots.inject('conversation.input.left', () => ctx.slots.register({
          name: 'conversation.input.left', id: 'local-screenshot', order: 10, locale: NS,
          label: () => ctx.locale.bind(NS)('label'),
        }, ScreenshotButton))
      },
    }
  },
})
