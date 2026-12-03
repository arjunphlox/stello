/* Stello — runs in <head> before first paint (was inline in index.html; moved to a file
 * so the Chrome extension, which refuses inline scripts, runs the same page). */
    /* Paint the stored theme before first paint. Mirrors ThemeManager in app.js:
       "system" follows the OS; each mode has its own accent set. */
    (function(){try{var t=JSON.parse(localStorage.getItem('stello.theme'))||{};var m=t.mode==='light'||t.mode==='dark'?t.mode:(t.mode==='system'&&window.matchMedia&&!matchMedia('(prefers-color-scheme: dark)').matches?'light':'dark');var s={dark:['amber','lime','yellow','grass','cyan','orange'],light:['iris','violet','plum','indigo','teal','bronze']}[m];var a=s.indexOf(t.accent)>=0?t.accent:s[0];document.documentElement.setAttribute('data-theme',m);document.documentElement.setAttribute('data-accent',a);}catch(e){}try{if(!/[?&]grid=old\b/.test(location.search)&&localStorage.getItem('stello.oldGrid')!=='1')document.documentElement.classList.add('view-calendar');}catch(e){}})();
    /* GSAP-fallback gate: when arriving from login on a browser that doesn't
       support cross-document view transitions, paint the header in its hero
       footprint before first paint so runLoginArrivalFallback() in app.js
       can tween it back to compact. Runs synchronously in <head> to avoid
       a FOUC flash of the compact sticky state. */
    (function(){try{
      if (!new URLSearchParams(location.search).has('welcome')) return;
      var supportsCrossDocVT = window.CSS && CSS.supports && CSS.supports('(view-transition-name: none)') && ('onpagereveal' in window);
      if (!supportsCrossDocVT) document.documentElement.classList.add('arriving-from-login');
    }catch(e){}})();
