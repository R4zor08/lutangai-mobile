import fs from 'node:fs'
import http from 'node:http'
import https from 'node:https'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { WebSocketServer } from 'ws'
import { createRoomRelay } from './rooms.mjs'

const SERVER_DIR = path.dirname(fileURLToPath(import.meta.url))
const ROOT_DIR = path.resolve(SERVER_DIR, '..')
const DEFAULT_WEB_DIR = path.join(ROOT_DIR, 'build', 'web')
const SERVER_VERSION = '1.0.0'

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml; charset=utf-8',
  '.ico': 'image/x-icon',
  '.wav': 'audio/wav',
  '.mp3': 'audio/mpeg',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff2': 'font/woff2',
  '.txt': 'text/plain; charset=utf-8',
}

function normalizeMountPath(raw, fallback) {
  const cleaned = '/' + String(raw ?? fallback).trim().replace(/^\/+/, '').replace(/\/+$/, '')
  return cleaned === '/' ? fallback : cleaned
}

function parseBool(v, fallback = false) {
  if (v === undefined || v === null || v === '') return fallback
  if (typeof v === 'boolean') return v
  return ['1', 'true', 'yes', 'on'].includes(String(v).toLowerCase())
}

function parseCsvList(raw) {
  if (!raw) return []
  return String(raw)
    .split(/[\n,]+/)
    .map((s) => s.trim())
    .filter(Boolean)
}

export function getLanAddresses() {
  const ifaces = os.networkInterfaces()
  const addrs = []
  for (const [name, list] of Object.entries(ifaces)) {
    if (!list) continue
    for (const info of list) {
      if (info.family !== 'IPv4' || info.internal) continue
      if (info.address.startsWith('169.254.')) continue
      const isPrivate =
        info.address.startsWith('192.168.') ||
        info.address.startsWith('10.') ||
        /^172\.(1[6-9]|2\d|3[01])\./.test(info.address)
      addrs.push({ name, address: info.address, isPrivate })
    }
  }
  addrs.sort((a, b) => Number(b.isPrivate) - Number(a.isPrivate))
  return addrs
}

function createLogger({ quiet = false, format = 'text', logFile = '' } = {}) {
  let fileStream = null
  if (logFile) {
    fs.mkdirSync(path.dirname(path.resolve(logFile)), { recursive: true })
    fileStream = fs.createWriteStream(path.resolve(logFile), { flags: 'a' })
  }

  function emit(level, event, fields = {}) {
    const entry = {
      ts: new Date().toISOString(),
      level,
      event,
      ...fields,
    }
    const line =
      format === 'json'
        ? JSON.stringify(entry)
        : `[${entry.ts}] ${level.toUpperCase()} ${event}${
            Object.keys(fields).length > 0 ? ' ' + JSON.stringify(fields) : ''
          }`

    if (fileStream) {
      fileStream.write(line + '\n')
    }
    if (quiet) return
    if (level === 'error') console.error(line)
    else if (level === 'warn') console.warn(line)
    else console.log(line)
  }

  return {
    info: (event, fields) => emit('info', event, fields),
    warn: (event, fields) => emit('warn', event, fields),
    error: (event, fields) => emit('error', event, fields),
    close: () =>
      new Promise((resolve) => {
        if (!fileStream) return resolve()
        fileStream.end(() => resolve())
      }),
  }
}

function setSecurityHeaders(res, { isHttpsRequest = false } = {}) {
  res.setHeader('X-Content-Type-Options', 'nosniff')
  res.setHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
  res.setHeader('X-Frame-Options', 'SAMEORIGIN')
  res.setHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()')
  if (isHttpsRequest) {
    res.setHeader('Strict-Transport-Security', 'max-age=31536000; includeSubDomains')
  }
}

function cacheControlFor(relPath) {
  const normalized = relPath.replace(/\\/g, '/')
  if (
    normalized === 'index.html' ||
    normalized === 'flutter_bootstrap.js' ||
    normalized === 'flutter_service_worker.js' ||
    normalized === 'manifest.json' ||
    normalized === 'version.json'
  ) {
    return 'no-cache, no-store, must-revalidate'
  }
  if (normalized.startsWith('assets/') || normalized.startsWith('canvaskit/')) {
    return 'public, max-age=31536000, immutable'
  }
  return 'public, max-age=3600'
}

export function createLutangaiServer(rawOpts = {}) {
  const port = rawOpts.port !== undefined ? Number(rawOpts.port) : Number(process.env.PORT ?? 9000)
  const host = String(rawOpts.host ?? process.env.HOST ?? '0.0.0.0')
  const wsPath = normalizeMountPath(rawOpts.wsPath ?? process.env.WS_PATH ?? '/ws', '/ws')
  const webDir = path.resolve(rawOpts.webDir ?? process.env.WEB_DIR ?? DEFAULT_WEB_DIR)
  const sslKey = rawOpts.sslKey ?? process.env.SSL_KEY ?? ''
  const sslCert = rawOpts.sslCert ?? process.env.SSL_CERT ?? ''
  const proxied = parseBool(rawOpts.proxied ?? process.env.PROXIED, false)
  const signallingOnly = parseBool(rawOpts.signallingOnly ?? process.env.SIGNALLING_ONLY, false)
  const quiet = Boolean(rawOpts.quiet)
  const logFormat = String(rawOpts.logFormat ?? process.env.LOG_FORMAT ?? 'text').toLowerCase()
  const logFile = String(rawOpts.logFile ?? process.env.LOG_FILE ?? '')
  const metricsToken = String(rawOpts.metricsToken ?? process.env.METRICS_TOKEN ?? '')
  const allowedOrigins = parseCsvList(rawOpts.allowedOrigins ?? process.env.ALLOWED_ORIGINS)
  const idleRoomMs = Number(rawOpts.idleRoomMs ?? process.env.ROOM_IDLE_MS ?? 15 * 60 * 1000)
  const graceMs = rawOpts.graceMs !== undefined ? Number(rawOpts.graceMs) : undefined
  const heartbeatMs = rawOpts.heartbeatMs !== undefined ? Number(rawOpts.heartbeatMs) : undefined

  const useHttps = Boolean(sslKey && sslCert)
  const logger = createLogger({ quiet, format: logFormat, logFile })
  const startedAt = Date.now()
  let httpErrorsTotal = 0

  const roomWss = new WebSocketServer({ noServer: true, maxPayload: 65536 })
  const roomRelay = createRoomRelay({
    wss: roomWss,
    log: logger.info,
    warn: logger.warn,
    error: logger.error,
    idleRoomMs,
    ...(graceMs !== undefined ? { graceMs } : {}),
    ...(heartbeatMs !== undefined ? { heartbeatMs } : {}),
  })

  function isSecureRequest(req) {
    if (useHttps) return true
    if (proxied && String(req.headers['x-forwarded-proto'] ?? '').toLowerCase() === 'https') {
      return true
    }
    return false
  }

  function sendJsonResponse(req, res, statusCode, body) {
    setSecurityHeaders(res, { isHttpsRequest: isSecureRequest(req) })
    res.statusCode = statusCode
    res.setHeader('Content-Type', 'application/json; charset=utf-8')
    res.setHeader('Cache-Control', 'no-store')
    res.setHeader('Access-Control-Allow-Origin', '*')
    res.end(JSON.stringify(body))
  }

  function serveStaticFile(req, res, absFile, relPath) {
    fs.stat(absFile, (err, stat) => {
      if (err || !stat.isFile()) {
        res.statusCode = 404
        res.end('Not found')
        return
      }
      const ext = path.extname(absFile).toLowerCase()
      const contentType = MIME_TYPES[ext] ?? 'application/octet-stream'
      setSecurityHeaders(res, { isHttpsRequest: isSecureRequest(req) })
      res.statusCode = 200
      res.setHeader('Content-Type', contentType)
      res.setHeader('Content-Length', stat.size)
      res.setHeader('Cache-Control', cacheControlFor(relPath))
      if (req.method === 'HEAD') {
        res.end()
        return
      }
      const stream = fs.createReadStream(absFile)
      stream.on('error', (readErr) => {
        httpErrorsTotal += 1
        logger.error('static_read_error', { path: relPath, message: readErr.message })
        if (!res.headersSent) {
          res.statusCode = 500
        }
        res.end()
      })
      stream.pipe(res)
    })
  }

  function requestHandler(req, res) {
    try {
      const url = new URL(req.url ?? '/', 'http://localhost')
      const pathname = decodeURIComponent(url.pathname)

      if (req.method === 'OPTIONS') {
        res.statusCode = 204
        res.setHeader('Access-Control-Allow-Origin', '*')
        res.setHeader('Access-Control-Allow-Methods', 'GET, HEAD, OPTIONS')
        res.end()
        return
      }

      if (pathname === '/health' || pathname === '/healthz') {
        const relayStats = roomRelay.stats()
        const memMb = Math.round((process.memoryUsage().rss / (1024 * 1024)) * 10) / 10
        sendJsonResponse(req, res, 200, {
          ok: true,
          name: 'lutangai-server',
          version: SERVER_VERSION,
          wsPath,
          wsClients: relayStats.clients,
          rooms: relayStats.rooms,
          counters: relayStats.counters,
          httpErrors: httpErrorsTotal,
          memoryMb: memMb,
          lanAddresses: getLanAddresses(),
          built: fs.existsSync(path.join(webDir, 'index.html')),
          signallingOnly,
          https: useHttps,
          proxied,
          uptime: Math.round((Date.now() - startedAt) / 1000),
        })
        return
      }

      if (pathname === '/metrics') {
        if (metricsToken) {
          const auth = String(req.headers.authorization ?? '')
          if (auth !== `Bearer ${metricsToken}`) {
            res.statusCode = 401
            res.setHeader('WWW-Authenticate', 'Bearer')
            res.end('Unauthorized')
            return
          }
        }
        const s = roomRelay.stats()
        const uptimeSec = Math.round((Date.now() - startedAt) / 1000)
        const rssBytes = process.memoryUsage().rss
        const lines = [
          '# HELP lutangai_up 1 when the LUTANGAI server is healthy.',
          '# TYPE lutangai_up gauge',
          'lutangai_up 1',
          '# HELP lutangai_rooms_active Active multiplayer rooms.',
          '# TYPE lutangai_rooms_active gauge',
          `lutangai_rooms_active ${s.rooms}`,
          '# HELP lutangai_ws_clients_active Active WebSocket clients.',
          '# TYPE lutangai_ws_clients_active gauge',
          `lutangai_ws_clients_active ${s.clients}`,
          '# HELP lutangai_connections_total Total WebSocket connections accepted.',
          '# TYPE lutangai_connections_total counter',
          `lutangai_connections_total ${s.counters.connectionsTotal}`,
          '# HELP lutangai_rooms_created_total Total rooms created.',
          '# TYPE lutangai_rooms_created_total counter',
          `lutangai_rooms_created_total ${s.counters.roomsCreatedTotal}`,
          '# HELP lutangai_reconnects_total Total guest reconnects.',
          '# TYPE lutangai_reconnects_total counter',
          `lutangai_reconnects_total ${s.counters.reconnectsTotal}`,
          '# HELP lutangai_messages_relayed_total Total game messages relayed.',
          '# TYPE lutangai_messages_relayed_total counter',
          `lutangai_messages_relayed_total ${s.counters.messagesRelayedTotal}`,
          '# HELP lutangai_errors_total Total server/WebSocket errors.',
          '# TYPE lutangai_errors_total counter',
          `lutangai_errors_total ${s.counters.errorsTotal + httpErrorsTotal}`,
          '# HELP lutangai_rejected_payloads_total Rejected oversized or malformed WS payloads.',
          '# TYPE lutangai_rejected_payloads_total counter',
          `lutangai_rejected_payloads_total ${s.counters.rejectedPayloadsTotal}`,
          '# HELP lutangai_rate_limited_total Rate-limited WS clients.',
          '# TYPE lutangai_rate_limited_total counter',
          `lutangai_rate_limited_total ${s.counters.rateLimitedTotal}`,
          '# HELP lutangai_process_resident_memory_bytes Process RSS in bytes.',
          '# TYPE lutangai_process_resident_memory_bytes gauge',
          `lutangai_process_resident_memory_bytes ${rssBytes}`,
          '# HELP lutangai_uptime_seconds Server uptime in seconds.',
          '# TYPE lutangai_uptime_seconds gauge',
          `lutangai_uptime_seconds ${uptimeSec}`,
          '',
        ]
        setSecurityHeaders(res, { isHttpsRequest: isSecureRequest(req) })
        res.statusCode = 200
        res.setHeader('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
        res.setHeader('Cache-Control', 'no-store')
        res.end(lines.join('\n'))
        return
      }

      if (signallingOnly) {
        const s = roomRelay.stats()
        sendJsonResponse(req, res, 200, {
          name: 'lutangai-server',
          version: SERVER_VERSION,
          mode: 'signalling-only',
          wsPath,
          wsClients: s.clients,
          rooms: s.rooms,
        })
        return
      }

      if (req.method !== 'GET' && req.method !== 'HEAD') {
        res.statusCode = 405
        res.end('Method Not Allowed')
        return
      }

      const cleanRel = pathname.replace(/^\/+/, '')
      if (cleanRel) {
        const candidate = path.resolve(webDir, cleanRel)
        if (!candidate.startsWith(webDir + path.sep) && candidate !== webDir) {
          res.statusCode = 403
          res.end('Forbidden')
          return
        }
        if (fs.existsSync(candidate) && fs.statSync(candidate).isFile()) {
          serveStaticFile(req, res, candidate, cleanRel)
          return
        }
        const ext = path.extname(pathname)
        if (ext && ext !== '.html') {
          res.statusCode = 404
          res.end('Not found')
          return
        }
      }

      const indexFile = path.join(webDir, 'index.html')
      if (!fs.existsSync(indexFile)) {
        setSecurityHeaders(res, { isHttpsRequest: isSecureRequest(req) })
        res.statusCode = 503
        res.setHeader('Content-Type', 'text/html; charset=utf-8')
        res.end(
          `<!doctype html><meta charset="utf-8"><title>LUTANGAI Relay Server</title>` +
            `<body style="font-family:system-ui,sans-serif;background:#11151B;color:#fff;padding:2rem">` +
            `<h1>LUTANGAI v${SERVER_VERSION} WebSocket Relay Active</h1>` +
            `<p>WebSocket relay <code>${wsPath}</code> and health endpoint <code>/health</code> are running, ` +
            `but <code>build/web/index.html</code> is not built in this folder.</p>` +
            `<p>Run <code>flutter build web --release</code> or launch with <code>--signalling-only</code>.</p></body>`,
        )
        return
      }

      // SPA fallback routing for Flutter web paths (/menu, /multiplayer/join, /solo, etc.).
      serveStaticFile(req, res, indexFile, 'index.html')
    } catch (err) {
      httpErrorsTotal += 1
      logger.error('http_request_error', { message: err?.message ?? String(err) })
      if (!res.headersSent) {
        res.statusCode = 500
        res.end('Internal Server Error')
      }
    }
  }

  const server = useHttps
    ? https.createServer({ key: fs.readFileSync(sslKey), cert: fs.readFileSync(sslCert) }, requestHandler)
    : http.createServer(requestHandler)

  server.on('clientError', (err, socket) => {
    httpErrorsTotal += 1
    logger.warn('http_client_error', { message: err?.message ?? String(err) })
    if (socket.writable) socket.end('HTTP/1.1 400 Bad Request\r\n\r\n')
  })

  server.on('upgrade', (req, socket, head) => {
    let pathname = '/'
    try {
      pathname = new URL(req.url ?? '/', 'http://localhost').pathname
    } catch {
      socket.destroy()
      return
    }
    if (pathname !== wsPath && pathname !== `${wsPath}/`) {
      socket.destroy()
      return
    }
    if (allowedOrigins.length > 0) {
      const origin = String(req.headers.origin ?? '')
      if (origin && !allowedOrigins.includes(origin)) {
        logger.warn('ws_origin_rejected', { origin })
        socket.write('HTTP/1.1 403 Forbidden\r\n\r\n')
        socket.destroy()
        return
      }
    }
    roomWss.handleUpgrade(req, socket, head, (ws) => {
      roomWss.emit('connection', ws, req)
    })
  })

  const config = {
    port,
    host,
    wsPath,
    webDir,
    useHttps,
    proxied,
    signallingOnly,
    idleRoomMs,
  }

  function start() {
    return new Promise((resolve, reject) => {
      const onError = (err) => {
        server.off('listening', onListen)
        reject(err)
      }
      const onListen = () => {
        server.off('error', onError)
        const address = server.address()
        const boundPort = typeof address === 'object' && address ? address.port : port
        resolve({ port: boundPort, host, protocol: useHttps ? 'https' : 'http' })
      }
      server.once('error', onError)
      server.once('listening', onListen)
      server.listen(port, host)
    })
  }

  async function stop() {
    roomRelay.closeAll()
    roomWss.clients?.forEach((ws) => {
      try {
        ws.terminate()
      } catch {}
    })
    await new Promise((resolve, reject) => {
      server.close((err) => (err ? reject(err) : resolve()))
      server.closeAllConnections?.()
    })
    await logger.close()
  }

  return { server, roomRelay, roomWss, config, start, stop }
}

function parseCliArgs(argv) {
  const opts = {}
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    const next = () => argv[++i]
    if (a === '--help' || a === '-h') opts.help = true
    else if (a === '--port' || a === '-p') opts.port = Number(next())
    else if (a.startsWith('--port=')) opts.port = Number(a.slice(7))
    else if (a === '--host') opts.host = next()
    else if (a.startsWith('--host=')) opts.host = a.slice(7)
    else if (a === '--ws-path') opts.wsPath = next()
    else if (a.startsWith('--ws-path=')) opts.wsPath = a.slice(10)
    else if (a === '--room-idle-ms') opts.idleRoomMs = Number(next())
    else if (a.startsWith('--room-idle-ms=')) opts.idleRoomMs = Number(a.slice(15))
    else if (a === '--web-dir') opts.webDir = next()
    else if (a.startsWith('--web-dir=')) opts.webDir = a.slice(10)
    else if (a === '--ssl-key') opts.sslKey = next()
    else if (a.startsWith('--ssl-key=')) opts.sslKey = a.slice(10)
    else if (a === '--ssl-cert') opts.sslCert = next()
    else if (a.startsWith('--ssl-cert=')) opts.sslCert = a.slice(11)
    else if (a === '--log-format') opts.logFormat = next()
    else if (a.startsWith('--log-format=')) opts.logFormat = a.slice(13)
    else if (a === '--log-file') opts.logFile = next()
    else if (a.startsWith('--log-file=')) opts.logFile = a.slice(11)
    else if (a === '--proxied') opts.proxied = true
    else if (a === '--signalling-only') opts.signallingOnly = true
    else if (a === '--quiet' || a === '-q') opts.quiet = true
  }
  return opts
}

function printHelp() {
  console.log(`LUTANGAI v${SERVER_VERSION} Web & /ws Multiplayer Relay Server

Usage:
  node index.mjs [options]

Options:
  -p, --port <number>       Listen port (default: 9000, or PORT env)
      --host <address>      Bind address (default: 0.0.0.0, or HOST env)
      --ws-path <path>      WebSocket relay path (default: /ws)
      --web-dir <dir>       Flutter Web build directory (default: ../build/web)
      --room-idle-ms <ms>   Idle room timeout in ms (default: 900000)
      --ssl-key <file>      TLS private key path (enables https / wss)
      --ssl-cert <file>     TLS certificate path (enables https / wss)
      --proxied             Trust X-Forwarded-* headers behind Caddy/Nginx/Cloud
      --signalling-only     Serve only /ws, /health, /healthz, and /metrics
      --log-format <fmt>    text or json (default: text, or LOG_FORMAT env)
      --log-file <file>     Append operational & error logs to file
  -q, --quiet               Suppress stdout/stderr logs
  -h, --help                Show help`)
}

const selfPath = fileURLToPath(import.meta.url)
const entryPath = process.argv[1] ? path.resolve(process.argv[1]) : ''
const isMain = Boolean(
  entryPath &&
    (process.platform === 'win32'
      ? entryPath.toLowerCase() === selfPath.toLowerCase()
      : entryPath === selfPath),
)

if (isMain) {
  const cli = parseCliArgs(process.argv.slice(2))
  if (cli.help) {
    printHelp()
    process.exit(0)
  }

  process.on('uncaughtException', (err) => {
    console.error('[fatal] uncaughtException:', err)
  })
  process.on('unhandledRejection', (reason) => {
    console.error('[fatal] unhandledRejection:', reason)
  })

  const instance = createLutangaiServer(cli)
  instance
    .start()
    .then(({ port, protocol }) => {
      const wsScheme = protocol === 'https' ? 'wss' : 'ws'
      const built = fs.existsSync(path.join(instance.config.webDir, 'index.html'))
      const lan = getLanAddresses()
      console.log('')
      console.log(`  LUTANGAI v${SERVER_VERSION} Relay & Host ready`)
      console.log(`  Local:    ${protocol}://localhost:${port}`)
      for (const item of lan) {
        console.log(`  LAN (${item.name}): ${protocol}://${item.address}:${port}`)
      }
      console.log(`  WS Relay: ${wsScheme}://localhost:${port}${instance.config.wsPath}`)
      console.log(`  Health:   ${protocol}://localhost:${port}/health`)
      console.log(`  Metrics:  ${protocol}://localhost:${port}/metrics`)
      if (!built && !instance.config.signallingOnly) {
        console.log('  Note: ../build/web/index.html not found; run `flutter build web --release`.')
      }
      console.log('')
    })
    .catch((err) => {
      console.error('Failed to start LUTANGAI server:', err)
      process.exit(1)
    })

  const shutdown = () => {
    instance.stop().then(() => process.exit(0)).catch(() => process.exit(1))
  }
  process.on('SIGINT', shutdown)
  process.on('SIGTERM', shutdown)
}
