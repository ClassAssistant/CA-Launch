/**
 * 上传页（由 Worker 直接返回，与 API 同源）
 *
 * 功能：
 *   · 拖入 / 选择 zip
 *   · 浏览器端解析 zip 中央目录，读出 plugin.json 做预校验
 *   · 计算 sha256（Web Crypto）
 *   · POST /api/upload
 */
export const UPLOAD_PAGE = `<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>插件市场 · 上传</title>
<style>
  :root{--accent:#1370f3;--text:#2b3038;--dim:#6b7280;--faint:#9aa3af;--border:#e3e8ef;--bg:#f4f6f8;--ok:#2fa36b;--err:#e0524a}
  *{box-sizing:border-box}
  body{margin:0;background:var(--bg);color:var(--text);font-family:"Microsoft YaHei UI","Microsoft YaHei",system-ui,sans-serif;font-size:14px}
  .wrap{max-width:720px;margin:0 auto;padding:28px 20px 40px}
  h1{font-size:19px;margin:0 0 4px}
  .sub{color:var(--dim);font-size:12.5px;margin:0 0 20px}
  .drop{border:2px dashed #c9d3e0;border-radius:12px;background:#fff;padding:44px 20px;text-align:center;cursor:pointer;transition:.15s}
  .drop:hover,.drop.over{border-color:var(--accent);background:#f7fbff}
  .drop b{display:block;font-size:15px;margin-bottom:6px}
  .drop span{color:var(--faint);font-size:12.5px}
  .card{background:#fff;border:1px solid var(--border);border-radius:10px;padding:16px 18px;margin-top:14px}
  .card h2{font-size:14px;margin:0 0 12px}
  .row{display:flex;gap:10px;font-size:13px;padding:5px 0;border-bottom:1px solid #f3f6fa}
  .row:last-child{border-bottom:0}
  .row b{width:78px;flex:none;color:var(--dim);font-weight:400}
  .row span{word-break:break-all}
  .bad{color:var(--err)}
  .good{color:var(--ok)}
  button{height:38px;padding:0 20px;border:0;border-radius:7px;background:var(--accent);color:#fff;font-family:inherit;font-size:14px;font-weight:600;cursor:pointer}
  button:disabled{opacity:.45;cursor:not-allowed}
  .status{margin-top:12px;font-size:13px;min-height:20px}
  .hidden{display:none}
  a{color:var(--accent)}
</style>
</head>
<body>
<div class="wrap">
  <h1>上传插件包</h1>
  <p class="sub">拖入 zip；页面会先解析 plugin.json 做检查，再上传到 R2 并镜像到 Gitee。</p>

  <div class="drop" id="drop">
    <b>把 zip 拖到这里</b>
    <span>或点击选择文件</span>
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
  var drop = document.getElementById('drop');
  var input = document.getElementById('file');
  var info = document.getElementById('info');
  var rows = document.getElementById('rows');
  var actions = document.getElementById('actions');
  var sendBtn = document.getElementById('send');
  var statusEl = document.getElementById('status');
  var current = null;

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

  function setStatus(text, cls){
    statusEl.textContent = text || '';
    statusEl.className = 'status ' + (cls || '');
  }

  function row(k, v, cls){
    return '<div class="row"><b>' + k + '</b><span class="' + (cls||'') + '">' + v + '</span></div>';
  }

  async function handle(file){
    current = null;
    info.classList.remove('hidden');
    actions.classList.remove('hidden');
    sendBtn.disabled = true;
    rows.innerHTML = row('文件', file.name) + row('大小', (file.size/1024).toFixed(1) + ' KB');
    setStatus('正在解析…');

    try {
      var buf = await file.arrayBuffer();
      var parsed = await parseZip(buf);
      var meta = JSON.parse(parsed.pluginJson);
      var problems = validate(meta, parsed.topDir, file.size);
      var sha = await sha256Hex(buf);

      current = { file: file, meta: meta, sha: sha };

      rows.innerHTML =
        row('文件', file.name) +
        row('大小', (file.size/1024).toFixed(1) + ' KB') +
        row('id', meta.id || '<span class="bad">缺失</span>') +
        row('名称', meta.name || '<span class="bad">缺失</span>') +
        row('版本', meta.version || '<span class="bad">缺失</span>') +
        row('入口', meta.entry || '<span class="bad">缺失</span>') +
        row('设置页', (meta.settings && meta.settings.type) || '无') +
        row('顶层目录', parsed.topDir || '<span class="bad">无</span>') +
        row('sha256', '<code>' + sha.slice(0,16) + '…</code>');

      if (problems.length){
        setStatus('校验未通过：' + problems.join('；'), 'bad');
        sendBtn.disabled = true;
      } else {
        setStatus('校验通过，可以上传');
        sendBtn.disabled = false;
      }
    } catch (err) {
      setStatus('解析失败：' + err.message, 'bad');
    }
  }

  function validate(meta, topDir, size){
    var out = [];
    if (!/^[a-z0-9][a-z0-9_-]{1,31}$/.test(meta.id || '')) out.push('id 必须是 2-32 位小写字母/数字/下划线');
    if (!/^\\d+\\.\\d+\\.\\d+$/.test(meta.version || '')) out.push('版本号要写成 x.y.z');
    if (!meta.entry) out.push('缺少 entry');
    if (topDir !== meta.id) out.push('顶层目录名（' + topDir + '）必须等于 id（' + meta.id + '）');
    if (size > 20 * 1024 * 1024) out.push('文件超过 20 MB');
    if (meta.settings && meta.settings.type === 'html' && !meta.settings.entry) out.push('settings.entry 缺失');
    return out;
  }

  // meta 用 base64 传，避免 HTTP 头里的非 ASCII 字符
  function encodeMeta(obj){
    var json = JSON.stringify(obj);
    var bytes = new TextEncoder().encode(json);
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

  sendBtn.addEventListener('click', async function(){
    if (!current) return;
    sendBtn.disabled = true;
    setStatus('上传中…');
    try {
      var res = await fetch('/api/upload', {
        method: 'POST',
        headers: {
          'content-type': 'application/zip',
          'x-plugin-id': current.meta.id,
          'x-plugin-version': current.meta.version,
          'x-plugin-sha256': current.sha,
          'x-plugin-meta': encodeMeta({
            name: current.meta.name, summary: current.meta.description || '',
            author: current.meta.author || '', tags: current.meta.tags || [],
            settings: current.meta.settings || { type: 'html' }
          })
        },
        body: current.file
      });
      var data = await res.json();
      if (data.ok){
        setStatus('上传成功');
        rows.innerHTML += row('主源', '<a href="' + data.url + '" target="_blank">' + data.url + '</a>');
        if (data.mirror) rows.innerHTML += row('镜像', '<a href="' + data.mirror + '" target="_blank">' + data.mirror + '</a>');
        if (data.mirrorError) rows.innerHTML += row('镜像失败', '<span class="bad">' + data.mirrorError + '</span>');
        (data.warnings || []).forEach(function(w){ rows.innerHTML += row('警告', '<span class="bad">' + w + '</span>'); });
      } else {
        setStatus('上传失败：' + (data.error || res.status), 'bad');
        sendBtn.disabled = false;
      }
    } catch (err) {
      setStatus('上传失败：' + err.message, 'bad');
      sendBtn.disabled = false;
    }
  });
})();
</script>
</body>
</html>`;
