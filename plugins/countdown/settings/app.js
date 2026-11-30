/* 倒计时 · 设置页脚本
 *
 * 与启动器通信（设置页由启动器托管，页面与接口同源）：
 *   GET  /api/read?plugin=<id>    → 当前配置 JSON
 *   POST /api/write?plugin=<id>   → 保存（body 是配置 JSON）
 *   POST /api/run?plugin=<id>     → 启动插件
 *
 * 配置结构与 countdown.py 保持一致：
 *   { name, mode: "exam"|"date", year, month, day, repeat, title, unit, opacity }
 * 文字模板用 {} 占位（与 Python str.format 相同）：
 *   {name} {year} {month} {day} {days} {date}
 */
(function () {
  'use strict';

  var YEAR_MIN = 2000;
  var YEAR_MAX = 2100;

  var DEFAULT_TITLE_EXAM = '距离{year}年{name}还有';
  var DEFAULT_TITLE_DATE = '距离{name}还有';
  var DEFAULT_UNIT = '{days}天';

  var PRESETS = [
    { key: 'gaokao',   label: '高考',   name: '高考',   mode: 'exam', month: 6,  day: 7,  title: DEFAULT_TITLE_EXAM, unit: DEFAULT_UNIT },
    { key: 'zhongkao', label: '中考',   name: '中考',   mode: 'exam', month: 6,  day: 20, title: DEFAULT_TITLE_EXAM, unit: DEFAULT_UNIT },
    { key: 'final',    label: '期末考', name: '期末考', mode: 'exam', month: 1,  day: 15, title: DEFAULT_TITLE_EXAM, unit: DEFAULT_UNIT },
    { key: 'spring',   label: '春节',   name: '春节',   mode: 'date', month: 2,  day: 6,  title: DEFAULT_TITLE_DATE, unit: DEFAULT_UNIT,
      note: '春节按农历，这里填的是某个公历日期，请按当年实际日期修改。' },
    { key: 'national', label: '国庆节', name: '国庆节', mode: 'date', month: 10, day: 1,  title: DEFAULT_TITLE_DATE, unit: DEFAULT_UNIT },
    { key: 'newyear',  label: '元旦',   name: '元旦',   mode: 'date', month: 1,  day: 1,  title: DEFAULT_TITLE_DATE, unit: DEFAULT_UNIT }
  ];

  var PLUGIN_ID = (function () {
    var p = new URLSearchParams(location.search).get('plugin');
    if (p) return p;
    var m = location.pathname.match(/^\/([^/]+)\//);
    return m ? m[1] : 'countdown';
  })();

  var els = {};
  var current = null;      // 上次从宿主读到的配置
  var connected = false;
  var activePreset = '';

  // ── 通用 ──────────────────────────────────────────────
  function $(id) { return document.getElementById(id); }

  function clampInt(v, lo, hi, fallback) {
    var n = parseInt(v, 10);
    if (isNaN(n)) return fallback;
    return Math.min(Math.max(n, lo), hi);
  }

  function lastDayOf(year, month) {
    return new Date(year, month, 0).getDate();
  }

  function defaultConfig() {
    var now = new Date();
    var year = now.getFullYear();
    if (now > new Date(year, 5, 7)) year += 1;
    return {
      name: '高考', mode: 'exam', year: clampInt(year, YEAR_MIN, YEAR_MAX, 2027),
      month: 6, day: 7, repeat: true,
      title: DEFAULT_TITLE_EXAM, unit: DEFAULT_UNIT, opacity: 0.7
    };
  }

  // 与 countdown.py 的 normalize() 对齐
  function normalize(raw) {
    var cfg = defaultConfig();
    if (raw && typeof raw === 'object') {
      if (raw.gk_year !== undefined && raw.mode === undefined) {      // 旧版配置
        cfg.year = clampInt(raw.gk_year, YEAR_MIN, YEAR_MAX, cfg.year);
      } else {
        if (raw.name !== undefined) cfg.name = String(raw.name);
        if (raw.mode !== undefined) cfg.mode = raw.mode;
        if (raw.year !== undefined) cfg.year = raw.year;
        if (raw.month !== undefined) cfg.month = raw.month;
        if (raw.day !== undefined) cfg.day = raw.day;
        if (raw.repeat !== undefined) cfg.repeat = !!raw.repeat;
        if (raw.title !== undefined) cfg.title = String(raw.title);
        if (raw.unit !== undefined) cfg.unit = String(raw.unit);
        if (raw.opacity !== undefined) cfg.opacity = raw.opacity;
      }
    }
    cfg.name = (cfg.name || '倒计时').trim().slice(0, 20) || '倒计时';
    cfg.mode = cfg.mode === 'date' ? 'date' : 'exam';
    cfg.year = clampInt(cfg.year, YEAR_MIN, YEAR_MAX, defaultConfig().year);
    cfg.month = clampInt(cfg.month, 1, 12, 6);
    cfg.day = clampInt(cfg.day, 1, 31, 7);
    cfg.repeat = cfg.repeat !== false;
    cfg.title = (cfg.title || '').trim() ||
      (cfg.mode === 'exam' ? DEFAULT_TITLE_EXAM : DEFAULT_TITLE_DATE);
    cfg.unit = (cfg.unit || '').trim() || DEFAULT_UNIT;
    var op = parseFloat(cfg.opacity);
    cfg.opacity = isNaN(op) ? 0.7 : Math.min(Math.max(op, 0.1), 1);
    return cfg;
  }

  // ── 日期计算（与 countdown.py 的 resolve_target / compute_days 对齐）──
  function clampDate(year, month, day) {
    var last = lastDayOf(year, month);
    return new Date(year, month - 1, clampInt(day, 1, last, 1));
  }

  function resolveTarget(cfg) {
    var year = clampInt(cfg.year, YEAR_MIN, YEAR_MAX, new Date().getFullYear());
    var target = clampDate(year, cfg.month, cfg.day);
    var today = startOfToday();
    if (cfg.mode === 'date' && cfg.repeat) {
      var guard = 0;
      while (target < today && year < YEAR_MAX && guard < 100) {
        year += 1;
        target = clampDate(year, cfg.month, cfg.day);
        guard += 1;
      }
    }
    return target;
  }

  function startOfToday() {
    var now = new Date();
    return new Date(now.getFullYear(), now.getMonth(), now.getDate());
  }

  function daysLeft(target) {
    var t = new Date(target.getFullYear(), target.getMonth(), target.getDate());
    return Math.max(Math.round((t - startOfToday()) / 86400000), 0);
  }

  // ── 模板渲染（{{ }} 转义、未知占位符原样保留，与 Python 一致）──
  function renderTemplate(template, values) {
    var text = String(template);
    var open = '\u0000OPEN\u0000';
    var close = '\u0000CLOSE\u0000';
    text = text.replace(/\{\{/g, open).replace(/\}\}/g, close);
    text = text.replace(/\{(\w+)\}/g, function (whole, key) {
      return Object.prototype.hasOwnProperty.call(values, key) ? String(values[key]) : whole;
    });
    return text.replace(new RegExp(open, 'g'), '{').replace(new RegExp(close, 'g'), '}');
  }

  function buildValues(cfg, target, days) {
    return {
      name: cfg.name,
      year: target.getFullYear(),
      month: target.getMonth() + 1,
      day: target.getDate(),
      days: days,
      date: formatDate(target)
    };
  }

  function formatDate(d) {
    var m = String(d.getMonth() + 1);
    var day = String(d.getDate());
    return d.getFullYear() + '-' + (m.length < 2 ? '0' + m : m) + '-' + (day.length < 2 ? '0' + day : day);
  }

  // ── 表单 → 配置 ───────────────────────────────────────
  function readForm() {
    return normalize({
      name: els.name.value,
      mode: els.mode.dataset.value,
      year: els.year.value,
      month: els.month.value,
      day: els.day.value,
      repeat: els.repeat.checked,
      title: els.title.value,
      unit: els.unit.value,
      opacity: els.opacity.value
    });
  }

  // ── 配置 → 表单 ───────────────────────────────────────
  function fillYears(selected) {
    var now = new Date().getFullYear();
    var from = Math.min(YEAR_MIN, now - 1);
    var to = Math.max(YEAR_MAX, now + 12);
    var html = '';
    for (var y = now - 1; y <= now + 12; y += 1) {
      html += '<option value="' + y + '">' + y + ' 年</option>';
    }
    els.year.innerHTML = html;
    els.year.value = String(selected);
    // 选中的年份不在范围里时补一个
    if (!els.year.value) {
      var opt = document.createElement('option');
      opt.value = String(selected);
      opt.textContent = selected + ' 年';
      els.year.appendChild(opt);
      els.year.value = String(selected);
    }
    return { from: from, to: to };
  }

  function fillMonths(selected) {
    var html = '';
    for (var m = 1; m <= 12; m += 1) html += '<option value="' + m + '">' + m + '</option>';
    els.month.innerHTML = html;
    els.month.value = String(selected);
  }

  function fillDays(year, month, selected) {
    var last = lastDayOf(year, month);
    var html = '';
    for (var d = 1; d <= last; d += 1) html += '<option value="' + d + '">' + d + '</option>';
    els.day.innerHTML = html;
    els.day.value = String(Math.min(selected, last));
  }

  function applyConfig(cfg) {
    els.name.value = cfg.name;
    els.title.value = cfg.title;
    els.unit.value = cfg.unit;
    els.repeat.checked = cfg.repeat !== false;
    els.opacity.value = String(cfg.opacity);
    els.opacityVal.textContent = Math.round(cfg.opacity * 100) + '%';

    fillYears(cfg.year);
    fillMonths(cfg.month);
    fillDays(cfg.year, cfg.month, cfg.day);

    setMode(cfg.mode, true);
    refreshPreview();
  }

  // ── 模式切换 ──────────────────────────────────────────
  function setMode(mode, keepTitle) {
    mode = mode === 'date' ? 'date' : 'exam';
    els.mode.dataset.value = mode;

    var buttons = els.mode.querySelectorAll('button');
    for (var i = 0; i < buttons.length; i += 1) {
      buttons[i].classList.toggle('active', buttons[i].dataset.mode === mode);
    }

    var isExam = mode === 'exam';
    els.rowRepeat.style.display = isExam ? 'none' : '';
    els.yearLabel.textContent = isExam ? '考试年份' : '起始年份';
    els.modeNote.textContent = isExam
      ? '考试类会显示年份，并在每年 8 月 1 日自动把年份 +1（当天只推一次）。'
      : '日期类用于节日、纪念日；打开「每年重复」后，日期过完就自动算下一年。';

    if (!keepTitle) {
      var isDefault = !els.title.value.trim() ||
        els.title.value === DEFAULT_TITLE_EXAM ||
        els.title.value === DEFAULT_TITLE_DATE;
      if (isDefault) els.title.value = isExam ? DEFAULT_TITLE_EXAM : DEFAULT_TITLE_DATE;
    }
    refreshPreview();
  }

  // ── 预览 ──────────────────────────────────────────────
  function refreshPreview() {
    var cfg = readForm();
    var target = resolveTarget(cfg);
    var days = daysLeft(target);
    var values = buildValues(cfg, target, days);

    els.pvTitle.textContent = renderTemplate(cfg.title, values) || '（第一行为空）';
    els.pvDays.textContent = renderTemplate(cfg.unit, values) || '（第二行为空）';

    var modeText = cfg.mode === 'exam' ? '考试' : (cfg.repeat ? '日期 · 每年重复' : '日期 · 不重复');
    els.pvMeta.textContent = '目标日期 ' + formatDate(target) + ' · 还有 ' + days + ' 天 · ' + modeText;

    // 长文字自动缩小，模拟悬浮窗的自动缩字号
    fitText(els.pvTitle, 17, 9);
    fitText(els.pvDays, 26, 12);

    els.headTitle.textContent = cfg.name || '倒计时';
  }

  function fitText(el, base, min) {
    var size = base;
    el.style.fontSize = size + 'px';
    while (size > min && el.scrollWidth > el.clientWidth + 1) {
      size -= 1;
      el.style.fontSize = size + 'px';
    }
  }

  // ── 预设 ──────────────────────────────────────────────
  function buildPresets() {
    els.presets.innerHTML = PRESETS.map(function (p) {
      return '<button type="button" class="chip" data-key="' + p.key + '">' + p.label + '</button>';
    }).join('');
    els.presets.addEventListener('click', function (e) {
      var btn = e.target.closest('.chip');
      if (!btn) return;
      applyPreset(btn.dataset.key);
    });
  }

  function applyPreset(key) {
    var preset = null;
    for (var i = 0; i < PRESETS.length; i += 1) {
      if (PRESETS[i].key === key) preset = PRESETS[i];
    }
    if (!preset) return;

    activePreset = key;
    markPreset();

    els.name.value = preset.name;
    els.title.value = preset.title;
    els.unit.value = preset.unit || DEFAULT_UNIT;
    fillMonths(preset.month);
    fillDays(clampInt(els.year.value, YEAR_MIN, YEAR_MAX, new Date().getFullYear()),
             preset.month, preset.day);
    setMode(preset.mode, true);
    els.presetNote.textContent = preset.note || '';
    refreshPreview();
  }

  function markPreset() {
    var chips = els.presets.querySelectorAll('.chip');
    for (var i = 0; i < chips.length; i += 1) {
      chips[i].classList.toggle('active', chips[i].dataset.key === activePreset);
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

  function save() {
    if (!connected) return;
    var cfg = readForm();
    var payload = {
      name: cfg.name, mode: cfg.mode, year: cfg.year, month: cfg.month, day: cfg.day,
      repeat: cfg.repeat, title: cfg.title, unit: cfg.unit, opacity: cfg.opacity
    };
    fetch(api('write'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        if (res && res.ok) {
          current = cfg;
          setStatus('已保存：' + cfg.name + ' · ' + formatDate(resolveTarget(cfg)));
        } else {
          setStatus('保存失败，请检查插件目录的写入权限', true);
        }
      })
      .catch(function () { setStatus('保存失败：接口没有响应', true); });
  }

  function runPlugin() {
    if (!connected) return;
    fetch(api('run'), { method: 'POST' })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        setStatus(res && res.ok ? '已启动倒计时窗口' : '启动失败，看看插件是否完整', !(res && res.ok));
      })
      .catch(function () { setStatus('启动失败：接口没有响应', true); });
  }

  function reset() {
    if (!current) return;
    applyConfig(current);
    activePreset = '';
    markPreset();
    setStatus('已还原为上次保存的设置');
  }

  // ── 事件绑定 ──────────────────────────────────────────
  function bind() {
    els.name.addEventListener('input', function () { activePreset = ''; markPreset(); refreshPreview(); });
    els.title.addEventListener('input', function () { activePreset = ''; markPreset(); refreshPreview(); });
    els.unit.addEventListener('input', refreshPreview);

    els.mode.addEventListener('click', function (e) {
      var btn = e.target.closest('button[data-mode]');
      if (!btn) return;
      setMode(btn.dataset.mode, false);
    });

    els.year.addEventListener('change', function () {
      fillDays(clampInt(els.year.value, YEAR_MIN, YEAR_MAX, 2027),
               clampInt(els.month.value, 1, 12, 6),
               clampInt(els.day.value, 1, 31, 1));
      refreshPreview();
    });

    els.month.addEventListener('change', function () {
      fillDays(clampInt(els.year.value, YEAR_MIN, YEAR_MAX, 2027),
               clampInt(els.month.value, 1, 12, 6),
               clampInt(els.day.value, 1, 31, 1));
      refreshPreview();
    });

    els.day.addEventListener('change', refreshPreview);
    els.repeat.addEventListener('change', refreshPreview);

    els.opacity.addEventListener('input', function () {
      els.opacityVal.textContent = Math.round(parseFloat(els.opacity.value) * 100) + '%';
    });

    els.save.addEventListener('click', save);
    els.reset.addEventListener('click', reset);
    els.previewBtn.addEventListener('click', runPlugin);

    // 占位符：插到当前获得焦点的输入框
    var lastInput = els.title;
    [els.title, els.unit].forEach(function (el) {
      el.addEventListener('focus', function () { lastInput = el; });
    });
    document.querySelector('.placeholders').addEventListener('click', function (e) {
      var btn = e.target.closest('.ph');
      if (!btn) return;
      var target = lastInput || els.title;
      var token = btn.dataset.ph;
      var start = target.selectionStart !== null ? target.selectionStart : target.value.length;
      var end = target.selectionEnd !== null ? target.selectionEnd : target.value.length;
      target.value = target.value.slice(0, start) + token + target.value.slice(end);
      target.focus();
      target.selectionStart = target.selectionEnd = start + token.length;
      refreshPreview();
    });
  }

  // ── 启动 ──────────────────────────────────────────────
  document.addEventListener('DOMContentLoaded', function () {
    els = {
      headTitle: $('head-title'),
      ver: $('ver'),
      offline: $('offline'),
      presets: $('presets'),
      presetNote: $('preset-note'),
      name: $('name'),
      mode: $('mode'),
      year: $('year'),
      yearLabel: $('year-label'),
      month: $('month'),
      day: $('day'),
      rowYear: $('row-year'),
      rowRepeat: $('row-repeat'),
      repeat: $('repeat'),
      modeNote: $('mode-note'),
      title: $('title'),
      unit: $('unit'),
      pvTitle: $('pv-title'),
      pvDays: $('pv-days'),
      pvMeta: $('pv-meta'),
      opacity: $('opacity'),
      opacityVal: $('opacity-val'),
      reset: $('reset'),
      previewBtn: $('preview-btn'),
      save: $('save'),
      status: $('status')
    };

    // 模式默认值挂在 dataset 上，方便读写
    els.mode.dataset.value = 'exam';

    buildPresets();
    bind();

    applyConfig(defaultConfig());
    loadSettings();
    loadMeta();
  });

  // 从插件目录读清单，显示名称与版本
  function loadMeta() {
    fetch('../plugin.json', { cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (meta) {
        if (!meta) return;
        if (meta.version) els.ver.textContent = 'v' + meta.version;
        document.title = (meta.name || '倒计时') + ' · 设置';
      })
      .catch(function () { /* 用浏览器直接打开时忽略 */ });
  }
})();