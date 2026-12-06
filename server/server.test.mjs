import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import fs from 'node:fs'
import https from 'node:https'
import os from 'node:os'
import path from 'node:path'
import test from 'node:test'
import { WebSocket } from 'ws'
import { createLutangaiServer } from './index.mjs'

function openWs(url, wsOpts = {}) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url, wsOpts)
    ws._queue = []
    ws._waiters = []
    ws.on('message', (buf) => {
      const msg = JSON.parse(buf.toString())
      const w = ws._waiters.shift()
      if (w) w(msg)
      else ws._queue.push(msg)
    })
    ws.nextMsg = (timeoutMs = 3000) => {
      if (ws._queue.length > 0) return Promise.resolve(ws._queue.shift())
      return new Promise((res, rej) => {
        const timer = setTimeout(() => rej(new Error('WS message timeout')), timeoutMs)
        ws._waiters.push((m) => {
          clearTimeout(timer)
          res(m)
        })
      })
    }
    ws.once('open', () => resolve(ws))
    ws.once('error', reject)
  })
}

function findOpenSsl() {
  const candidates = [
    'openssl',
    'C:\\Program Files\\Git\\usr\\bin\\openssl.exe',
    'C:\\Program Files (x86)\\Git\\usr\\bin\\openssl.exe',
  ]
  for (const bin of candidates) {
    try {
      execFileSync(bin, ['version'], { stdio: 'ignore' })
      return bin
    } catch {}
  }
  return null
}

function httpsGet(url) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, { rejectUnauthorized: false }, (res) => {
      const chunks = []
      res.on('data', (c) => chunks.push(c))
      res.on('end', () => {
        resolve({
          status: res.statusCode,
          headers: res.headers,
          body: Buffer.concat(chunks).toString('utf8'),
        })
      })
    })
    req.on('error', reject)
  })
}

test('HTTP health, metrics, static hosting, SPA fallback routing, and log file output', async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lutangai-srv-'))
  const webDir = path.join(tmp, 'web')
  const assetsDir = path.join(webDir, 'assets')
  fs.mkdirSync(assetsDir, { recursive: true })
  fs.writeFileSync(path.join(webDir, 'index.html'), '<!doctype html><title>LUTANGAI Web</title>')
  fs.writeFileSync(path.join(assetsDir, 'test.wasm'), 'wasm-bytes')
  const logFile = path.join(tmp, 'server.log')

  const srv = createLutangaiServer({
    port: 0,
    host: '127.0.0.1',
    webDir,
    quiet: true,
    logFormat: 'json',
    logFile,
  })
  const { port } = await srv.start()

  try {
    const healthRes = await fetch(`http://127.0.0.1:${port}/health`)
    assert.equal(healthRes.status, 200)
    assert.equal(healthRes.headers.get('x-content-type-options'), 'nosniff')
    const health = await healthRes.json()
    assert.equal(health.ok, true)
    assert.equal(health.name, 'lutangai-server')
    assert.equal(health.version, '1.0.0')
    assert.equal(health.wsPath, '/ws')
    assert.equal(health.built, true)
    assert.equal(health.https, false)

    const spaRes = await fetch(`http://127.0.0.1:${port}/multiplayer/join?room=ABCDE`)
    assert.equal(spaRes.status, 200)
    assert.match(await spaRes.text(), /LUTANGAI Web/)

    const wasmRes = await fetch(`http://127.0.0.1:${port}/assets/test.wasm`)
    assert.equal(wasmRes.status, 200)
    assert.equal(wasmRes.headers.get('content-type'), 'application/wasm')
    assert.match(wasmRes.headers.get('cache-control') ?? '', /immutable/)

    const missingAssetRes = await fetch(`http://127.0.0.1:${port}/assets/missing.js`)
    assert.equal(missingAssetRes.status, 404)

    const metricsRes = await fetch(`http://127.0.0.1:${port}/metrics`)
    assert.equal(metricsRes.status, 200)
    const metricsBody = await metricsRes.text()
    assert.match(metricsBody, /^lutangai_up 1$/m)
    assert.match(metricsBody, /^lutangai_rooms_active 0$/m)
  } finally {
    await srv.stop()
  }

  // Re-open with a WebSocket connection briefly to verify JSON log file persistence.
  const srv2 = createLutangaiServer({
    port: 0,
    host: '127.0.0.1',
    webDir,
    quiet: true,
    logFormat: 'json',
    logFile,
  })
  const { port: p2 } = await srv2.start()
  try {
    const hostWs = await openWs(`ws://127.0.0.1:${p2}/ws`)
    hostWs.send(JSON.stringify({ type: 'create', code: 'LOG01' }))
    const created = await hostWs.nextMsg()
    assert.equal(created.code, 'LOG01')
    hostWs.close()
  } finally {
    await srv2.stop()
  }

  const logContent = fs.readFileSync(logFile, 'utf8')
  assert.match(logContent, /"event":"room_created"/)
  fs.rmSync(tmp, { recursive: true, force: true })
})

test('WebSocket Protocol v3 relay: create, join, relay, transient grace reconnect, malformed JSON, host-close', async () => {
  const srv = createLutangaiServer({
    port: 0,
    host: '127.0.0.1',
    signallingOnly: true,
    quiet: true,
    graceMs: 3000,
  })
  const { port } = await srv.start()
  const wsUrl = `ws://127.0.0.1:${port}/ws`

  try {
    const host = await openWs(wsUrl)
    host.send(JSON.stringify({ type: 'ws-ping', t0: 1234 }))
    const pong = await host.nextMsg()
    assert.equal(pong.type, 'ws-pong')
    assert.equal(pong.t0, 1234)

    host.send(JSON.stringify({ type: 'create', code: 'TEST9' }))
    const created = await host.nextMsg()
    assert.equal(created.type, 'room-created')
    assert.equal(created.code, 'TEST9')

    const guest = await openWs(wsUrl)
    guest.send(JSON.stringify({ type: 'join', code: 'TEST9', token: 'tok-guest-1' }))
    const joined = await guest.nextMsg()
    assert.equal(joined.type, 'joined')
    assert.equal(joined.reconnected, false)
    const guestId = joined.selfId

    const hostPeerOpen = await host.nextMsg()
    assert.equal(hostPeerOpen.type, 'peer-open')
    assert.equal(hostPeerOpen.id, guestId)

    // Start race so grace period applies on unexpected disconnect.
    host.send(JSON.stringify({ type: 'room-state', racing: true }))
    guest.send(JSON.stringify({ type: 'relay', data: { type: 'input', flip: 1 } }))
    const relayedToHost = await host.nextMsg()
    assert.equal(relayedToHost.type, 'relay')
    assert.equal(relayedToHost.from, guestId)
    assert.equal(relayedToHost.data.flip, 1)

    // Simulate transient drop and reconnect with token.
    guest.terminate()
    const transientClose = await host.nextMsg()
    assert.equal(transientClose.type, 'peer-close')
    assert.equal(transientClose.id, guestId)
    assert.equal(transientClose.transient, true)

    const guestAgain = await openWs(wsUrl)
    guestAgain.send(JSON.stringify({ type: 'join', code: 'TEST9', token: 'tok-guest-1' }))
    const rejoined = await guestAgain.nextMsg()
    assert.equal(rejoined.type, 'joined')
    assert.equal(rejoined.selfId, guestId)
    assert.equal(rejoined.reconnected, true)

    const hostPeerReopen = await host.nextMsg()
    assert.equal(hostPeerReopen.type, 'peer-open')
    assert.equal(hostPeerReopen.reconnected, true)

    // Malformed JSON triggers structured ws-error and counter increment.
    guestAgain.send('{not-valid-json')
    const errMsg = await guestAgain.nextMsg()
    assert.equal(errMsg.type, 'ws-error')
    assert.equal(errMsg.reason, 'bad-json')

    // Host close cleanly tears down room.
    host.send(JSON.stringify({ type: 'host-close', reason: 'Finished match' }))
    const closedMsg = await guestAgain.nextMsg()
    assert.equal(closedMsg.type, 'host-closed')
    assert.equal(closedMsg.reason, 'Finished match')

    const metricsRes = await fetch(`http://127.0.0.1:${port}/metrics`)
    const metrics = await metricsRes.text()
    assert.match(metrics, /^lutangai_reconnects_total 1$/m)
    assert.match(metrics, /^lutangai_messages_relayed_total 1$/m)
    assert.match(metrics, /^lutangai_rejected_payloads_total 1$/m)

    host.close()
    guestAgain.close()
  } finally {
    await srv.stop()
  }
})

test('HTTPS + WSS TLS end-to-end hosting, HSTS header, and encrypted WebSocket relay', async (t) => {
  const openssl = findOpenSsl()
  if (!openssl) {
    t.skip('openssl binary not available on this host')
    return
  }

  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lutangai-tls-'))
  const keyPath = path.join(tmp, 'key.pem')
  const certPath = path.join(tmp, 'cert.pem')
  execFileSync(
    openssl,
    [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-keyout',
      keyPath,
      '-out',
      certPath,
      '-days',
      '1',
      '-nodes',
      '-subj',
      '/CN=127.0.0.1',
    ],
    { stdio: 'ignore' },
  )

  const webDir = path.join(tmp, 'web')
  fs.mkdirSync(webDir, { recursive: true })
  fs.writeFileSync(path.join(webDir, 'index.html'), '<h1>LUTANGAI TLS</h1>')

  const srv = createLutangaiServer({
    port: 0,
    host: '127.0.0.1',
    webDir,
    sslKey: keyPath,
    sslCert: certPath,
    quiet: true,
  })
  const { port, protocol } = await srv.start()
  assert.equal(protocol, 'https')

  try {
    const res = await httpsGet(`https://127.0.0.1:${port}/health`)
    assert.equal(res.status, 200)
    assert.match(res.headers['strict-transport-security'] ?? '', /max-age=31536000/)
    const health = JSON.parse(res.body)
    assert.equal(health.ok, true)
    assert.equal(health.https, true)

    const spaRes = await httpsGet(`https://127.0.0.1:${port}/solo`)
    assert.equal(spaRes.status, 200)
    assert.match(spaRes.body, /LUTANGAI TLS/)

    const ws1 = await openWs(`wss://127.0.0.1:${port}/ws`, { rejectUnauthorized: false })
    const ws2 = await openWs(`wss://127.0.0.1:${port}/ws`, { rejectUnauthorized: false })
    ws1.send(JSON.stringify({ type: 'create', code: 'TLS88' }))
    assert.equal((await ws1.nextMsg()).code, 'TLS88')
    ws2.send(JSON.stringify({ type: 'join', code: 'TLS88', token: 'tls-tok' }))
    assert.equal((await ws2.nextMsg()).type, 'joined')
    assert.equal((await ws1.nextMsg()).type, 'peer-open')

    ws1.send(JSON.stringify({ type: 'relay', data: { type: 'snap', seq: 42 } }))
    const snap = await ws2.nextMsg()
    assert.equal(snap.data.seq, 42)

    ws1.close()
    ws2.close()
  } finally {
    await srv.stop()
    fs.rmSync(tmp, { recursive: true, force: true })
  }
})
