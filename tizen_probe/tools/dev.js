/*
 * Runs the test app on a computer: starts the real service and serves the real
 * page with stand-ins for Samsung's own APIs.
 *
 *   node tools/dev.js                     live backend
 *   BACKEND=http://127.0.0.1:8099 node tools/dev.js
 *
 * The stand-in player downloads the playlists and segments but shows no
 * picture, so it proves the relay works, not Samsung's player.
 */
'use strict';
var http = require('http'), fs = require('fs'), path = require('path');
var service = require('../service/service.js');
var root = path.join(__dirname, '..');
if (process.env.BACKEND) service.config.backend = process.env.BACKEND;
if (process.env.CAST_CODE) service.config.castCode = process.env.CAST_CODE;
if (process.env.SAMPLE) service.config.sample = process.env.SAMPLE;

function shim() {
  window.tizen = {
    ApplicationControl: function () {},
    application: {
      launchAppControl: function (c, id, ok) { setTimeout(ok, 0); },
      getCurrentApplication: function () { return { exit: function () { console.log('exit'); } }; }
    },
    systeminfo: { getCapability: function () { return '(computer)'; } }
  };
  var timer, listener, address, ms, state;
  function get(u, binary) {
    return fetch(u).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return binary ? r.arrayBuffer() : r.text();
    });
  }
  function links(text) { return text.split('\n').filter(function (l) { return l && l[0] !== '#'; }); }
  window.webapis = {
    productinfo: { getRealModel: function () { return 'Stand-in TV'; }, getFirmware: function () { return 'none'; } },
    avplay: {
      open: function (u) { address = u; }, setListener: function (l) { listener = l; },
      setDisplayRect: function () {}, setDisplayMethod: function () {}, close: function () {},
      prepareAsync: function (ok, bad) {
        get(address).then(function (t) {
          if (t.indexOf('#EXT-X-STREAM-INF') < 0) return t;
          return get(new URL(links(t)[0], address).href);
        }).then(function (t) {
          var l = links(t).slice(0, 3);
          if (!l.length) throw new Error('empty playlist');
          return l.reduce(function (p, u) {
            return p.then(function () { return get(new URL(u, address).href, true); }).then(function (b) {
              if (!b.byteLength) throw new Error('empty segment');
              console.log('segment', b.byteLength);
            });
          }, Promise.resolve());
        }).then(ok, function (e) { bad({ name: e.message }); });
      },
      play: function () {
        if (state !== 'PAUSED') ms = 0;
        state = 'PLAYING';
        clearInterval(timer);
        timer = setInterval(function () {
          listener.oncurrentplaytime(ms += 500);
          if (ms >= 600000) { clearInterval(timer); listener.onstreamcompleted(); }
        }, 100);
      },
      pause: function () { state = 'PAUSED'; clearInterval(timer); },
      seekTo: function (to) { console.log('seekTo', to); ms = to; },
      getState: function () { return state; }, getDuration: function () { return 600000; },
      stop: function () { state = 'IDLE'; clearInterval(timer); }
    }
  };
}

service.onStart();
var PORT = 8128, TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.png': 'image/png' };
http.createServer(function (req, res) {
  var name = req.url.split('?')[0];
  if (name === '/') name = '/index.html';
  if (/webapis\.js$/.test(name)) { res.setHeader('Content-Type', TYPES['.js']); return res.end('(' + shim + ')()'); }
  if (['/index.html', '/js/main.js', '/icon.png'].indexOf(name) < 0) { res.statusCode = 404; return res.end(); }
  res.setHeader('Content-Type', TYPES[path.extname(name)]);
  res.end(fs.readFileSync(path.join(root, name)));
}).listen(PORT, '127.0.0.1', function () { console.log('http://127.0.0.1:' + PORT); });
