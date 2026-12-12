/**
 * Senapso — folders in Safari, through the Senapso Safari extension (folder plan step 5, Dec 3 2026).
 *
 * Safari can't open a folder itself (WebKit opposes the folder-picking API), so the Senapso
 * Safari extension does it: its page script (content.js) passes requests to the extension,
 * which reads and writes the folders added in the Senapso app on this Mac, iPad or iPhone.
 *
 * This file makes each of those folders look like a browser folder handle (File System
 * Access), so folders.js reads and writes them exactly as it does in Chrome:
 * entries(), getDirectoryHandle(), getFileHandle(), getFile(), createWritable(),
 * removeEntry() and move().
 *   - The whole folder is listed in one request (path, size, time of every file); media/
 *     and projects/ are listed only when something opens them.
 *   - Text files are read only when asked, many per request (or just their start).
 *   - Pictures and other files come whole, as a real File.
 *   - A file iCloud hasn't downloaded to this device is never waited on: reading it fails
 *     with `senapsoNotDownloaded`, and the extension asks iCloud for it meanwhile.
 *
 * Browser only: `window.SenapsoFolderBridge` = { present, wait(ms), folders(), handle(id, name) }.
 * `present` is false when the extension isn't installed or isn't allowed on this site (yet).
 */
(function () {
  'use strict';
  if (typeof window === 'undefined') return;

  // The extension's page script marks the page (0.2 and up answer folder listing, batch reads
  // and writes). On iPhone and iPad, Safari can add the script after this file has run (seen
  // on a reload, Dec 3 2026), so the mark is read each time and `wait` gives it a moment.
  const isPresent = () => {
    const tag = document.documentElement.dataset.senapsoExtension;
    return !!tag && parseFloat(tag) >= 0.2;
  };
  function wait(ms) {
    if (isPresent()) return Promise.resolve(true);
    return new Promise((resolve) => {
      const obs = new MutationObserver(() => { if (isPresent()) done(true); });
      const timer = setTimeout(() => done(isPresent()), ms);
      function done(v) { obs.disconnect(); clearTimeout(timer); resolve(v); }
      obs.observe(document.documentElement, { attributes: true, attributeFilter: ['data-senapso-extension'] });
    });
  }

  // ---------------------------------------------------------- messages to the extension

  const prefix = `sfb-${Math.random().toString(36).slice(2)}-`;
  let seq = 0;
  const waiting = new Map();
  window.addEventListener('message', (e) => {
    if (e.source !== window || !e.data || e.data.senapsoFolderReply == null) return;
    const done = waiting.get(e.data.senapsoFolderReply);
    if (!done) return;
    waiting.delete(e.data.senapsoFolderReply);
    const { senapsoFolderReply, ...reply } = e.data;
    done(reply);
  });

  /** One request to the extension; resolves with its answer (which may carry `error`). */
  function ask(request, ms = 60000) {
    return new Promise((resolve) => {
      const id = prefix + ++seq;
      const timer = setTimeout(() => {
        if (waiting.delete(id)) resolve({ error: 'The Senapso Safari extension didn’t answer' });
      }, ms);
      waiting.set(id, (reply) => { clearTimeout(timer); resolve(reply || {}); });
      window.postMessage({ senapsoFolderRequest: id, route: 'auto', ...request }, location.origin);
    });
  }

  const fail = (name, message, extra) => Object.assign(new DOMException(message, name), extra || {});

  // ---------------------------------------------------------- file kinds

  const TEXT = /\.(md|markdown|txt|csv|tsv|html?|webloc|url|json|canvas|ya?ml)$/i;
  const TYPES = {
    jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp', gif: 'image/gif',
    heic: 'image/heic', avif: 'image/avif', svg: 'image/svg+xml', pdf: 'application/pdf',
    mp4: 'video/mp4', mov: 'video/quicktime', m4v: 'video/x-m4v',
    md: 'text/markdown', markdown: 'text/markdown', txt: 'text/plain', csv: 'text/csv', html: 'text/html',
    htm: 'text/html', json: 'application/json',
  };
  const typeOf = (name) => TYPES[(/\.([^.]+)$/.exec(name) || [])[1]?.toLowerCase()] || '';

  function bytesFromBase64(b64) {
    const bin = atob(b64 || '');
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  async function base64FromBlob(blob) {
    const buf = new Uint8Array(await blob.arrayBuffer());
    let s = '';
    for (let i = 0; i < buf.length; i += 0x8000) s += String.fromCharCode.apply(null, buf.subarray(i, i + 0x8000));
    return btoa(s);
  }

  // ---------------------------------------------------------- one folder

  const SKIP = ['media', 'projects', 'node_modules'];
  const READ_BATCH = 100;

  class Folder {
    constructor(id, name) {
      this.id = id;
      this.name = name;
      this.top = null;        // the folder's tree once listed
      this.listedAt = 0;
      this.listing = null;
      this.queue = new Map(); // "max|path" → [{ resolve, reject }]
      this.flushing = null;
    }

    node(path, parent) {
      const name = path ? path.slice(path.lastIndexOf('/') + 1) : this.name;
      return { name, path, parent, dirs: new Map(), files: new Map(), listed: false };
    }

    /** Lists the whole folder (or one sub-folder) from the extension. */
    async list(dirNode) {
      const dir = dirNode ? dirNode.path : '';
      const r = await ask({ cmd: 'tree', folder: this.id, dir, skip: dir ? [] : SKIP });
      if (r.error) {
        if (r.missing && dirNode && dirNode.parent) { dirNode.parent.dirs.delete(dirNode.name); return dirNode; }
        throw fail(r.missing ? 'NotFoundError' : 'NotReadableError', r.error);
      }
      const base = dirNode || this.node('', null);
      base.dirs = new Map();
      base.files = new Map();
      base.listed = true;
      const at = (path) => {
        // The node for a folder-relative path under `base`, made on the way.
        let n = base;
        const rest = dir ? path.slice(dir.length + 1) : path;
        if (!rest) return n;
        let sofar = dir;
        for (const seg of rest.split('/')) {
          sofar = sofar ? `${sofar}/${seg}` : seg;
          let next = n.dirs.get(seg);
          if (!next) { next = this.node(sofar, n); next.listed = true; n.dirs.set(seg, next); }
          n = next;
        }
        return n;
      };
      for (const d of r.dirs || []) {
        const n = at(d);
        // Folders listed on their own when opened: media/, projects/, and .trash day folders.
        if ((!dir && SKIP.includes(d)) || (/^\.trash\/[^/]+$/.test(d))) n.listed = false;
      }
      for (const [path, size, mtime, nd] of r.files || []) {
        const i = path.lastIndexOf('/');
        const parent = at(i < 0 ? '' : path.slice(0, i));
        parent.files.set(path.slice(i + 1), { size: Math.max(0, size), mtime: mtime || 0, nd: !!nd });
      }
      if (!dirNode) { this.top = base; this.listedAt = Date.now(); }
      return base;
    }

    /** The folder's tree, listed again when older than `fresh` ms. */
    async root(fresh) {
      if (this.top && (fresh == null || Date.now() - this.listedAt < fresh)) return this.top;
      if (!this.listing) this.listing = this.list(null).finally(() => { this.listing = null; });
      return this.listing;
    }

    async ready(node) {
      if (!node.path && !this.top) return this.root();
      if (!node.listed) await this.list(node);
      return node;
    }

    /** Text of a file (or its first `max` bytes); many asks are sent together. */
    readText(path, max) {
      return new Promise((resolve, reject) => {
        const key = `${max || 0}|${path}`;
        const list = this.queue.get(key);
        if (list) list.push({ resolve, reject }); else this.queue.set(key, [{ resolve, reject }]);
        if (!this.flushing) this.flushing = setTimeout(() => this.flush(), 0);
      });
    }

    async flush() {
      this.flushing = null;
      const all = [...this.queue.entries()];
      this.queue.clear();
      const byMax = new Map();
      for (const [key, waiters] of all) {
        const i = key.indexOf('|');
        const max = Number(key.slice(0, i)) || 0;
        if (!byMax.has(max)) byMax.set(max, []);
        byMax.get(max).push({ path: key.slice(i + 1), waiters });
      }
      const calls = [];
      for (const [max, list] of byMax) {
        for (let i = 0; i < list.length; i += READ_BATCH) calls.push({ max, list: list.slice(i, i + READ_BATCH) });
      }
      // Two requests at a time keep the extension busy without piling up.
      let next = 0;
      const run = async () => {
        while (next < calls.length) {
          const { max, list } = calls[next++];
          const req = { cmd: 'readMany', folder: this.id, paths: list.map((x) => x.path) };
          if (max) req.max = max;
          const r = await ask(req);
          for (const { path, waiters } of list) {
            const f = r.files && r.files[path];
            let err = null;
            if (!f) err = fail('NotReadableError', r.error || 'No answer for this file');
            else if (f.notDownloaded) err = fail('NotReadableError', 'Not downloaded to this device yet', { senapsoNotDownloaded: true });
            else if (f.missing) err = fail('NotFoundError', 'File not found');
            else if (f.error) err = fail('NotReadableError', f.error);
            for (const w of waiters) err ? w.reject(err) : w.resolve(f.text);
          }
        }
      };
      await Promise.all([run(), run()]);
    }
  }

  // ---------------------------------------------------------- handles

  const pathIn = (node, name) => (node.path ? `${node.path}/${name}` : name);

  /** A text file read only when asked: what getFile() gives for Markdown, text and links. */
  class LazyFile {
    constructor(folder, path, name, entry) {
      this._folder = folder;
      this._path = path;
      this.name = name;
      this.size = entry.size;
      this.lastModified = entry.mtime;
      this.type = typeOf(name);
    }
    text() { return this._folder.readText(this._path); }
    async arrayBuffer() { return new TextEncoder().encode(await this.text()).buffer; }
    slice(start = 0, end) {
      const file = this;
      const sliced = async () => {
        if (!start && end != null) {
          // Only the start: the extension reads just those bytes.
          const t = await file._folder.readText(file._path, end);
          return new TextEncoder().encode(t).slice(0, end);
        }
        return new TextEncoder().encode(await file.text()).slice(start, end);
      };
      return {
        size: Math.max(0, Math.min(end == null ? file.size : end, file.size) - start),
        type: file.type,
        text: async () => new TextDecoder().decode(await sliced()),
        arrayBuffer: async () => (await sliced()).buffer,
      };
    }
  }

  class FileHandle {
    constructor(folder, dir, name) {
      this.kind = 'file';
      this.name = name;
      this._folder = folder;
      this._dir = dir;
      this.senapsoExtension = true;
    }
    get _path() { return pathIn(this._dir, this.name); }
    _entry() {
      const e = this._dir.files.get(this.name);
      if (!e) throw fail('NotFoundError', 'File not found');
      return e;
    }
    /** Size and date from the listing, without reading the file (PDFs and videos). */
    stat() {
      const entry = this._entry();
      return { size: entry.size, lastModified: entry.mtime };
    }
    async getFile() {
      const entry = this._entry();
      if (TEXT.test(this.name)) return new LazyFile(this._folder, this._path, this.name, entry);
      const r = await ask({ cmd: 'image', folder: this._folder.id, path: this._path });
      if (r.error) throw fail('NotReadableError', r.error);
      return new File([bytesFromBase64(r.base64)], this.name, { type: r.type && r.type !== 'application/octet-stream' ? r.type : typeOf(this.name), lastModified: entry.mtime });
    }
    async createWritable() {
      const handle = this;
      const parts = [];
      return {
        async write(data) {
          if (data && typeof data === 'object' && !(data instanceof Blob) && !ArrayBuffer.isView(data) && !(data instanceof ArrayBuffer) && 'type' in data) {
            if (data.type !== 'write') throw fail('NotSupportedError', 'Only plain writes are supported');
            data = data.data;
          }
          parts.push(data);
        },
        async close() {
          const allText = parts.every((p) => typeof p === 'string');
          const req = { cmd: 'write', folder: handle._folder.id, path: handle._path };
          if (allText) req.text = parts.join('');
          else req.base64 = await base64FromBlob(new Blob(parts));
          const r = await ask(req);
          if (r.error) throw fail(r.denied ? 'NotAllowedError' : 'NoModificationAllowedError', r.error);
          handle._dir.files.set(handle.name, { size: r.size || 0, mtime: r.mtime || Date.now(), nd: false });
        },
        async abort() { parts.length = 0; },
      };
    }
    async move(dest, name) {
      if (typeof dest === 'string') { name = dest; dest = null; }
      const toDir = dest ? dest._node : this._dir;
      const to = pathIn(toDir, name || this.name);
      const r = await ask({ cmd: 'move', folder: this._folder.id, path: this._path, to });
      if (r.error) throw fail(r.missing ? 'NotFoundError' : 'NoModificationAllowedError', r.error);
      const entry = this._dir.files.get(this.name);
      this._dir.files.delete(this.name);
      if (entry && toDir.listed) toDir.files.set(name || this.name, entry);
      this._dir = toDir;
      this.name = name || this.name;
    }
    async isSameEntry(other) { return !!other && other._folder === this._folder && other._path === this._path; }
    async queryPermission() { return 'granted'; }
    async requestPermission() { return 'granted'; }
  }

  class DirHandle {
    constructor(folder, node) {
      this.kind = 'directory';
      this._folder = folder;
      this._node = node;
      this.name = node ? node.name : folder.name;
      this.senapsoExtension = true;
      // folders.js reads more files per round in an extension folder.
      this.batchSize = 200;
    }
    async _ready() {
      if (!this._node) this._node = await this._folder.root();
      return this._folder.ready(this._node);
    }
    async *entries() {
      // The top of the folder is listed again on each walk, so changes show up.
      if (!this._node || !this._node.path) this._node = await this._folder.root(1500);
      const node = await this._ready();
      const dirs = [...node.dirs.values()];
      const files = [...node.files.keys()];
      for (const d of dirs) yield [d.name, new DirHandle(this._folder, d)];
      for (const f of files) yield [f, new FileHandle(this._folder, node, f)];
    }
    async *values() { for await (const [, h] of this.entries()) yield h; }
    async *keys() { for await (const [n] of this.entries()) yield n; }
    [Symbol.asyncIterator]() { return this.entries(); }
    async getDirectoryHandle(name, opts) {
      const node = await this._ready();
      let d = node.dirs.get(name);
      if (!d) {
        if (node.files.has(name)) throw fail('TypeMismatchError', 'That is a file');
        if (!(opts && opts.create)) throw fail('NotFoundError', 'Folder not found');
        const path = pathIn(node, name);
        const r = await ask({ cmd: 'mkdir', folder: this._folder.id, path });
        if (r.error) throw fail(r.denied ? 'NotAllowedError' : 'NoModificationAllowedError', r.error);
        d = this._folder.node(path, node);
        d.listed = true;
        node.dirs.set(name, d);
      }
      return new DirHandle(this._folder, d);
    }
    async getFileHandle(name, opts) {
      const node = await this._ready();
      if (!node.files.has(name)) {
        if (node.dirs.has(name)) throw fail('TypeMismatchError', 'That is a folder');
        if (!(opts && opts.create)) throw fail('NotFoundError', 'File not found');
        // Made for real on the first write (createWritable → close).
        node.files.set(name, { size: 0, mtime: Date.now(), nd: false });
      }
      return new FileHandle(this._folder, node, name);
    }
    async removeEntry(name, opts) {
      const node = await this._ready();
      const r = await ask({ cmd: 'remove', folder: this._folder.id, path: pathIn(node, name), recursive: !!(opts && opts.recursive) });
      if (r.error && !r.missing) throw fail(r.denied ? 'NotAllowedError' : 'InvalidModificationError', r.error);
      node.files.delete(name);
      node.dirs.delete(name);
      if (r.missing) throw fail('NotFoundError', 'Not found');
    }
    async isSameEntry(other) {
      return !!other && other._folder === this._folder && (other._node ? other._node.path : '') === (this._node ? this._node.path : '');
    }
    async resolve() { return null; }
    async queryPermission() { return 'granted'; }
    async requestPermission() { return 'granted'; }
  }

  // ---------------------------------------------------------- public

  const open = new Map();

  /** The folders added in the Senapso app: [{ id, name }] in the app's order, or { error }. */
  async function folders() {
    // The extension's background part may still be starting (iPhone, iPad): ask up to 3 times.
    let r = {};
    for (let i = 0; i < 3; i++) {
      r = await ask({ cmd: 'folders' }, 15000);
      if (!r.error) break;
      await new Promise((ok) => setTimeout(ok, 600));
    }
    if (r.error) return { error: r.error };
    return (r.folders || []).map((f) => ({ id: String(f.id).toLowerCase(), appId: f.id, name: f.name }));
  }

  /** A folder handle for one of them (the same one each time). */
  function handle(id, name, appId) {
    const key = String(id).toLowerCase();
    if (!open.has(key)) open.set(key, new DirHandle(new Folder(appId || id, name), null));
    return open.get(key);
  }

  window.SenapsoFolderBridge = { get present() { return isPresent(); }, wait, folders, handle, ask };
})();
