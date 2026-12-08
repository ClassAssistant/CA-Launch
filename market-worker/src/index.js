/**
 * 插件市场上传服务
 *
 * 路由：
 *   GET  /                 上传页（同源，无需 CORS）
 *   GET  /api/health       健康检查
 *   POST /api/upload       接收 zip → 写 R2 → 镜像到 Gitee → 更新索引
 *
 * 鉴权：整个域名由 Cloudflare Access 保护；这里再检查一次 JWT 头存在，
 *       防止有人绕过 Access 直连 Worker。
 *
 * 环境变量（wrangler.toml [vars]）：PUBLIC_BASE / GITEE_OWNER / GITEE_REPO /
 *                                  GITEE_BRANCH / MAX_BYTES
 * 密钥（wrangler secret put）：GITEE_TOKEN
 */
import { UPLOAD_PAGE } from './page.js';

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if ((request.method === 'GET' || request.method === 'HEAD') && (url.pathname === '/' || url.pathname === '/index.html')) {
      return new Response(UPLOAD_PAGE, {
        headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' },
      });
    }

    if (url.pathname === '/api/health') {
      return json({ ok: true, at: new Date().toISOString() });
    }

    // 更新模式下，页面按名称查已有条目
    if (url.pathname === '/api/plugin') {
      if (request.method !== 'GET') return json({ ok: false, error: '请用 GET' }, 405);
      return pluginInfo(url, env);
    }

    if (url.pathname === '/api/upload') {
      if (request.method !== 'POST') return json({ ok: false, error: '请用 POST' }, 405);
      return upload(request, env);
    }

    return json({ ok: false, error: 'not found' }, 404);
  },
};

// ================================================================
//  查询已有插件（更新模式用）
// ================================================================
function findPlugin(doc, key) {
  const want = String(key || '').trim().toLowerCase();
  if (!want) return null;
  const list = doc.plugins || [];
  return (
    list.find((p) => String(p.id).toLowerCase() === want) ||
    list.find((p) => String(p.name || '').toLowerCase() === want) ||
    null
  );
}

async function pluginInfo(url, env) {
  const id = (url.searchParams.get('id') || '').trim();
  if (!id) return json({ ok: false, error: '缺少 id' }, 400);
  const doc = await readIndex(env);
  const hit = findPlugin(doc, id);
  return json({ ok: true, exists: !!hit, plugin: hit });
}


// ================================================================
//  上传
// ================================================================
async function upload(request, env) {
  // 上传鉴权：
  //   OPEN_UPLOAD=1（默认）→ 任何人都能上传（临时开放，见 wrangler.toml）；
  //   OPEN_UPLOAD=0          → 恢复 Cloudflare Access / DEV_TOKEN 校验。
  const openUpload = String(env.OPEN_UPLOAD ?? '1') === '1';
  const hasAccess = request.headers.get('cf-access-jwt-assertion');
  const devToken = env.DEV_TOKEN;
  const isDev = !!devToken && request.headers.get('x-dev-token') === devToken;
  if (!openUpload && !hasAccess && !isDev) {
    return json({ ok: false, error: '上传需要登录（Cloudflare Access）' }, 401);
  }
  // 有 Access 时记录上传人；开放模式下就是匿名
  const uploader = request.headers.get('cf-access-authenticated-user-email') || '';

  const id = (request.headers.get('x-plugin-id') || '').trim().toLowerCase();
  const version = (request.headers.get('x-plugin-version') || '').trim();
  const mode = (request.headers.get('x-plugin-mode') || 'new').trim().toLowerCase();
  const sha256 = (request.headers.get('x-plugin-sha256') || '').trim().toLowerCase();
  // meta 用 base64 传（HTTP 头只允许 ASCII），解码后再解析
  let meta = {};
  const metaRaw = request.headers.get('x-plugin-meta') || '';
  if (metaRaw) {
    try {
      const bin = atob(metaRaw);
      const bytes = Uint8Array.from(bin, (c) => c.charCodeAt(0));
      meta = JSON.parse(new TextDecoder().decode(bytes));
    } catch {
      return json({ ok: false, error: 'meta 解码失败（应为 base64 的 JSON）' }, 400);
    }
  }

  if (!/^[a-z0-9][a-z0-9_-]{1,31}$/.test(id)) return json({ ok: false, error: '插件 id 不合法' }, 400);
  if (!/^\d+\.\d+\.\d+$/.test(version)) return json({ ok: false, error: '版本号不合法' }, 400);
  if (!/^[a-f0-9]{64}$/.test(sha256)) return json({ ok: false, error: 'sha256 不合法' }, 400);
  if (mode !== 'new' && mode !== 'update') return json({ ok: false, error: 'mode 只能是 new 或 update' }, 400);

  // 「新插件」不允许覆盖已有条目；「更新插件」必须存在，防止名字打错建出个新条目
  const indexBefore = await readIndex(env);
  const existing = findPlugin(indexBefore, id);
  if (mode === 'new' && existing) {
    return json({ ok: false, error: `插件 ${id} 已存在（当前 ${existing.version}），请用「更新插件」` }, 409);
  }
  if (mode === 'update' && !existing) {
    return json({ ok: false, error: `插件 ${id} 不存在，新建请用「新插件」` }, 404);
  }

  const maxBytes = Number(env.MAX_BYTES || 20971520);
  const len = Number(request.headers.get('content-length') || 0);
  if (!len || len > maxBytes) return json({ ok: false, error: `文件为空或超过 ${maxBytes} 字节` }, 413);

  // 1) 写 R2（流式）
  const key = `packages/${id}/${version}/${id}-${version}.zip`;
  await env.PACKAGES.put(key, request.body, {
    httpMetadata: { contentType: 'application/zip', cacheControl: 'public, max-age=31536000, immutable' },
    customMetadata: { sha256, id, version },
  });
  const primaryUrl = `${env.PUBLIC_BASE}/${key}`;

  // 2) 镜像到 Gitee（失败不阻断）
  let mirrorUrl = '';
  let mirrorError = '';
  try {
    mirrorUrl = await mirrorToGitee(env, id, version, key);
  } catch (err) {
    mirrorError = String(err && err.message ? err.message : err);
    console.warn('Gitee 镜像失败：', mirrorError);
  }

  // 3) 更新索引
  // 表单优先：页面上填的简介/名字覆盖包里的；更新模式下没填的字段沿用旧值
  const prev = existing || {};
  const entry = {
    id,
    name: meta.name || prev.name || id,
    version,
    summary: (typeof meta.summary === 'string' && meta.summary.trim() ? meta.summary.trim() : prev.summary || ''),
    author: meta.author || prev.author || '',
    tags: Array.isArray(meta.tags) && meta.tags.length ? meta.tags : prev.tags || [],
    settings: meta.settings || prev.settings || { type: 'html' },
    size: len,
    sha256,
    package: { url: primaryUrl, provider: 'r2' },
    mirrors: mirrorUrl ? [{ provider: 'gitee', url: mirrorUrl }] : [],
    published: new Date().toISOString().slice(0, 10),
  };
  let indexWarnings = [];
  try {
    await updateIndexInR2(env, entry);
  } catch (err) {
    indexWarnings.push(`R2 索引写入失败：${err.message}`);
  }
  try {
    await updateIndexInGitee(env, entry);
  } catch (err) {
    indexWarnings.push(`Gitee 索引写入失败：${err.message}`);
  }

  return json({ ok: true, url: primaryUrl, mirror: mirrorUrl, mirrorError, sha256, size: len, warnings: indexWarnings });
}

// ================================================================
//  Gitee：建 release → 传附件
// ================================================================
async function mirrorToGitee(env, id, version, r2Key) {
  const token = env.GITEE_TOKEN;
  if (!token) throw new Error('未配置 GITEE_TOKEN（wrangler secret put GITEE_TOKEN）');

  const repo = `${env.GITEE_OWNER}/${env.GITEE_REPO}`;
  const api = 'https://gitee.com/api/v5';
  const tag = `${id}-v${version}`;

  // 复用已有 release
  let releaseId = null;
  const listRes = await fetch(`${api}/repos/${repo}/releases?access_token=${token}&per_page=100`);
  if (listRes.ok) {
    const list = await listRes.json();
    const hit = Array.isArray(list) ? list.find((r) => r.tag_name === tag) : null;
    if (hit) releaseId = hit.id;
  }
  if (!releaseId) {
    const res = await fetch(`${api}/repos/${repo}/releases?access_token=${token}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        tag_name: tag,
        name: `${id} ${version}`,
        target_commitish: env.GITEE_BRANCH || 'master',
      }),
    });
    if (!res.ok) throw new Error(`建 release 失败 ${res.status}`);
    releaseId = (await res.json()).id;
  }

  // 同名附件先删掉（Gitee 不接受重复文件名）
  const file = `${id}-${version}.zip`;
  try {
    const detail = await fetch(`${api}/repos/${repo}/releases/${releaseId}?access_token=${token}`);
    if (detail.ok) {
      const rel = await detail.json();
      for (const asset of rel.assets || []) {
        if (asset.name === file || asset.browser_download_url?.endsWith(file)) {
          await fetch(`${api}/repos/${repo}/releases/${releaseId}/attach_files/${asset.id}?access_token=${token}`, {
            method: 'DELETE',
          });
        }
      }
    }
  } catch {
    /* 删不掉就继续，下面会报错 */
  }

  // 从 R2 取回字节（FormData 只接受 Blob/File，不能直接塞 ReadableStream）
  const obj = await env.PACKAGES.get(r2Key);
  if (!obj) throw new Error('R2 里找不到刚写入的对象');
  const bytes = await obj.arrayBuffer();

  const form = new FormData();
  form.append('access_token', token);
  form.append('file', new Blob([bytes], { type: 'application/zip' }), file);

  const up = await fetch(`${api}/repos/${repo}/releases/${releaseId}/attach_files`, {
    method: 'POST',
    body: form,
  });
  if (!up.ok) {
    const detail = await up.text();
    throw new Error(`上传附件失败 ${up.status} ${detail.slice(0, 120)}`);
  }
  const info = await up.json();
  return info.browser_download_url || info.url || '';
}

// ================================================================
//  索引
// ================================================================
const INDEX_KEY = 'index/marketplace.json';

async function readIndex(env) {
  const obj = await env.PACKAGES.get(INDEX_KEY);
  if (!obj) return { schema: 1, updated: '', plugins: [] };
  try {
    const doc = await obj.json();
    if (doc && Array.isArray(doc.plugins)) return doc;
  } catch {
    /* 坏索引 → 重建 */
  }
  return { schema: 1, updated: '', plugins: [] };
}

function mergeEntry(doc, entry) {
  doc.plugins = (doc.plugins || []).filter((p) => p.id !== entry.id);
  doc.plugins.push(entry);
  doc.plugins.sort((a, b) => String(a.id).localeCompare(String(b.id)));
  doc.updated = new Date().toISOString();
  return doc;
}

async function updateIndexInR2(env, entry) {
  const doc = mergeEntry(await readIndex(env), entry);
  await env.PACKAGES.put(INDEX_KEY, JSON.stringify(doc, null, 2), {
    httpMetadata: { contentType: 'application/json', cacheControl: 'public, max-age=60' },
  });
  return doc;
}

async function updateIndexInGitee(env, entry) {
  const token = env.GITEE_TOKEN;
  if (!token) return;
  const repo = `${env.GITEE_OWNER}/${env.GITEE_REPO}`;
  const api = 'https://gitee.com/api/v5';
  const path = 'marketplace.json';

  // 读当前文件（含 sha）
  let doc = { schema: 1, updated: '', plugins: [] };
  let sha = null;
  const cur = await fetch(`${api}/repos/${repo}/contents/${path}?access_token=${token}`);
  if (cur.ok) {
    const info = await cur.json();
    sha = info.sha;
    if (info.content) {
      try {
        doc = JSON.parse(atob(info.content.replace(/\s/g, '')));
      } catch {
        /* 用默认 */
      }
    }
  }
  mergeEntry(doc, entry);

  const body = {
    access_token: token,
    content: btoa(unescape(encodeURIComponent(JSON.stringify(doc, null, 2)))),
    message: `feat(market): ${entry.id} ${entry.version}`,
    branch: env.GITEE_BRANCH || 'master',
  };
  if (sha) body.sha = sha;

  const res = await fetch(`${api}/repos/${repo}/contents/${path}`, {
    method: 'PUT',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`索引提交失败 ${res.status}`);
}
