/* 自动关机 · 设置页脚本
 *
 * 与启动器通信（设置页由启动器托管，页面与接口同源）：
 *   GET  /api/read?plugin=<id>    → 当前配置 JSON
 *   POST /api/write?plugin=<id>   → 保存（body 是配置 JSON，宿主会与已有配置合并）
 *   POST /api/run?plugin=<id>     → 启动插件
 *
 * 配置结构与 autoshutdown.py 保持一致：
 *   { enabled, time: "HH:MM", daily, countdown, dryRun, lastFired, previewOnce }
 */
(function () {
  'use strict';

  var PLUGIN_ID = (function () {
    var p = new URLSearchParams(location.search).get('plugin');
    if (p) return p;
    var m = location.pathname.match(/^\/([^/]+)\//);
    return m ? m[1] : 'autoshutdown';
  })();

  var els = {};
  var current = null;
  var connected = false;

  function $(id) { return document.getElementById(id); }

  function clampInt(v, lo, hi, fallback) {
    var n = parseInt(v, 10);
    if (isNaN(n)) return fallback;
    return Math.min(Math.max(n, lo), hi);
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  function defaultConfig() {
    return { enabled: true, time: '22:00', daily: true, countdown: 20, dryRun: false };
  }

  function normalizeTime(value) {
    var text = String(value || '').replace('：', ':').trim();
    var parts = text.split(':');
    if (parts.length !== 2) return '22:00';
    var h = parseInt(parts[0], 10);
    var m = parseInt(parts[1], 10);
    if (isNaN(h) || isNaN(m) || h < 0 || h > 23 || m < 0 || m > 59) return '22:00';
    return pad(h) + ':' + pad(m);
  }

  function normalize(raw) {
    var cfg = defaultConfig();
    if (raw && typeof raw === 'object') {
      if (raw.enabled !== undefined) cfg.enabled = !!raw.enabled;
      if (raw.time !== undefined) cfg.time = raw.time;
      if (raw.daily !== undefined) cfg.daily = !!raw.daily;
      if (raw.countdown !== undefined) cfg.countdown = raw.countdown;
      if (raw.dryRun !== undefined) cfg.dryRun = !!raw.dryRun;
    }
    cfg.time = normalizeTime(cfg.time);
    cfg.countdown = clampInt(cfg.countdown, 5, 300, 20);
    return cfg;
  }

  // ── 下次关机时间（与 autoshutdown.py 的 next_shutdown_at 对齐）──
  function nextShutdownAt(cfg) {
    if (!cfg.enabled) return { date: null, reason: 'off' };
    var parts = cfg.time.split(':');
    var now = new Date();
    var target = new Date(now.getFullYear(), now.getMonth(), now.getDate(),
                          parseInt(parts[0], 10), parseInt(parts[1], 10), 0, 0);
    if (target > now) return { date: target, reason: 'today' };
    if (cfg.daily) return { date: new Date(target.getTime() + 86400000), reason: 'tomorrow' };
    return { date: null, reason: 'passed' };
  }

  function formatWhen(date) {
    var now = new Date();
    var time = pad(date.getHours()) + ':' + pad(date.getMinutes());
    var sameDay = date.getFullYear() === now.getFullYear() &&
                  date.getMonth() === now.getMonth() &&
                  date.getDate() === now.getDate();
    var tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
    var isTomorrow = date.getFullYear() === tomorrow.getFullYear() &&
                     date.getMonth() === tomorrow.getMonth() &&
                     date.getDate() === tomorrow.getDate();
    if (sameDay) return '今天 ' + time;
    if (isTomorrow) return '明天 ' + time;
    return (date.getMonth() + 1) + ' 月 ' + date.getDate() + ' 日 ' + time;
  }

  // ── 表单 ──────────────────────────────────────────────
  function readForm() {
    return normalize({
      enabled: els.enabled.checked,
      time: els.timeInput.value,
      daily: els.daily.checked,
      countdown: els.countdown.value,
      dryRun: els.dryRun.checked
    });
  }

  function applyConfig(cfg) {
    els.enabled.checked = cfg.enabled;
    els.daily.checked = cfg.daily;
    els.dryRun.checked = cfg.dryRun;
    els.timeInput.value = cfg.time;
    els.countdown.value = String(cfg.countdown);
    refreshStatus();
  }

  // ── 状态卡 ────────────────────────────────────────────
  function refreshStatus() {
    var cfg = readForm();
    var next = nextShutdownAt(cfg);

    els.badge.textContent = cfg.enabled ? '已启用' : '已停用';
    els.badge.classList.toggle('off', !cfg.enabled);

    if (!cfg.enabled) {
      els.label.textContent = '当前状态';
      els.when.textContent = '已停用';
      els.meta.textContent = '打开上面的开关后开始计时';
    } else if (next.reason === 'passed') {
      els.label.textContent = '下次关机';
      els.when.textContent = '今天的时间已过';
      els.meta.textContent = '没有开启每天重复，所以不会触发；改成更晚的时间或打开每天重复';
    } else {
      els.label.textContent = '下次关机';
      els.when.textContent = formatWhen(next.date);
      els.meta.textContent = (cfg.daily ? '每天' : '仅今天一次') +
        ' · 提前 ' + cfg.countdown + ' 秒弹窗提醒' +
        (cfg.dryRun ? ' · 测试模式（不会真的关机）' : '');
    }

    if (next.reason === 'passed') {
      els.timeNote.textContent = '今天的时间已经过了，且没有开启每天重复，所以不会触发。';
    } else if (cfg.daily) {
      els.timeNote.textContent = '每天到这个时间弹窗提醒一次；关机后需要手动开机。';
    } else {
      els.timeNote.textContent = '只在今天生效一次，明天不会自动再关。';
    }
  }

  // ── 宿主接口 ──────────────────────────────────────────
  function api(action) {
    return '/api/' + action + '?plugin=' + encodeURIComponent(PLUGIN_ID);
  }

  function setStatus(text, isError) {
    els.status.textContent = text || '';
    els.status.className = 'status' + (isError ? ' err' : '');
  }

  function goOffline(reason) {
    connected = false;
    els.offline.hidden = false;
    els.save.disabled = true;
    els.reset.disabled = true;
    els.previewBtn.disabled = true;
    setStatus(reason || '未连接到启动器', true);
  }

  function loadSettings() {
    return fetch(api('read'), { cache: 'no-store' })
      .then(function (r) {
        if (!r.ok) throw new Error('HTTP ' + r.status);
        return r.json();
      })
      .then(function (raw) {
        connected = true;
        current = normalize(raw);
        applyConfig(current);
        setStatus('已读取当前设置');
      })
      .catch(function () {
        goOffline('未连接到启动器（用浏览器直接打开时只能预览）');
        applyConfig(defaultConfig());
      });
  }

  function payload(extra) {
    var cfg = readForm();
    var data = {
      enabled: cfg.enabled, time: cfg.time, daily: cfg.daily,
      countdown: cfg.countdown, dryRun: cfg.dryRun
    };
    if (extra) {
      Object.keys(extra).forEach(function (k) { data[k] = extra[k]; });
    }
    return data;
  }

  function save() {
    if (!connected) return Promise.resolve(false);
    return fetch(api('write'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload())
    })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        if (res && res.ok) {
          current = readForm();
          refreshStatus();
          var next = nextShutdownAt(current);
          setStatus(next.date ? '已保存：下次 ' + formatWhen(next.date) : '已保存（当前不会触发）');
          return true;
        }
        setStatus('保存失败，请检查插件目录的写入权限', true);
        return false;
      })
      .catch(function () {
        setStatus('保存失败：接口没有响应', true);
        return false;
      });
  }

  function preview() {
    if (!connected) return;
    // 先保存当前设置，再让插件立刻弹一次窗口（previewOnce 由插件自己清掉）
    fetch(api('write'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload({ previewOnce: true }))
    })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        if (!(res && res.ok)) throw new Error('save failed');
        current = readForm();
        return fetch(api('run'), { method: 'POST' });
      })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        setStatus(res && res.ok ? '已保存，提醒窗口应该出现了' : '启动插件失败', !(res && res.ok));
        refreshStatus();
      })
      .catch(function () { setStatus('试一试失败：接口没有响应', true); });
  }

  function reset() {
    if (!current) return;
    applyConfig(current);
    setStatus('已还原为上次保存的设置');
  }

  // ── 绑定 ──────────────────────────────────────────────
  function bind() {
    [els.enabled, els.daily, els.dryRun].forEach(function (el) {
      el.addEventListener('change', refreshStatus);
    });
    [els.timeInput, els.countdown].forEach(function (el) {
      el.addEventListener('input', refreshStatus);
      el.addEventListener('change', refreshStatus);
    });
    els.save.addEventListener('click', save);
    els.reset.addEventListener('click', reset);
    els.previewBtn.addEventListener('click', preview);
  }

  document.addEventListener('DOMContentLoaded', function () {
    els = {
      offline: $('offline'),
      badge: $('status-badge'),
      label: $('status-label'),
      when: $('status-time'),
      meta: $('status-meta'),
      enabled: $('enabled'),
      timeInput: $('time'),
      daily: $('daily'),
      countdown: $('countdown'),
      dryRun: $('dryRun'),
      timeNote: $('time-note'),
      previewBtn: $('preview-btn'),
      reset: $('reset'),
      save: $('save'),
      status: $('status'),
      ver: $('ver')
    };

    bind();
    applyConfig(defaultConfig());
    loadSettings();
    loadMeta();
  });

  function loadMeta() {
    fetch('../plugin.json', { cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (meta) {
        if (!meta) return;
        if (meta.version) els.ver.textContent = 'v' + meta.version;
        document.title = (meta.name || '自动关机') + ' · 设置';
      })
      .catch(function () { /* 忽略 */ });
  }
})();
