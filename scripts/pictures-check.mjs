#!/usr/bin/env node
/**
 * Before the web is retired: find anything held only in Cloudflare (D1 + R2) and
 * not in the Stello Library folder, mainly item pictures, and copy missing pictures in.
 *
 *   node scripts/pictures-check.mjs --library <Stello Library> --out <report folder> [--apply]
 *
 * Reads D1 with `wrangler d1 execute --remote` and lists R2 through Cloudflare's API
 * with wrangler's own sign-in (read-only). Without --apply it only reports
 * (<out>/pictures-check-report.json). With --apply it downloads each missing picture
 * from the Worker's public /img/<key> route to media/<item file name>/<n>.<ext> and
 * adds its "file" to that one image line in the item's header. Nothing else in the
 * file changes. It never deletes anything and never writes to Cloudflare.
 */
import { readFile, writeFile, readdir, mkdir, stat, rename } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { homedir } from 'node:os';
import https from 'node:https';
import { existsSync, createWriteStream } from 'node:fs';
import { join, dirname, relative, basename, extname } from 'node:path';
import { parseItemFile } from '../src/lib/folder-format.js';

const args = Object.fromEntries(process.argv.slice(2).reduce((a, x, i, all) => {
  if (x.startsWith('--')) a.push([x.slice(2), all[i + 1] && !all[i + 1].startsWith('--') ? all[i + 1] : true]);
  return a;
}, []));
const LIB = args.library, OUT = args.out, APPLY = !!args.apply, EXTRAS = !!args.extras;
if (!LIB || !OUT) { console.error('Usage: --library <folder> --out <folder> [--apply]'); process.exit(1); }
const BASE = (args.base || 'https://stello.arjunphlox.workers.dev').replace(/\/$/, '');
const wrangler = (...a) => execFileSync('npx', ['wrangler', ...a], { encoding: 'utf8', maxBuffer: 1 << 30, stdio: ['ignore', 'pipe', 'pipe'] });
const sql = (q) => JSON.parse(wrangler('d1', 'execute', 'stello', '--remote', '--json', '--command', q))[0].results;
async function sqlAll(table, cols) {
  const n = sql(`SELECT COUNT(*) AS n FROM "${table}"`)[0].n, rows = [];
  for (let off = 0; off < n; off += 500) rows.push(...sql(`SELECT ${cols} FROM "${table}" ORDER BY rowid LIMIT 500 OFFSET ${off}`));
  return rows;
}
function wranglerToken() {
  if (process.env.CLOUDFLARE_API_TOKEN) return process.env.CLOUDFLARE_API_TOKEN;
  wrangler('whoami'); // refreshes an expired sign-in
  for (const p of ['Library/Preferences/.wrangler/config/default.toml', '.config/.wrangler/config/default.toml', '.wrangler/config/default.toml'].map((x) => join(homedir(), x))) {
    const m = existsSync(p) && /oauth_token\s*=\s*"([^"]+)"/.exec(execFileSync('cat', [p], { encoding: 'utf8' }));
    if (m) return m[1];
  }
  throw new Error('No wrangler sign-in: run npx wrangler login');
}
async function listR2() {
  const token = wranglerToken();
  const cf = async (path) => {
    const j = await (await fetch(`https://api.cloudflare.com/client/v4${path}`, { headers: { authorization: `Bearer ${token}` } })).json();
    if (!j.success) throw new Error(`${path}: ${JSON.stringify(j.errors)}`);
    return j;
  };
  const account = (await cf('/accounts')).result[0].id, out = [];
  let cursor = '';
  do {
    const j = await cf(`/accounts/${account}/r2/buckets/stello-item-images/objects?per_page=1000${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`);
    for (const o of j.result) out.push({ key: o.key, size: o.size });
    cursor = j.result_info && j.result_info.is_truncated ? j.result_info.cursor : '';
  } while (cursor);
  return out;
}
function download(key, file) {
  const url = `${BASE}/img/${key.split('/').map(encodeURIComponent).join('/')}`;
  return new Promise((resolve, reject) => {
    const req = https.get(url, { headers: { 'accept-encoding': 'identity' }, timeout: 60000 }, (res) => {
      if (res.statusCode !== 200) { res.resume(); return reject(new Error(`HTTP ${res.statusCode}`)); }
      const ws = createWriteStream(file);
      res.pipe(ws); ws.on('finish', resolve); ws.on('error', reject); res.on('error', reject);
    });
    req.on('timeout', () => req.destroy(new Error('timeout')));
    req.on('error', reject);
  });
}

// What the downloaded bytes really are (R2 holds a few web pages saved under og-image keys).
async function sniff(file) {
  const b = (await readFile(file)).subarray(0, 8192);
  const head = b.toString('latin1');
  if (b[0] === 0xff && b[1] === 0xd8) return '.jpg';
  if (head.startsWith('\x89PNG')) return '.png';
  if (head.startsWith('GIF8')) return '.gif';
  if (head.startsWith('RIFF') && head.slice(8, 12) === 'WEBP') return '.webp';
  if (head.slice(4, 12).startsWith('ftypavif')) return '.avif';
  if (/<svg[\s>]/i.test(b.toString('utf8'))) return '.svg';
  return null; // not a picture
}
async function fixType(target) {
  const real = await sniff(target);
  if (!real) { // keep it out of the library, but don't delete it
    const away = join(OUT, 'rejected', relative(LIB, target));
    await mkdir(dirname(away), { recursive: true });
    await rename(target, away);
    return { ok: false };
  }
  if (real === extname(target).toLowerCase()) return { ok: true, target };
  const fixed = target.slice(0, -extname(target).length) + real;
  if (existsSync(fixed)) return { ok: true, target };
  await rename(target, fixed);
  return { ok: true, target: fixed };
}
await mkdir(OUT, { recursive: true });

const keyOf = (p) => {
  if (typeof p !== 'string' || !p) return null;
  const i = p.indexOf('/img/');
  if (i >= 0) return decodeURIComponent(p.slice(i + 5).split('?')[0]);
  if (/^https?:\/\//i.test(p)) return null;
  return p.replace(/^\/+/, '').split('?')[0] || null;
};

async function walk(dir, out, hidden = false) {
  for (const e of await readdir(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    const isHidden = hidden || e.name.startsWith('.');
    if (e.isDirectory()) { if (e.name !== 'media') await walk(p, out, isHidden); }
    else if (e.name.endsWith('.md') || e.name.endsWith('.canvas')) out.push({ path: p, hidden: isHidden });
  }
  return out;
}

const files = await walk(LIB, []);
const byId = new Map(), trashIds = new Set(), canvasIds = new Set(), parseErrors = [];
for (const f of files) {
  const text = await readFile(f.path, 'utf8').catch((e) => { parseErrors.push({ file: relative(LIB, f.path), error: e.message }); return null; });
  if (text == null) continue;
  if (f.path.endsWith('.canvas')) {
    try { const j = JSON.parse(text); if (j.stello && j.stello.id && !f.hidden) canvasIds.add(String(j.stello.id)); } catch (e) { parseErrors.push({ file: relative(LIB, f.path), error: e.message }); }
    continue;
  }
  let header;
  try { header = parseItemFile(text).header; } catch (e) { parseErrors.push({ file: relative(LIB, f.path), error: e.message }); continue; }
  if (!header.id) continue;
  if (f.hidden) { trashIds.add(header.id); continue; }
  byId.set(header.id, { path: f.path, header, text });
}

const r2List = await listR2();
const r2 = new Map(r2List.map((o) => [o.key, o]));
const d1Items = await sqlAll('items', 'id, slug, title, images, og_image_path, enrichment_candidates, deleted_at, purged_at');
const d1Projects = await sqlAll('projects', 'id, name, deleted_at').catch(() => []);
const d1Settings = await sqlAll('user_settings', 'setting_key').catch(() => []);
const tables = sql("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_cf_%'").map((r) => ({ name: r.name, rows: sql(`SELECT COUNT(*) AS n FROM "${r.name}"`)[0].n }));

// 1. Image lines in folder files whose picture file is missing.
const missing = [];
let imageLines = 0, withFile = 0;
for (const [id, it] of byId) {
  const imgs = Array.isArray(it.header.images) ? it.header.images : [];
  imgs.forEach((img, index) => {
    if (!img) return;
    imageLines++;
    const local = img.file ? join(dirname(it.path), img.file) : null;
    if (local && existsSync(local)) { withFile++; return; }
    const key = keyOf(img.path);
    missing.push({ id, file: relative(LIB, it.path), index, key, had_file: img.file || null, reason: img.file ? 'file not on disk' : 'no file', in_r2: !!(key && r2.has(key)) });
  });
}

// 2. Live D1 items: no file at all, or pictures the folder file doesn't list.
const live = d1Items.filter((r) => !r.deleted_at && !r.purged_at);
const noFile = [], notListed = [];
for (const r of live) {
  const it = byId.get(r.id);
  if (!it) { noFile.push({ id: r.id, title: r.title, in_trash: trashIds.has(r.id) }); continue; }
  const listed = new Set((it.header.images || []).map((x) => keyOf(x && x.path)).filter(Boolean));
  let imgs = []; try { imgs = JSON.parse(r.images || '[]'); } catch {}
  const keys = imgs.map((x) => keyOf(x && x.path)).filter(Boolean);
  const og = keyOf(r.og_image_path);
  if (og) keys.push(og);
  for (const k of new Set(keys)) {
    if (listed.has(k)) continue;
    // Apple-written files may carry the picture as a local file only: count those by size match later.
    notListed.push({ id: r.id, file: relative(LIB, it.path), key: k, og: k === og, in_r2: r2.has(k), folder_images: (it.header.images || []).length });
  }
}

// 3. R2 objects no folder file points at, grouped by what they are.
const folderKeys = new Set();
for (const it of byId.values()) for (const x of it.header.images || []) { const k = keyOf(x && x.path); if (k) folderKeys.add(k); }
const groups = {};
for (const o of r2List) {
  if (folderKeys.has(o.key)) continue;
  const base = o.key.replace(/(\.offline|\.figma)(\.[a-z0-9]+)?$/i, '');
  const kind = o.key.startsWith('snapshots/') ? 'daily library snapshots'
    : /candidate/i.test(o.key) ? 'picture candidates (unused cover choices)'
    : /avatar|profile/i.test(o.key) ? 'profile photo'
    : /offline|figma|__w\d+|_w\d+/i.test(o.key) ? 'resized copies (offline / Figma)'
    : 'other';
  const g = (groups[kind] ||= { count: 0, bytes: 0, sample: [] });
  g.count++; g.bytes += o.size; if (g.sample.length < 15) g.sample.push(o.key);
}

// 4. Canvases and settings held in D1.
const liveProjects = d1Projects.filter((p) => !p.deleted_at);
const projectsMissing = liveProjects.filter((p) => !canvasIds.has(String(p.id))).map((p) => ({ id: p.id, name: p.name }));
const settingsKeys = [...new Set(d1Settings.map((s) => s.setting_key))];

// 5. Fill in: download picture, add "file" to that one header line.
const applied = [], cantFill = [];
if (APPLY && !EXTRAS) {
  const byFile = new Map();
  for (const m of missing) (byFile.get(m.file) || byFile.set(m.file, []).get(m.file)).push(m);
  for (const [rel, list] of byFile) {
    const it = byId.get(list[0].id);
    const name = basename(it.path, '.md');
    let text = await readFile(it.path, 'utf8');
    if (text !== it.text) { cantFill.push(...list.map((m) => ({ ...m, why: 'file changed during run' }))); continue; }
    const lines = text.split('\n');
    const start = lines.findIndex((l) => l.replace(/\r$/, '') === 'images:');
    let changed = false;
    for (const m of list) {
      if (!m.key || !r2.has(m.key)) { cantFill.push({ ...m, why: 'not in R2' }); continue; }
      let n = m.index + 1, target;
      const ext = (extname(m.key) || '.webp').toLowerCase();
      do { target = join(LIB, 'media', name, `${n}${ext}`); n++; } while (existsSync(target));
      const at = start + 1 + m.index;
      const line = lines[at];
      if (start < 0 || !line || !line.startsWith('  - ')) { cantFill.push({ ...m, why: 'image line not found' }); continue; }
      const img = JSON.parse(line.slice(4).replace(/\r$/, ''));
      if (keyOf(img.path) !== m.key) { cantFill.push({ ...m, why: 'image line mismatch' }); continue; }
      await mkdir(dirname(target), { recursive: true });
      try { await download(m.key, target); } catch (e) { cantFill.push({ ...m, why: e.message }); continue; }
      if ((await stat(target)).size !== r2.get(m.key).size) { cantFill.push({ ...m, why: 'size mismatch' }); continue; }
      const t = await fixType(target);
      if (!t.ok) { cantFill.push({ ...m, why: 'not a picture (web page)' }); continue; }
      target = t.target;
      const { file: _old, ...rest } = img;
      lines[at] = `  - ${JSON.stringify({ file: relative(dirname(it.path), target), ...rest })}${line.endsWith('\r') ? '\r' : ''}`;
      changed = true;
      applied.push({ file: rel, index: m.index, picture: relative(LIB, target) });
    }
    if (changed) await writeFile(it.path, lines.join('\n'));
  }
  // Pictures D1 has for an item that its folder file doesn't list (old og-images).
  // Item with no pictures: the picture becomes its one picture (header line added).
  // Item that already has pictures: the file is kept in its media folder, header untouched.
  for (const m of notListed) {
    const it = byId.get(m.id);
    if (!m.in_r2) { cantFill.push({ ...m, why: 'not in R2' }); continue; }
    const text = await readFile(it.path, 'utf8');
    if (text !== it.text) { cantFill.push({ ...m, why: 'file changed during run' }); continue; }
    const name = basename(it.path, '.md');
    const ext = (extname(m.key) || '.webp').toLowerCase();
    let n = 1, target;
    do { target = join(LIB, 'media', name, `${n}${ext}`); n++; } while (existsSync(target));
    await mkdir(dirname(target), { recursive: true });
    try { await download(m.key, target); } catch (e) { cantFill.push({ ...m, why: e.message }); continue; }
    if ((await stat(target)).size !== r2.get(m.key).size) { cantFill.push({ ...m, why: 'size mismatch' }); continue; }
    const t = await fixType(target);
    if (!t.ok) { cantFill.push({ ...m, why: 'not a picture (web page)' }); continue; }
    target = t.target;
    let listed = false;
    if (!(it.header.images || []).length) {
      const lines = text.split('\n');
      const end = lines.findIndex((l, i) => i > 0 && l.replace(/\r$/, '') === '---');
      const hasBlock = lines.slice(0, end).some((l) => l.replace(/\r$/, '') === 'images:');
      if (end > 0) {
        const entry = `  - ${JSON.stringify({ file: relative(dirname(it.path), target), path: `/img/${m.key}`, is_primary: true })}`;
        lines.splice(end, 0, ...(hasBlock ? [entry] : ['images:', entry]));
        await writeFile(it.path, lines.join('\n'));
        listed = true;
      }
    }
    applied.push({ file: m.file, picture: relative(LIB, target), listed_in_header: listed });
  }
}

// 6. --extras (Arjun, Dec 3): also keep the profile photo and the unused cover choices.
//    profile photo → <library>/profile.<ext>; cover choices → media/<item file name>/choices/.
const extras = { profile: null, choices: 0, choices_no_item: 0, not_pictures: 0, failed: [] };
if (APPLY && EXTRAS) {
  const fileBySlug = new Map();
  for (const r of d1Items) { const it = byId.get(r.id); if (it && r.slug) fileBySlug.set(r.slug, basename(it.path, '.md')); }
  const jobs = [];
  for (const o of r2List) {
    if (/^profile\/avatar/.test(o.key) || /\/profile\/avatar/.test(o.key)) {
      jobs.push({ o, target: join(LIB, `profile${(extname(o.key) || '.webp').toLowerCase()}`), kind: 'profile' });
      continue;
    }
    const m = /^[^/]+\/([^/]+)\/(candidate-\d+\.[a-z0-9]+)$/i.exec(o.key);
    if (!m) continue;
    const name = fileBySlug.get(m[1]);
    jobs.push({ o, target: name ? join(LIB, 'media', name, 'choices', m[2]) : join(LIB, 'media', '_choices-without-item', m[1], m[2]), kind: name ? 'choice' : 'orphan' });
  }
  let next = 0;
  await Promise.all(Array.from({ length: 12 }, async () => {
    while (next < jobs.length) {
      const j = jobs[next++];
      try {
        const base = j.target.slice(0, -extname(j.target).length);
        if (['.webp', '.jpg', '.png', '.svg', '.gif', '.avif'].some((x) => existsSync(base + x))) continue;
        await mkdir(dirname(j.target), { recursive: true });
        await download(j.o.key, j.target);
        if ((await stat(j.target)).size !== j.o.size) throw new Error('size mismatch');
        const t = await fixType(j.target);
        if (!t.ok) { extras.not_pictures++; continue; }
        if (j.kind === 'profile') extras.profile = relative(LIB, t.target);
        else if (j.kind === 'choice') extras.choices++;
        else extras.choices_no_item++;
      } catch (e) { extras.failed.push({ key: j.o.key, error: e.message }); }
    }
  }));
}

const report = {
  at: new Date().toISOString(), library: LIB, applied: APPLY,
  folder: { item_files: byId.size, trash_files: trashIds.size, canvases: canvasIds.size, image_lines: imageLines, image_lines_with_file: withFile, parse_errors: parseErrors },
  missing_pictures: { count: missing.length, in_r2: missing.filter((m) => m.in_r2).length, list: missing },
  r2: { objects: r2List.length, bytes: r2List.reduce((a, o) => a + o.size, 0), not_in_folder: groups },
  d1: { tables, live_items: live.length, no_file: noFile, pictures_not_listed: { count: notListed.length, list: notListed }, projects_live: liveProjects.length, projects_missing: projectsMissing, settings_keys: settingsKeys },
  filled: applied.length, filled_list: applied, cant_fill: cantFill, extras,
};
await writeFile(join(OUT, `pictures-check-${APPLY ? 'applied' : 'report'}.json`), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify({
  item_files: byId.size, image_lines: imageLines, with_file: withFile, missing: missing.length, missing_in_r2: report.missing_pictures.in_r2,
  d1_live: live.length, d1_no_file: noFile.length, d1_pictures_not_listed: notListed.length, projects_live: liveProjects.length,
  projects_missing: projectsMissing.length, r2_objects: r2List.length, r2_not_in_folder: Object.fromEntries(Object.entries(groups).map(([k, g]) => [k, `${g.count} (${(g.bytes / 1e6).toFixed(1)} MB)`])), tables, settings_keys: settingsKeys, parse_errors: parseErrors.length, filled: applied.length, cant_fill: cantFill.length, extras: { ...extras, failed: extras.failed.length },
}, null, 2));
