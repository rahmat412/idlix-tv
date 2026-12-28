/*
 * Background service of the IDLIX TV test app.
 *
 * A web page cannot send its own Origin, Referer, Cookie or User-Agent, so this
 * Node.js service talks to the backend and relays video to the TV's player.
 * It listens on 127.0.0.1 only and fetches nothing except the fixed flow below.
 *
 * Written in ES5: 2017 TVs ship a very old Node.js.
 */
'use strict';
var http = require('http');
var https = require('https');
var url = require('url');
var dns = require('dns');
var crypto = require('crypto');
var os = require('os');

var config = {
  port: 8127,
  castPort: 8130,
  backend: 'https://z4.idlixku.com',
  lastRedeem: 'https://e2e.majorplay.net/api/play',
  sample: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
  appUserAgent: 'IdlixTV-Client/1.0 (Tizen)',
  cdnUserAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36'
};

function each(list, fn) { for (var i = 0; i < list.length; i++) fn(list[i], i); }
function failure(step, message, extra) {
  var e = new Error(message);
  e.step = step;
  if (extra) for (var k in extra) e[k] = extra[k];
  return e;
}
/** Lets a callback run once, whatever fires afterwards. */
function once(fn) {
  var done = false;
  return function () { if (!done) { done = true; fn.apply(null, arguments); } };
}

// DNS over HTTPS ------------------------------------------------------------
// Some providers block the site in their own DNS, so ask Google or Cloudflare
// first, as the other IDLIX apps do.

var DOH = [
  { ip: '8.8.8.8', host: 'dns.google', path: '/resolve' },
  { ip: '1.1.1.1', host: 'cloudflare-dns.com', path: '/dns-query' }
];
var dnsCache = {};
var dnsUsed = {};

function askDoh(server, name, cb) {
  cb = once(cb);
  var req = https.get({
    host: server.ip, servername: server.host, agent: false,
    path: server.path + '?name=' + encodeURIComponent(name) + '&type=A',
    headers: { Host: server.host, Accept: 'application/dns-json' }
  }, function (res) {
    collect(res, 65536, function (err, body) {
      if (err || res.statusCode !== 200) return cb(err || new Error('HTTP ' + res.statusCode));
      var ips = [];
      try {
        each(JSON.parse(body.toString('utf8')).Answer || [], function (a) {
          if (a.type === 1) ips.push(a.data);
        });
      } catch (e) { return cb(e); }
      if (ips.length) cb(null, ips); else cb(new Error('no address'));
    });
  });
  req.setTimeout(4000, function () { req.abort(); cb(new Error('timeout')); });
  req.on('error', cb);
}

function resolveHost(name, cb) {
  var hit = dnsCache[name];
  if (hit && hit.until > Date.now()) return cb(null, hit.ips);
  function found(ips, how) {
    dnsCache[name] = { ips: ips, until: Date.now() + 600000 };
    dnsUsed[name] = how;
    cb(null, ips);
  }
  (function next(i) {
    if (i < DOH.length) {
      return askDoh(DOH[i], name, function (err, ips) {
        if (err) next(i + 1); else found(ips, DOH[i].host);
      });
    }
    dns.lookup(name, 4, function (err, ip) {
      if (err) cb(err); else found([ip], 'system');
    });
  })(0);
}

function lookup(name, options, cb) {
  if (typeof options === 'function') { cb = options; options = {}; }
  resolveHost(name, function (err, ips) {
    if (err) return cb(err);
    if (options && options.all) {
      return cb(null, ips.map(function (ip) { return { address: ip, family: 4 }; }));
    }
    cb(null, ips[0], 4);
  });
}

// HTTP ----------------------------------------------------------------------

function collect(res, max, cb) {
  cb = once(cb);
  var parts = [], size = 0;
  res.on('data', function (d) {
    size += d.length;
    if (size > max) { res.destroy(); return cb(new Error('response too large')); }
    parts.push(d);
  });
  res.on('end', function () { cb(null, Buffer.concat(parts)); });
  res.on('error', cb);
  res.on('aborted', function () { cb(new Error('connection closed early')); });
}

function open(method, target, headers, body, cb) {
  cb = once(cb);
  var u = url.parse(target);
  var secure = u.protocol === 'https:';
  var options = {
    method: method, protocol: u.protocol, hostname: u.hostname, port: u.port || (secure ? 443 : 80),
    path: u.path, headers: headers
  };
  if (!/^[\d.]+$|^localhost$/.test(u.hostname)) options.lookup = lookup;
  var req = (secure ? https : http).request(options, function (res) { cb(null, res); });
  req.setTimeout(30000, function () { req.abort(); cb(new Error('timeout')); });
  req.on('error', cb);
  if (body) req.write(body);
  req.end();
  return req;
}

function originOf(target) {
  var u = url.parse(target);
  return u.protocol + '//' + u.host;
}
function site(target) { return url.parse(target).hostname.split('.').slice(-2).join('.'); }
function sameSite(a, b) { return site(a) === site(b); }

var cookies = {};
function storeCookies(target, res) {
  if (!sameSite(target, config.backend)) return;
  each(res.headers['set-cookie'] || [], function (line) {
    var m = /^\s*([^=;\s]+)=([^;]*)/.exec(line);
    if (m) cookies[m[1]] = m[2];
  });
}
function cookieHeader() {
  if (!cookies.did) cookies.did = crypto.randomBytes(16).toString('hex');
  return Object.keys(cookies).map(function (k) { return k + '=' + cookies[k]; }).join('; ');
}

/** Calls the backend; cb(err, {status, url, json, text, headers}). */
function api(method, target, body, cb) {
  var hops = 0;
  (function go(verb, current) {
    var payload = verb === 'POST' ? Buffer1(JSON.stringify(body || {})) : null;
    var origin = originOf(current);
    var headers = {
      Accept: 'application/json, text/plain, */*', 'User-Agent': config.appUserAgent,
      Referer: origin + '/', Origin: origin
    };
    if (sameSite(current, config.backend)) headers.Cookie = cookieHeader();
    if (payload) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
      headers['Content-Length'] = payload.length;
    }
    open(verb, current, headers, payload, function (err, res) {
      if (err) return cb(err);
      storeCookies(current, res);
      var location = res.headers.location;
      if (location && [301, 302, 303, 307, 308].indexOf(res.statusCode) >= 0) {
        res.resume();
        var next = url.resolve(current, location);
        var keeps = res.statusCode >= 307;
        if (++hops > 9) return cb(new Error('too many redirects'));
        if (/^https:/.test(current) && !/^https:/.test(next)) return cb(new Error('refused an insecure redirect'));
        if (verb === 'POST' && keeps && !sameSite(current, next)) return cb(new Error('refused a cross-site redirect'));
        return go(keeps ? verb : 'GET', next);
      }
      collect(res, 8 << 20, function (err2, buf) {
        if (err2) return cb(err2);
        var text = buf.toString('utf8'), json = null;
        try { json = JSON.parse(text); } catch (e) {}
        cb(null, { status: res.statusCode, url: current, json: json, text: text, headers: res.headers });
      });
    });
  })(method, target);
}

// Node.js before 4.5 has no usable Buffer.from.
function Buffer1(value, encoding) {
  return Buffer.alloc ? Buffer.from(value, encoding) : new Buffer(value, encoding);
}

function describe(r) {
  if (r.headers['cf-mitigated']) return 'Cloudflare blocked the request (HTTP ' + r.status + ')';
  var e = r.json && r.json.error;
  if (e && typeof e === 'object') e = e.message;
  return 'HTTP ' + r.status + (e ? ': ' + e : '');
}

// The one title to test -----------------------------------------------------

var current = null;

function catalog(cb) {
  api('GET', config.backend + '/api/movies?page=1&limit=20', null, function (err, r) {
    if (err) return cb(failure('catalog', err.message));
    var list = r.json && r.json.data;
    if (r.status !== 200 || !list || !list.length) return cb(failure('catalog', describe(r)));
    cb(null, {
      titles: list.map(function (m) { return { id: String(m.id), title: String(m.title) }; }),
      dns: dnsUsed[url.parse(config.backend).hostname] || 'system'
    });
  });
}

function didFromGateToken(token) {
  try {
    var text = Buffer1(token.split('.')[0].replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString('utf8');
    return (/"owner":"d:([^"]+)"/.exec(text) || [])[1];
  } catch (e) { return null; }
}

/** Asks for permission to play; the server says how long to wait. */
function start(id, cb) {
  if (!/^[\w-]+$/.test(id || '')) return cb(failure('play-info', 'bad title id'));
  current = null;
  api('GET', config.backend + '/api/watch/play-info/movie/' + id, null, function (err, r) {
    if (err) return cb(failure('play-info', err.message));
    var info = r.json || {};
    if (r.status !== 200 || !info.gateToken) return cb(failure('play-info', describe(r)));
    var did = didFromGateToken(info.gateToken);
    if (did) cookies.did = did;
    var v = info.verification;
    current = { origin: originOf(r.url), gateToken: info.gateToken };
    cb(null, {
      waitMs: info.serverNow > 0 && info.unlockAt > info.serverNow ? info.unlockAt - info.serverNow : 15000,
      verification: v && v.siteKey ? { siteKey: v.siteKey, action: v.action || 'play' } : null
    });
  });
}

/** Claims the stream. `token` is what the viewer's own Cloudflare check gave. */
function claim(token, cb) {
  var job = current;
  if (!job) return cb(failure('claim', 'no title started'));
  var body = { gateToken: job.gateToken };
  if (token) body.verificationToken = token;
  var tries = 0, failures = 0;
  (function again() {
    if (++tries > 12) return cb(failure('claim', 'the server kept asking to wait'));
    api('POST', job.origin + '/api/watch/session/claim', body, function (err, r) {
      if (err) {
        if (++failures >= 3) return cb(failure('claim', err.message));
        return setTimeout(again, 600);
      }
      var j = r.json || {};
      if (r.status >= 200 && r.status < 300) {
        if (j.kind === 'pentos' && j.claim) return redeem(job, j, cb);
        var wait = j.kind === 'pending' ? Math.min(5000, Math.max(250, (j.remainingMs || 0) + 125)) : 600;
        return setTimeout(again, wait);
      }
      if (j.code === 'VERIFICATION_REQUIRED') {
        return cb(null, { verification: { siteKey: j.siteKey || '', action: 'play' } });
      }
      var permanent = r.status >= 400 && r.status < 500 && r.status !== 429;
      if (permanent || j.code || ++failures >= 4) {
        return cb(failure('claim', describe(r) + (j.code ? ' [' + j.code + ']' : '')));
      }
      setTimeout(again, 600);
    });
  })();
}

function redeemUrls(raw, origin) {
  var out = [];
  function add(u) { if (out.indexOf(u) < 0) out.push(u); }
  raw = String(raw || '').trim();
  if (/^https?:\/\//i.test(raw)) {
    if (sameSite(raw, config.backend) && raw.indexOf('/watch/') >= 0 && raw.indexOf('/api/watch/') < 0) {
      add(raw.replace('/watch/', '/api/watch/'));
    }
    add(raw);
  } else if (/^\/?api\//.test(raw)) {
    add(origin + '/' + raw.replace(/^\//, ''));
  } else if (raw) {
    add(origin + '/api/' + raw.replace(/^\//, ''));
    add(origin + '/' + raw.replace(/^\//, ''));
  }
  add(origin + '/api/watch/session/redeem');
  add(config.lastRedeem);
  return out;
}

function redeem(job, claimed, cb) {
  var urls = redeemUrls(claimed.redeemUrl, job.origin), last = 'no address';
  (function next(i) {
    if (i >= urls.length) return cb(failure('redeem', last));
    api('POST', urls[i], { claim: claimed.claim, mode: 'browser' }, function (err, r) {
      if (!err && r.status >= 200 && r.status < 300 && r.json && r.json.url) {
        openStream(r.json.url, true);
        return cb(null, { ready: true, playUrl: playUrl(), directUrl: r.json.url });
      }
      last = err ? err.message : describe(r);
      next(i + 1);
    });
  })(0);
}

// Video relay ---------------------------------------------------------------
// Playlists are rewritten so every address points back here. Only addresses
// found in the open stream's own playlists can be fetched.

var stream = null;
var streamCount = 0;

function openStream(master, cdn) {
  var q = (url.parse(master).query || '').split('#')[0];
  stream = {
    id: ++streamCount, master: master, cdn: cdn, links: [], known: {},
    token: /(^|&)t=/.test(q) ? q : '',
    stats: { master: 0, playlist: 0, segments: 0, bytes: 0, lastError: '' }
  };
}
function playUrl() { return 'http://127.0.0.1:' + config.port + '/hls/' + stream.id + '/index.m3u8'; }

function withToken(s, target) {
  if (!s.token || /[?&]t=/.test(target)) return target;
  return target + (target.indexOf('?') >= 0 ? '&' : '?') + s.token;
}
function extension(target) {
  var m = /\.(m4s|mp4|aac|vtt|m3u8)$/.exec(target.split('?')[0].toLowerCase());
  return m ? m[0] : '.ts'; // The CDN disguises MPEG-TS as images or scripts.
}
function link(s, target, kind, ext) {
  var key = kind + ' ' + target;
  if (s.known[key] === undefined) {
    s.known[key] = s.links.length;
    s.links.push({ url: target, kind: kind });
  }
  return 'http://127.0.0.1:' + config.port + '/hls/' + s.id + '/' + s.known[key] + ext;
}

function rewrite(s, text, base) {
  var isMaster = text.indexOf('#EXT-X-STREAM-INF') >= 0;
  var out = [];
  each(text.split('\n'), function (raw) {
    var line = raw.trim();
    if (!line || line.indexOf('#EXT-X-I-FRAME-STREAM-INF') === 0) return;
    if (line.charAt(0) !== '#') {
      var target = withToken(s, url.resolve(base, line));
      out.push(isMaster ? link(s, target, 'playlist', '.m3u8') : link(s, target, 'media', extension(target)));
      return;
    }
    out.push(line.replace(/URI="([^"]+)"/, function (all, uri) {
      if (/^(data|skd):/.test(uri)) return all;
      var t = withToken(s, url.resolve(base, uri));
      if (isMaster) return 'URI="' + link(s, t, 'playlist', '.m3u8') + '"';
      var ext = line.indexOf('#EXT-X-KEY') === 0 ? '.bin' : line.indexOf('#EXT-X-MAP') === 0 ? '.mp4' : extension(t);
      return 'URI="' + link(s, t, 'media', ext) + '"';
    }));
  });
  return out.join('\n') + '\n';
}

function openMedia(s, target, extra, cb, hops) {
  var headers = { 'User-Agent': config.cdnUserAgent, 'Accept-Encoding': 'identity' };
  if (s.cdn) {
    headers.Referer = config.backend + '/';
    headers.Origin = config.backend;
  }
  for (var k in extra) headers[k] = extra[k];
  return open('GET', target, headers, null, function (err, res) {
    if (!err && res.headers.location && res.statusCode >= 300 && res.statusCode < 400 && (hops || 0) < 5) {
      res.resume();
      return openMedia(s, url.resolve(target, res.headers.location), extra, cb, (hops || 0) + 1);
    }
    cb(err, res, target);
  });
}

var TYPES = {
  '.ts': 'video/mp2t', '.m4s': 'video/iso.segment', '.mp4': 'video/mp4',
  '.aac': 'audio/aac', '.vtt': 'text/vtt', '.m3u8': 'application/vnd.apple.mpegurl'
};

function serveStream(req, res, parts) {
  var s = stream;
  if (!s || parts[1] !== String(s.id)) return reply(res, 404, 'gone', 'text/plain');
  var item = parts[2] === 'index.m3u8' ? { url: withToken(s, s.master), kind: 'master' } : s.links[parseInt(parts[2], 10)];
  if (!item) return reply(res, 404, 'unknown', 'text/plain');
  function bad(status, message) {
    s.stats.lastError = item.kind + ': ' + message;
    if (res.headersSent) res.destroy ? res.destroy() : res.end();
    else reply(res, status, message, 'text/plain');
  }
  if (item.kind !== 'media') {
    return openMedia(s, item.url, {}, function (err, up, finalUrl) {
      if (err) return bad(502, err.message);
      if (up.statusCode !== 200) { up.resume(); return bad(up.statusCode, 'HTTP ' + up.statusCode); }
      collect(up, 8 << 20, function (err2, buf) {
        if (err2) return bad(502, err2.message);
        s.stats[item.kind]++;
        reply(res, 200, rewrite(s, buf.toString('utf8'), finalUrl), TYPES['.m3u8']);
      });
    });
  }
  var ext = (/\.\w+$/.exec(parts[2]) || [''])[0];
  var upstream = openMedia(s, item.url, req.headers.range ? { Range: req.headers.range } : {}, function (err, up) {
    if (err) return bad(502, err.message);
    if (up.statusCode >= 400) { up.resume(); return bad(up.statusCode, 'HTTP ' + up.statusCode); }
    var headers = { 'Content-Type': TYPES[ext] || 'application/octet-stream', 'Access-Control-Allow-Origin': '*' };
    each(['content-length', 'content-range'], function (h) { if (up.headers[h]) headers[h] = up.headers[h]; });
    res.writeHead(up.statusCode, headers);
    if (req.method === 'HEAD') { up.destroy(); return res.end(); }
    up.on('data', function (d) { s.stats.bytes += d.length; });
    up.on('end', function () { s.stats.segments++; });
    up.on('error', function (e) { bad(502, e.message); });
    up.on('aborted', function () { bad(502, 'connection closed early'); });
    res.on('close', function () { up.destroy(); });
    up.pipe(res);
  });
  return upstream;
}

// Receiving from the phone --------------------------------------------------
// The phone passes the site's own check, then sends the address of the video.
// This is the only part reachable from the home network. It needs the code on
// the TV screen, and answers only while the TV is waiting.

var receiver = null;
var waiting = null; // { code, wrong, received: null | {title, playUrl, directUrl} }

function sameText(a, b) {
  // Compares hashes so timing says nothing about the code.
  function h(v) { return crypto.createHash('sha256').update(String(v)).digest('hex'); }
  return h(a) === h(b);
}
function isPublicHttps(target) {
  var u = url.parse(String(target));
  return u.protocol === 'https:' && !!u.hostname && u.hostname.indexOf('.') > 0 && !/^[\d.]+$|:/.test(u.hostname);
}

function receive(req, res) {
  if (req.method !== 'POST' || req.url !== '/cast') return reply(res, 404, { ok: false, error: 'not found' });
  collect(req, 16384, function (err, buf) {
    var m;
    try { m = JSON.parse(buf.toString('utf8')); } catch (e) { m = null; }
    if (err || !m) return reply(res, 400, { ok: false, error: 'bad request' });
    if (!waiting || waiting.received) return reply(res, 409, { ok: false, error: 'the TV is not waiting' });
    if (!sameText(m.code, waiting.code)) {
      if (++waiting.wrong >= 5) stopWaiting();
      return reply(res, 403, { ok: false, error: 'wrong code' });
    }
    if (!isPublicHttps(m.url)) return reply(res, 400, { ok: false, error: 'not a video address' });
    openStream(m.url, true);
    waiting.received = { title: String(m.title || 'Video').slice(0, 120), playUrl: playUrl(), directUrl: m.url };
    reply(res, 200, { ok: true });
  });
}

function startWaiting(cb) {
  stopWaiting();
  var code = config.castCode || String(100000 + crypto.randomBytes(4).readUInt32BE(0) % 900000);
  cb = once(cb);
  receiver = http.createServer(receive);
  receiver.on('error', function (e) { stopWaiting(); cb(failure('receiver', e.message)); });
  receiver.listen(config.castPort, '0.0.0.0', function () {
    waiting = { code: code, wrong: 0, received: null };
    var addresses = [], all = os.networkInterfaces();
    each(Object.keys(all), function (name) {
      each(all[name], function (a) { if ((a.family === 'IPv4' || a.family === 4) && !a.internal) addresses.push(a.address); });
    });
    cb(null, { code: code, addresses: addresses, port: config.castPort });
  });
}
function stopWaiting() {
  if (receiver) receiver.close();
  receiver = null;
  waiting = null;
}

// Cloudflare widget page ----------------------------------------------------
// The viewer completes the check. This page only reports what happened.

function verifyPage(siteKey, action) {
  function js(v) { return JSON.stringify(String(v)).replace(/</g, '\\u003c'); }
  return '<!DOCTYPE html><html><head><meta charset="utf-8"><style>html,body{margin:0;background:#1a1a1a;height:100%}' +
    '#box{display:flex;align-items:center;justify-content:center;height:100%}</style><script>' +
    'function send(d){d.probe="verify";parent.postMessage(JSON.stringify(d),"*")}' +
    'window.onerror=function(m){send({scriptError:String(m)})};' +
    'document.addEventListener("keydown",function(e){send({key:e.keyCode})});' +
    'document.addEventListener("mousemove",function(){send({pointer:true})});' +
    'function onReady(){try{turnstile.render("#box",{sitekey:' + js(siteKey) + ',action:' + js(action) + ',theme:"dark",appearance:"always",' +
    '"callback":function(t){send({token:t})},' +
    '"error-callback":function(c){send({error:String(c||"unknown")});return true},' +
    '"unsupported-callback":function(){send({error:"unsupported browser"})},' +
    '"before-interactive-callback":function(){send({interactive:true})},' +
    '"expired-callback":function(){send({error:"token expired"})}});send({rendered:true})}' +
    'catch(e){send({error:String(e&&e.message||e)})}}' +
    '</script><script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=onReady" async defer ' +
    'onerror="send({error:\'Cloudflare script did not load\'})"></script></head><body><div id="box"></div></body></html>';
}

// Server --------------------------------------------------------------------

function reply(res, status, body, type) {
  var buf = Buffer1(typeof body === 'string' ? body : JSON.stringify(body), 'utf8');
  res.writeHead(status, {
    'Content-Type': type || 'application/json; charset=utf-8', 'Content-Length': buf.length,
    'Cache-Control': 'no-store', 'Access-Control-Allow-Origin': '*'
  });
  res.end(buf);
}

function handle(req, res) {
  var u = url.parse(req.url, true);
  var parts = u.pathname.split('/').slice(1);
  function answer(err, value) {
    if (err) reply(res, 200, { ok: false, step: err.step, error: err.message });
    else { value.ok = true; reply(res, 200, value); }
  }
  if (parts[0] === 'hls') return serveStream(req, res, parts);
  switch (u.pathname) {
    case '/ping':
      return answer(null, { service: 'idlix-probe', node: process.version, openssl: process.versions.openssl, arch: process.arch });
    case '/catalog': return catalog(answer);
    case '/start': return start(u.query.id, answer);
    case '/claim': return claim(u.query.token, answer);
    case '/sample':
      openStream(config.sample, false);
      return answer(null, { playUrl: playUrl(), directUrl: config.sample });
    case '/cast/start': return startWaiting(answer);
    case '/cast/stop': stopWaiting(); return answer(null, {});
    case '/cast/poll':
      if (!waiting) return answer(failure('receiver', 'closed after too many wrong codes'));
      return answer(null, { received: waiting.received });
    case '/stats': return answer(null, { stats: stream ? stream.stats : null });
    case '/verify':
      return reply(res, 200, verifyPage(u.query.key || '', u.query.action || 'play'), 'text/html; charset=utf-8');
  }
  reply(res, 404, { ok: false, error: 'not found' });
}

var server = null;
function listen() {
  if (server) return;
  server = http.createServer(function (req, res) {
    try { handle(req, res); } catch (e) { if (!res.headersSent) reply(res, 500, { ok: false, error: e.message }); }
  });
  server.on('error', function (e) { console.error('probe service: ' + e.message); server = null; });
  server.listen(config.port, '127.0.0.1');
}

module.exports.config = config;
module.exports.rewrite = rewrite;
module.exports.redeemUrls = redeemUrls;
module.exports.onStart = listen;
module.exports.onRequest = listen;
module.exports.onStop = module.exports.onExit = function () {
  stopWaiting();
  if (server) server.close();
  server = null;
};
