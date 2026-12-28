/* Test screen. ES5 only: the oldest TV this targets runs Chromium 47. */
(function () {
  'use strict';
  var SERVICE = 'http://127.0.0.1:8127';
  var SERVICE_ID = 'IdlixProbe.Service';
  // Cloudflare's published test keys: the first passes by itself, the second needs a click.
  var KEY_AUTOMATIC = '1x00000000000000000000AA';
  var KEY_CLICK = '3x00000000000000000000FF';

  var TESTS = [
    ['service', 'Background service starts'],
    ['backend', 'Service reaches the backend'],
    ['player', 'TV player plays a sample video'],
    ['widget', 'Cloudflare check loads'],
    ['remote', 'Check can be done by remote'],
    ['title', 'One real title plays'],
    ['phone', 'Video sent from the phone plays']
  ];
  var BACK = 10009;

  var KEYS = { 13: 'toggle', 10252: 'toggle', 415: 'play', 19: 'pause', 37: 'back', 412: 'back', 39: 'forward', 417: 'forward' };

  function $(id) { return document.getElementById(id); }
  var rows = {}, running = false, leave = null, control = null;

  TESTS.forEach(function (t) {
    var row = document.createElement('div');
    row.className = 'row';
    ['mark', 'what', 'info'].forEach(function (c) {
      var cell = document.createElement('div');
      cell.className = c;
      row.appendChild(cell);
    });
    $('rows').appendChild(row);
    rows[t[0]] = row;
  });

  var LABELS = { '': '–', running: 'TESTING', pass: 'PASS', fail: 'FAIL', warn: 'NOT DONE' };
  function mark(id, state, info) {
    var row = rows[id];
    row.className = 'row ' + state;
    row.children[0].textContent = LABELS[state];
    row.children[2].textContent = info || '';
  }
  function info(id, text) { rows[id].children[2].textContent = text; }
  TESTS.forEach(function (t) { rows[t[0]].children[1].textContent = t[1]; mark(t[0], ''); });
  function buttons(on) { $('go').disabled = $('phone').disabled = !on; }

  function call(path, timeout, cb) {
    var x = new XMLHttpRequest(), done = false;
    function end(err, value) { if (!done) { done = true; cb(err, value); } }
    x.open('GET', SERVICE + path);
    x.timeout = timeout;
    x.onload = function () {
      var j;
      try { j = JSON.parse(x.responseText); } catch (e) { return end('unreadable answer from the service'); }
      if (j.ok) end(null, j); else end((j.step ? j.step + ': ' : '') + j.error);
    };
    x.onerror = function () { end('cannot reach the service'); };
    x.ontimeout = function () { end('no answer after ' + timeout / 1000 + ' s'); };
    x.send();
  }

  // Device ------------------------------------------------------------------

  function attempt(fn) { try { return fn() || ''; } catch (e) { return ''; } }
  function showDevice() {
    var parts = [
      attempt(function () { return webapis.productinfo.getRealModel(); }) ||
        attempt(function () { return webapis.productinfo.getModel(); }),
      attempt(function () {
        return 'Tizen ' + tizen.systeminfo.getCapability('http://tizen.org/feature/platform.version');
      }),
      attempt(function () { return 'Chromium ' + /Chrom(?:e|ium)\/([\d.]+)/.exec(navigator.userAgent)[1]; }),
      attempt(function () { return 'firmware ' + webapis.productinfo.getFirmware(); })
    ];
    $('device').textContent = parts.filter(Boolean).join('  ·  ') || navigator.userAgent;
  }

  // Service -----------------------------------------------------------------

  function testService(cb) {
    mark('service', 'running');
    var launchError = '';
    function launch() {
      try {
        var control = new tizen.ApplicationControl('http://tizen.org/appcontrol/operation/pick');
        tizen.application.launchAppControl(control, SERVICE_ID, function () {}, function (e) {
          launchError = e.name + ' ' + e.message;
        });
      } catch (e) { launchError = e.name + ' ' + e.message; }
    }
    launch();
    var tries = 0;
    (function ping() {
      call('/ping', 3000, function (err, r) {
        if (!err && r.service === 'idlix-probe') {
          mark('service', 'pass', 'Node.js ' + r.node + ', OpenSSL ' + r.openssl + ', ' + r.arch);
          return cb(true);
        }
        if (++tries < 15) return setTimeout(ping, 1000);
        mark('service', 'fail', launchError ? 'launch refused: ' + launchError : 'started, but never answered (' + err + ')');
        cb(false);
      });
    })();
  }

  var titles = [];
  function testBackend(cb) {
    mark('backend', 'running');
    call('/catalog', 60000, function (err, r) {
      if (err) { mark('backend', 'fail', err); return cb(false); }
      titles = r.titles;
      mark('backend', 'pass', r.titles.length + ' titles, address found through ' + r.dns);
      cb(true);
    });
  }

  // Player ------------------------------------------------------------------

  /**
   * Plays for `seconds`; cb(null, details) once the picture clock has really moved that far.
   * Without `seconds` it plays to the end or until Back, and the remote can pause and skip.
   */
  function play(address, seconds, caption, cb) {
    var player, done = false, position = 0, first = -1, began = Date.now(), startup = 0, buffering = false, timer;
    var length = 0, hideCaption, asked = 0;
    function finish(err) {
      if (done) return;
      done = true;
      clearInterval(timer);
      clearTimeout(hideCaption);
      leave = control = null;
      var size = attempt(function () {
        var v = player.getCurrentStreamInfo().filter(function (s) { return s.type === 'VIDEO'; })[0];
        var x = JSON.parse(v.extra_info);
        return (x.Width || x.width) + 'x' + (x.Height || x.height);
      });
      try { player.stop(); } catch (e) {}
      try { player.close(); } catch (e) {}
      document.body.className = '';
      if (!err) return cb(null, 'started in ' + (startup / 1000).toFixed(1) + ' s' + (size ? ', ' + size : ''));
      if (address.indexOf(SERVICE) !== 0) return cb(err, startup);
      call('/stats', 3000, function (e, r) {
        var s = r && r.stats;
        cb(err + (s ? ' (relay: ' + s.master + ' master, ' + s.playlist + ' playlists, ' + s.segments + ' segments' +
          (s.lastError ? ', ' + s.lastError : '') + ')' : ''), startup);
      });
    }
    function clock(ms) {
      var s = Math.floor(ms / 1000), m = Math.floor(s / 60) % 60, h = Math.floor(s / 3600);
      s %= 60;
      return (h ? h + ':' + (m < 10 ? '0' : '') : '') + m + ':' + (s < 10 ? '0' : '') + s;
    }
    /** Shows where the film is, and hides that again while it plays. */
    function showPlace(state) {
      $('caption').textContent = caption + ' · ' + state + clock(position) + (length ? ' / ' + clock(length) : '');
      document.body.className = 'playing';
      clearTimeout(hideCaption);
      if (state !== 'Paused · ') hideCaption = setTimeout(function () { document.body.className = 'playing quiet'; }, 4000);
    }
    function remote(key) {
      if (!startup) return;
      var paused = attempt(function () { return player.getState(); }) === 'PAUSED';
      if (key === 'toggle') key = paused ? 'play' : 'pause';
      try {
        if (key === 'pause') { player.pause(); paused = true; }
        if (key === 'play') { player.play(); paused = false; }
        if (key === 'back' || key === 'forward') {
          var to = Math.max(0, position + (key === 'back' ? -10000 : 10000));
          if (length && to > length - 5000) return;
          position = to;
          // Several presses in a row become one skip.
          clearTimeout(asked);
          asked = setTimeout(function () { asked = 0; if (!done) attempt(function () { player.seekTo(to); }); }, 400);
        }
      } catch (e) { return; }
      showPlace(paused ? 'Paused · ' : '');
    }
    try {
      player = webapis.avplay;
      player.open(address);
      player.setListener({
        onbufferingstart: function () { buffering = true; },
        onbufferingcomplete: function () { buffering = false; },
        oncurrentplaytime: function (ms) {
          ms = Number(ms);
          if (first < 0) { first = ms; return; }
          if (!startup && ms > first) startup = Date.now() - began;
          if (!asked) position = ms;
          if (!seconds) {
            if (startup && !control) {
              length = attempt(function () { return player.getDuration(); }) || 0;
              control = remote;
              showPlace('');
            }
            return;
          }
          $('caption').textContent = caption + ' · ' + Math.floor((ms - first) / 1000) + ' of ' + seconds + ' s';
          if (ms - first >= seconds * 1000) finish(null);
        },
        onstreamcompleted: function () { finish(seconds ? 'the video ended early' : null); },
        onerror: function (type) { finish('player error ' + type); }
      });
      player.setDisplayRect(0, 0, 1920, 1080);
      attempt(function () { player.setDisplayMethod('PLAYER_DISPLAY_MODE_LETTER_BOX'); });
      document.body.className = 'playing';
      $('caption').textContent = caption + ' · loading';
      player.prepareAsync(function () {
        if (done) return;
        try { player.play(); } catch (e) { finish('play failed: ' + e.name); }
      }, function (e) { finish('prepare failed: ' + (e && (e.name || e.message) || e)); });
    } catch (e) { return finish('open failed: ' + (e.name || '') + ' ' + (e.message || '')); }
    leave = function () { finish(!seconds && startup ? null : 'stopped with Back'); };
    timer = setInterval(function () {
      if (!seconds && startup) return;
      if (Date.now() - began > 60000 + seconds * 1000) {
        finish(position > first && first >= 0 ? 'only played ' + ((position - first) / 1000).toFixed(1) + ' s' + (buffering ? ', still buffering' : '')
          : 'no picture after ' + (60 + seconds) + ' s');
      }
    }, 1000);
  }

  /** Through the service first; if that fails, straight from the internet, to tell the two apart. */
  function playBothWays(r, seconds, caption, cb) {
    play(r.playUrl, seconds, caption, function (err, how) {
      if (!err) return cb(null, how);
      // A film that broke off must not start again from the beginning.
      if (!seconds && how) return cb('stopped after it had started: ' + err);
      if (err === 'stopped with Back' || err.indexOf('stopped with Back') === 0) return cb(err);
      play(r.directUrl, seconds, caption + ' (direct)', function (err2, how2) {
        cb('through the service: ' + err + '. Direct: ' + (err2 ? err2 : 'plays, ' + how2));
      });
    });
  }

  function testPlayer(cb) {
    mark('player', 'running');
    call('/sample', 5000, function (err, r) {
      if (err) { mark('player', 'fail', err); return cb(false); }
      playBothWays(r, 8, 'Sample video', function (err2, how) {
        mark('player', err2 ? 'fail' : 'pass', err2 || how);
        cb(!err2);
      });
    });
  }

  // Cloudflare check ---------------------------------------------------------

  /**
   * Shows the widget and waits for the viewer. Nothing here clicks or answers it.
   * cb({token, error, skipped, rendered, pointer}).
   */
  function check(title, text, key, action, seconds, cb) {
    var result = { token: '', error: '', skipped: false, rendered: false, pointer: false }, left = seconds, done = false;
    function finish() {
      if (done) return;
      done = true;
      clearInterval(timer);
      window.removeEventListener('message', onMessage);
      document.removeEventListener('mousemove', onMove);
      leave = null;
      $('check').className = '';
      $('frame').src = 'about:blank';
      $('go').focus();
      cb(result);
    }
    function skipped() { result.skipped = true; finish(); }
    function onMove() { result.pointer = true; }
    function onMessage(e) {
      if (e.source !== $('frame').contentWindow || e.origin !== SERVICE) return;
      var d;
      try { d = JSON.parse(e.data); } catch (x) { return; }
      if (d.probe !== 'verify') return;
      if (d.rendered) result.rendered = true;
      if (d.pointer) result.pointer = true;
      if (d.key === BACK) return skipped();
      if (d.scriptError && !result.rendered) result.error = d.scriptError;
      if (d.error) { result.error = d.error; setTimeout(finish, 1500); }
      if (d.token) { result.token = d.token; result.error = ''; setTimeout(finish, 800); }
      status();
    }
    function status() {
      $('checkStatus').textContent = result.token ? 'Done' : result.error ? 'Error: ' + result.error : left + ' s left · Back to skip';
    }
    window.addEventListener('message', onMessage);
    document.addEventListener('mousemove', onMove);
    $('checkTitle').textContent = title;
    $('checkText').textContent = text;
    $('check').className = 'open';
    $('frame').onload = function () { $('frame').focus(); };
    $('frame').src = SERVICE + '/verify?key=' + encodeURIComponent(key) + '&action=' + encodeURIComponent(action);
    leave = skipped;
    var timer = setInterval(function () { left--; status(); if (left <= 0) finish(); }, 1000);
    status();
  }

  function why(r) {
    if (r.error) return explain(r.error);
    if (r.skipped) return 'skipped with Back';
    return r.rendered ? 'not completed in time' : 'nothing loaded';
  }

  function explain(code) {
    code = String(code);
    if (code === '110200') return '110200: Cloudflare does not accept this key from a TV app address';
    if (/^(300|600)/.test(code)) return code + ': Cloudflare did not trust this TV browser';
    if (code === '200500') return '200500: the check could not load';
    if (code === '200100') return '200100: the TV clock may be wrong';
    return code;
  }

  function testWidget(cb) {
    mark('widget', 'running');
    check('Cloudflare check, part 1', 'This one should finish by itself.', KEY_AUTOMATIC, 'test', 40, function (r) {
      if (r.token) mark('widget', 'pass', 'Cloudflare test key finished on this TV');
      else mark('widget', 'fail', why(r));
      cb(!!r.token);
    });
  }

  function testRemote(cb) {
    mark('remote', 'running');
    check('Cloudflare check, part 2', 'Try to tick the box with the arrows and OK. If you cannot, try a USB mouse.',
      KEY_CLICK, 'test', 90, function (r) {
        if (r.token) {
          mark('remote', r.pointer ? 'warn' : 'pass', r.pointer ? 'done, but a mouse or pointer was used' : 'done with the remote buttons');
        } else mark('remote', r.skipped ? 'warn' : 'fail', why(r));
        cb(!!r.token);
      });
  }

  // Real title ----------------------------------------------------------------

  function testTitle(cb) {
    mark('title', 'running');
    var name = titles[0].title;
    function stop(text) { mark('title', 'fail', name + ': ' + text); cb(false); }
    function played(r) {
      playBothWays(r, 15, name, function (err, how) {
        if (err) return stop(err);
        mark('title', 'pass', name + ': ' + how);
        cb(true);
      });
    }
    var asked = 0;
    function verify(v) {
      if (!v.siteKey) return stop('the backend asked for a check but sent no key');
      if (++asked > 2) return stop('the backend kept asking for the check');
      check('Security check for ' + name, 'This is the real one. Complete it yourself to play the title.',
        v.siteKey, v.action, 120, function (r) {
          if (!r.token) return stop('the real check failed. ' + why(r));
          claim(r.token, v);
        });
    }
    function claim(token) {
      info('title', name + ': asking for the video');
      call('/claim' + (token ? '?token=' + encodeURIComponent(token) : ''), 120000, function (err, r) {
        if (err) return stop(err);
        if (r.verification) return verify(r.verification);
        played(r);
      });
    }
    call('/start?id=' + encodeURIComponent(titles[0].id), 60000, function (err, r) {
      if (err) return stop(err);
      var left = Math.ceil(r.waitMs / 1000);
      (function tick() {
        if (left > 0) {
          info('title', name + ': the server asks to wait ' + left + ' s');
          left--;
          return setTimeout(tick, 1000);
        }
        if (r.verification) verify(r.verification); else claim('');
      })();
    });
  }

  // Run -----------------------------------------------------------------------

  function skip(ids, why) { ids.forEach(function (id) { mark(id, 'warn', why); }); }

  function run() {
    if (running) return;
    running = true;
    TESTS.forEach(function (t) { if (t[0] !== 'phone') mark(t[0], ''); });
    buttons(false);
    $('hint').textContent = 'Testing. Keep the remote nearby for the Cloudflare check.';
    function end() {
      running = false;
      buttons(true);
      $('go').textContent = 'Run again';
      $('hint').textContent = 'Finished. Take a photo of this screen.';
      $('go').focus();
    }
    testService(function (up) {
      if (!up) { skip(['backend', 'player', 'widget', 'remote', 'title'], 'needs the background service'); return end(); }
      testBackend(function (reached) {
        testPlayer(function () {
          testWidget(function (loads) {
            function last() {
              if (!reached) { skip(['title'], 'needs the backend'); return end(); }
              testTitle(end);
            }
            if (loads) testRemote(last); else { skip(['remote'], 'needs the check to load'); last(); }
          });
        });
      });
    });
  }

  // From the phone --------------------------------------------------------------

  function fromPhone() {
    if (running) return;
    running = true;
    buttons(false);
    $('hint').textContent = 'Waiting for the phone.';
    var closed = false, left = 180, timer;
    function close() {
      closed = true;
      clearInterval(timer);
      leave = null;
      $('cast').className = '';
      call('/cast/stop', 3000, function () {});
    }
    function end(state, text) {
      if (!closed) close();
      mark('phone', state, text);
      running = false;
      buttons(true);
      $('hint').textContent = 'Finished. Take a photo of this screen.';
      $('phone').focus();
    }
    testService(function (up) {
      if (!up) return end('warn', 'needs the background service');
      mark('phone', 'running');
      call('/cast/start', 5000, function (err, r) {
        if (err) return end('fail', err);
        $('castCode').textContent = r.code;
        $('castText').textContent = 'TV address: ' + (r.addresses.join(' or ') || 'no network') + ', port ' + r.port;
        $('cast').className = 'open';
        leave = function () { end('warn', 'skipped with Back'); };
        timer = setInterval(function () {
          $('castStatus').textContent = --left + ' s left · Back to cancel';
          if (left <= 0) return end('fail', 'nothing arrived from the phone');
          call('/cast/poll', 3000, function (err2, p) {
            if (closed) return;
            if (err2) return end('fail', err2);
            if (!p.received) return;
            close();
            playBothWays(p.received, 0, p.received.title, function (err3, how) {
              end(err3 ? 'fail' : 'pass', p.received.title + ': ' + (err3 || how));
            });
          });
        }, 1000);
      });
    });
  }

  document.addEventListener('keydown', function (e) {
    if (control && KEYS[e.keyCode]) {
      e.preventDefault();
      return control(KEYS[e.keyCode]);
    }
    if (e.keyCode === 37 && document.activeElement === $('phone')) $('go').focus();
    if (e.keyCode === 39 && document.activeElement === $('go')) $('phone').focus();
    if (e.keyCode === BACK) {
      e.preventDefault();
      if (leave) return leave();
      if (!running) attempt(function () { tizen.application.getCurrentApplication().exit(); });
    }
  });
  $('go').addEventListener('click', run);
  $('phone').addEventListener('click', fromPhone);
  document.addEventListener('visibilitychange', function () {
    if (document.hidden && leave) leave();
  });

  ['MediaPlayPause', 'MediaPlay', 'MediaPause', 'MediaRewind', 'MediaFastForward'].forEach(function (k) {
    attempt(function () { tizen.tvinputdevice.registerKey(k); });
  });
  showDevice();
  $('go').focus();
})();
