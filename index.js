/**
 * Host half of the screenshot bundle. A capture runs in the plugin's own editor
 * (native/*.swift, built once and kept running, see daemon.js): region selection with
 * window snapping, then rectangle, ellipse, arrow, pen, mosaic, text and number tools, and
 * send, copy, save or cancel. Without a Swift compiler the plugin falls back to macOS
 * `screencapture -i` (selection only).
 *
 * Routes (inside Connection's authentication fence, owner only):
 *   GET  /api/local-screenshot/status           support, window options, editor state, hotkey
 *   POST /api/local-screenshot/capture          start a job; ?window=hide|keep, ?lang=zh|en,
 *        ?press=N claims hotkey press N (each press is given to one page only),
 *        ?front=1 brings the Desktop window to the front when the image is added
 *        202 {id} | 409 busy | 409 claimed | 503 unloading
 *   GET  /api/local-screenshot/result?id=…      wait up to 5 s for the job
 *        200 image/png (send) | 200 {state:'pending'|'copied'|'saved'|'cancelled'|'idle'|'failed'|'permission'} | 404
 *   POST /api/local-screenshot/cancel?id=…      stop a running job
 *   GET  /api/local-screenshot/events?after=N   wait up to 5 s for hotkey presses after N
 *   POST /api/local-screenshot/hotkey           body {key, modifiers}; key '' turns it off
 *   POST /api/local-screenshot/permission       open the Screen Recording settings pane
 *   POST /api/local-screenshot/reveal           body {path}; select a file this Host saved in Finder
 */
import { randomUUID } from 'node:crypto'
import { lstat, mkdtemp, readFile, rename, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { CACHE_DIR, createEditorBuilder, ensureCacheDir, EditorDaemon, EditorUnavailable, run } from './daemon.js'

export const inject = ['connection']

/** Raised with every Host protocol change; the page compares it to find a stale Host. */
export const HOST_VERSION = 4
const BASE = '/api/local-screenshot'
const SCREENCAPTURE = '/usr/sbin/screencapture'
const OPEN = '/usr/bin/open'
/** The editor closes itself after 10 idle minutes; this is the Host's outer bound for the fallback. */
const CAPTURE_TIMEOUT_MS = 30 * 60 * 1000
/**
 * One poll waits at most this long. Before installing an update, Desktop refuses new API requests
 * and gives the ones in flight 10 s to finish; a longer poll makes every update fail with
 * "desktop update: task inspection timed out".
 */
const POLL_WAIT_MS = 5_000
/** A finished job's result is kept this long for a page that reconnects. */
const RESULT_TTL_MS = 5 * 60 * 1000
const SCREEN_RECORDING_SETTINGS = 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'
const MODIFIERS = new Set(['command', 'option', 'control', 'shift'])
/** Saved files the page may ask to show in Finder: only ones this Host saved, the latest few. */
const REVEALABLE_MAX = 20

/** The `.app` bundle that owns this Host process, or undefined outside the Desktop app. */
function appBundlePath() {
  const match = /^(.+?\.app)\/Contents\/MacOS\//u.exec(process.execPath)
  return match === null ? undefined : match[1]
}

const NO_STORE = { 'cache-control': 'no-store' }
const json = (status, body) => Response.json(body, { status, headers: NO_STORE })
const empty = status => new Response(null, { status, headers: NO_STORE })

/** The result of the system `screencapture` helper, including a launch failure with no stderr. */
export function fallbackCaptureOutcome(bytes, result) {
  if (bytes !== undefined && bytes.byteLength > 0) return { state: 'image', bytes, fallback: true }
  if (result.error !== null) {
    const message = result.stderr || (result.error instanceof Error ? result.error.message : String(result.error))
    return { state: 'failed', message }
  }
  if (result.stderr !== '') return { state: 'failed', message: result.stderr }
  return { state: 'cancelled' }
}

/** Resolve after `ms`, or earlier when `signal` aborts or `wake` is called. */
function waitFor(ms, signal, waiters) {
  return new Promise((resolve) => {
    const done = () => { clearTimeout(timer); signal?.removeEventListener('abort', done); waiters?.delete(done); resolve() }
    const timer = setTimeout(done, ms)
    signal?.addEventListener('abort', done, { once: true })
    waiters?.add(done)
  })
}

export function apply(ctx, config) {
  const hideWindow = config?.hideWindow !== false
  const supported = process.platform === 'darwin'
  const bundle = supported ? appBundlePath() : undefined
  const lifetime = new AbortController()
  const builder = createEditorBuilder(ctx.logger)
  /** The running or recently finished capture; only one at a time. */
  let job
  /** Hotkey presses: a counter the page long-polls, and the current registration. */
  let hotkeySeq = 0
  /** The last press a page claimed with ?press=N on /capture. */
  let claimedPress = 0
  const hotkeyWaiters = new Set()
  let hotkey = { key: '', modifiers: [], ok: true, message: 'off' }
  let editorState = 'building'
  const revealable = []
  /** Changes with every activation, so a page can tell a restarted Host from another page's hotkey change. */
  const instance = randomUUID()

  const daemon = new EditorDaemon({
    builder,
    logger: ctx.logger,
    onEvent(message) {
      if (message.event === 'hotkey') {
        hotkeySeq += 1
        for (const wake of [...hotkeyWaiters]) wake()
      } else if (message.event === 'hotkeyStatus') {
        hotkey = { ...hotkey, ok: message.ok === true, message: String(message.message ?? '') }
      }
    },
    onExit() {
      // Restart in the background so the next capture and the hotkey keep working.
      setTimeout(() => { if (!lifetime.signal.aborted) void warm() }, 1000).unref?.()
    },
  })

  /** Build and start the editor ahead of the first click, and re-register a saved hotkey. */
  let warmTimer
  async function warm() {
    try {
      await daemon.ensure()
      editorState = 'ready'
      if (hotkey.key !== '') await daemon.setHotkey(hotkey.key, hotkey.modifiers)
    } catch (error) {
      editorState = error instanceof EditorUnavailable ? 'fallback' : 'building'
      if (!(error instanceof EditorUnavailable)) ctx.logger?.warn?.('screenshot: editor start failed', error)
      // Retry in the background: installing the Xcode Command Line Tools (or fixing the build)
      // later restores the editor without reloading the plugin.
      clearTimeout(warmTimer)
      warmTimer = setTimeout(() => { if (!lifetime.signal.aborted) void warm() }, 30_000)
      warmTimer.unref?.()
    }
  }
  if (supported) void warm()

  function finishJob(target, outcome) {
    target.outcome = outcome
    for (const wake of [...target.waiters]) wake()
    const timer = setTimeout(() => { if (job === target) job = undefined }, RESULT_TTL_MS)
    timer.unref?.()
  }

  /** The system selection tool, used when the editor cannot be built (the window stays visible). */
  async function captureFallback(target) {
    const { signal } = target.controller
    let directory
    try {
      directory = await mkdtemp(join(tmpdir(), 'dsh-screenshot-'))
      const file = join(directory, 'screenshot.png')
      const result = await run(SCREENCAPTURE, ['-i', '-t', 'png', file], { signal, timeout: CAPTURE_TIMEOUT_MS })
      signal.throwIfAborted()
      let bytes
      try { bytes = await readFile(file) } catch (error) { if (error?.code !== 'ENOENT') throw error }
      finishJob(target, fallbackCaptureOutcome(bytes, result))
    } finally {
      if (directory !== undefined) await rm(directory, { recursive: true, force: true }).catch(() => {})
    }
  }

  async function runCapture(target, { wantHide, lang, front }) {
    // An editor that never shows its overlay (a capture API that never answers) still answers
    // pings, so the watchdog keeps it; this outer bound ends the job instead of leaving it busy.
    const signal = AbortSignal.any([target.controller.signal, AbortSignal.timeout(CAPTURE_TIMEOUT_MS)])
    let directory
    try {
      directory = await mkdtemp(join(tmpdir(), 'dsh-screenshot-'))
      const output = join(directory, 'screenshot.png')
      let result
      try {
        result = await daemon.capture({
          id: target.id, output, lang,
          ...(wantHide ? { hidePid: process.ppid, hideBundle: bundle } : {}),
        }, signal)
      } catch (error) {
        if (!(error instanceof EditorUnavailable)) throw error
        editorState = 'fallback'
        ctx.logger?.warn?.('screenshot: using screencapture fallback:', error.message)
        await captureFallback(target)
        return
      }
      signal.throwIfAborted()
      // The editor brought the hidden window back; bring this app to the front too. When the
      // editor crashed (or the watchdog stopped it) nothing showed the window again: do it here.
      // An image added from a hotkey press in another app comes to the front as well, so the user sees it.
      const comeForward = result.restored === true || (result.crashed === true && wantHide) || (front && result.action === 'send')
      if (bundle !== undefined && comeForward) await run(OPEN, [bundle])
      switch (result.action) {
        case 'send': finishJob(target, { state: 'image', bytes: await readFile(output) }); break
        case 'copy': finishJob(target, { state: 'copied' }); break
        case 'save':
          if (typeof result.path === 'string') {
            revealable.push(result.path)
            if (revealable.length > REVEALABLE_MAX) revealable.shift()
          }
          finishJob(target, { state: 'saved', path: result.path })
          break
        case 'permission': finishJob(target, { state: 'permission' }); break
        case 'busy': finishJob(target, { state: 'busy' }); break
        // The editor closes itself after 10 idle minutes; the page says so instead of staying silent.
        case 'cancel': finishJob(target, { state: result.reason === 'idle' ? 'idle' : 'cancelled' }); break
        default: finishJob(target, { state: 'failed', message: String(result.message ?? 'The screenshot editor failed.').slice(0, 500) })
      }
    } catch (error) {
      if (signal.aborted) {
        // Only the outer bound fired: stop the editor's capture too, so its overlay never stays up.
        const timedOut = !target.controller.signal.aborted
        if (timedOut) target.controller.abort()
        finishJob(target, { state: lifetime.signal.aborted ? 'unloading' : timedOut ? 'timeout' : 'cancelled' })
      } else {
        ctx.logger?.warn?.('screenshot: capture failed', error)
        finishJob(target, { state: 'failed', message: (error instanceof Error ? error.message : String(error)).slice(0, 500) })
      }
    } finally {
      if (directory !== undefined) await rm(directory, { recursive: true, force: true }).catch(() => {})
    }
  }

  function start(request) {
    if (!supported) return json(501, { code: 'unsupported', message: 'Screenshots need a macOS Host.' })
    if (lifetime.signal.aborted) return json(503, { code: 'unloading' })
    const params = new URL(request.url).searchParams
    // Every open page hears a hotkey press; only the first to claim it captures, the others stay quiet.
    const press = params.get('press')
    if (press !== null) {
      const n = Number(press)
      if (!Number.isInteger(n) || n <= claimedPress || n > hotkeySeq) return json(409, { code: 'claimed' })
      claimedPress = n
    }
    // The running job's id stays with the page that started it: the id alone fetches the image.
    if (job !== undefined && job.outcome === undefined) return json(409, { code: 'busy' })
    // The page sends its dropdown choice as window=hide|keep; hideWindow is the default for pages that send none.
    const requested = params.get('window')
    const keepWindow = requested === 'keep'
      || (requested !== 'hide' && (params.get('keepWindow') === '1' || !hideWindow))
    const wantHide = !keepWindow && bundle !== undefined
    const lang = params.get('lang') === 'en' ? 'en' : 'zh'
    const front = params.get('front') === '1'
    const controller = new AbortController()
    const onUnload = () => { controller.abort() }
    lifetime.signal.addEventListener('abort', onUnload, { once: true })
    const target = { id: randomUUID(), controller, waiters: new Set(), outcome: undefined }
    job = target
    // Drop the unload listener when the job ends, so captures do not pile up listeners.
    target.done = runCapture(target, { wantHide, lang, front })
      .finally(() => { lifetime.signal.removeEventListener('abort', onUnload) })
    return json(202, { id: target.id })
  }

  async function result(request) {
    const id = new URL(request.url).searchParams.get('id')
    const target = job
    if (target === undefined || target.id !== id) return json(404, { code: 'unknown' })
    if (target.outcome === undefined) await waitFor(POLL_WAIT_MS, request.signal, target.waiters)
    const outcome = target.outcome
    if (outcome === undefined) return json(200, { state: 'pending' })
    if (outcome.state === 'image') {
      const headers = { 'content-type': 'image/png', ...NO_STORE }
      if (outcome.fallback === true) headers['x-screenshot-fallback'] = '1'
      // Handed over once: the screenshot is not kept in memory for anyone who asks again.
      target.outcome = { state: 'delivered' }
      return new Response(outcome.bytes, { status: 200, headers })
    }
    return json(200, outcome.state === 'saved' ? { state: 'saved', path: outcome.path } : outcome)
  }

  function cancel(request) {
    const id = new URL(request.url).searchParams.get('id')
    if (job !== undefined && job.id === id && job.outcome === undefined) job.controller.abort()
    return empty(204)
  }

  async function events(request) {
    const after = Number(new URL(request.url).searchParams.get('after') ?? '-1')
    // A page that has not seen any press yet learns the current counter without waiting.
    if (after >= 0 && hotkeySeq <= after) await waitFor(POLL_WAIT_MS, request.signal, hotkeyWaiters)
    // The current registration lets a page restore its saved hotkey after the Host restarts.
    return json(200, { seq: hotkeySeq, instance, hotkey: { key: hotkey.key, modifiers: hotkey.modifiers } })
  }

  async function setHotkey(request) {
    if (!supported) return json(501, { code: 'unsupported' })
    let body
    try { body = await request.json() } catch { return json(400, { code: 'invalid' }) }
    const key = typeof body?.key === 'string' ? body.key.trim().toUpperCase() : ''
    const modifiers = Array.isArray(body?.modifiers) ? body.modifiers.filter(m => MODIFIERS.has(m)) : []
    if (!/^(|[A-Z0-9]|F([1-9]|1[0-2]))$/u.test(key)) return json(400, { code: 'invalid', message: 'unsupported key' })
    hotkey = { key, modifiers, ok: true, message: key === '' ? 'off' : 'pending' }
    try {
      await daemon.setHotkey(key, modifiers)
    } catch (error) {
      hotkey = { ...hotkey, ok: false, message: error instanceof Error ? error.message : String(error) }
      return json(200, { hotkey })
    }
    // The editor answers with a hotkeyStatus event; give it a moment before reporting.
    for (let i = 0; i < 20 && hotkey.message === 'pending'; i++) await waitFor(25)
    return json(200, { hotkey })
  }

  const routes = [
    [`${BASE}/status`, ['GET'], () => json(200, {
      version: HOST_VERSION, supported, canHideWindow: bundle !== undefined, hideWindow, editor: editorState, hotkey,
    })],
    [`${BASE}/capture`, ['POST'], start],
    [`${BASE}/result`, ['GET'], result],
    [`${BASE}/cancel`, ['POST'], cancel],
    [`${BASE}/events`, ['GET'], events],
    [`${BASE}/hotkey`, ['POST'], setHotkey],
    [`${BASE}/permission`, ['POST'], async () => {
      if (!supported) return json(501, { code: 'unsupported' })
      const opened = await run(OPEN, [SCREEN_RECORDING_SETTINGS])
      return opened.error === null ? empty(204) : json(500, { code: 'failed', message: opened.stderr || String(opened.error) })
    }],
    // Only a file this Host saved (and still a plain file, not a link put in its place) is shown.
    [`${BASE}/reveal`, ['POST'], async (request) => {
      if (!supported) return json(501, { code: 'unsupported' })
      let body
      try { body = await request.json() } catch { return json(400, { code: 'invalid' }) }
      const path = typeof body?.path === 'string' ? body.path : ''
      if (!revealable.includes(path)) return json(404, { code: 'unknown' })
      try {
        if (!(await lstat(path)).isFile()) return json(404, { code: 'unknown' })
      } catch {
        return json(404, { code: 'unknown' })
      }
      // An absolute path, so `open` never reads it as an option; -R selects it instead of opening it.
      const opened = await run(OPEN, ['-R', path])
      return opened.error === null ? empty(204) : json(500, { code: 'failed' })
    }],
  ]
  // Each route registers on its own, so one failure cannot leave the others missing.
  const registered = {}
  for (const [path, methods, handler] of routes) {
    try {
      ctx.effect(() => ctx.connection.fetch.register({
        path, methods, requestBody: 'buffered', fetch: request => Promise.resolve(handler(request)),
      }), `screenshot: ${path}`)
      registered[path] = 'ok'
    } catch (error) {
      registered[path] = error instanceof Error ? error.message : String(error)
      ctx.logger?.warn?.('screenshot: route registration failed', path, error)
    }
  }
  // A small record of this activation, for diagnosing a page that reports a missing route.
  // Written to a new file and renamed into place, so a link left at the name is replaced, not followed.
  void (async () => {
    await ensureCacheDir()
    const staging = join(CACHE_DIR, `host-state.${process.pid}.${randomUUID()}.tmp`)
    await writeFile(staging, JSON.stringify({
      version: HOST_VERSION, pid: process.pid, startedAt: new Date().toISOString(), routes: registered,
    }, null, 2), { flag: 'wx', mode: 0o600 })
    await rename(staging, join(CACHE_DIR, 'host-state.json'))
  })().catch(() => {})

  ctx.effect(() => async () => {
    // Unloading stops a running capture, lets the editor restore any hidden window, and ends it.
    lifetime.abort()
    for (const wake of [...hotkeyWaiters]) wake()
    // Wait for the capture to finish, but never block unloading on a hung editor.
    if (job !== undefined) {
      await Promise.race([job.done.catch(() => {}), new Promise(resolve => setTimeout(resolve, 5000))])
    }
    await daemon.close()
  }, 'screenshot: editor process')
}
