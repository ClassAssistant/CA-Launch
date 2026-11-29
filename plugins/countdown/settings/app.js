/* 高考倒计时 · 设置页脚本
 *
 * 与启动器的通信：设置页由启动器的 csh:// 协议托管，页面与接口同源，
 * 直接用 fetch 调用（插件 id 由 URL 路径里的目录名给出，也可用 ?plugin= 覆盖）：
 *
 *   GET  /api/read?plugin=<id>    → 当前配置 JSON
 *   POST /api/write?plugin=<id>   → 保存（body 是配置 JSON）
 *   POST /api/run?plugin=<id>     → 启动插件
 *   POST /api/stop?plugin=<id>    → 停止插件
 *
 * 直接用浏览器打开本页时没有这些接口，页面进入只读模式。
 */
(function () {
  'use strict';

  var GK_START = 2026;
  var GK_COUNT = 50;

  // 插件 id：优先取 ?plugin=，否则取 csh://plugin/<id>/... 里的 <id>
  var params = new URLSearchParams(location.search);
  var PLUGIN_ID = params.get('plugin');
  if (!PLUGIN_ID) {
    var m = location.pathname.match(/^\/([^/]+)\//);
    PLUGIN_ID = m ? m[1] : 'countdown';
  }

  var current = null;          // 当前生效的配置
  var connected = false;
  var els = {};

  // ── 基础工具 ──────────────────────────────────────────
  function $(id) { return document.getElementById(id); }

  function defaultConfig() {
    var year = new Date().getFullYear();
    if (new Date() > new Date(year, 5, 7)) year += 1;
    return { gk_year: Math.min(Math.max(year, GK_START), GK_START + GK_COUNT - 1), opacity: 0.7 };
  }

  function clampYear(y) {
    y = parseInt(y, 10);
    if (isNaN(y)) return defaultConfig().gk_year;
    return Math.min(Math.max(y, GK_START), GK_START + GK_COUNT - 1);
  }

  function daysLeft(year) {
    var now = new Date();
    var target = new Date(year, 5, 7);          // 6 月 7 日
    return Math.max(Math.ceil((target - now) / 86400000), 0);
  }

  function setStatus(text, isError) {
    els.status.textContent = text || '';
    els.status.className = 'status' + (isError ? ' err' : '');
  }

  // ── 渲染 ──────────────────────────────────────────────
  function fillYears(selected) {
    var html = '';
    for (var i = 0; i < GK_COUNT; i++) {
      var y = GK_START + i;
      html += '<option value="' + y + '"' + (y === selected ? ' selected' : '') + '>' + y + ' 年</option>';
    }
    els.year.innerHTML = html;
  }

  function renderPreview() {
    var year = clampYear(els.year.value);
    els.preview.innerHTML = '距离 <b>' + year + '</b> 年高考还有 <b>' + daysLeft(year) + '</b> 天';
  }

  function applyConfig(cfg) {
    current = cfg;
    fillYears(clampYear(cfg.gk_year));
    var op = typeof cfg.opacity === 'number' ? cfg.opacity : 0.7;
    els.opacity.value = String(op);
    els.opacityVal.textContent = Math.round(op * 100) + '%';
    renderPreview();
  }

  function collect() {
    return {
      gk_year: clampYear(els.year.value),
      opacity: Math.round(parseFloat(els.opacity.value) * 100) / 100
    };
  }

  // ── 宿主接口 ──────────────────────────────────────────
  function api(action) {
    return '/api/' + action + '?plugin=' + encodeURIComponent(PLUGIN_ID);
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
      .then(function (cfg) {
        connected = true;
        applyConfig(cfg && typeof cfg === 'object' ? cfg : defaultConfig());
        setStatus('已读取当前设置');
      })
      .catch(function () {
        goOffline('未连接到启动器（用浏览器直接打开时只能预览）');
      });
  }

  function save() {
    if (!connected) return;
    var cfg = collect();
    fetch(api('write'), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(cfg)
    })
      .then(function (r) { return r.json(); })
      .then(function (res) {
        if (res && res.ok) {
          current = cfg;
          setStatus('已保存（' + cfg.gk_year + ' 年 · 不透明度 ' + Math.round(cfg.opacity * 100) + '%）');
        } else {
          setStatus('保存失败，请检查插件目录的写入权限', true);
        }
      })
      .catch(function () { setStatus('保存失败：接口没有响应', true); });
  }

  function preview() {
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
    setStatus('已还原为上次保存的设置');
  }

  // ── 启动 ──────────────────────────────────────────────
  document.addEventListener('DOMContentLoaded', function () {
    els = {
      year: $('year'),
      opacity: $('opacity'),
      opacityVal: $('opacity-val'),
      preview: $('preview'),
      previewBtn: $('preview-btn'),
      save: $('save'),
      reset: $('reset'),
      status: $('status'),
      offline: $('offline'),
      ver: $('ver')
    };

    els.year.addEventListener('change', renderPreview);
    els.opacity.addEventListener('input', function () {
      els.opacityVal.textContent = Math.round(parseFloat(els.opacity.value) * 100) + '%';
    });
    els.save.addEventListener('click', save);
    els.reset.addEventListener('click', reset);
    els.previewBtn.addEventListener('click', preview);

    applyConfig(defaultConfig());   // 先用默认值占位
    loadSettings();                 // 再向宿主取真实配置
  });
})();
