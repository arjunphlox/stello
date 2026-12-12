// How Senapso pushes back under the fingers: one stretch rule shared by every gesture.
// Apple twin: apple/Senapso/Senapso/Views/Feel.swift (which also taps haptics; Safari can't).
(function () {
  // How far something shows when pulled `over` px past its limit, inside a space `span`
  // px across (iOS's scroll-view curve): about half the pull at first, never reaching span.
  function rubber(over, span) {
    if (!over || !(span > 0)) return 0;
    const a = Math.abs(over), shown = (1 - 1 / (a * 0.55 / span + 1)) * span;
    return over < 0 ? -shown : shown;
  }
  // A value kept between lo and hi, stretching past either end instead of stopping.
  const clamp = (v, lo, hi, span) => v < lo ? lo + rubber(v - lo, span) : v > hi ? hi + rubber(v - hi, span) : v;
  // Zoom stretches in steps of scale (log), so it feels the same at both ends.
  const scale = (s, lo, hi) => s < lo ? lo * Math.exp(rubber(Math.log(s / lo), .5)) : s > hi ? hi * Math.exp(rubber(Math.log(s / hi), .5)) : s;
  window.SenapsoFeel = { rubber, clamp, scale, springMs: 380 };
})();
