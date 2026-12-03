/**
 * TextEncoder / TextDecoder for a bare JavaScript engine (JavaScriptCore in the Apple
 * apps has neither). Added only when missing. Its own module so it runs before
 * whatwg-url, which makes an encoder as it loads.
 */
const g = globalThis;

if (typeof g.TextEncoder !== 'function') {
  g.TextEncoder = class TextEncoder {
    get encoding() { return 'utf-8'; }
    encode(input = '') {
      const s = String(input);
      const out = [];
      for (let i = 0; i < s.length; i++) {
        let c = s.charCodeAt(i);
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) {
          const d = s.charCodeAt(i + 1);
          if (d >= 0xdc00 && d <= 0xdfff) { c = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00); i++; } else c = 0xfffd;
        } else if (c >= 0xd800 && c <= 0xdfff) c = 0xfffd;
        if (c < 0x80) out.push(c);
        else if (c < 0x800) out.push(0xc0 | (c >> 6), 0x80 | (c & 63));
        else if (c < 0x10000) out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
        else out.push(0xf0 | (c >> 18), 0x80 | ((c >> 12) & 63), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
      }
      return new Uint8Array(out);
    }
  };
}

if (typeof g.TextDecoder !== 'function') {
  g.TextDecoder = class TextDecoder {
    constructor(label = 'utf-8', { fatal = false, ignoreBOM = false } = {}) {
      const l = String(label).toLowerCase();
      this.encoding = l === 'latin1' || l === 'iso-8859-1' ? 'windows-1252' : 'utf-8';
      this.fatal = fatal;
      this.ignoreBOM = ignoreBOM;
    }
    decode(input) {
      if (input == null) return '';
      const b = input instanceof Uint8Array ? input : new Uint8Array(input.buffer ?? input, input.byteOffset ?? 0, input.byteLength);
      if (this.encoding !== 'utf-8') {
        let s = '';
        for (let i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
        return s;
      }
      let s = '';
      let i = 0;
      if (!this.ignoreBOM && b[0] === 0xef && b[1] === 0xbb && b[2] === 0xbf) i = 3;
      const bad = () => { if (this.fatal) throw new TypeError('The encoded data was not valid utf-8'); return 0xfffd; };
      // WHATWG UTF-8 decoder: one U+FFFD per maximal bad subpart.
      while (i < b.length) {
        const a = b[i];
        let cp;
        if (a < 0x80) { cp = a; i += 1; } else {
          let need = 0, lo = 0x80, hi = 0xbf, v = 0;
          if (a >= 0xc2 && a <= 0xdf) { need = 1; v = a & 0x1f; }
          else if (a >= 0xe0 && a <= 0xef) { need = 2; v = a & 0xf; if (a === 0xe0) lo = 0xa0; if (a === 0xed) hi = 0x9f; }
          else if (a >= 0xf0 && a <= 0xf4) { need = 3; v = a & 0x7; if (a === 0xf0) lo = 0x90; if (a === 0xf4) hi = 0x8f; }
          else { cp = bad(); i += 1; }
          if (need) {
            let j = 1;
            for (; j <= need; j++) {
              const x = b[i + j];
              if (x === undefined || x < lo || x > hi) break;
              v = (v << 6) | (x & 0x3f);
              lo = 0x80; hi = 0xbf;
            }
            if (j > need) { cp = v; i += need + 1; } else { cp = bad(); i += j; }
          }
        }
        s += cp > 0xffff ? String.fromCharCode(0xd800 + ((cp - 0x10000) >> 10), 0xdc00 + ((cp - 0x10000) & 0x3ff)) : String.fromCharCode(cp);
      }
      return s;
    }
  };
}
