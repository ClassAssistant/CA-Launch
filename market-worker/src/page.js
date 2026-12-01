/**
 * 上传页（由 Worker 直接返回，与 API 同源）
 *
 * 流程：
 *   1. 顶部选「新插件 / 更新插件」
 *   2. 中间填名称（= 插件 id）、版本号、简介（可选）
 *      · 更新模式：输完名称自动去 /api/plugin 查已有信息，回填简介并给出下一个版本号
 *   3. 拖入 zip，页面解析 plugin.json 做一致性校验
 *   4. POST /api/upload（带上模式，服务端再校验一次"确实该新建 / 确实该更新"）
 */
export const UPLOAD_PAGE = `<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>插件市场 · 上传</title>
<style>
  :root{--accent:#1370f3;--accent-d:#0f5ccb;--text:#2b3038;--dim:#6b7280;--faint:#9aa3af;--border:#e3e8ef;--bg:#f4f6f8;--ok:#2fa36b;--err:#e0524a;--warn:#c9821a}
  *{box-sizing:border-box}
  body{margin:0;background:var(--bg);color:var(--text);font-family:"Microsoft YaHei UI","Microsoft YaHei",system-ui,sans-serif;font-size:14px}
  .wrap{max-width:720px;margin:0 auto;padding:28px 20px 48px}
  h1{font-size:19px;margin:0 0 4px}
  .sub{color:var(--dim);font-size:12.5px;margin:0 0 18px}

  /* 模式切换 */
  .modes{display:flex;gap:6px;background:#e9edf3;border-radius:9px;padding:4px;margin-bottom:14px}
  .mode{flex:1;height:36px;border:0;border-radius:7px;background:transparent;color:var(--dim);font-family:inherit;font-size:13.5px;font-weight:600;cursor:pointer;transition:.15s}
  .mode:hover{color:var(--text)}
  .mode.on{background:#fff;color:var(--accent);box-shadow:0 1px 3px rgba(16,36,64,.10)}

  .card{background:#fff;border:1px solid var(--border);border-radius:10px;padding:16px 18px;margin-top:14px}
  .card h2{font-size:14px;margin:0 0 12px}

  .field{margin-bottom:14px}
  .field:last-of-type{margin-bottom:0}
  .field label{display:block;font-size:13px;font-weight:600;margin-bottom:6px}
  .req{color:var(--err);font-weight:600}
  .opt{color:var(--faint);font-weight:400;font-size:12px}
  .field input,.field textarea{width:100%;border:1px solid var(--border);border-radius:8px;padding:9px 11px;font-family:inherit;font-size:13.5px;color:var(--text);background:#fbfcfe;outline:none;transition:.15s;resize:vertical}
  .field input:focus,.field textarea:focus{border-color:var(--accent);background:#fff;box-shadow:0 0 0 3px rgba(19,112,243,.10)}
  .field input.bad{border-color:var(--err);background:#fff7f6}
  .hint{color:var(--faint);font-size:11.5px;margin-top:5px;line-height:1.5}
  .hint.warn{color:var(--warn)}

  .lookup{display:flex;align-items:center;gap:10px;margin-top:12px;padding-top:12px;border-top:1px dashed var(--border)}
  button{height:38px;padding:0 20px;border:0;border-radius:7px;background:var(--accent);color:#fff;font-family:inherit;font-size:14px;font-weight:600;cursor:pointer}
  button:hover:not(:disabled){background:var(--accent-d)}
  button:disabled{opacity:.45;cursor:not-allowed}
  button.ghost{background:#eef3fb;color:var(--accent);height:34px;padding:0 14px;font-size:13px}
  button.ghost:hover:not(:disabled){background:#e2ebfa}

  .found{margin-top:12px;border:1px solid #cfe3d8;background:#f3fbf6;border-radius:9px;padding:12px 14px;font-size:12.5px;line-height:1.7}
  .found b{color:var(--text)}
  .found .tag{display:inline-block;background:#dff3e7;color:#24804f;border-radius:5px;padding:1px 7px;font-size:11.5px;font-weight:600;margin-left:6px}
  .found a{color:var(--accent);word-break:break-all}
  .found.miss{border-color:#f0d6d4;background:#fdf4f3}
  .found.miss .tag{background:#fbe4e2;color:#b3403a}

  .drop{border:2px dashed #c9d3e0;border-radius:12px;background:#fff;padding:34px 20px;text-align:center;cursor:pointer;transition:.15s;margin-top:14px}
  .drop:hover,.drop.over{border-color:var(--accent);background:#f7fbff}
  .drop b{display:block;font-size:15px;margin-bottom:6px}
  .drop span{color:var(--faint);font-size:12.5px}
  .drop.has{border-style:solid;border-color:#cfe3d8;background:#f8fdfa}

  .row{display:flex;gap:10px;font-size:13px;padding:5px 0;border-bottom:1px solid #f3f6fa}
  .row:last-child{border-bottom:0}
  .row b{width:88px;flex:none;color:var(--dim);font-weight:400}
  .row span{word-break:break-all}
  .bad{color:var(--err)}
  .good{color:var(--ok)}
  .warnc{color:var(--warn)}
  code{font-family:Consolas,monospace;font-size:12px}
  .status{font-size:13px;min-height:18px}
  .hidden{display:none}
  a{color:var(--accent)}
</style>
</head>
<body>
<div class="wrap">
  <h1>插件市场 · 上传</h1>
  <p class="sub">新插件会创建条目；更新插件会覆盖同名条目的版本信息，旧包仍保留在存储里。</p>

  <div class="modes">
    <button class="mode on" id="modeNew" data-mode="new">新插件</button>
    <button class="mode" id="modeUpdate" data-mode="update">更新插件</button>
  </div>

  <div class="card">
    <div class="field">
      <label for="name">插件名称 <span class="req">*</span></label>
      <input id="name" placeholder="例如 countdown" autocomplete="off" spellcheck="false">
      <div class="hint" id="nameHint">唯一标识：小写字母 / 数字 / 下划线，2-32 位。</div>
    </div>

    <div class="field">
      <label for="version">版本号 <span class="req">*</span></label>
      <input id="version" placeholder="例如 1.1.0" autocomplete="off" spellcheck="false">
    </div>

    <div class="field">
      <label for="summary">简介 <span class="opt">可选</span></label>
      <textarea id="summary" rows="3" placeholder="一句话说明这个插件做什么，会显示在插件市场列表里"></textarea>
    </div>

    <div class="lookup hidden" id="lookupBar">
      <button class="ghost" id="lookupBtn" type="button">查找已有信息</button>
      <span class="status" id="lookupStatus"></span>
    </div>

    <div class="found hidden" id="found"></div>
  </div>

  <div class="drop" id="drop">
    <b>把插件 zip 拖到这里</b>
    <span>或点击选择文件（形如 countdown/plugin.json + 其它文件）</span>
    <input type="file" id="file" accept=".zip" class="hidden">
  </div>

  <div class="card hidden" id="info">
    <h2>包信息</h2>
    <div id="rows"></div>
  </div>

  <div class="card hidden" id="actions">
    <button id="send" disabled>上传</button>
    <span class="status" id="status"></span>
  </div>
</div>

<script>
(function(){
  var $ = function(id){ return document.getElementById(id); };
  var nameEl = $('name'), versionEl = $('version'), summaryEl = $('summary');
  var modeNew = $('modeNew'), modeUpdate = $('modeUpdate');
  var lookupBar = $('lookupBar'), lookupBtn = $('lookupBtn'), lookupStatus = $('lookupStatus');
  var foundEl = $('found'), nameHint = $('nameHint');
  var drop = $('drop'), input = $('file'), info = $('info'), rows = $('rows');
  var actions = $('actions'), sendBtn = $('send'), statusEl = $('status');

  var mode = 'new';
  var found = null;      // 更新模式下查到的已有条目
  var zip = null;        // { file, meta, sha, topDir, problems }
  var lookupSeq = 0;

  // ── 模式 ────────────────────────────────────────────────
  function setMode(m){
    mode = m;
    modeNew.classList.toggle('on', m === 'new');
    modeUpdate.classList.toggle('on', m === 'update');
    lookupBar.classList.toggle('hidden', m !== 'update');
    found = null;
    foundEl.classList.add('hidden');
    foundEl.innerHTML = '';
    lookupStatus.textContent = '';
    nameHint.className = 'hint';
    nameHint.textContent = m === 'update'
      ? '输入已有插件的名称，会自动查出当前版本和简介。'
      : '唯一标识：小写字母 / 数字 / 下划线，2-32 位。';
    if (m === 'update' && nameEl.value.trim())
      lookup(true);
    sync();
  }

  modeNew.addEventListener('click', function(){ setMode('new'); });
  modeUpdate.addEventListener('click', function(){ setMode('update'); });

  // ── 查找已有条目 ────────────────────────────────────────
  function nextPatch(v){
    var m = /^(\\d+)\\.(\\d+)\\.(\\d+)$/.exec(v || '');
    if (!m) return '';
    return m[1] + '.' + m[2] + '.' + (Number(m[3]) + 1);
  }

  async function lookup(silent){
    var name = nameEl.value.trim().toLowerCase();
    if (!name) {
      if (!silent) lookupStatus.textContent = '先填插件名称';
      return;
    }
    var seq = ++lookupSeq;
    lookupStatus.textContent = '查找中…';
    try {
      var res = await fetch('/api/plugin?id=' + encodeURIComponent(name));
      var data = await res.json();
      if (seq !== lookupSeq) return;
      found = data && data.plugin ? data.plugin : null;

      if (found) {
        showFound(found);
        lookupStatus.textContent = '';
        if (!versionEl.value.trim()) versionEl.value = nextPatch(found.version) || '';
        if (!summaryEl.value.trim() && found.summary) summaryEl.value = found.summary;
      } else {
        showMissing(name);
        lookupStatus.textContent = silent ? '' : '没有这个插件';
      }
    } catch (err) {
      if (seq !== lookupSeq) return;
      lookupStatus.textContent = '查找失败：' + err.message;
    }
    sync();
  }

  function showFound(p){
    var links = '';
    if (p.package && p.package.url)
      links += '<div>下载：<a href="' + p.package.url + '" target="_blank">' + p.package.url + '</a></div>';
    (p.mirrors || []).forEach(function(m){
      if (m && m.url) links += '<div>镜像（' + m.provider + '）：<a href="' + m.url + '" target="_blank">' + m.url + '</a></div>';
    });
    foundEl.className = 'found';
    foundEl.innerHTML =
      '<div><b>' + esc(p.name || p.id) + '</b><span class="tag">已存在</span></div>' +
      '<div>当前版本：<b>' + esc(p.version) + '</b>' + (p.published ? ' · 发布于 ' + esc(p.published) : '') + '</div>' +
      (p.summary ? '<div>当前简介：' + esc(p.summary) + '</div>' : '') +
      links;
    foundEl.classList.remove('hidden');
  }

  function showMissing(name){
    foundEl.className = 'found miss';
    foundEl.innerHTML = '<div><b>' + esc(name) + '</b><span class="tag">没有找到</span></div>' +
      '<div>这是新名称，上传后会创建新条目；如果只是名字写错了，改一下再查。</div>';
    foundEl.classList.remove('hidden');
  }

  nameEl.addEventListener('blur', function(){ if (mode === 'update') lookup(true); });
  nameEl.addEventListener('keydown', function(e){ if (e.key === 'Enter'){ e.preventDefault(); lookup(false); } });
  lookupBtn.addEventListener('click', function(){ lookup(false); });

  // ── 文件 ────────────────────────────────────────────────
  drop.addEventListener('click', function(){ input.click(); });
  input.addEventListener('change', function(){ if (input.files[0]) handle(input.files[0]); });
  ['dragenter','dragover'].forEach(function(t){
    drop.addEventListener(t, function(e){ e.preventDefault(); drop.classList.add('over'); });
  });
  ['dragleave','drop'].forEach(function(t){
    drop.addEventListener(t, function(e){ e.preventDefault(); drop.classList.remove('over'); });
  });
  drop.addEventListener('drop', function(e){
    var f = e.dataTransfer.files[0];
    if (f) handle(f);
  });

  async function handle(file){
    zip = null;
    info.classList.remove('hidden');
    actions.classList.remove('hidden');
    sendBtn.disabled = true;
    rows.innerHTML = row('文件', esc(file.name)) + row('大小', (file.size/1024).toFixed(1) + ' KB');
    setStatus('正在解析…');

    try {
      var buf = await file.arrayBuffer();
      var parsed = await parseZip(buf);
      var meta = JSON.parse(parsed.pluginJson);
      var sha = await sha256Hex(buf);
      zip = { file: file, meta: meta, sha: sha, topDir: parsed.topDir };
      drop.classList.add('has');

      rows.innerHTML =
        row('文件', esc(file.name)) +
        row('大小', (file.size/1024).toFixed(1) + ' KB') +
        row('id', meta.id ? esc(meta.id) : '<span class="bad">缺失</span>') +
        row('名称', meta.name ? esc(meta.name) : '<span class="bad">缺失</span>') +
        row('版本', meta.version ? esc(meta.version) : '<span class="bad">缺失</span>') +
        row('入口', meta.entry ? esc(meta.entry) : '<span class="bad">缺失</span>') +
        row('设置页', esc((meta.settings && meta.settings.type) || '无')) +
        row('顶层目录', parsed.topDir ? esc(parsed.topDir) : '<span class="bad">无</span>') +
        row('sha256', '<code>' + sha.slice(0,16) + '…</code>');

      // 名称还没填时，用包里的 id/版本兜底填上
      if (!nameEl.value.trim() && meta.id) nameEl.value = meta.id;
      if (!versionEl.value.trim() && meta.version) versionEl.value = meta.version;

      setStatus('包已解析，填完上面的信息就能上传');
      if (mode === 'update' && nameEl.value.trim()) lookup(true);
    } catch (err) {
      drop.classList.remove('has');
      setStatus('解析失败：' + err.message, 'bad');
    }
    sync();
  }

  // ── 校验 + 按钮状态 ─────────────────────────────────────
  function problems(){
    var out = [];
    var name = nameEl.value.trim().toLowerCase();
    var version = versionEl.value.trim();

    if (!/^[a-z0-9][a-z0-9_-]{1,31}$/.test(name))
      out.push('名称必须是 2-32 位小写字母/数字/下划线');

    if (!/^\\d+\\.\\d+\\.\\d+$/.test(version))
      out.push('版本号要写成 x.y.z');

    if (summaryEl.value.length > 200)
      out.push('简介不要超过 200 字');

    if (!zip) {
      out.push('还没选 zip');
      return out;
    }

    if (zip.meta.id !== name)
      out.push('zip 里的 id（' + zip.meta.id + '）和上面填的名称（' + name + '）不一致');
    if (zip.meta.version !== version)
      out.push('zip 里的版本（' + zip.meta.version + '）和上面填的（' + version + '）不一致');
    if (zip.topDir !== name)
      out.push('包里顶层目录（' + zip.topDir + '）必须等于名称（' + name + '）');
    if (!zip.meta.entry)
      out.push('plugin.json 缺少 entry');
    if (zip.meta.settings && zip.meta.settings.type === 'html' && !zip.meta.settings.entry)
      out.push('settings.entry 缺失');
    if (zip.file.size > 20 * 1024 * 1024)
      out.push('文件超过 20 MB');

    if (mode === 'update' && !found)
      out.push('更新模式需要先查到这个插件（点「查找已有信息」）');
    if (mode === 'new' && found)
      out.push('这个名称已经存在，请切到「更新插件」');

    return out;
  }

  function sync(){
    var list = problems();
    var real = list.filter(function(x){ return x !== '还没选 zip'; });
    var nameBad = !/^[a-z0-9][a-z0-9_-]{1,31}$/.test(nameEl.value.trim().toLowerCase());
    nameEl.classList.toggle('bad', nameEl.value.trim() !== '' && nameBad);

    if (real.length){
      sendBtn.disabled = true;
      if (zip) setStatus(real[0], 'bad');
    } else if (list.length === 0){
      sendBtn.disabled = false;
      if (zip) setStatus('校验通过，可以上传');
    }
    actions.classList.toggle('hidden', !zip);
  }

  nameEl.addEventListener('input', sync);
  versionEl.addEventListener('input', sync);
  summaryEl.addEventListener('input', sync);

  // ── 上传 ────────────────────────────────────────────────
  sendBtn.addEventListener('click', async function(){
    if (!zip) return;
    var name = nameEl.value.trim().toLowerCase();
    var version = versionEl.value.trim();
    var summary = summaryEl.value.trim();

    sendBtn.disabled = true;
    setStatus('上传中…');
    try {
      var res = await fetch('/api/upload', {
        method: 'POST',
        headers: {
          'content-type': 'application/zip',
          'x-plugin-mode': mode,
          'x-plugin-id': name,
          'x-plugin-version': version,
          'x-plugin-sha256': zip.sha,
          'x-plugin-meta': encodeMeta({
            name: zip.meta.name || name,
            summary: summary || zip.meta.description || '',
            author: zip.meta.author || '',
            tags: zip.meta.tags || [],
            settings: zip.meta.settings || { type: 'html' }
          })
        },
        body: zip.file
      });
      var data = await res.json();
      if (data.ok){
        setStatus('上传成功（' + (mode === 'update' ? '已更新' : '已创建') + '）', 'good');
        rows.innerHTML += row('主源', '<a href="' + data.url + '" target="_blank">' + esc(data.url) + '</a>');
        if (data.mirror) rows.innerHTML += row('镜像', '<a href="' + data.mirror + '" target="_blank">' + esc(data.mirror) + '</a>');
        if (data.mirrorError) rows.innerHTML += row('镜像失败', '<span class="bad">' + esc(data.mirrorError) + '</span>');
        (data.warnings || []).forEach(function(w){ rows.innerHTML += row('警告', '<span class="bad">' + esc(w) + '</span>'); });
        if (mode === 'update') lookup(true);
      } else {
        setStatus('上传失败：' + (data.error || res.status), 'bad');
        sendBtn.disabled = false;
      }
    } catch (err) {
      setStatus('上传失败：' + err.message, 'bad');
      sendBtn.disabled = false;
    }
  });

  // ── 工具 ────────────────────────────────────────────────
  function esc(s){
    return String(s == null ? '' : s)
      .replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;')
      .replace(/"/g,'&quot;');
  }

  function setStatus(text, cls){
    statusEl.textContent = text || '';
    statusEl.className = 'status ' + (cls || '');
  }

  function row(k, v, cls){
    return '<div class="row"><b>' + k + '</b><span class="' + (cls||'') + '">' + v + '</span></div>';
  }

  // meta 用 base64 传，避免 HTTP 头里的非 ASCII 字符
  function encodeMeta(obj){
    var bytes = new TextEncoder().encode(JSON.stringify(obj));
    var bin = '';
    for (var i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return btoa(bin);
  }

  async function sha256Hex(buf){
    var digest = await crypto.subtle.digest('SHA-256', buf);
    return Array.from(new Uint8Array(digest)).map(function(b){ return b.toString(16).padStart(2,'0'); }).join('');
  }

  // 读 zip 中央目录，取顶层目录名与 plugin.json
  async function parseZip(buf){
    var view = new DataView(buf);
    var eocd = -1;
    for (var i = buf.byteLength - 22; i >= Math.max(0, buf.byteLength - 66000); i--){
      if (view.getUint32(i, true) === 0x06054b50){ eocd = i; break; }
    }
    if (eocd < 0) throw new Error('不是有效的 zip（找不到中央目录）');
    var count = view.getUint16(eocd + 10, true);
    var cdOffset = view.getUint32(eocd + 16, true);

    var p = cdOffset, entries = [];
    for (var n = 0; n < count; n++){
      if (view.getUint32(p, true) !== 0x02014b50) throw new Error('中央目录损坏');
      var method = view.getUint16(p + 10, true);
      var compSize = view.getUint32(p + 20, true);
      var nameLen = view.getUint16(p + 28, true);
      var extraLen = view.getUint16(p + 30, true);
      var commentLen = view.getUint16(p + 32, true);
      var localOff = view.getUint32(p + 42, true);
      var name = new TextDecoder('utf-8').decode(new Uint8Array(buf, p + 46, nameLen));
      entries.push({ name: name, method: method, compSize: compSize, localOff: localOff });
      p += 46 + nameLen + extraLen + commentLen;
    }

    var topDir = null;
    for (var k = 0; k < entries.length; k++){
      var e = entries[k].name.split('/');
      if (e.length > 1 && e[0]){ topDir = e[0]; break; }
    }

    var target = entries.find(function(e){ return e.name.split('/').length === 2 && e.name.split('/')[1] === 'plugin.json'; });
    if (!target) throw new Error('包里没有 <id>/plugin.json');

    var data = await readEntry(buf, view, target);
    return { topDir: topDir, pluginJson: new TextDecoder('utf-8').decode(data) };
  }

  async function readEntry(buf, view, entry){
    var lo = entry.localOff;
    if (view.getUint32(lo, true) !== 0x04034b50) throw new Error('本地文件头损坏');
    var nameLen = view.getUint16(lo + 26, true);
    var extraLen = view.getUint16(lo + 28, true);
    var start = lo + 30 + nameLen + extraLen;
    var raw = new Uint8Array(buf, start, entry.compSize);
    if (entry.method === 0) return raw;
    if (entry.method !== 8) throw new Error('不支持的压缩方式 ' + entry.method);
    var ds = new DecompressionStream('deflate-raw');
    var stream = new Blob([raw]).stream().pipeThrough(ds);
    return new Uint8Array(await new Response(stream).arrayBuffer());
  }

  setMode('new');
})();
</script>
</body>
</html>`;
