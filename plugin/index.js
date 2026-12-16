/**
 * dsh-phone-bridge — DSH Host plugin (для the DSH Android app's 「切换客户端」)
 *
 * 1) 端口对齐：DSH 桌面版每次启动网页端口都会变。这里从 ctx.webServer.port 拿当前端口，
 *    把 <bind>:57577 -> 127.0.0.1:<当前端口> 的 portproxy 规则对齐（启动时一次 + 每 3 秒核对）。
 * 2) token 服务：<bind>:57578 上 /dsh-token /check?token= /health。
 *    token 用 scan-token.ps1 扫本进程内存取候选，再用 127.0.0.1:<端口>/?token= 验证。
 *
 * Windows only（用 netsh + PowerShell）。
 * <bind> 取哪个地址：config.bind → 同目录 config.json 的 {"bind":"..."} → 自动挑
 *   （优先 Tailscale 100.64.x.x，其次 192.168/10/172.16-31；跳过 VirtualBox/vEthernet 等）。
 */
import { execFile, execFileSync } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const name = 'dsh-phone-bridge';
export const inject = ['webServer'];

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SCAN_PS1 = path.join(HERE, 'scan-token.ps1');

const ALIGN_PORT = 57577;   // 手机 App 白名单只认这个对外端口
const TOKEN_PORT = 57578;   // 手机端 client.js 的 token 服务端口

let cachedToken = null;

function isTailscale(addr) {
  const p = addr.split('.').map(Number);
  return p.length === 4 && p[0] === 100 && p[1] >= 64 && p[1] <= 127;
}
function isPrivate(addr) {
  const p = addr.split('.').map(Number);
  if (p.length !== 4) return false;
  if (p[0] === 10) return true;
  if (p[0] === 192 && p[1] === 168) return true;
  if (p[0] === 172 && p[1] >= 16 && p[1] <= 31) return true;
  return false;
}
function resolveBind(config) {
  if (config && typeof config.bind === 'string' && config.bind.trim()) return config.bind.trim();
  try {
    const j = JSON.parse(fs.readFileSync(path.join(HERE, 'config.json'), 'utf8'));
    if (typeof j.bind === 'string' && j.bind.trim()) return j.bind.trim();
  } catch {}
  const nis = os.networkInterfaces();
  let tail = null, priv = null;
  const skip = /virtualbox|vethernet|wsl|hyper-v|vmware|docker|loopback|bluetooth|teredo|isatap/i;
  for (const [nm, list] of Object.entries(nis)) {
    if (skip.test(nm)) continue;
    for (const a of list || []) {
      if (a.family !== 'IPv4' || a.internal) continue;
      if (isTailscale(a.address)) { if (!tail) tail = a.address; }
      else if (isPrivate(a.address)) { if (!priv) priv = a.address; }
    }
  }
  return tail || priv || null;
}

function readRules() {
  try {
    const out = execFileSync('netsh', ['interface', 'portproxy', 'show', 'v4tov4'], { encoding: 'utf8', windowsHide: true, timeout: 5000 });
    const rules = [];
    for (const ln of String(out).split(/\r?\n/)) {
      const m = ln.match(/^\s*(\S+)\s+(\d+)\s+(\S+)\s+(\d+)\s*$/);
      if (m) rules.push({ listenAddr: m[1], listenPort: Number(m[2]), connectAddr: m[3], connectPort: Number(m[4]) });
    }
    return rules;
  } catch { return []; }
}

function alignProxy(bind, targetPort) {
  if (!targetPort) return false;
  const rule = readRules().find(r => r.listenAddr === bind && r.listenPort === ALIGN_PORT);
  if (rule && rule.connectAddr === '127.0.0.1' && rule.connectPort === targetPort) return true;
  try {
    if (rule) execFileSync('netsh', ['interface', 'portproxy', 'delete', 'v4tov4', 'listenaddress=' + bind, 'listenport=' + ALIGN_PORT], { windowsHide: true, timeout: 5000 });
    execFileSync('netsh', ['interface', 'portproxy', 'add', 'v4tov4', 'listenaddress=' + bind, 'listenport=' + ALIGN_PORT, 'connectaddress=127.0.0.1', 'connectport=' + String(targetPort)], { windowsHide: true, timeout: 5000 });
    return true;
  } catch { return false; }
}

function checkToken(port, tok) {
  return new Promise((resolve) => {
    let done = false;
    const finish = (v) => { if (!done) { done = true; resolve(v); } };
    try {
      const req = http.request({ host: '127.0.0.1', port, path: '/?token=' + encodeURIComponent(tok), method: 'GET', timeout: 3000 }, (res) => { res.resume(); finish(res.statusCode === 303 || res.statusCode === 200); });
      req.on('error', () => finish(false));
      req.on('timeout', () => { try { req.destroy(); } catch {} finish(false); });
      req.end();
    } catch { finish(false); }
  });
}

function scanCandidates(pid) {
  return new Promise((resolve) => {
    execFile('powershell.exe', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', SCAN_PS1, '-DshPid', String(pid)], { encoding: 'utf8', windowsHide: true, timeout: 60000, maxBuffer: 8 * 1024 * 1024 }, (err, stdout) => {
      if (err && !stdout) return resolve([]);
      const lines = String(stdout || '').split(/\r?\n/).map((s) => s.trim()).filter((s) => s.length === 43);
      resolve(lines);
    });
  });
}

async function findToken(port) {
  if (cachedToken && await checkToken(port, cachedToken)) return cachedToken;
  cachedToken = null;
  const cands = await scanCandidates(process.pid);
  for (const c of cands) {
    if (await checkToken(port, c)) { cachedToken = c; return c; }
  }
  return null;
}

export function apply(ctx, config = {}) {
  const log = (m) => { try { ctx.logger.info('[phone-bridge] ' + m); } catch {} };
  const bind = resolveBind(config);
  if (!bind) { log('no bind address: set config.bind or config.json {"bind":"<your LAN/Tailscale IP>"}'); return; }

  // 把自己写进 DSH 的来客白名单（connection.trustedHosts）—— 免去手改 cordis.patch.yml
  const authority = bind + ':' + ALIGN_PORT;
  ctx.inject(['connection'], (cctx) => {
    try {
      const th = cctx.connection && cctx.connection.trustedHosts;
      if (Array.isArray(th) && !th.includes(authority)) th.push(authority);
    } catch {}
  });

  ctx.inject(['webServer'], (sctx) => {
    const ws = sctx.webServer;
    sctx.effect(() => {
      const align = () => { try { const p = ws.port; if (p) alignProxy(bind, p); } catch {} };
      align();
      const timer = setInterval(align, 3000);
      if (timer.unref) timer.unref();

      const srv = http.createServer(async (req, res) => {
        const send = (code, body) => { try { res.writeHead(code, { 'Content-Type': 'text/plain; charset=utf-8', 'Access-Control-Allow-Origin': '*', 'Cache-Control': 'no-store' }); res.end(body); } catch {} };
        try {
          const url = new URL(req.url || '/', 'http://dsh.invalid');
          if (url.pathname === '/health') return send(200, 'ok');
          const port = ws.port;
          if (url.pathname === '/check') {
            const t = url.searchParams.get('token') || '';
            if (!t || !port) return send(200, 'bad');
            return send(200, (await checkToken(port, t)) ? 'ok' : 'bad');
          }
          if (url.pathname === '/dsh-token') {
            if (!port) return send(503, 'none');
            const t = await findToken(port);
            return t ? send(200, t) : send(503, 'none');
          }
          return send(404, 'not found');
        } catch { return send(500, 'error'); }
      });
      srv.on('error', (e) => log('http error: ' + e.message));
      srv.listen(TOKEN_PORT, bind, () => log('token server on ' + bind + ':' + TOKEN_PORT));
      log('port align active ' + bind + ':' + ALIGN_PORT + ' -> 127.0.0.1:' + String(ws.port));
      return () => { clearInterval(timer); try { srv.close(); } catch {} };
    }, 'dsh-phone-bridge');
  });
}
