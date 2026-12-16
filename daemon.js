/**
 * Builds the native editor (native/*.swift) once per source and compiler version, and keeps
 * one editor process running in `--daemon` mode so a capture starts without launching anything.
 * The process talks JSON lines over stdin/stdout; see native/main.swift.
 */
import { execFile, spawn } from 'node:child_process'
import { createHash, randomUUID } from 'node:crypto'
import { chmod, lstat, mkdir, readdir, readFile, rename, rm, stat } from 'node:fs/promises'
import { homedir } from 'node:os'
import { dirname, join } from 'node:path'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'

const NATIVE_DIR = join(dirname(fileURLToPath(import.meta.url)), 'native')
export const CACHE_DIR = join(homedir(), 'Library', 'Caches', 'dsh-screenshot')
const XCRUN = '/usr/bin/xcrun'
const XCODE_SELECT = '/usr/bin/xcode-select'
const BINARY_PREFIX = 'dsh-screenshot-editor-'
/** While a capture runs, the editor must answer a ping this often; a hung editor is restarted. */
const WATCHDOG_INTERVAL_MS = 30_000
const WATCHDOG_TIMEOUT_MS = 10_000
/** The editor gets only what AppKit needs, not the Host's tokens and keys. */
const EDITOR_ENV_KEYS = ['HOME', 'USER', 'LOGNAME', 'PATH', 'TMPDIR', 'LANG', 'LC_ALL', 'LC_CTYPE', '__CF_USER_TEXT_ENCODING']

function editorEnv() {
  const env = {}
  for (const key of EDITOR_ENV_KEYS) if (typeof process.env[key] === 'string') env[key] = process.env[key]
  env.HOME ??= homedir()
  env.PATH ??= '/usr/bin:/bin:/usr/sbin:/sbin'
  return env
}

/**
 * The private cache folder: created owner-only, and tightened if an older version made it 0755.
 * The editor inherits DeepSeek Harness's Screen Recording permission, so only this user may change it.
 */
export async function ensureCacheDir() {
  await mkdir(CACHE_DIR, { recursive: true, mode: 0o700 })
  const info = await lstat(CACHE_DIR)
  if (!info.isDirectory() || info.uid !== process.getuid?.()) throw new Error(`${CACHE_DIR} is not a folder owned by this user.`)
  if ((info.mode & 0o077) !== 0) await chmod(CACHE_DIR, 0o700)
}

/**
 * Whether a cached editor can be run as is: a regular file (not a link), owned by this user and
 * writable by nobody else. A binary that fails the check is removed and built again.
 */
async function trustedBinary(path) {
  let info
  try { info = await lstat(path) } catch { return false }
  if (info.isFile() && info.uid === process.getuid?.() && (info.mode & 0o022) === 0) {
    if ((info.mode & 0o777) !== 0o700) await chmod(path, 0o700)
    return true
  }
  await rm(path, { force: true })
  return false
}

/**
 * Run one executable without a shell. Like the editor, compilers and system tools get only the
 * variables they need, never the Host's tokens and API keys.
 * @returns exit information; never rejects.
 */
export function run(file, args, { signal, timeout = 15_000, env = toolEnv() } = {}) {
  return new Promise((resolve) => {
    execFile(file, args, { signal, timeout, env, encoding: 'utf8', maxBuffer: 4 * 1024 * 1024 }, (error, stdout, stderr) => {
      resolve({ error, code: error?.code ?? 0, stdout: String(stdout ?? '').trim(), stderr: String(stderr ?? '').trim() })
    })
  })
}

/** The editor's variables plus those that choose the Xcode toolchain, for xcode-select and xcrun. */
function toolEnv() {
  const env = editorEnv()
  for (const key of ['DEVELOPER_DIR', 'TOOLCHAINS', 'SDKROOT']) if (typeof process.env[key] === 'string') env[key] = process.env[key]
  return env
}

/**
 * Whether a Swift compiler is installed, checked without running `xcrun`: on a Mac without
 * developer tools, the /usr/bin/xcrun shim opens the "install command line tools" dialog.
 */
async function hasSwiftCompiler() {
  const selected = await run(XCODE_SELECT, ['-p'])
  if (selected.error !== null || selected.stdout === '') return false
  for (const relative of ['usr/bin/swiftc', 'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc']) {
    try {
      if ((await stat(join(selected.stdout, relative))).isFile()) return true
    } catch {}
  }
  return false
}

const NO_COMPILER = 'Swift compiler unavailable (install the Xcode Command Line Tools).'

/**
 * Build the editor or reuse the cached binary. A failure is retried on the next call, but the
 * same sources with the same compiler are not compiled again: they would fail the same way.
 */
export function createEditorBuilder(logger) {
  let pending
  let failed
  async function build() {
    const names = (await readdir(NATIVE_DIR)).filter(name => name.endsWith('.swift')).sort()
    if (names.length === 0) return { reason: 'Editor sources are missing.' }
    if (!await hasSwiftCompiler()) return { reason: NO_COMPILER }
    const version = await run(XCRUN, ['swiftc', '--version'], { timeout: 60_000 })
    if (version.error !== null) return { reason: version.stderr || NO_COMPILER }
    const hash = createHash('sha256').update(version.stdout)
    for (const name of names) hash.update(name).update(await readFile(join(NATIVE_DIR, name)))
    const key = hash.digest('hex').slice(0, 16)
    if (failed?.key === key) return failed.result
    const binary = join(CACHE_DIR, BINARY_PREFIX + key)
    await ensureCacheDir()
    if (await trustedBinary(binary)) return { binary }
    const staging = `${binary}.${process.pid}.${randomUUID()}.tmp`
    const sources = names.map(name => join(NATIVE_DIR, name))
    const compiled = await run(XCRUN, ['swiftc', '-O', '-swift-version', '5', '-o', staging, ...sources], { timeout: 300_000 })
    if (compiled.error !== null) {
      await rm(staging, { force: true })
      logger?.warn?.('screenshot: editor build failed', compiled.stderr)
      const result = { reason: compiled.stderr.split('\n').find(line => line.includes('error:')) ?? 'Editor build failed.' }
      // A timeout or a kill may pass on the next try; a compile error will not.
      if (compiled.error.killed !== true) failed = { key, result }
      return result
    }
    await chmod(staging, 0o700)
    await rename(staging, binary)
    // Binaries of older sources are no longer used; a process still running one keeps its file open.
    for (const entry of await readdir(CACHE_DIR)) {
      if (entry.startsWith(BINARY_PREFIX) && !entry.endsWith('.tmp') && join(CACHE_DIR, entry) !== binary) {
        await rm(join(CACHE_DIR, entry), { force: true })
      }
    }
    return { binary }
  }
  return {
    get() {
      pending ??= build().catch(error => ({ reason: error instanceof Error ? error.message : String(error) }))
      return pending.then((result) => {
        if (result.binary === undefined) pending = undefined
        return result
      })
    },
  }
}

/** Raised when the editor cannot be built, so the caller uses the system fallback. */
export class EditorUnavailable extends Error {}

/** One long-running editor process and its pending capture requests. */
export class EditorDaemon {
  constructor({ builder, logger, onEvent, onExit }) {
    this.builder = builder
    this.logger = logger
    this.onEvent = onEvent
    this.onExit = onExit
    this.child = undefined
    this.ready = undefined
    this.waiting = new Map()
    /** Resolvers of pings waiting for the editor's pong. */
    this.pings = new Set()
    this.closed = false
    this.lastError = ''
  }

  /** Start the process once; later calls share it. */
  ensure() {
    if (this.closed) return Promise.reject(new Error('The screenshot plugin is unloading.'))
    this.ready ??= this.launch().catch((error) => {
      this.ready = undefined
      throw error
    })
    return this.ready
  }

  async launch() {
    const built = await this.builder.get()
    if (built.binary === undefined) throw new EditorUnavailable(built.reason)
    if (this.closed) throw new Error('The screenshot plugin is unloading.')
    const child = spawn(built.binary, ['--daemon'], { stdio: ['pipe', 'pipe', 'pipe'], env: editorEnv() })
    this.child = child
    let settle
    const started = new Promise((resolve, reject) => { settle = { resolve, reject } })
    const timer = setTimeout(() => { settle.reject(new Error('The screenshot editor did not start.')) }, 10_000)
    child.once('error', (error) => { settle.reject(error) })
    child.stdin.on('error', () => {})
    child.stderr.setEncoding('utf8')
    child.stderr.on('data', (chunk) => { this.lastError = String(chunk).trim().split('\n').at(-1) ?? '' })
    createInterface({ input: child.stdout }).on('line', (line) => {
      let message
      try { message = JSON.parse(line) } catch { return }
      if (message.event === 'ready') settle.resolve(message)
      this.dispatch(message)
    })
    child.once('exit', (code, signal) => {
      clearTimeout(timer)
      settle.reject(new Error(`The screenshot editor stopped (${String(code ?? signal)}).`))
      if (this.child === child) {
        this.child = undefined
        this.ready = undefined
      }
      const reason = this.lastError || `The screenshot editor stopped (${String(code ?? signal)}).`
      // `crashed` tells the Host that a window the editor hid was never shown again.
      for (const resolve of this.waiting.values()) resolve({ action: 'failed', message: reason, crashed: true })
      this.waiting.clear()
      for (const resolve of [...this.pings]) resolve(false)
      this.pings.clear()
      if (!this.closed) this.onExit?.()
    })
    try {
      return await started
    } finally {
      clearTimeout(timer)
    }
  }

  send(command) {
    this.child?.stdin.write(JSON.stringify(command) + '\n')
  }

  dispatch(message) {
    if (message.event === 'result' && this.waiting.has(message.id)) {
      const resolve = this.waiting.get(message.id)
      this.waiting.delete(message.id)
      resolve(message)
      return
    }
    if (message.event === 'pong') {
      for (const resolve of [...this.pings]) resolve(true)
      this.pings.clear()
      return
    }
    this.onEvent?.(message)
  }

  /** Whether the editor's main thread answers within `timeout` ms. */
  ping(timeout) {
    if (this.child === undefined) return Promise.resolve(false)
    return new Promise((resolve) => {
      const done = (value) => { clearTimeout(timer); this.pings.delete(done); resolve(value) }
      const timer = setTimeout(() => { done(false) }, timeout)
      this.pings.add(done)
      this.send({ cmd: 'ping' })
    })
  }

  /**
   * Show the editor and wait for the user's action.
   * The overlay covers every display at screen-saver level, so a hung editor would lock the
   * screen: while the capture runs, an editor that stops answering pings is killed, which
   * ends the capture as failed (and the Host shows its window again).
   * @returns the editor's result line: action send|copy|save|cancel|permission|busy|failed.
   */
  async capture(request, signal) {
    await this.ensure()
    signal?.throwIfAborted()
    const child = this.child
    return await new Promise((resolve) => {
      const onAbort = () => { this.send({ cmd: 'cancel', id: request.id }) }
      let checking = false
      const watchdog = setInterval(() => {
        if (checking) return
        checking = true
        void this.ping(WATCHDOG_TIMEOUT_MS).then((alive) => {
          checking = false
          if (alive || this.child !== child || !this.waiting.has(request.id)) return
          this.logger?.warn?.('screenshot: the editor stopped responding; restarting it')
          this.lastError = 'The screenshot editor stopped responding and was restarted.'
          child?.kill('SIGKILL')
        })
      }, WATCHDOG_INTERVAL_MS)
      watchdog.unref?.()
      const finish = (value) => {
        clearInterval(watchdog)
        signal?.removeEventListener('abort', onAbort)
        resolve(value)
      }
      this.waiting.set(request.id, finish)
      signal?.addEventListener('abort', onAbort, { once: true })
      this.send({ cmd: 'capture', ...request })
    })
  }

  /** Register (or with key '' remove) the global hotkey; the answer arrives as a hotkeyStatus event. */
  async setHotkey(key, modifiers) {
    await this.ensure()
    this.send({ cmd: 'hotkey', key, modifiers })
  }

  /** Close stdin so the editor restores any hidden window and exits; force it after 3 s. */
  async close() {
    this.closed = true
    const child = this.child
    if (child === undefined) return
    await new Promise((resolve) => {
      const timer = setTimeout(() => { child.kill('SIGKILL'); resolve() }, 3000)
      child.once('exit', () => { clearTimeout(timer); resolve() })
      child.stdin.end()
    })
  }
}
