/**
 * Builds the native editor (native/*.swift) once per source and compiler version, and keeps
 * one editor process running in `--daemon` mode so a capture starts without launching anything.
 * The process talks JSON lines over stdin/stdout; see native/main.swift.
 */
import { execFile, spawn } from 'node:child_process'
import { createHash, randomUUID } from 'node:crypto'
import { chmod, mkdir, readdir, readFile, rename, rm, stat } from 'node:fs/promises'
import { homedir } from 'node:os'
import { dirname, join } from 'node:path'
import { createInterface } from 'node:readline'
import { fileURLToPath } from 'node:url'

const NATIVE_DIR = join(dirname(fileURLToPath(import.meta.url)), 'native')
export const CACHE_DIR = join(homedir(), 'Library', 'Caches', 'dsh-screenshot')
const XCRUN = '/usr/bin/xcrun'
const XCODE_SELECT = '/usr/bin/xcode-select'
const BINARY_PREFIX = 'dsh-screenshot-editor-'

/**
 * Run one executable without a shell.
 * @returns exit information; never rejects.
 */
export function run(file, args, { signal, timeout = 15_000 } = {}) {
  return new Promise((resolve) => {
    execFile(file, args, { signal, timeout, encoding: 'utf8', maxBuffer: 4 * 1024 * 1024 }, (error, stdout, stderr) => {
      resolve({ error, code: error?.code ?? 0, stdout: String(stdout ?? '').trim(), stderr: String(stderr ?? '').trim() })
    })
  })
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
    try {
      if ((await stat(binary)).isFile()) return { binary }
    } catch {}
    await mkdir(CACHE_DIR, { recursive: true })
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
    await chmod(staging, 0o755)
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
    const child = spawn(built.binary, ['--daemon'], { stdio: ['pipe', 'pipe', 'pipe'] })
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
      for (const resolve of this.waiting.values()) resolve({ action: 'failed', message: reason })
      this.waiting.clear()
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
    this.onEvent?.(message)
  }

  /**
   * Show the editor and wait for the user's action.
   * @returns the editor's result line: action send|copy|save|cancel|permission|busy|failed.
   */
  async capture(request, signal) {
    await this.ensure()
    signal?.throwIfAborted()
    return await new Promise((resolve) => {
      const onAbort = () => { this.send({ cmd: 'cancel', id: request.id }) }
      const finish = (value) => {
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
