/**
 * The few web globals the readers use that a bare JavaScript engine lacks (Apple's
 * JavaScriptCore in the apps and their extensions has no URL, TextEncoder or
 * TextDecoder). Each one is added only when missing, so browsers, Node and the Worker
 * keep their own. URL is the reference implementation (whatwg-url), so links parse
 * exactly as they do in Chrome, Safari and the Worker.
 */
import './text-polyfill.js';
import { URL as WhatwgURL, URLSearchParams as WhatwgURLSearchParams } from 'whatwg-url';

const g = globalThis;

if (typeof g.URL !== 'function') {
  g.URL = WhatwgURL;
  g.URLSearchParams = WhatwgURLSearchParams;
}

if (typeof g.structuredClone !== 'function') {
  const clone = (v) => {
    if (v === null || typeof v !== 'object') return v;
    if (v instanceof Date) return new Date(v.getTime());
    if (Array.isArray(v)) return v.map(clone);
    const out = {};
    for (const k of Object.keys(v)) out[k] = clone(v[k]);
    return out;
  };
  g.structuredClone = clone;
}
