/* === Stello — App Logic === */

(function () {
  'use strict';

  // --- Icons (Phosphor regular, 16x16) ---
  const ICONS = {
    'gear': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M128,80a48,48,0,1,0,48,48A48.05,48.05,0,0,0,128,80Zm0,80a32,32,0,1,1,32-32A32,32,0,0,1,128,160Zm88-29.84q.06-2.16,0-4.32l14.92-18.64a8,8,0,0,0,1.48-7.06,107.21,107.21,0,0,0-10.88-26.25,8,8,0,0,0-6-3.93l-23.72-2.64q-1.48-1.56-3-3L186,40.54a8,8,0,0,0-3.94-6,107.71,107.71,0,0,0-26.25-10.87,8,8,0,0,0-7.06,1.49L130.16,40Q128,40,125.84,40L107.2,25.11a8,8,0,0,0-7.06-1.48A107.6,107.6,0,0,0,73.89,34.51a8,8,0,0,0-3.93,6L67.32,64.27q-1.56,1.49-3,3L40.54,70a8,8,0,0,0-6,3.94,107.71,107.71,0,0,0-10.87,26.25,8,8,0,0,0,1.49,7.06L40,125.84Q40,128,40,130.16L25.11,148.8a8,8,0,0,0-1.48,7.06,107.21,107.21,0,0,0,10.88,26.25,8,8,0,0,0,6,3.93l23.72,2.64q1.49,1.56,3,3L70,215.46a8,8,0,0,0,3.94,6,107.71,107.71,0,0,0,26.25,10.87,8,8,0,0,0,7.06-1.49L125.84,216q2.16.06,4.32,0l18.64,14.92a8,8,0,0,0,7.06,1.48,107.21,107.21,0,0,0,26.25-10.88,8,8,0,0,0,3.93-6l2.64-23.72q1.56-1.48,3-3L215.46,186a8,8,0,0,0,6-3.94,107.71,107.71,0,0,0,10.87-26.25,8,8,0,0,0-1.49-7.06Zm-16.1-6.5a73.93,73.93,0,0,1,0,8.68,8,8,0,0,0,1.74,5.48l14.19,17.73a91.57,91.57,0,0,1-6.23,15L187,173.11a8,8,0,0,0-5.1,2.64,74.11,74.11,0,0,1-6.14,6.14,8,8,0,0,0-2.64,5.1l-2.51,22.58a91.32,91.32,0,0,1-15,6.23l-17.74-14.19a8,8,0,0,0-5-1.75h-.48a73.93,73.93,0,0,1-8.68,0,8,8,0,0,0-5.48,1.74L100.45,215.8a91.57,91.57,0,0,1-15-6.23L82.89,187a8,8,0,0,0-2.64-5.1,74.11,74.11,0,0,1-6.14-6.14,8,8,0,0,0-5.1-2.64L46.43,170.6a91.32,91.32,0,0,1-6.23-15l14.19-17.74a8,8,0,0,0,1.74-5.48,73.93,73.93,0,0,1,0-8.68,8,8,0,0,0-1.74-5.48L40.2,100.45a91.57,91.57,0,0,1,6.23-15L69,82.89a8,8,0,0,0,5.1-2.64,74.11,74.11,0,0,1,6.14-6.14A8,8,0,0,0,82.89,69L85.4,46.43a91.32,91.32,0,0,1,15-6.23l17.74,14.19a8,8,0,0,0,5.48,1.74,73.93,73.93,0,0,1,8.68,0,8,8,0,0,0,5.48-1.74L155.55,40.2a91.57,91.57,0,0,1,15,6.23L173.11,69a8,8,0,0,0,2.64,5.1,74.11,74.11,0,0,1,6.14,6.14,8,8,0,0,0,5.1,2.64l22.58,2.51a91.32,91.32,0,0,1,6.23,15l-14.19,17.74A8,8,0,0,0,199.87,123.66Z"/></svg>',
    'cloud-arrow-down': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"><path d="M80,128a80,80,0,1,1,80,80H72A56,56,0,1,1,85.92,97.74"/><path d="M144,112v56"/><path d="M120,144l24,24,24-24"/></svg>',
    'plus': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M224,128a8,8,0,0,1-8,8H136v80a8,8,0,0,1-16,0V136H40a8,8,0,0,1,0-16h80V40a8,8,0,0,1,16,0v80h80A8,8,0,0,1,224,128Z"/></svg>',
    // Filter: three lines getting shorter, the Apple apps' line.3.horizontal.decrease (parity pass, Nov 22 2026).
    'funnel': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round"><path d="M40 76h176M72 128h112M104 180h48"/></svg>',
    'caret-right': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M181.66,133.66l-80,80a8,8,0,0,1-11.32-11.32L164.69,128,90.34,53.66a8,8,0,0,1,11.32-11.32l80,80A8,8,0,0,1,181.66,133.66Z"/></svg>',
    'x': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M205.66,194.34a8,8,0,0,1-11.32,11.32L128,139.31,61.66,205.66a8,8,0,0,1-11.32-11.32L116.69,128,50.34,61.66A8,8,0,0,1,61.66,50.34L128,116.69l66.34-66.35a8,8,0,0,1,11.32,11.32L139.31,128Z"/></svg>',
    'frame-corners': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M200,80v32a8,8,0,0,1-16,0V88H160a8,8,0,0,1,0-16h32A8,8,0,0,1,200,80ZM96,168H72V144a8,8,0,0,0-16,0v32a8,8,0,0,0,8,8H96a8,8,0,0,0,0-16ZM232,56V200a16,16,0,0,1-16,16H40a16,16,0,0,1-16-16V56A16,16,0,0,1,40,40H216A16,16,0,0,1,232,56ZM216,200V56H40V200H216Z"/></svg>',
    'arrow-up-right': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M200,64V168a8,8,0,0,1-16,0V83.31L69.66,197.66a8,8,0,0,1-11.32-11.32L172.69,72H88a8,8,0,0,1,0-16H192A8,8,0,0,1,200,64Z"/></svg>',
    'magnifying-glass': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M229.66,218.34l-50.07-50.06a88.11,88.11,0,1,0-11.31,11.31l50.06,50.07a8,8,0,0,0,11.32-11.32ZM40,112a72,72,0,1,1,72,72A72.08,72.08,0,0,1,40,112Z"/></svg>',
    'caret-down': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M213.66,101.66l-80,80a8,8,0,0,1-11.32,0l-80-80A8,8,0,0,1,53.66,90.34L128,164.69l74.34-74.35a8,8,0,0,1,11.32,11.32Z"/></svg>',
    'caret-up': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M213.66,165.66a8,8,0,0,1-11.32,0L128,91.31,53.66,165.66a8,8,0,0,1-11.32-11.32l80-80a8,8,0,0,1,11.32,0l80,80A8,8,0,0,1,213.66,165.66Z"/></svg>',
    'shuffle': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M237.66,178.34a8,8,0,0,1,0,11.32l-24,24a8,8,0,0,1-11.32-11.32L212.69,192H200.94a72.12,72.12,0,0,1-58.59-30.15l-41.72-58.4A56.1,56.1,0,0,0,55.06,80H32a8,8,0,0,1,0-16H55.06a72.12,72.12,0,0,1,58.59,30.15l41.72,58.4A56.1,56.1,0,0,0,200.94,176h11.75l-10.35-10.34a8,8,0,0,1,11.32-11.32ZM143,107a8,8,0,0,0,11.16-1.86l1.2-1.67A56.1,56.1,0,0,1,200.94,80h11.75L202.34,90.34a8,8,0,0,0,11.32,11.32l24-24a8,8,0,0,0,0-11.32l-24-24a8,8,0,0,0-11.32,11.32L212.69,64H200.94a72.12,72.12,0,0,0-58.59,30.15l-1.2,1.67A8,8,0,0,0,143,107Zm-30,42a8,8,0,0,0-11.16,1.86l-1.2,1.67A56.1,56.1,0,0,1,55.06,176H32a8,8,0,0,0,0,16H55.06a72.12,72.12,0,0,0,58.59-30.15l1.2-1.67A8,8,0,0,0,113,149Z"/></svg>',
    'crosshair': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M232,120H215.63a88.13,88.13,0,0,0-79.63-79.63V24a8,8,0,0,0-16,0V40.37A88.13,88.13,0,0,0,40.37,120H24a8,8,0,0,0,0,16H40.37A88.13,88.13,0,0,0,120,215.63V232a8,8,0,0,0,16,0V215.63A88.13,88.13,0,0,0,215.63,136H232a8,8,0,0,0,0-16ZM128,200a72,72,0,1,1,72-72A72.08,72.08,0,0,1,128,200Zm0-112a40,40,0,1,0,40,40A40,40,0,0,0,128,88Zm0,64a24,24,0,1,1,24-24A24,24,0,0,1,128,152Z"/></svg>',
    'trash': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,48H176V40a24,24,0,0,0-24-24H104A24,24,0,0,0,80,40v8H40a8,8,0,0,0,0,16h8V208a16,16,0,0,0,16,16H192a16,16,0,0,0,16-16V64h8a8,8,0,0,0,0-16ZM96,40a8,8,0,0,1,8-8h48a8,8,0,0,1,8,8v8H96Zm96,168H64V64H192ZM112,104v64a8,8,0,0,1-16,0V104a8,8,0,0,1,16,0Zm48,0v64a8,8,0,0,1-16,0V104a8,8,0,0,1,16,0Z"/></svg>',
    'user-circle': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M128,24A104,104,0,1,0,232,128,104.11,104.11,0,0,0,128,24ZM74.08,197.5a64,64,0,0,1,107.84,0,87.83,87.83,0,0,1-107.84,0ZM96,120a32,32,0,1,1,32,32A32,32,0,0,1,96,120Zm97.76,66.41a79.66,79.66,0,0,0-36.06-28.75,48,48,0,1,0-59.4,0,79.66,79.66,0,0,0-36.06,28.75,88,88,0,1,1,131.52,0Z"/></svg>',
    'sparkle': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M128 20c6 50 28 74 80 80-52 6-74 28-80 80-6-52-28-74-80-80 52-6 74-30 80-80Z"/><path d="M204 156c3 22 12 31 32 34-20 3-29 12-32 34-3-22-12-31-32-34 20-3 29-12 32-34Z"/></svg>',
    'copy': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linejoin="round"><rect x="88" y="88" width="128" height="128" rx="12"/><path d="M168 88V52a12 12 0 0 0-12-12H52a12 12 0 0 0-12 12v104a12 12 0 0 0 12 12h36"/></svg>',
    'warning': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linejoin="round" stroke-linecap="round"><path d="M128 32 16 216h224Z"/><path d="M128 104v48"/><circle cx="128" cy="184" r="4" fill="currentColor"/></svg>',
    'share': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"><path d="M176 96h24a8 8 0 0 1 8 8v104a8 8 0 0 1-8 8H56a8 8 0 0 1-8-8V104a8 8 0 0 1 8-8h24"/><path d="M128 24v112M88 64l40-40 40 40"/></svg>',
    'link': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round"><path d="M136 72l14-14a44 44 0 0 1 62 62l-30 30a44 44 0 0 1-62 0"/><path d="M120 184l-14 14a44 44 0 0 1-62-62l30-30a44 44 0 0 1 62 0"/></svg>',
    'download': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"><circle cx="128" cy="128" r="96"/><path d="M128 80v88M92 132l36 36 36-36"/></svg>',
    'eye': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M247.31 124.76c-.35-.79-8.82-19.58-27.65-38.41C194.57 61.26 162.88 48 128 48S61.43 61.26 36.34 86.35C17.51 105.18 9 124 8.69 124.76a8 8 0 0 0 0 6.5c.35.79 8.82 19.57 27.65 38.4C61.43 194.74 93.12 208 128 208s66.57-13.26 91.66-38.34c18.83-18.83 27.3-37.61 27.65-38.4a8 8 0 0 0 0-6.5ZM128 168a40 40 0 1 1 40-40 40 40 0 0 1-40 40Z"/></svg>',
    'play': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M232.4 114.49 88.32 26.35a16 16 0 0 0-16.2-.3A15.86 15.86 0 0 0 64 39.87v176.26a15.94 15.94 0 0 0 16 15.87 16.12 16.12 0 0 0 8.32-2.35l144.08-88.14a15.68 15.68 0 0 0 0-27Z"/></svg>',
    'stack': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="18" stroke-linejoin="round"><rect x="72" y="72" width="144" height="144" rx="16"/><path d="M184 40H56a16 16 0 0 0-16 16v128"/></svg>',
    'calendar-blank': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M208,32H184V24a8,8,0,0,0-16,0v8H88V24a8,8,0,0,0-16,0v8H48A16,16,0,0,0,32,48V208a16,16,0,0,0,16,16H208a16,16,0,0,0,16-16V48A16,16,0,0,0,208,32ZM72,48v8a8,8,0,0,0,16,0V48h80v8a8,8,0,0,0,16,0V48h24V80H48V48ZM208,208H48V96H208V208Z"/></svg>',
    'squares-four': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M104,40H56A16,16,0,0,0,40,56v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,104,40Zm0,64H56V56h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,200,40Zm0,64H152V56h48v48Zm-96,32H56a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,104,136Zm0,64H56V152h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,200,136Zm0,64H152V152h48v48Z"/></svg>',
    'graph': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="none" stroke="currentColor" stroke-width="16" stroke-linecap="round"><circle cx="64" cy="76" r="28"/><circle cx="192" cy="100" r="28"/><circle cx="108" cy="192" r="28"/><path d="M92 81l72 14M170 118l-42 52M74 102l22 63"/></svg>',
    'check-circle': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M8.2 12.4l2.6 2.6 5-5.4"/></svg>',
    'tag': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 12.6V4.5a1 1 0 0 1 1-1h8.1a1 1 0 0 1 .7.3l7.4 7.4a1 1 0 0 1 0 1.4l-8.1 8.1a1 1 0 0 1-1.4 0l-7.4-7.4a1 1 0 0 1-.3-.7z"/><circle cx="8.2" cy="8.2" r="1.3" fill="currentColor" stroke="none"/></svg>',
    // Figma's mark, drawn as five stacked shapes (outline, to sit with the other icons).
    'figma': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"><path d="M12 2.8H9a3.1 3.1 0 0 0 0 6.2h3zM12 2.8h3a3.1 3.1 0 0 1 0 6.2h-3zM12 9H9a3.1 3.1 0 0 0 0 6.2h3zM12 15.2H9a3.1 3.1 0 1 0 3 3.1z"/><circle cx="15" cy="12.1" r="3.1"/></svg>',
    'dots-three': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M140,128a12,12,0,1,1-12-12A12,12,0,0,1,140,128ZM48,116a12,12,0,1,0,12,12A12,12,0,0,0,48,116Zm160,0a12,12,0,1,0,12,12A12,12,0,0,0,208,116Z"/></svg>',
  };
  function icon(name) { return ICONS[name] || ''; }

  // --- State ---
  let allItems = [];
  let itemsBySlug = {};      // slug -> item lookup
  let loadedFromDevice = 0;  // savedAt (ms) when the grid opened from the offline copy
  let libraryComplete = false; // every page arrived from the server this session
  let activeTags = [];      // tag names; a name matches in any category, as on the Mac (ItemFilter)
  let needsReviewOnly = false;
  let offlineOnly = false;   // filter: items whose images are kept on this device
  let searchQuery = '';
  let relatedIndex = {};     // slug -> Set of related slugs

  // --- Category colors (for pills) ---
  const CAT_CLASS = {
    format: 'tag-format',
    intent: 'tag-subject',
    domain: 'tag-domain',
    style: 'tag-style',
    subject: 'tag-subject',
    tool: 'tag-tool',
    location: 'tag-location',
    mood: 'tag-mood',
    color: 'tag-color',
  };

  // Warm earthy hues for placeholders

  // Color name → CSS color for tag swatches
  const COLOR_MAP = {
    // Reds / pinks
    red: '#c0392b', crimson: '#dc143c', burgundy: '#800020', maroon: '#800000',
    scarlet: '#ff2400', ruby: '#e0115f', cherry: '#de3163', rose: '#ff007f',
    blush: '#de5d83', coral: '#ff7f50', salmon: '#fa8072', pink: '#e8909c',
    magenta: '#c20078', fuchsia: '#c154c1', mauve: '#e0b0ff', dusty_rose: '#dcae96',
    'dusty-rose': '#dcae96', raspberry: '#e30b5c', wine: '#722f37', terracotta: '#e2725b',
    // Oranges
    orange: '#e67e22', tangerine: '#ff9966', peach: '#ffcba4', apricot: '#fbceb1',
    amber: '#ffbf00', rust: '#b7410e', copper: '#b87333', burnt_orange: '#cc5500',
    'burnt-orange': '#cc5500', sienna: '#a0522d',
    // Yellows
    yellow: '#f1c40f', gold: '#ffd700', golden: '#daa520', mustard: '#e1ad01',
    lemon: '#fff44f', cream: '#fffdd0', butter: '#ffff99', saffron: '#f4c430',
    honey: '#eb9605', wheat: '#f5deb3', sand: '#c2b280',
    // Greens
    green: '#27ae60', emerald: '#50c878', lime: '#32cd32', olive: '#808000',
    sage: '#bcb88a', mint: '#98ff98', teal: '#008080', forest: '#228b22',
    'forest-green': '#228b22', jade: '#00a86b', chartreuse: '#7fff00',
    moss: '#8a9a5b', avocado: '#568203', pistachio: '#93c572', seafoam: '#93e9be',
    // Blues
    blue: '#2980b9', navy: '#001f3f', cobalt: '#0047ab', royal: '#4169e1',
    'royal-blue': '#4169e1', sky: '#87ceeb', 'sky-blue': '#87ceeb',
    azure: '#007fff', cerulean: '#007ba7', turquoise: '#40e0d0', aqua: '#00ffff',
    indigo: '#4b0082', periwinkle: '#ccccff', slate: '#708090', 'slate-blue': '#6a5acd',
    steel: '#4682b4', 'steel-blue': '#4682b4', powder: '#b0e0e6', 'powder-blue': '#b0e0e6',
    // Purples
    purple: '#8e44ad', violet: '#7f00ff', lavender: '#b57edc', plum: '#8e4585',
    lilac: '#c8a2c8', amethyst: '#9966cc', orchid: '#da70d6', grape: '#6f2da8',
    eggplant: '#614051', mulberry: '#c54b8c',
    // Browns
    brown: '#795548', chocolate: '#7b3f00', coffee: '#6f4e37', mocha: '#967969',
    tan: '#d2b48c', taupe: '#483c32', caramel: '#ffd59a', cinnamon: '#d2691e',
    walnut: '#773f1a', chestnut: '#954535', espresso: '#3c1414', umber: '#635147',
    // Neutrals
    black: '#1a1a1a', charcoal: '#36454f', 'dark-gray': '#555555',
    gray: '#888888', grey: '#888888', silver: '#c0c0c0', 'light-gray': '#d3d3d3',
    white: '#f5f5f5', ivory: '#fffff0', bone: '#e3dac9', pearl: '#eae0c8',
    beige: '#f5f5dc', off_white: '#faf0e6', 'off-white': '#faf0e6',
  };

  // Returns the hex color of an item's highest-weighted `color` tag, or '#ffffff'.
  function dominantColor(item) {
    if (!item || !item.tags) return '#ffffff';
    const colorTags = item.tags.filter(t => t.category === 'color');
    if (!colorTags.length) return '#ffffff';
    const top = colorTags.reduce((a, b) => (b.weight > a.weight ? b : a));
    const key = top.tag;
    return COLOR_MAP[key] || COLOR_MAP[key.replace(/[-_\s]/g, '_')] || '#ffffff';
  }

  function hexToRgba(hex, a) {
    const clean = hex.replace('#', '');
    const r = parseInt(clean.slice(0, 2), 16);
    const g = parseInt(clean.slice(2, 4), 16);
    const b = parseInt(clean.slice(4, 6), 16);
    return `rgba(${r}, ${g}, ${b}, ${a})`;
  }

  // --- Theme Manager ---
  // Mirrors the Mac's Theme.swift: mode is System / Light / Dark (System follows
  // the OS), and each mode has its own six accents: bright ones in dark, muted
  // ones in light. One accent is stored; when it isn't in the current mode's
  // set, that mode's default shows (amber in dark, iris in light).
  const ThemeManager = {
    STORAGE_KEY: 'stello.theme',
    defaults: { mode: 'dark', accent: 'amber' },
    ACCENTS: {
      dark: ['amber', 'lime', 'yellow', 'grass', 'cyan', 'orange'],
      light: ['iris', 'violet', 'plum', 'indigo', 'teal', 'bronze'],
    },
    // Picker dots: step 9 of each accent (the same in both modes).
    SWATCH: {
      amber: '#ffc53d', lime: '#bdee63', yellow: '#ffe629', grass: '#46a758', cyan: '#00a2c7', orange: '#f76b15',
      iris: '#5b5bd6', violet: '#6e56cf', plum: '#ab4aba', indigo: '#3e63dd', teal: '#12a594', bronze: '#a18072',
    },
    _mql: window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null,

    load() {
      try {
        const raw = localStorage.getItem(this.STORAGE_KEY);
        return raw ? { ...this.defaults, ...JSON.parse(raw) } : { ...this.defaults };
      } catch { return { ...this.defaults }; }
    },

    // 'light' | 'dark' — what the page paints right now.
    resolvedMode(prefs = this.load()) {
      if (prefs.mode === 'light' || prefs.mode === 'dark') return prefs.mode;
      return this._mql && !this._mql.matches ? 'light' : 'dark';
    },

    resolvedAccent(prefs = this.load(), mode = this.resolvedMode(prefs)) {
      const set = this.ACCENTS[mode];
      return set.includes(prefs.accent) ? prefs.accent : set[0];
    },

    apply(prefs) {
      const mode = this.resolvedMode(prefs);
      document.documentElement.setAttribute('data-theme', mode);
      document.documentElement.setAttribute('data-accent', this.resolvedAccent(prefs, mode));
    },

    save(prefs) {
      try { localStorage.setItem(this.STORAGE_KEY, JSON.stringify(prefs)); } catch {}
    },

    setMode(mode) {
      const prefs = this.load();
      prefs.mode = mode;
      this.save(prefs);
      this.apply(prefs);
    },

    setAccent(accent) {
      const prefs = this.load();
      prefs.accent = accent;
      this.save(prefs);
      this.apply(prefs);
    },

    init() {
      this.apply(this.load());
      // System mode follows the OS live, like the Mac app.
      if (this._mql) {
        const onChange = () => {
          const prefs = this.load();
          if (prefs.mode !== 'system') return;
          this.apply(prefs);
          document.dispatchEvent(new CustomEvent('stello:themechange'));
        };
        if (this._mql.addEventListener) this._mql.addEventListener('change', onChange);
        else if (this._mql.addListener) this._mql.addListener(onChange);
      }
    }
  };

  // --- Auth-aware fetch wrapper ---
  function apiFetch(url, opts = {}) {
    if (window.Stello) return Stello.apiFetch(url, opts);
    return fetch(url, opts); // local dev fallback
  }

  // --- Login arrival fallback (GSAP) ---
  // When the inline <head> gate in index.html detects a browser without
  // cross-document view-transition support, it adds .arriving-from-login
  // to <html>. This helper measures the natural compact state, then tweens
  // the header's hero footprint back to compact — mimicking the native
  // @view-transition morph (see ::view-transition-* rules in style.css).
  function runLoginArrivalFallback() {
    const html = document.documentElement;
    if (!html.classList.contains('arriving-from-login')) return;

    const header = document.querySelector('.header');
    if (!header) { html.classList.remove('arriving-from-login'); return; }

    // Reduced motion — or GSAP failed to load: snap straight to the
    // compact state, skip the tween.
    const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reduced || typeof window.gsap === 'undefined') {
      html.classList.remove('arriving-from-login');
      return;
    }

    // Measure the natural compact state by briefly removing the hero class.
    // Same tick, no paint between — offsetHeight forces layout only.
    html.classList.remove('arriving-from-login');
    const naturalHeight = header.offsetHeight;
    const naturalPad = parseFloat(getComputedStyle(header).paddingTop) + 'px';
    html.classList.add('arriving-from-login');

    // Parallel tween matching ::view-transition-old/new durations in
    // style.css: header 275ms, root (body opacity) 225ms, same ease.
    const ease = 'cubic-bezier(0.2, 0, 0, 1)';
    const tl = window.gsap.timeline({
      onComplete: () => {
        window.gsap.set([header, document.body], { clearProps: 'all' });
        html.classList.remove('arriving-from-login');
      }
    });
    tl.to(header, { height: naturalHeight, padding: naturalPad, duration: 0.275, ease }, 0);
    tl.to(document.body, { opacity: 1, duration: 0.225, ease }, 0);
  }

  // --- DOM refs ---
  const $grid = document.getElementById('masonry-grid');
  const $search = document.getElementById('search-input');
  const $activeFilters = document.getElementById('active-filters');
  const $headerCount = document.getElementById('header-count');
  // Filter UI elements live inside the tool panel when open; looked up dynamically.
  const $drawer = () => document.getElementById('filter-tag-drawer');

  // --- Version ---
  const APP_VERSION = '2026.001';

  // --- Boot ---
  async function init() {
    ThemeManager.init();

    // One-shot "just logged in" flag from ?welcome=1. Drives the post-login
    // stagger reveal defined in style.css. Stripped from the URL so a reload
    // doesn't replay the animation.
    try {
      const params = new URLSearchParams(window.location.search);
      if (params.has('welcome')) {
        // If the inline <head> gate in index.html flagged this browser as
        // lacking cross-document view-transition support, drive the header
        // morph with GSAP instead. Runs before .just-logged-in so the hero
        // footprint is in place while the stagger timers tick.
        runLoginArrivalFallback();
        document.body.classList.add('just-logged-in');
        params.delete('welcome');
        const qs = params.toString();
        const clean = window.location.pathname + (qs ? '?' + qs : '') + window.location.hash;
        window.history.replaceState(null, '', clean);
        // Remove the flag after the longest animation finishes so it doesn't
        // linger on future grid re-renders.
        setTimeout(() => document.body.classList.remove('just-logged-in'), 900);
      }
    } catch (e) { /* ignore — animation is nice-to-have */ }

    // Auth guard — Stello client is required for multi-tenant data
    if (!window.Stello) {
      console.error('Stello auth module failed to load');
      return;
    }
    const session = await Stello.requireAuth();
    if (!session) return; // redirecting to login
    Stello.initAuthListener();

    // Load items from the Worker (/api/items), paging through results.
    // First-page-first: render with the newest 250 items immediately,
    // then stream older history in the background. Subsequent pages cover
    // older weeks that are collapsed by default, so their headers can be
    // appended without disturbing the already-rendered first weeks.
    const PAGE = 1000;
    // The grid shows after a small first page (the newest saves fill several
    // screens); the rest streams in behind it.
    const FIRST_PAGE = 250;

    // Returns null when the network or server fails (offline), so the
    // caller can fall back to the copy on this device.
    async function fetchItemsPage(from, limit = PAGE) {
      try {
        const body = await Stello.apiGet(`/api/items?offset=${from}&limit=${limit}`);
        if (!body) { console.error('Failed to load items'); return null; }
        return body.items || [];
      } catch {
        return null;
      }
    }

    const userId = Stello.getUserId();
    const Offline = window.StelloOffline || null;
    let firstPage = Stello.isSessionFromCache && Stello.isSessionFromCache() ? null : await fetchItemsPage(0, FIRST_PAGE);
    if (firstPage === null && Offline) {
      const saved = await Offline.loadLibrary(userId);
      if (saved) {
        allItems = saved.items.map(normalizeItem);
        loadedFromDevice = saved.savedAt;
      } else {
        allItems = [];
      }
    } else {
      allItems = (firstPage || []).map(normalizeItem);
    }
    sortItemsByAddedAt(allItems);
    itemsBySlug = {};
    allItems.forEach(item => { itemsBySlug[item.slug] = item; });

    // Stello shows only what's in the added folders: know which items they hold before the
    // first grid (the folder list and index are on this browser, so this is quick).
    if (window.StelloFolders && window.StelloFolders.supported) {
      try { await window.StelloFolders.load(); } catch (err) { console.warn('[folders] load failed', err); }
    }
    buildRelatedIndex();
    renderStats();
    injectHeaderIcons();
    bindEvents();
    startGridColsObserver();   // sizes the columns, then renders the grid
    PanelManager.init();
    // Folder sources: load the saved list + index, then keep the open panel's Folder rows current.
    if (window.StelloFolders && window.StelloFolders.supported) {
      let shownVersion = window.StelloFolders.heldVersion();
      let shownState = window.StelloFolders.state();
      document.addEventListener('stello:folderschange', () => {
        const slug = PanelManager.getOpenSlug();
        if (slug) PanelManager.refreshItem(slug);
        // A file added, moved away or renamed in a folder: the grid follows.
        const v = window.StelloFolders.heldVersion(), st = window.StelloFolders.state();
        if (v === shownVersion && st === shownState) return;
        shownVersion = v; shownState = st;
        buildRelatedIndex();
        renderStats();
        renderGrid({ stagger: false, keepScroll: true });
      });
    }
    CardMenu.init();
    GridSelect.init();
    DropManager.init();
    ProfileManager.init();
    OfflineUI.init();

    // The canvas view (canvas.js) reads the library through this small hook.
    window.StelloApp = {
      items: () => allItems.filter(inFolders),
      filtered: () => filteredCache,
      colorHex: (name) => COLOR_MAP[name] || COLOR_MAP[String(name).replace(/[-_\s]/g, '_')] || '#888888',
      item: (slug) => itemsBySlug[slug] || null,
      openItem: (slug) => PanelManager.open(slug),
      closeItem: () => PanelManager.close(),
      // The calendar's search bar (tag pills above it) and popovers (account, add)
      activeTags: () => activeTags.slice(),
      toggleTag: (tag) => { const i = activeTags.indexOf(tag); if (i >= 0) activeTags.splice(i, 1); else activeTags.push(tag); renderTagDrawer(); renderActiveFilters(); renderGrid(); },
      needsReview: () => needsReviewOnly,
      setNeedsReview: (on) => setNeedsReview(on),
      offlineOnly: () => offlineOnly,
      setOfflineOnly: (on) => setOfflineOnly(on),
      toolOpen: () => PanelManager.state.tool,
      closeTool: () => PanelManager.closeTool(),
      openSlug: () => PanelManager.getOpenSlug(),
      // A touch hold on a grid card (canvas.js): while selecting, the selection's menu.
      openCardMenu: (slug, x, y, more) => (!more && GridSelect.isOn() ? GridSelect.holdAt(slug, x, y) : CardMenu.openAt(slug, x, y, more)),
      closeCardMenu: () => CardMenu.close(),
      thumbHTML: canvasThumbHTML,
      glyphSVG: (item) => {
        const g = glyphTileFor(item);
        const isNote = (!item.kind || item.kind === 'link') && !item.source_url;
        const name = g ? g.icon : (isNote ? 'file-text' : (KIND_GLYPH[item.kind] || 'link'));
        return GLYPH_SVG[name] || GLYPH_SVG.link;
      },
      displayLink: (item) => window.StelloPanel.displayLink(item),
      visibleTags: (item) => (item.tags || []).filter(t => t.category !== 'color' && t.category !== 'intent' && t.weight >= 0.5),
      toast: (msg, action) => showToast(msg, action),
      kindLine: (item) => window.StelloPanel.kindLineFor(item),
      dominantColor,
      // The grid card's pill, review badge and post badges, for the calendar's screen layer.
      cardChromeHTML: (item) => { const c = cardChrome(item); return (item.has_image && item.image_path ? postBadgesHTML(item) : '') + c.reviewBadge + c.urlPill; },
      glyphTileHTML: (item) => {
        const g = glyphTileFor(item);
        const isNote = (!item.kind || item.kind === 'link') && !item.source_url;
        return glyphTileHTML(g ? g.icon : (isNote ? 'file-text' : (KIND_GLYPH[item.kind] || 'link')), 'none');
      },
      icon,
      esc: escHtml,
    };
    document.dispatchEvent(new CustomEvent('stello:ready'));

    // Library fully in memory from the server → refresh the device copy and
    // the offline images (idle, after first paint).
    const afterFullLoad = () => {
      libraryComplete = true;
      // Folder sources: write edits made elsewhere (or record the baseline the first time).
      if (window.StelloFolders && window.StelloFolders.supported) {
        window.StelloFolders.load().then(() => window.StelloFolders.syncLibrary(allItems))
          .catch(err => console.warn('[folders] library write failed', err));
        // Part 3: folders that turn their other files into items read them now.
        window.StelloFolders.setLibrary({
          items: () => allItems, push: pushNewItems, added: addFolderItems,
          update: applyFolderEdits, addFiles: addItemsFromFiles,
        });
      }
      if (!Offline) return;
      const run = () => {
        Offline.saveLibrary(userId, allItems).catch(err => console.warn('[offline] save failed', err));
        Offline.syncImages(allItems);
      };
      if (typeof requestIdleCallback === 'function') requestIdleCallback(run, { timeout: 5000 });
      else setTimeout(run, 2000);
    };

    if (loadedFromDevice) {
      // Offline launch: no server work. Offline images still line up with the
      // device copy (and drop items that aged out of the 4-week window).
      if (Offline) Offline.syncImages(allItems);
      return;
    }

    // Background-stream remaining pages. Only runs if the first page hit the
    // limit — small libraries are done in a single round trip.
    if (firstPage && firstPage.length === FIRST_PAGE) {
      (async () => {
        let complete = true;
        for (let from = FIRST_PAGE; ; from += PAGE) {
          const page = await fetchItemsPage(from);
          if (page === null) { complete = false; break; }
          if (page.length === 0) break;
          const normalized = page.map(normalizeItem);
          allItems = allItems.concat(normalized);
          normalized.forEach(item => { itemsBySlug[item.slug] = item; });
          if (page.length < PAGE) break;
        }
        sortItemsByAddedAt(allItems);
        buildRelatedIndex();
        renderStats();
        appendOlderWeeks();
        // Re-run dimensions backfill now that older pages are in memory.
        // Use setTimeout rather than requestIdleCallback because the
        // initial backfill keeps the main thread fairly busy (image
        // probes + dimension writes), so an idle callback can be starved.
        // backfillImageDimensions is idempotent and self-locking so
        // overlapping calls coalesce safely.
        setTimeout(() => backfillImageDimensions(), 500);
        // A page failed mid-way: keep the older device copy rather than save a partial one.
        if (complete) afterFullLoad();
      })();
    } else if (firstPage) {
      afterFullLoad();
    }

    // Kick off silent backfill for items that predate the entity-decode
    // and rule-enrichment fixes. Runs in the background, two concurrent
    // requests at a time, so it doesn't compete with the initial render.
    if (typeof requestIdleCallback === 'function') {
      requestIdleCallback(() => backfillEnrichment(), { timeout: 4000 });
    } else {
      setTimeout(() => backfillEnrichment(), 2500);
    }

    // Backfill image dimensions for legacy items (captured before sharp
    // started storing width/height). Sniffs naturalWidth/naturalHeight
    // from the loaded image and persists via the user's session — the
    // RLS policy `Users can update own items` covers this. After enough
    // sessions every card has explicit width/height, eliminating the
    // column-count reflow that caused thumbnails to fragment across
    // columns.
    if (typeof requestIdleCallback === 'function') {
      requestIdleCallback(() => backfillImageDimensions(), { timeout: 8000 });
    } else {
      setTimeout(() => backfillImageDimensions(), 6000);
    }
  }

  // --- Silent re-enrichment drip for pre-fix items ---
  // Flags an item as needing reprocessing if it's stuck in text_done / pending
  // or if its stored title/summary still contain HTML-entity artifacts from
  // before the decode fix landed.
  function itemNeedsBackfill(item) {
    const status = item.enrichment_status;
    if (status === 'error') return false;            // give up
    // vision_done = image+vision finished; candidates_done = terminal for
    // imageless pages (nothing left to fetch). Anything earlier still has work.
    if (status && status !== 'vision_done' && status !== 'candidates_done') return true;
    const text = (item.title || '') + ' ' + (item.summary || '');
    if (/&#\d|&#x|&amp;|&quot;|&lt;|&gt;/i.test(text)) return true;
    // Vision-done items with no image → nothing to do
    return false;
  }

  async function backfillEnrichment() {
    const queue = allItems.filter(itemNeedsBackfill);
    if (queue.length === 0) return;

    console.log(`[stello] backfill: re-enriching ${queue.length} items`);

    const CONCURRENCY = 2;
    let next = 0;
    let processed = 0;

    async function worker() {
      while (!worker.stop) {
        const slot = next++;
        if (slot >= queue.length) return;
        const item = queue[slot];
        try {
          const res = await apiFetch('/api/reprocess', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ slug: item.slug }),
          });
          if (!res.ok) continue;

          // Refetch the updated row so the UI shows the new tags/image
          // without another round trip.
          const data = (await Stello.apiGet(`/api/item?slug=${encodeURIComponent(item.slug)}`))?.item;
          if (!data) continue;

          const refreshed = normalizeItem(data);
          const idx = allItems.findIndex(i => i.slug === item.slug);
          if (idx >= 0) allItems[idx] = refreshed;
          itemsBySlug[item.slug] = refreshed;
          folderWrite(refreshed);

          const cardEl = $grid.querySelector(`.card[data-slug="${item.slug}"]:not(.card-question)`);
          if (cardEl && cardEl.dataset.renderSig !== cardRenderSig(refreshed)) {
            cardEl.outerHTML = renderCard(refreshed, 0);
          }
          PanelManager.refreshItem(item.slug);   // diff-aware; safe to call every pass

          // If reprocess downloaded an image, kick off vision enrichment
          // too. Fire-and-forget; pollForEnrichment handles the UI update.
          if (refreshed.enrichment_status === 'text_done' && refreshed.has_image) {
            apiFetch('/api/enrich', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ slug: item.slug }),
            }).catch(() => {});
            pollForEnrichment(item.slug, { maxAttempts: 12, interval: 4000 });
          }
        } catch { /* move on to the next slot */ }
        processed++;
      }
    }

    const workers = [];
    for (let i = 0; i < CONCURRENCY; i++) workers.push(worker());
    await Promise.all(workers);

    buildRelatedIndex();
    console.log(`[stello] backfill: done (${processed}/${queue.length})`);
  }

  // --- Lazy image-dimensions backfill ---
  // Sniffs naturalWidth/naturalHeight from each legacy image and persists
  // them into items.images[] so subsequent renders emit <img width=W
  // height=H> and the column-count engine never reflows on image-load.
  // Runs at idle priority, two concurrent fetches at a time, capped at
  // 50 items per session to avoid hammering the API on first visit.
  function loadImageDimensions(url) {
    return new Promise(resolve => {
      const probe = new Image();
      let done = false;
      const finish = (val) => { if (done) return; done = true; resolve(val); };
      probe.onload = () => finish({ width: probe.naturalWidth || 0, height: probe.naturalHeight || 0 });
      probe.onerror = () => finish(null);
      probe.src = url;
      // Guard against images that never resolve so we don't hold a worker forever.
      setTimeout(() => finish(null), 8000);
    });
  }

  let dimsBackfillRunning = false;
  let dimsBackfillPending = false;
  async function backfillImageDimensions() {
    if (dimsBackfillRunning) {
      // A call arrived mid-run — likely after background pages added more
      // items. Mark for re-run once the current pass releases the lock.
      dimsBackfillPending = true;
      return;
    }
    if (!window.Stello) return;
    if (!Stello.getUserId()) return;

    // Items qualify if they have a renderable image (either an entry in
    // images[] or just og_image_path from a legacy capture) and that
    // image lacks dimensions. Legacy rows often have only og_image_path,
    // so we synthesise an images[] entry here — same shape as the seeding
    // step in api/item-update.js.
    const queue = allItems.filter(item => {
      if (!item.has_image) return false;
      const imgs = item.images || [];
      const primary = imgs.find(i => i && i.is_primary) || imgs[0];
      if (primary && primary.path) {
        return !(primary.width && primary.height);
      }
      // No images[] entry — fall back to og_image_path. Caller will seed.
      return !!item.og_image_path;
    });
    if (queue.length === 0) return;
    dimsBackfillRunning = true;

    // No per-session cap — runs at idle priority so it's harmless to let
    // the whole queue drain. 4 concurrent fetches is well below R2
    // storage's per-IP rate limits.
    const work = queue;
    const CONCURRENCY = 4;
    let next = 0;
    let processed = 0;

    async function worker() {
      while (true) {
        const slot = next++;
        if (slot >= work.length) return;
        const item = work[slot];
        try {
          let imgs = (item.images || []).slice();
          let primaryIdx = imgs.findIndex(i => i && i.is_primary);
          // Legacy row: synthesise the OG entry into images[] so the
          // dimensions can ride along on the same JSON shape we use for
          // every other image source.
          if (primaryIdx < 0 && (!imgs.length || !imgs[0]?.path)) {
            if (!item.og_image_path) continue;
            imgs = [{ path: item.og_image_path, source: 'og', is_primary: true }];
            primaryIdx = 0;
          }
          const idx = primaryIdx >= 0 ? primaryIdx : 0;
          const entry = imgs[idx];
          if (!entry || !entry.path) continue;

          const dims = await loadImageDimensions(entry.path);
          if (!dims || !dims.width || !dims.height) continue;

          imgs[idx] = { ...entry, width: dims.width, height: dims.height };
          const saved = await Stello.apiFetch('/api/item-dims', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ slug: item.slug, images: imgs }),
          });
          if (!saved.ok) continue;

          // Update in-memory state so subsequent renders pick up the dims.
          item.images = imgs;
          item.image_width = dims.width;
          item.image_height = dims.height;
          itemsBySlug[item.slug] = item;

          // Patch the live <img> attrs in case the card is currently mounted —
          // doesn't change layout (image already loaded), but keeps the DOM
          // accurate and helps tools that introspect it.
          const cardEl = $grid.querySelector(`.card[data-slug="${cssSelectorEscape(item.slug)}"] .card-thumb`);
          if (cardEl) {
            cardEl.setAttribute('width', String(dims.width));
            cardEl.setAttribute('height', String(dims.height));
          }
          processed++;
        } catch { /* keep working */ }
      }
    }

    const workers = [];
    for (let i = 0; i < CONCURRENCY; i++) workers.push(worker());
    await Promise.all(workers);
    dimsBackfillRunning = false;

    if (processed > 0) console.log(`[stello] image-dims backfill: ${processed}/${work.length} items`);

    // If another call arrived mid-run (likely from the background-page
    // loader handing off more items), pick those up now.
    if (dimsBackfillPending) {
      dimsBackfillPending = false;
      backfillImageDimensions();
    }
  }

  function cssSelectorEscape(s) {
    if (window.CSS && CSS.escape) return CSS.escape(s);
    return String(s).replace(/([^a-zA-Z0-9_-])/g, '\\$1');
  }

  /** Normalize an item row from /api/items to match the frontend shape */
  function normalizeItem(row) {
    const tags = parseJsonField(row.tags, []);
    const images = parseJsonField(row.images, []);
    const snippets = parseJsonField(row.snippets, []);
    const enrichment_candidates = parseJsonField(row.enrichment_candidates, {});
    const primary = images.find(i => i && i.is_primary) || images[0] || null;
    const image_path = primary?.path || row.og_image_path || null;
    // When the primary image entry carries width/height (populated by the
    // server-side sharp pipeline), surface them so renderCard can emit them
    // as <img width=W height=H> — locks the card's aspect-ratio slot before
    // pixels arrive, preventing column-count reflow on load.
    const image_width = primary?.width || null;
    const image_height = primary?.height || null;
    return {
      ...row,
      tags,
      images,
      snippets,
      enrichment_candidates,
      has_image: !!image_path,
      image_path,
      image_width,
      image_height,
    };
  }

  /** New items from a folder's own files (folders.js), sent like an Apple sync push. */
  async function pushNewItems(changes) {
    const res = await apiFetch('/api/sync/push', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ changes }),
    });
    if (!res.ok) throw new Error(`push ${res.status}`);
    return res.json();
  }

  /** Items made from a folder's own files: into the grid at their dates, then written like any save. */
  function addFolderItems(rows) {
    const fresh = rows.map(normalizeItem).filter(item => !itemsBySlug[item.slug]);
    if (!fresh.length) return;
    for (const item of fresh) { allItems.push(item); itemsBySlug[item.slug] = item; }
    sortItemsByAddedAt(allItems);
    buildRelatedIndex();
    renderStats();
    renderGrid({ stagger: false });
    // Saved as Markdown files in the folder they came from (folders.js picks it).
    fresh.forEach(folderWrite);
    showToast(`Added ${fresh.length.toLocaleString()} item${fresh.length === 1 ? '' : 's'} from folder files`);
  }

  /**
   * Stello shows only what's in the added folders (grid part 1, Nov 28 2026): an item shows
   * when a folder holds its file. Stello's own copy (D1) stays as a safety net for now;
   * Settings › Folders lists anything in it that no folder holds.
   */
  function inFolders(item) {
    const F = window.StelloFolders;
    return !!(F && F.supported && item && F.holds(item.id));
  }

  /** Sends changes read from folder files on, like an Apple sync push (100 at a time). */
  async function pushChanges(changes) {
    for (let i = 0; i < changes.length; i += 100) {
      try { await pushNewItems(changes.slice(i, i + 100)); }
      catch (err) { console.warn('[folders] could not send folder changes', err); }
    }
  }

  /** Files edited outside Stello: their items take the changed fields. Returns id → item. */
  async function applyFolderEdits(changes) {
    const out = new Map();
    const byId = new Map(allItems.map(i => [String(i.id).toLowerCase(), i]));
    for (const c of changes) {
      const old = byId.get(c.id);
      if (!old) continue;
      const next = normalizeItem({ ...old, ...c.fields, updated_at: new Date(c.clock).toISOString() });
      const i = allItems.indexOf(old);
      if (i >= 0) allItems[i] = next;
      itemsBySlug[next.slug] = next;
      out.set(c.id, next);
    }
    if (!out.size) return out;
    if (changes.some(c => c.fields.added_at)) sortItemsByAddedAt(allItems);
    buildRelatedIndex();
    renderGrid({ stagger: false, keepScroll: true });
    const slug = PanelManager.getOpenSlug();
    if (slug) PanelManager.refreshItem(slug);
    showToast(`Updated ${out.size.toLocaleString()} item${out.size === 1 ? '' : 's'} from folder files`);
    pushChanges(changes.filter(c => out.has(c.id)));
    return out;
  }

  /** Stello files in a folder whose items Stello didn't have: into the grid at their dates. */
  async function addItemsFromFiles(changes) {
    const out = new Map();
    for (const c of changes) {
      let slug = c.fields.slug;
      const taken = itemsBySlug[slug];
      if (taken && String(taken.id).toLowerCase() !== c.id) slug = `${slug}-${c.id.slice(0, 6)}`;
      if (itemsBySlug[slug]) continue;
      c.fields.slug = slug;
      const item = normalizeItem({ id: c.id, ...c.fields, updated_at: new Date(c.clock).toISOString() });
      allItems.push(item);
      itemsBySlug[slug] = item;
      out.set(c.id, item);
    }
    if (!out.size) return out;
    sortItemsByAddedAt(allItems);
    buildRelatedIndex();
    renderStats();
    renderGrid({ stagger: false, keepScroll: true });
    showToast(`Added ${out.size.toLocaleString()} item${out.size === 1 ? '' : 's'} from folder files`);
    pushChanges(changes.filter(c => out.has(c.id)));
    return out;
  }

  /** A save or edit: write the item's file in its folder (folders.js decides if anything changed). */
  function folderWrite(item) {
    if (!item || !window.StelloFolders || !window.StelloFolders.supported) return;
    window.StelloFolders.itemChanged(item).catch(err => console.warn('[folders] write failed', err));
  }

  function parseJsonField(v, fallback) {
    if (v == null) return fallback;
    if (typeof v === 'string') {
      try { return JSON.parse(v); } catch { return fallback; }
    }
    return v;
  }

  function injectHeaderIcons() {
    document.querySelectorAll('[data-icon]').forEach(el => {
      const name = el.dataset.icon;
      if (name && ICONS[name]) el.innerHTML = icon(name);
    });
  }

  // --- Relatedness Index ---
  // Item B is related to item A if BOTH:
  //   • A and B share a tag in category `format` OR `domain` (category match)
  //   • A and B share ≥ 3 tags with weight ≥ 0.5 (any category)
  // A category match alone isn't enough; tag overlap alone isn't enough.
  // Built lazily: load only makes the inverted maps (linear in tags); each
  // item's related set is worked out the first time it is asked for. The old
  // eager pass compared every item with its whole format/domain pool, which
  // is quadratic and froze the page for seconds on a large library.
  let relMaps = null;
  function buildRelatedIndex() { relMaps = null; relatedIndex = {}; }
  function relMapsGet() {
    if (relMaps) return relMaps;
    const fmt = {}, dom = {}, heavy = {};
    const shown = allItems.filter(inFolders);
    shown.forEach(item => {
      item.tags.forEach(t => {
        if (t.category === 'format') (fmt[t.tag] || (fmt[t.tag] = [])).push(item.slug);
        if (t.category === 'domain') (dom[t.tag] || (dom[t.tag] = [])).push(item.slug);
        if (t.weight >= 0.5) { const k = t.category + ':' + t.tag; (heavy[k] || (heavy[k] = [])).push(item.slug); }
      });
    });
    relMaps = { fmt, dom, heavy, bySlug: new Map(shown.map(i => [i.slug, i])) };
    return relMaps;
  }
  function relatedOf(slug) {
    if (relatedIndex[slug]) return relatedIndex[slug];
    const m = relMapsGet();
    const item = m.bySlug.get(slug);
    const related = new Set();
    if (item) {
      const candidates = new Set();
      item.tags.forEach(t => {
        const pool = t.category === 'format' ? m.fmt[t.tag] : t.category === 'domain' ? m.dom[t.tag] : null;
        if (pool) pool.forEach(s => { if (s !== slug) candidates.add(s); });
      });
      const overlap = new Map();
      item.tags.forEach(t => {
        if (t.weight < 0.5) return;
        (m.heavy[t.category + ':' + t.tag] || []).forEach(s => {
          if (s !== slug && candidates.has(s)) overlap.set(s, (overlap.get(s) || 0) + 1);
        });
      });
      overlap.forEach((c, s) => { if (c >= 3) related.add(s); });
    }
    relatedIndex[slug] = related;
    return related;
  }

  // --- Stats (inline count) ---
  function renderStats() {
    let n = 0;
    for (const i of allItems) if (inFolders(i)) n++;
    $headerCount.textContent = n.toLocaleString();
  }


  // --- Tag Drawer ---
  function collectTags() {
    const map = {};
    allItems.forEach(i => {
      if (!inFolders(i)) return;
      i.tags.forEach(t => {
        if (t.category === 'collection') return; // Collections retired (Nov 27 2026): kinds, places and tags cover them
        if (!map[t.category]) map[t.category] = {};
        map[t.category][t.tag] = (map[t.category][t.tag] || 0) + 1;
      });
    });
    return map;
  }

  // Default: only the first category shown (Why saved, when present) is expanded.
  let expandedCategories = null;
  let tagSearchQuery = '';

  const CATEGORY_LABELS = {
    // Singular, as in the Apple apps' TagFilterSheet (parity pass, Nov 22 2026).
    intent: 'Why saved', domain: 'Domain', subject: 'Subject', format: 'Format',
    tool: 'Tool', style: 'Style', mood: 'Mood',
    location: 'Location', color: 'Color',
  };

  function renderTagDrawer() {
    const el = $drawer();
    if (!el) return;
    const map = collectTags();
    // Same order as the Mac's TagFilterSheet (Why saved first; Collections retired Nov 27 2026).
    const order = ['intent', 'format', 'domain', 'style', 'subject', 'tool', 'location', 'mood', 'color'];
    const categories = order.filter(c => map[c]);
    Object.keys(map).forEach(c => { if (!categories.includes(c)) categories.push(c); });
    if (!expandedCategories) expandedCategories = new Set(categories.slice(0, 1));

    const q = tagSearchQuery.trim().toLowerCase();

    el.innerHTML = categories.map(cat => {
      const entries = Object.entries(map[cat]).sort((a, b) => b[1] - a[1]);
      const filtered = q ? entries.filter(([tag]) => tag.toLowerCase().includes(q)) : entries;
      if (q && filtered.length === 0) return ''; // hide empty sections during search

      // When searching, auto-expand any matching section; otherwise respect toggle state
      const isExpanded = q ? true : expandedCategories.has(cat);
      const label = CATEGORY_LABELS[cat] || (cat.charAt(0).toUpperCase() + cat.slice(1));
      const caret = icon('caret-right'); // turns down when open (CSS), like the Apple disclosure
      const count = filtered.length;

      const chipsHtml = filtered.map(([tag, count]) => {
        const cls = CAT_CLASS[cat] || 'tag-format';
        const isActive = activeTags.includes(tag);
        const dot = cat === 'color' ? `<span class="color-dot" style="background:${COLOR_MAP[tag] || COLOR_MAP[tag.replace(/[-_\s]/g, '_')] || '#888'}"></span>` : '';
        return `<span class="tag-chip ${cls}${isActive ? ' active' : ''}" data-tag="${escAttr(tag)}" data-cat="${cat}">${dot}${tag} <span class="chip-count">${count}</span></span>`;
      }).join('');

      return `<div class="tag-category-group${isExpanded ? ' is-expanded' : ''}" data-cat="${cat}">
        <button type="button" class="tag-category-header" data-cat="${cat}" aria-expanded="${isExpanded}">
          <span class="tag-category-label">${label}</span>
          <span class="tag-category-count">${count}</span>
          <span class="tag-category-caret">${caret}</span>
        </button>
        <div class="tag-chips">${chipsHtml}</div>
      </div>`;
    }).join('');
  }

  // --- Search + review (the Mac's ItemSearchBlob / AwaitingReviewFilter) ---
  // Every text the item holds, metadata included, lowercased once per item
  // object (normalizeItem makes a new object on change, so the cache never
  // goes stale).
  const _searchBlobs = new WeakMap();
  function collectStrings(v, out) {
    if (v == null) return;
    if (typeof v === 'string') { if (v) out.push(v); return; }
    if (typeof v === 'number') return;
    if (Array.isArray(v)) { for (const x of v) collectStrings(x, out); return; }
    if (typeof v === 'object') for (const k in v) collectStrings(v[k], out);
  }
  function searchBlob(item) {
    let b = _searchBlobs.get(item);
    if (b !== undefined) return b;
    const parts = [item.title, item.summary, item.author, item.domain, item.body_markdown];
    for (const t of item.tags || []) parts.push(t.tag);
    for (const sn of item.snippets || []) parts.push(sn && sn.text);
    collectStrings(item.enrichment_candidates && item.enrichment_candidates.reasons, parts);
    collectStrings(window.StelloPanel.metaOf(item), parts);
    b = parts.filter(Boolean).join(' ').toLowerCase();
    _searchBlobs.set(item, b);
    return b;
  }

  // Awaiting review: enrichment has run, the item still needs review, and
  // there is something to review (why-save suggestions, or text-only results).
  function isAwaitingReview(item) {
    if (item.needs_review !== true || item.enrichment_status === 'pending') return false;
    if (item.enrichment_status === 'text_done') return true;
    return whySavedSuggestions(item).length > 0;
  }

  // --- Grid ---
  function getFilteredItems() {
    return allItems.filter(item => {
      if (!inFolders(item)) return false;
      if (searchQuery && !searchBlob(item).includes(searchQuery.toLowerCase())) return false;
      if (needsReviewOnly && !isAwaitingReview(item)) return false;
      if (offlineOnly && !(window.StelloOffline && StelloOffline.isOffline(item.slug))) return false;
      if (selectedWeek && getWeekKey(item.added_at) !== selectedWeek) return false;
      if (activeTags.length > 0) {
        // Same rule as the Mac's ItemFilter: a tag is its name, whatever its category.
        return activeTags.every(name => item.tags.some(t => t.tag === name));
      }
      return true;
    });
  }

  function getISOWeek(date) {
    const d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()));
    d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7));
    const yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
    return Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
  }

  function formatWeekLabel(dateStr) {
    if (!dateStr) return null;
    const d = new Date(dateStr);
    if (isNaN(d.getTime())) return null;
    const week = getISOWeek(d);
    const month = d.toLocaleDateString('en-US', { month: 'long' });
    return `Week ${week} — ${month}`;
  }

  const weekKeyCache = new Map();
  function getWeekKey(dateStr) {
    if (!dateStr) return 'undated';
    const hit = weekKeyCache.get(dateStr);
    if (hit) return hit;
    const key = computeWeekKey(dateStr);
    if (weekKeyCache.size > 50000) weekKeyCache.clear();
    weekKeyCache.set(dateStr, key);
    return key;
  }
  function computeWeekKey(dateStr) {
    const d = new Date(dateStr);
    if (isNaN(d.getTime())) return 'undated';
    const week = getISOWeek(d);
    return `${d.getFullYear()}-W${String(week).padStart(2, '0')}`;
  }

  function groupByWeek(items) {
    const weeks = [];
    let currentWeekKey = null;
    let currentWeek = null;

    items.forEach((item, idx) => {
      const weekKey = getWeekKey(item.added_at);
      if (weekKey !== currentWeekKey) {
        currentWeekKey = weekKey;
        currentWeek = {
          key: weekKey,
          label: formatWeekLabel(item.added_at) || 'Undated',
          items: [],
        };
        weeks.push(currentWeek);
      }
      currentWeek.items.push({ item, idx });
    });
    return weeks;
  }

  // ---- Continuous masonry + week timeline (Mac app parity) ----
  // The grid is one continuous masonry (no per-week sections), rendered in
  // batches as you scroll. Week grouping lives in the left-gutter timeline:
  // one bar per ISO week, spanning that week's cards. Hover shows the week,
  // click filters the grid to it — same model as the native app.
  //
  // The column count is set at full window width (auto by breakpoint, or
  // your pinch choice) and never changes when the side panel or the Split
  // canvas opens: the cards narrow instead. Only a pinch changes columns.
  const BATCH = 120;
  const ZOOM_KEY = 'stello.gridColumns';   // 0 = auto; 1…12 = pinch choice
  const MIN_COLS = 1, MAX_COLS = 12;
  let zoomCols = (() => {
    const n = parseInt(localStorage.getItem(ZOOM_KEY) || '0', 10);
    return Number.isFinite(n) && n >= MIN_COLS && n <= MAX_COLS ? n : 0;
  })();
  let selectedWeek = null;        // 'YYYY-Wnn' week filter, or null
  let filteredCache = [];          // getFilteredItems() snapshot for the current render
  let renderedCount = 0;
  let gridCols = 0;
  let gridColsAtFullWidth = 0;    // column count with no panel open (sets card width)
  let cardWidth = 0;
  let panelExtra = 0;              // px the open panel grows to absorb leftover space
  let colHeights = [];             // running estimated column heights (px)
  let weekScrollMemory = null;     // { scrollTop, count } to restore after clearing a week filter

  const isSearchActive = () => !!(searchQuery || activeTags.length > 0 || selectedWeek);

  function computeGridCols(width) {
    if (width <= 500) return 2;
    if (width <= 768) return 3;
    if (width <= 1200) return 4;
    return 5;
  }
  function gridGap() {
    const sec = $grid.querySelector('.masonry-section');
    const g = sec ? parseFloat(getComputedStyle(sec).columnGap) : NaN;
    return Number.isFinite(g) ? g : (window.innerWidth <= 768 ? 12 : 24);
  }
  function isOverlayPanelMode() { return window.innerWidth <= 768; }

  // Grid width with no panel and no Split — the auto column count comes from it.
  function windowGridWidth() {
    const mc = document.querySelector('.main-content');
    const inner = document.querySelector('.content-inner');
    const cs = getComputedStyle(inner);
    const padL = parseFloat(cs.paddingLeft) || 0;
    const maxW = parseFloat(cs.maxWidth);
    const sb = mc ? (mc.offsetWidth - mc.clientWidth) : 0;
    const innerW = Math.min(window.innerWidth - sb, Number.isFinite(maxW) ? maxW : Infinity);
    return Math.max(0, innerW - 2 * padL);
  }
  // Grid width with no panel open (half the window in Split).
  function fullGridWidth() {
    const mc = document.querySelector('.main-content');
    const inner = document.querySelector('.content-inner');
    const cs = getComputedStyle(inner);
    const padL = parseFloat(cs.paddingLeft) || 0;
    const maxW = parseFloat(cs.maxWidth);
    const sb = mc ? (mc.offsetWidth - mc.clientWidth) : 0;
    // Split view: the grid owns only its half of the window.
    const base = document.documentElement.classList.contains('view-split') && mc ? mc.clientWidth - sb : window.innerWidth - sb;
    const innerW = Math.min(base, Number.isFinite(maxW) ? maxW : Infinity);
    return Math.max(0, innerW - 2 * padL);
  }
  function fitCols(avail, cw, gap) {
    return Math.max(1, Math.floor((avail + gap + 0.5) / (cw + gap)));
  }
  function colsWidth(cols, cw, gap) { return cols * cw + (cols - 1) * gap; }

  function estimateCardHeight(item) {
    const w = cardWidth || 250;
    if (item.image_width && item.image_height) return w * (item.image_height / item.image_width);
    if (item.has_image) return w * (630 / 1200);
    return Math.min(242, w);
  }

  function scaffoldHTML(cols) {
    let html = '<div class="masonry-section">';
    for (let i = 0; i < cols; i++) html += '<div class="masonry-col"></div>';
    return html + '</div>';
  }

  // Append the next batch of filtered items, packed into the shortest column.
  function appendBatch(n) {
    const section = $grid.querySelector('.masonry-section');
    if (!section) return;
    const cols = section.children;
    if (!cols.length) return;
    // Re-sync the running heights with real layout once per batch, so
    // estimate drift from earlier batches doesn't accumulate.
    for (let i = 0; i < cols.length; i++) colHeights[i] = cols[i].offsetHeight;
    const end = Math.min(filteredCache.length, renderedCount + n);
    const buckets = Array.from({ length: cols.length }, () => []);
    for (let i = renderedCount; i < end; i++) {
      const item = filteredCache[i];
      let best = 0;
      for (let c = 1; c < colHeights.length; c++) if (colHeights[c] < colHeights[best]) best = c;
      buckets[best].push(renderCard(item, i));
      colHeights[best] += estimateCardHeight(item) + gridGap();
    }
    buckets.forEach((b, i) => { if (b.length) cols[i].insertAdjacentHTML('beforeend', b.join('')); });
    renderedCount = end;
  }

  // Render (or re-render) the grid from scratch. `minCount` keeps at least
  // that many cards rendered — used to hold scroll position on reflow.
  function renderGrid(opts) {
    opts = opts || {};
    // A re-render the person didn't ask for (a folder changed) keeps their place.
    const mcKeep = opts.keepScroll ? document.querySelector('.main-content') : null;
    if (mcKeep) {
      const top = mcKeep.scrollTop;
      opts = { ...opts, keepScroll: false, minCount: Math.max(opts.minCount || 0, renderedCount) };
      renderGrid(opts);
      mcKeep.scrollTop = top;
      return;
    }
    filteredCache = getFilteredItems();
    if (filteredCache.length === 0) {
      $grid.innerHTML = `<div class="no-results">${escHtml(emptyGridText())}</div>`;
      renderedCount = 0;
      scheduleTimeline();
      PanelManager.refreshAfterGridRender();
      document.dispatchEvent(new CustomEvent('stello:results'));
      return;
    }
    const cols = gridCols || 1;
    $grid.innerHTML = scaffoldHTML(cols);
    colHeights = new Array(cols).fill(0);
    renderedCount = 0;
    const want = Math.max(BATCH, opts.minCount || 0);
    while (renderedCount < Math.min(want, filteredCache.length)) appendBatch(BATCH);

    if (opts.stagger !== false) {
      $grid.querySelectorAll('.card').forEach((c, j) => { if (j < 60) c.style.setProperty('--idx', j); });
    }
    PanelManager.refreshAfterGridRender();
    const openSlug = PanelManager.getOpenSlug();
    syncHighlightsToOpenPanels(openSlug ? [openSlug] : []);
    scheduleTimeline();
    updateFilterButtonState();
    requestAnimationFrame(fillViewport);
    document.dispatchEvent(new CustomEvent('stello:results'));
  }

  /** Why the grid is empty: no folder yet, a browser that can't open folders, or filters. */
  function emptyGridText() {
    const F = window.StelloFolders;
    const st = F ? F.state() : 'unsupported';
    if (st === 'unsupported') return 'Stello shows the items in your folders. Open it in Chrome, Edge or Arc on a computer, or in the Mac app.';
    if (st === 'none') return 'Stello shows the items in your folders. Add a folder in Settings › Folders.';
    if (st === 'reading') return 'Reading your folders…';
    if (isSearchActive() || needsReviewOnly || offlineOnly) return 'No items match your filters.';
    return 'Your folders hold no Stello items yet.';
  }

  // Keep rendering until the sentinel is past the viewport bottom.
  function fillViewport() {
    const mc = document.querySelector('.main-content');
    const sentinel = document.getElementById('grid-sentinel');
    if (!mc || !sentinel) return;
    // Grid hidden (canvas view): the sentinel sits at the top and would look
    // "in view" forever, rendering the whole library. Fill only a visible grid.
    const grid = document.querySelector('.grid-container');
    if (!grid || grid.offsetParent === null || !grid.getClientRects().length) return;
    let guard = 0;
    while (renderedCount < filteredCache.length && guard++ < 40) {
      const r = sentinel.getBoundingClientRect();
      if (r.top > mc.getBoundingClientRect().bottom + 1500) break;
      appendBatch(BATCH);
      PanelManager.refreshAfterGridRender();
    }
    scheduleTimeline();
  }

  // Older pages streamed in after first paint: extend the list in place.
  function appendOlderWeeks() {
    filteredCache = getFilteredItems();
    if (renderedCount === 0) { renderGrid(); return; }
    fillViewport();
    document.dispatchEvent(new CustomEvent('stello:results'));
  }

  // Reflow for a column-count change, keeping the first visible card in place.
  function reflowGrid() {
    const mc = document.querySelector('.main-content');
    let anchor = null, anchorTop = 0;
    if (mc && mc.scrollTop > 0) {
      const top = mc.getBoundingClientRect().top + 140;
      for (const card of $grid.querySelectorAll('.card')) {
        const r = card.getBoundingClientRect();
        if (r.bottom > top) { anchor = card.dataset.slug; anchorTop = r.top; break; }
      }
    }
    renderGrid({ minCount: renderedCount, stagger: false });
    if (anchor && mc) {
      const el = $grid.querySelector(`.card[data-slug="${cssSelectorEscape(anchor)}"]`);
      if (el) mc.scrollTop += el.getBoundingClientRect().top - anchorTop;
    }
  }

  // Recompute card width + column count. Called on resize, panel
  // open/close and pinch. Re-renders only when the column count changes.
  function updateGridCols() {
    const mc = document.querySelector('.main-content');
    const inner = document.querySelector('.content-inner');
    if (!mc || !inner) return;
    const gap = gridGap();
    const wide = windowGridWidth();
    // A pinch choice made on a wide window shouldn't crush cards on a
    // narrow one: keep cards at least 110px wide at full window width.
    const maxFit = Math.max(1, Math.floor((wide + gap) / (110 + gap)));
    const baseCols = Math.min(zoomCols || computeGridCols(wide), maxFit);
    gridColsAtFullWidth = baseCols;
    applyCardDensity(baseCols);

    // Same columns with a panel or Split open; the cards take the width left.
    setPanelExtra(0);
    const panelOpen = !!document.querySelector('#panels-container .panel');
    const avail = panelOpen && !isOverlayPanelMode() ? ($grid.clientWidth || fullGridWidth()) : fullGridWidth();
    const cols = baseCols;
    cardWidth = Math.max(40, (avail - gap * (cols - 1)) / cols);
    document.documentElement.style.setProperty('--card-w', cardWidth + 'px');
    document.documentElement.style.setProperty('--grid-cols', String(cols));
    if (cols !== gridCols) {
      gridCols = cols;
      reflowGrid();
    } else {
      scheduleTimeline();
    }
  }
  // The Mac card's zoom rules (ItemCardView.swift): past 5 columns the title
  // shrinks 16 → 12 pt and the link pill 11 → 9 pt; past 9 columns the card
  // overlays (title, link pill, review mark, post marks) hide. Keyed to the
  // card size (base columns), which stays fixed when the panel opens.
  function applyCardDensity(cols) {
    const title = cols <= 5 ? 16 : Math.max(12, 16 - (cols - 5));
    const pill = cols <= 5 ? 11 : Math.max(9, 11 - 0.5 * (cols - 5));
    const root = document.documentElement;
    root.style.setProperty('--card-title-scale', (title / 16).toFixed(4));
    root.style.setProperty('--card-pill-scale', (pill / 11).toFixed(4));
    root.classList.toggle('cards-dense', cols > 9);
  }
  function setPanelExtra(px) {
    px = Math.round(px);
    if (Math.abs(px - panelExtra) < 1) return;
    panelExtra = px;
    PanelManager.applyWidth && PanelManager.applyWidth();
  }
  function getPanelExtra() { return isOverlayPanelMode() ? 0 : panelExtra; }

  function startGridColsObserver() {
    updateGridCols();
    const mc = document.querySelector('.main-content');
    if (!mc) return;
    let raf = 0;
    const kick = () => { cancelAnimationFrame(raf); raf = requestAnimationFrame(updateGridCols); };
    if (typeof ResizeObserver === 'function') {
      new ResizeObserver(kick).observe(mc);
      // Card heights settle as images load — keep timeline bars in step.
      new ResizeObserver(scheduleTimeline).observe($grid);
    } else {
      window.addEventListener('resize', kick);
    }
    // Progressive rendering as the sentinel nears the viewport.
    const sentinel = document.getElementById('grid-sentinel');
    if (sentinel && typeof IntersectionObserver === 'function') {
      new IntersectionObserver((entries) => {
        if (entries.some(e => e.isIntersecting)) fillViewport();
      }, { root: mc, rootMargin: '0px 0px 1500px 0px' }).observe(sentinel);
    }
    mc.addEventListener('scroll', () => {
      if (!spyRaf) spyRaf = requestAnimationFrame(() => { spyRaf = 0; updateScrollSpy(); });
    }, { passive: true });
    bindTimeline();
    bindPinchZoom();
  }

  // ---- Pinch zoom (trackpad pinch, Ctrl/⌘+scroll, touch pinch, +/− keys) ----
  // Spread → fewer, bigger cards. Pinch → more, smaller cards. Same
  // direction and 1…12 range as the Mac app. Saved per browser.
  function currentBaseCols() { return gridColsAtFullWidth || zoomCols || computeGridCols(fullGridWidth()); }
  function setZoomCols(n) {
    n = Math.max(MIN_COLS, Math.min(MAX_COLS, n));
    if (n === currentBaseCols() && zoomCols) return;
    zoomCols = n;
    try { localStorage.setItem(ZOOM_KEY, String(n)); } catch { /* silent */ }
    updateGridCols();
  }
  function stepZoom(delta) { setZoomCols(currentBaseCols() + delta); }
  // Settings stepper (Mac: Grid section, 0 = Auto, 1…12 columns).
  function setGridColumns(n) {
    if (n <= 0) {
      zoomCols = 0;
      try { localStorage.removeItem(ZOOM_KEY); } catch { /* silent */ }
      updateGridCols();
    } else setZoomCols(n);
  }

  function bindPinchZoom() {
    const mc = document.querySelector('.main-content');
    if (!mc) return;
    // Chrome/Firefox/Edge (and Safari 17+) report trackpad pinch as a
    // ctrlKey wheel event. ⌘+scroll on a mouse is treated the same way.
    let wheelAccum = 0, wheelTimer = 0;
    mc.addEventListener('wheel', (e) => {
      if (!(e.ctrlKey || e.metaKey)) return;
      e.preventDefault();
      wheelAccum += e.deltaY;
      clearTimeout(wheelTimer);
      wheelTimer = setTimeout(() => { wheelAccum = 0; }, 250);
      const STEP = 40;
      while (wheelAccum <= -STEP) { wheelAccum += STEP; stepZoom(-1); }
      while (wheelAccum >= STEP) { wheelAccum -= STEP; stepZoom(1); }
    }, { passive: false });

    // Safari's proprietary gesture events (older Safari, no ctrl-wheel).
    let gestureBase = null;
    const onGesture = (scale) => {
      if (gestureBase == null) gestureBase = currentBaseCols();
      const target = Math.round(gestureBase / Math.max(0.2, scale));
      if (target !== currentBaseCols()) setZoomCols(target);
    };
    mc.addEventListener('gesturestart', (e) => { e.preventDefault(); gestureBase = currentBaseCols(); });
    mc.addEventListener('gesturechange', (e) => { e.preventDefault(); onGesture(e.scale); });
    mc.addEventListener('gestureend', (e) => { e.preventDefault(); gestureBase = null; });

    // Two-finger touch pinch (iPad, phones, touchscreens).
    let touchStart = null;
    const dist = (t) => Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY);
    mc.addEventListener('touchstart', (e) => {
      if (e.touches.length === 2) touchStart = { d: dist(e.touches), cols: currentBaseCols() };
    }, { passive: true });
    mc.addEventListener('touchmove', (e) => {
      if (!touchStart || e.touches.length !== 2) return;
      e.preventDefault();
      const scale = dist(e.touches) / Math.max(1, touchStart.d);
      const target = Math.round(touchStart.cols / Math.max(0.2, scale));
      if (target !== currentBaseCols()) setZoomCols(target);
    }, { passive: false });
    mc.addEventListener('touchend', (e) => { if (e.touches.length < 2) touchStart = null; });

    document.addEventListener('keydown', (e) => {
      if (e.target && e.target.matches && e.target.matches('input, textarea, [contenteditable]')) return;
      if (e.metaKey || e.ctrlKey || e.altKey) return;
      if (e.key === '+' || e.key === '=') { e.preventDefault(); stepZoom(-1); }
      else if (e.key === '-' || e.key === '_') { e.preventDefault(); stepZoom(1); }
      else if (e.key === '/') { e.preventDefault(); $search.focus(); }
    });
  }

  // ---- Week timeline ----
  const BAR_GAP = 4, BAR_MIN = 6;
  let timelineRaf = 0, spyRaf = 0, lastTimelineAt = -Infinity, lastBarsHTML = '';
  let barLayouts = [];            // [{ key, label, top, bottom }] sorted by top, grid-container coords
  let hoverWeek = null;
  let spyWeek = null;

  function weekLabelFor(key) {
    const it = filteredCache.find(i => getWeekKey(i.added_at) === key);
    return (it && formatWeekLabel(it.added_at)) || 'Undated';
  }

  function scheduleTimeline() {
    // At most one layout pass per ~150 ms: card heights settle on every
    // frame while scrolling, and each pass reads layout.
    if (timelineRaf) return;
    const wait = Math.max(0, lastTimelineAt + 150 - performance.now());
    const run = () => { timelineRaf = requestAnimationFrame(() => { timelineRaf = 0; lastTimelineAt = performance.now(); layoutTimeline(); }); };
    if (wait > 0) { timelineRaf = -1; setTimeout(run, wait); } else run();
  }

  function layoutTimeline() {
    const container = document.querySelector('.grid-container');
    const $bars = document.getElementById('timeline-bars');
    if (!container || !$bars) return;
    const base = container.getBoundingClientRect().top;
    const ranges = new Map();
    const extend = (key, top, bottom) => {
      const cur = ranges.get(key);
      if (!cur) ranges.set(key, { top, bottom });
      else { if (top < cur.top) cur.top = top; if (bottom > cur.bottom) cur.bottom = bottom; }
    };
    // Cards sit in each column in date order, so a week is one run of
    // cards per column: measure only the first and last card of each run,
    // not every card (that made each batch cost grow with cards rendered).
    for (const col of $grid.querySelectorAll('.masonry-col')) {
      let runKey = null, runFirst = null, runLast = null;
      const flush = () => {
        if (!runFirst) return;
        const a = runFirst.getBoundingClientRect();
        const b = runLast === runFirst ? a : runLast.getBoundingClientRect();
        if (a.height || b.height) extend(runKey, a.top - base, b.bottom - base);
      };
      for (const card of col.children) {
        const slug = card.dataset && card.dataset.slug;
        const item = slug && itemsBySlug[slug];
        if (!item) continue;
        const key = getWeekKey(item.added_at);
        if (key !== runKey) { flush(); runKey = key; runFirst = card; }
        runLast = card;
      }
      flush();
    }
    const raw = [...ranges.entries()].map(([key, r]) => ({ key, top: r.top, bottom: r.bottom }))
      .sort((a, b) => a.top - b.top);
    // Masonry interleaves weeks across columns, so ranges overlap; stack
    // bars top-to-bottom with a small gap, like the Mac timeline does.
    let prevBottom = -Infinity;
    barLayouts = raw.map(b => {
      let top = b.top;
      if (top < prevBottom + BAR_GAP) top = prevBottom + BAR_GAP;
      const bottom = Math.max(top + BAR_MIN, b.bottom);
      prevBottom = bottom;
      return { key: b.key, top, bottom };
    });
    // Read the scroll-spy line before writing, so the write doesn't force
    // a second layout.
    const spyLine = scrollSpyLine(container);
    const html = barLayouts.map(b =>
      `<div class="timeline-bar" data-week="${b.key}" style="top:${b.top}px;height:${b.bottom - b.top}px"></div>`
    ).join('');
    if (html !== lastBarsHTML) { $bars.innerHTML = html; lastBarsHTML = html; }
    applyTimelineStates();
    updateScrollSpy(spyLine);
  }

  // Bands split at the middle of each inter-bar gap, so every point over
  // a bar (or just around it) resolves to that bar.
  function weekAtY(y) {
    if (!barLayouts.length) return null;
    for (let i = 0; i < barLayouts.length; i++) {
      const next = barLayouts[i + 1];
      if (!next) return barLayouts[i].key;
      if (y < (barLayouts[i].bottom + next.top) / 2) return barLayouts[i].key;
    }
    return barLayouts[barLayouts.length - 1].key;
  }

  function applyTimelineStates() {
    const $bars = document.getElementById('timeline-bars');
    if (!$bars) return;
    for (const el of $bars.children) {
      const k = el.dataset.week;
      el.classList.toggle('is-hover', k === hoverWeek);
      el.classList.toggle('is-selected', k === selectedWeek);
      el.classList.toggle('is-spy', k === spyWeek && k !== hoverWeek && k !== selectedWeek);
    }
    const $label = document.getElementById('timeline-label');
    if (!$label) return;
    const bar = hoverWeek && barLayouts.find(b => b.key === hoverWeek);
    if (!bar) { $label.hidden = true; return; }
    // Top-aligned with the bar, but kept below the sticky header so long
    // weeks that start above the fold still show their label.
    const container = document.querySelector('.grid-container');
    const header = document.querySelector('.header');
    const visibleTop = header
      ? header.getBoundingClientRect().bottom - container.getBoundingClientRect().top + 8
      : 0;
    $label.textContent = weekLabelFor(hoverWeek);
    $label.style.top = Math.min(bar.bottom - 10, Math.max(bar.top, visibleTop)) + 'px';
    $label.hidden = false;
  }

  function scrollSpyLine(container) {
    const header = document.querySelector('.header');
    return (header ? header.getBoundingClientRect().bottom : 0) + 16 - container.getBoundingClientRect().top;
  }

  function updateScrollSpy(knownLine) {
    const container = document.querySelector('.grid-container');
    if (!container || !barLayouts.length) { spyWeek = null; return; }
    const line = typeof knownLine === 'number' ? knownLine : scrollSpyLine(container);
    const next = weekAtY(line);
    if (next !== spyWeek) { spyWeek = next; applyTimelineStates(); }
    else if (hoverWeek) applyTimelineStates();
  }

  function setWeekFilter(key) {
    const mc = document.querySelector('.main-content');
    if (key && !selectedWeek && mc) weekScrollMemory = { scrollTop: mc.scrollTop, count: renderedCount };
    selectedWeek = key;
    hoverWeek = null;
    renderActiveFilters();
    if (key) {
      renderGrid({ stagger: false });
      if (mc) mc.scrollTop = 0;
    } else {
      const mem = weekScrollMemory;
      weekScrollMemory = null;
      renderGrid({ stagger: false, minCount: mem ? mem.count : 0 });
      if (mc && mem) mc.scrollTop = mem.scrollTop;
    }
  }

  function bindTimeline() {
    const tl = document.getElementById('timeline');
    const container = document.querySelector('.grid-container');
    if (!tl || !container) return;
    const yOf = (e) => e.clientY - container.getBoundingClientRect().top;
    tl.addEventListener('pointermove', (e) => {
      const k = weekAtY(yOf(e));
      if (k !== hoverWeek) { hoverWeek = k; applyTimelineStates(); }
    });
    tl.addEventListener('pointerleave', (e) => {
      if (e.pointerType === 'touch') return;
      hoverWeek = null; applyTimelineStates();
    });
    // Touch: drag along the bars to scrub weeks (the label follows the
    // finger); lifting the finger toggles that week's filter, like the
    // iPhone app's scrub gesture. The click that follows is swallowed.
    let touchScrub = false;
    tl.addEventListener('pointerdown', (e) => {
      if (e.pointerType !== 'touch') return;
      touchScrub = true;
      try { tl.setPointerCapture(e.pointerId); } catch {}
      hoverWeek = weekAtY(yOf(e)); applyTimelineStates();
    });
    const endScrub = (e, commit) => {
      if (!touchScrub) return;
      touchScrub = false;
      const k = commit ? weekAtY(yOf(e)) : null;
      hoverWeek = null; applyTimelineStates();
      if (k) setWeekFilter(selectedWeek === k ? null : k);
      suppressClick = true;
      setTimeout(() => { suppressClick = false; }, 400);
    };
    let suppressClick = false;
    tl.addEventListener('pointerup', (e) => endScrub(e, true));
    tl.addEventListener('pointercancel', (e) => endScrub(e, false));
    tl.addEventListener('click', (e) => {
      if (suppressClick) { suppressClick = false; return; }
      const k = weekAtY(yOf(e));
      if (!k) return;
      setWeekFilter(selectedWeek === k ? null : k);
    });
  }

  function updateFilterButtonState() {
    const btn = document.getElementById('filter-panel-btn');
    if (btn) btn.classList.toggle('has-filters', activeTags.length > 0 || !!selectedWeek || needsReviewOnly || offlineOnly);
  }

  function sortItemsByAddedAt(arr) {
    arr.sort((a, b) => {
      const da = a.added_at ? new Date(a.added_at).getTime() : 0;
      const db = b.added_at ? new Date(b.added_at).getTime() : 0;
      return db - da;
    });
  }

  function cssSlug(slug) {
    return slug.replace(/[^a-zA-Z0-9-]/g, '-');
  }

  // Signature of everything that affects a card's rendered appearance. Used to
  // skip DOM replacement during enrichment polling when nothing visible
  // changed — re-rendering an unchanged card re-creates its <img> (a flash)
  // and, because re-renders pass idx=0, flips placeholder hues. Excludes idx
  // deliberately so a no-op re-render is a true no-op.
  function hashStr(s) {
    let h = 5381;
    for (let i = 0; i < s.length; i++) h = ((h << 5) + h + s.charCodeAt(i)) | 0;
    return h.toString(36);
  }
  function cardRenderSig(item) {
    return hashStr([
      (item.has_image && item.image_path) || '',
      item.image_width || '', item.image_height || '',
      item.title || '', item.domain || '',
      item.has_image ? '' : (item.summary || '').slice(0, 200),
      dominantColor(item),
      cardExtrasSig(item),
    ].join('|'));
  }

  // Post marks (top-right of an image card), as on the Mac: play for a
  // video, "GIF", a count for a carousel, "AI" for AI art.
  function postBadgesHTML(item) {
    if (item.kind !== 'post') return '';
    const m = window.StelloPanel.metaOf(item);
    if (!m) return '';
    const count = m.mediaCount || 0;
    const b = [];
    if (m.mediaType === 'video') b.push(`<span class="card-badge" aria-label="Video">${icon('play')}</span>`);
    if (m.mediaType === 'gif') b.push('<span class="card-badge">GIF</span>');
    if (count > 1) b.push(`<span class="card-badge" aria-label="${count} media">${icon('stack')}${count}</span>`);
    if (m.isAIArt === true) b.push('<span class="card-badge" aria-label="AI art">AI</span>');
    return b.length ? `<div class="card-badges">${b.join('')}</div>` : '';
  }
  function cardExtrasSig(item) {
    const m = item.metadata ? JSON.stringify(item.metadata).length : 0;
    return [item.kind || '', m, isAwaitingReview(item) ? 'r' : ''].join(':');
  }

  // Imageless cards without text: a neutral tile with one type glyph at 32px
  // (Arjun, 11 Nov; same set as the Mac's ItemCardView, SF Symbols → Phosphor).
  const GLYPH_SVG = {
    'code': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M69.12,94.15,28.5,128l40.62,33.85a8,8,0,1,1-10.24,12.29l-48-40a8,8,0,0,1,0-12.29l48-40a8,8,0,0,1,10.24,12.3Zm176,27.7-48-40a8,8,0,1,0-10.24,12.3L227.5,128l-40.62,33.85a8,8,0,1,0,10.24,12.29l48-40a8,8,0,0,0,0-12.29ZM162.73,32.48a8,8,0,0,0-10.25,4.79l-64,176a8,8,0,0,0,4.79,10.26A8.14,8.14,0,0,0,96,224a8,8,0,0,0,7.52-5.27l64-176A8,8,0,0,0,162.73,32.48Z"/></svg>',
    'puzzle-piece': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M220.27,158.54a8,8,0,0,0-7.7-.46,20,20,0,1,1,0-36.16A8,8,0,0,0,224,114.69V72a16,16,0,0,0-16-16H171.78a35.36,35.36,0,0,0,.22-4,36.11,36.11,0,0,0-11.36-26.24,36,36,0,0,0-60.55,23.62,36.56,36.56,0,0,0,.14,6.62H64A16,16,0,0,0,48,72v32.22a35.36,35.36,0,0,0-4-.22,36.12,36.12,0,0,0-26.24,11.36,35.7,35.7,0,0,0-9.69,27,36.08,36.08,0,0,0,33.31,33.6,35.68,35.68,0,0,0,6.62-.14V208a16,16,0,0,0,16,16H208a16,16,0,0,0,16-16V165.31A8,8,0,0,0,220.27,158.54ZM208,208H64V165.31a8,8,0,0,0-11.43-7.23,20,20,0,1,1,0-36.16A8,8,0,0,0,64,114.69V72h46.69a8,8,0,0,0,7.23-11.43,20,20,0,1,1,36.16,0A8,8,0,0,0,161.31,72H208v32.23a35.68,35.68,0,0,0-6.62-.14A36,36,0,0,0,204,176a35.36,35.36,0,0,0,4-.22Z"/></svg>',
    'cpu': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M152,96H104a8,8,0,0,0-8,8v48a8,8,0,0,0,8,8h48a8,8,0,0,0,8-8V104A8,8,0,0,0,152,96Zm-8,48H112V112h32Zm88,0H216V112h16a8,8,0,0,0,0-16H216V56a16,16,0,0,0-16-16H160V24a8,8,0,0,0-16,0V40H112V24a8,8,0,0,0-16,0V40H56A16,16,0,0,0,40,56V96H24a8,8,0,0,0,0,16H40v32H24a8,8,0,0,0,0,16H40v40a16,16,0,0,0,16,16H96v16a8,8,0,0,0,16,0V216h32v16a8,8,0,0,0,16,0V216h40a16,16,0,0,0,16-16V160h16a8,8,0,0,0,0-16Zm-32,56H56V56H200v95.87s0,.09,0,.13,0,.09,0,.13V200Z"/></svg>',
    'app-window': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,40H40A16,16,0,0,0,24,56V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V56A16,16,0,0,0,216,40Zm0,160H40V56H216V200ZM80,84A12,12,0,1,1,68,72,12,12,0,0,1,80,84Zm40,0a12,12,0,1,1-12-12A12,12,0,0,1,120,84Z"/></svg>',
    'globe': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M128,24h0A104,104,0,1,0,232,128,104.12,104.12,0,0,0,128,24Zm88,104a87.61,87.61,0,0,1-3.33,24H174.16a157.44,157.44,0,0,0,0-48h38.51A87.61,87.61,0,0,1,216,128ZM102,168H154a115.11,115.11,0,0,1-26,45A115.27,115.27,0,0,1,102,168Zm-3.9-16a140.84,140.84,0,0,1,0-48h59.88a140.84,140.84,0,0,1,0,48ZM40,128a87.61,87.61,0,0,1,3.33-24H81.84a157.44,157.44,0,0,0,0,48H43.33A87.61,87.61,0,0,1,40,128ZM154,88H102a115.11,115.11,0,0,1,26-45A115.27,115.27,0,0,1,154,88Zm52.33,0H170.71a135.28,135.28,0,0,0-22.3-45.6A88.29,88.29,0,0,1,206.37,88ZM107.59,42.4A135.28,135.28,0,0,0,85.29,88H49.63A88.29,88.29,0,0,1,107.59,42.4ZM49.63,168H85.29a135.28,135.28,0,0,0,22.3,45.6A88.29,88.29,0,0,1,49.63,168Zm98.78,45.6a135.28,135.28,0,0,0,22.3-45.6h35.66A88.29,88.29,0,0,1,148.41,213.6Z"/></svg>',
    'squares-four': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M104,40H56A16,16,0,0,0,40,56v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,104,40Zm0,64H56V56h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,200,40Zm0,64H152V56h48v48Zm-96,32H56a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,104,136Zm0,64H56V152h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,200,136Zm0,64H152V152h48v48Z"/></svg>',
    'file-text': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M213.66,82.34l-56-56A8,8,0,0,0,152,24H56A16,16,0,0,0,40,40V216a16,16,0,0,0,16,16H200a16,16,0,0,0,16-16V88A8,8,0,0,0,213.66,82.34ZM160,51.31,188.69,80H160ZM200,216H56V40h88V88a8,8,0,0,0,8,8h48V216Zm-32-80a8,8,0,0,1-8,8H96a8,8,0,0,1,0-16h64A8,8,0,0,1,168,136Zm0,32a8,8,0,0,1-8,8H96a8,8,0,0,1,0-16h64A8,8,0,0,1,168,168Z"/></svg>',
    'file': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M213.66,82.34l-56-56A8,8,0,0,0,152,24H56A16,16,0,0,0,40,40V216a16,16,0,0,0,16,16H200a16,16,0,0,0,16-16V88A8,8,0,0,0,213.66,82.34ZM160,51.31,188.69,80H160ZM200,216H56V40h88V88a8,8,0,0,0,8,8h48V216Z"/></svg>',
    'layout': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,40H40A16,16,0,0,0,24,56V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V56A16,16,0,0,0,216,40Zm0,16V96H40V56ZM40,112H96v88H40Zm176,88H112V112H216v88Z"/></svg>',
    'copy': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,32H88a8,8,0,0,0-8,8V80H40a8,8,0,0,0-8,8V216a8,8,0,0,0,8,8H168a8,8,0,0,0,8-8V176h40a8,8,0,0,0,8-8V40A8,8,0,0,0,216,32ZM160,208H48V96H160Zm48-48H176V88a8,8,0,0,0-8-8H96V48H208Z"/></svg>',
    'image': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,40H40A16,16,0,0,0,24,56V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V56A16,16,0,0,0,216,40Zm0,16V158.75l-26.07-26.06a16,16,0,0,0-22.63,0l-20,20-44-44a16,16,0,0,0-22.62,0L40,149.37V56ZM40,172l52-52,80,80H40Zm176,28H194.63l-36-36,20-20L216,181.38V200ZM144,100a12,12,0,1,1,12,12A12,12,0,0,1,144,100Z"/></svg>',
    'star': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M239.18,97.26A16.38,16.38,0,0,0,224.92,86l-59-4.76L143.14,26.15a16.36,16.36,0,0,0-30.27,0L90.11,81.23,31.08,86a16.46,16.46,0,0,0-9.37,28.86l45,38.83L53,211.75a16.38,16.38,0,0,0,24.5,17.82L128,198.49l50.53,31.08A16.4,16.4,0,0,0,203,211.75l-13.76-58.07,45-38.83A16.43,16.43,0,0,0,239.18,97.26Zm-15.34,5.47-48.7,42a8,8,0,0,0-2.56,7.91l14.88,62.8a.37.37,0,0,1-.17.48c-.18.14-.23.11-.38,0l-54.72-33.65a8,8,0,0,0-8.38,0L69.09,215.94c-.15.09-.19.12-.38,0a.37.37,0,0,1-.17-.48l14.88-62.8a8,8,0,0,0-2.56-7.91l-48.7-42c-.12-.1-.23-.19-.13-.5s.18-.27.33-.29l63.92-5.16A8,8,0,0,0,103,91.86l24.62-59.61c.08-.17.11-.25.35-.25s.27.08.35.25L153,91.86a8,8,0,0,0,6.75,4.92l63.92,5.16c.15,0,.24,0,.33.29S224,102.63,223.84,102.73Z"/></svg>',
    'books': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M231.65,194.55,198.46,36.75a16,16,0,0,0-19-12.39L132.65,34.42a16.08,16.08,0,0,0-12.3,19l33.19,157.8A16,16,0,0,0,169.16,224a16.25,16.25,0,0,0,3.38-.36l46.81-10.06A16.09,16.09,0,0,0,231.65,194.55ZM136,50.15c0-.06,0-.09,0-.09l46.8-10,3.33,15.87L139.33,66Zm6.62,31.47,46.82-10.05,3.34,15.9L146,97.53Zm6.64,31.57,46.82-10.06,13.3,63.24-46.82,10.06ZM216,197.94l-46.8,10-3.33-15.87L212.67,182,216,197.85C216,197.91,216,197.94,216,197.94ZM104,32H56A16,16,0,0,0,40,48V208a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V48A16,16,0,0,0,104,32ZM56,48h48V64H56Zm0,32h48v96H56Zm48,128H56V192h48v16Z"/></svg>',
    'package': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M223.68,66.15,135.68,18a15.88,15.88,0,0,0-15.36,0l-88,48.17a16,16,0,0,0-8.32,14v95.64a16,16,0,0,0,8.32,14l88,48.17a15.88,15.88,0,0,0,15.36,0l88-48.17a16,16,0,0,0,8.32-14V80.18A16,16,0,0,0,223.68,66.15ZM128,32l80.34,44-29.77,16.3-80.35-44ZM128,120,47.66,76l33.9-18.56,80.34,44ZM40,90l80,43.78v85.79L40,175.82Zm176,85.78h0l-80,43.79V133.82l32-17.51V152a8,8,0,0,0,16,0V107.55L216,90v85.77Z"/></svg>',
    'stack': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M230.91,172A8,8,0,0,1,228,182.91l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,36,169.09l92,53.65,92-53.65A8,8,0,0,1,230.91,172ZM220,121.09l-92,53.65L36,121.09A8,8,0,0,0,28,134.91l96,56a8,8,0,0,0,8.06,0l96-56A8,8,0,1,0,220,121.09ZM24,80a8,8,0,0,1,4-6.91l96-56a8,8,0,0,1,8.06,0l96,56a8,8,0,0,1,0,13.82l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,24,80Zm23.88,0L128,126.74,208.12,80,128,33.26Z"/></svg>',
    'text-aa': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M87.24,52.59a8,8,0,0,0-14.48,0l-64,136a8,8,0,1,0,14.48,6.81L39.9,160h80.2l16.66,35.4a8,8,0,1,0,14.48-6.81ZM47.43,144,80,74.79,112.57,144ZM200,96c-12.76,0-22.73,3.47-29.63,10.32a8,8,0,0,0,11.26,11.36c3.8-3.77,10-5.68,18.37-5.68,13.23,0,24,9,24,20v3.22A42.76,42.76,0,0,0,200,128c-22.06,0-40,16.15-40,36s17.94,36,40,36a42.73,42.73,0,0,0,24-7.25,8,8,0,0,0,16-.75V132C240,112.15,222.06,96,200,96Zm0,88c-13.23,0-24-9-24-20s10.77-20,24-20,24,9,24,20S213.23,184,200,184Z"/></svg>',
    'user': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M230.92,212c-15.23-26.33-38.7-45.21-66.09-54.16a72,72,0,1,0-73.66,0C63.78,166.78,40.31,185.66,25.08,212a8,8,0,1,0,13.85,8c18.84-32.56,52.14-52,89.07-52s70.23,19.44,89.07,52a8,8,0,1,0,13.85-8ZM72,96a56,56,0,1,1,56,56A56.06,56.06,0,0,1,72,96Z"/></svg>',
    'users-three': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M244.8,150.4a8,8,0,0,1-11.2-1.6A51.6,51.6,0,0,0,192,128a8,8,0,0,1-7.37-4.89,8,8,0,0,1,0-6.22A8,8,0,0,1,192,112a24,24,0,1,0-23.24-30,8,8,0,1,1-15.5-4A40,40,0,1,1,219,117.51a67.94,67.94,0,0,1,27.43,21.68A8,8,0,0,1,244.8,150.4ZM190.92,212a8,8,0,1,1-13.84,8,57,57,0,0,0-98.16,0,8,8,0,1,1-13.84-8,72.06,72.06,0,0,1,33.74-29.92,48,48,0,1,1,58.36,0A72.06,72.06,0,0,1,190.92,212ZM128,176a32,32,0,1,0-32-32A32,32,0,0,0,128,176ZM72,120a8,8,0,0,0-8-8A24,24,0,1,1,87.24,82a8,8,0,1,0,15.5-4A40,40,0,1,0,37,117.51,67.94,67.94,0,0,0,9.6,139.19a8,8,0,1,0,12.8,9.61A51.6,51.6,0,0,1,64,128,8,8,0,0,0,72,120Z"/></svg>',
    'text-t': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M208,56V88a8,8,0,0,1-16,0V64H136V192h24a8,8,0,0,1,0,16H96a8,8,0,0,1,0-16h24V64H64V88a8,8,0,0,1-16,0V56a8,8,0,0,1,8-8H200A8,8,0,0,1,208,56Z"/></svg>',
    'map-pin': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M128,64a40,40,0,1,0,40,40A40,40,0,0,0,128,64Zm0,64a24,24,0,1,1,24-24A24,24,0,0,1,128,128Zm0-112a88.1,88.1,0,0,0-88,88c0,31.4,14.51,64.68,42,96.25a254.19,254.19,0,0,0,41.45,38.3,8,8,0,0,0,9.18,0A254.19,254.19,0,0,0,174,200.25c27.45-31.57,42-64.85,42-96.25A88.1,88.1,0,0,0,128,16Zm0,206c-16.53-13-72-60.75-72-118a72,72,0,0,1,144,0C200,161.23,144.53,209,128,222Z"/></svg>',
    'music-note': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M210.3,56.34l-80-24A8,8,0,0,0,120,40V148.26A48,48,0,1,0,136,184V98.75l69.7,20.91A8,8,0,0,0,216,112V64A8,8,0,0,0,210.3,56.34ZM88,216a32,32,0,1,1,32-32A32,32,0,0,1,88,216ZM200,101.25l-64-19.2V50.75L200,70Z"/></svg>',
    'shopping-bag': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,40H40A16,16,0,0,0,24,56V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V56A16,16,0,0,0,216,40Zm0,160H40V56H216V200ZM176,88a48,48,0,0,1-96,0,8,8,0,0,1,16,0,32,32,0,0,0,64,0,8,8,0,0,1,16,0Z"/></svg>',
    'chat-circle-text': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M168,112a8,8,0,0,1-8,8H96a8,8,0,0,1,0-16h64A8,8,0,0,1,168,112Zm-8,24H96a8,8,0,0,0,0,16h64a8,8,0,0,0,0-16Zm72-8A104,104,0,0,1,79.12,219.82L45.07,231.17a16,16,0,0,1-20.24-20.24l11.35-34.05A104,104,0,1,1,232,128Zm-16,0A88,88,0,1,0,51.81,172.06a8,8,0,0,1,.66,6.54L40,216,77.4,203.53a7.85,7.85,0,0,1,2.53-.42,8,8,0,0,1,4,1.08A88,88,0,0,0,216,128Z"/></svg>',
    'book-open': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M232,48H160a40,40,0,0,0-32,16A40,40,0,0,0,96,48H24a8,8,0,0,0-8,8V200a8,8,0,0,0,8,8H96a24,24,0,0,1,24,24,8,8,0,0,0,16,0,24,24,0,0,1,24-24h72a8,8,0,0,0,8-8V56A8,8,0,0,0,232,48ZM96,192H32V64H96a24,24,0,0,1,24,24V200A39.81,39.81,0,0,0,96,192Zm128,0H160a39.81,39.81,0,0,0-24,8V88a24,24,0,0,1,24-24h64Z"/></svg>',
    'graduation-cap': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M251.76,88.94l-120-64a8,8,0,0,0-7.52,0l-120,64a8,8,0,0,0,0,14.12L32,117.87v48.42a15.91,15.91,0,0,0,4.06,10.65C49.16,191.53,78.51,216,128,216a130,130,0,0,0,48-8.76V240a8,8,0,0,0,16,0V199.51a115.63,115.63,0,0,0,27.94-22.57A15.91,15.91,0,0,0,224,166.29V117.87l27.76-14.81a8,8,0,0,0,0-14.12ZM128,200c-43.27,0-68.72-21.14-80-33.71V126.4l76.24,40.66a8,8,0,0,0,7.52,0L176,143.47v46.34C163.4,195.69,147.52,200,128,200Zm80-33.75a97.83,97.83,0,0,1-16,14.25V134.93l16-8.53ZM188,118.94l-.22-.13-56-29.87a8,8,0,0,0-7.52,14.12L171,128l-43,22.93L25,96,128,41.07,231,96Z"/></svg>',
    'article': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M216,40H40A16,16,0,0,0,24,56V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V56A16,16,0,0,0,216,40Zm0,160H40V56H216V200ZM184,96a8,8,0,0,1-8,8H80a8,8,0,0,1,0-16h96A8,8,0,0,1,184,96Zm0,32a8,8,0,0,1-8,8H80a8,8,0,0,1,0-16h96A8,8,0,0,1,184,128Zm0,32a8,8,0,0,1-8,8H80a8,8,0,0,1,0-16h96A8,8,0,0,1,184,160Z"/></svg>',
    'link': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" fill="currentColor"><path d="M240,88.23a54.43,54.43,0,0,1-16,37L189.25,160a54.27,54.27,0,0,1-38.63,16h-.05A54.63,54.63,0,0,1,96,119.84a8,8,0,0,1,16,.45A38.62,38.62,0,0,0,150.58,160h0a38.39,38.39,0,0,0,27.31-11.31l34.75-34.75a38.63,38.63,0,0,0-54.63-54.63l-11,11A8,8,0,0,1,135.7,59l11-11A54.65,54.65,0,0,1,224,48,54.86,54.86,0,0,1,240,88.23ZM109,185.66l-11,11A38.41,38.41,0,0,1,70.6,208h0a38.63,38.63,0,0,1-27.29-65.94L78,107.31A38.63,38.63,0,0,1,144,135.71a8,8,0,0,0,16,.45A54.86,54.86,0,0,0,144,96a54.65,54.65,0,0,0-77.27,0L32,130.75A54.62,54.62,0,0,0,70.56,224h0a54.28,54.28,0,0,0,38.64-16l11-11A8,8,0,0,0,109,185.66Z"/></svg>',
  };
  const TOOL_GLYPH = { library: 'code', extension: 'puzzle-piece', 'AI model': 'cpu', app: 'app-window' };
  const RESOURCE_GLYPH = {
    plugin: 'puzzle-piece', widget: 'squares-four', file: 'file', template: 'layout',
    component: 'copy', pen: 'code', mockup: 'image', 'icon set': 'star',
    'reading list': 'books', library: 'package',
  };
  // Every other imageless card, text-only ones included: its kind's glyph (Mac kindGlyph).
  const KIND_GLYPH = {
    typeface: 'text-aa', website: 'globe', individual: 'user', studio: 'users-three',
    foundry: 'text-t', place: 'map-pin', music: 'music-note', product: 'shopping-bag',
    post: 'chat-circle-text', book: 'book-open', course: 'graduation-cap', article: 'article',
    tool: 'globe', resource: 'stack',
  };
  // Tool / Resource with metadata → its subtype glyph; null for other kinds.
  function glyphTileFor(item) {
    if (item.kind !== 'tool' && item.kind !== 'resource') return null;
    const m = window.StelloPanel.metaOf(item);
    if (!m) return null;
    const icon = item.kind === 'tool'
      ? (TOOL_GLYPH[m.subtype] || 'globe')
      : (RESOURCE_GLYPH[m.subtype] || 'stack');
    return { icon };
  }
  function glyphTileHTML(iconName, vtName) {
    return `<div class="card-glyph-tile" style="view-transition-name:${vtName}"><span class="card-glyph" aria-hidden="true">${GLYPH_SVG[iconName] || GLYPH_SVG.link}</span></div>`;
  }

  // A cover that fails to load (missing in storage) shows the neutral icon tile, as an
  // imageless card does, never an empty or tinted box.
  window.stelloCoverFailed = function (img) {
    const area = img.parentElement;
    const card = img.closest('.card');
    if (!area || !card) return;
    const vt = img.style.viewTransitionName || '';
    img.outerHTML = glyphTileHTML(img.dataset.glyph || 'link', vt);
    card.classList.remove('card-visual');
    card.classList.add('card-glyph-card');
    area.querySelectorAll('.card-badges').forEach(n => n.remove());
  };

  // Cover for a canvas card: the grid's image, or its neutral icon tile.
  function canvasThumbHTML(item) {
    const glyph = glyphTileFor(item);
    const isNote = (!item.kind || item.kind === 'link') && !item.source_url;
    const glyphName = glyph ? glyph.icon : (isNote ? 'file-text' : (KIND_GLYPH[item.kind] || 'link'));
    if (item.has_image && item.image_path) {
      const dims = (item.image_width && item.image_height) ? ` width="${item.image_width}" height="${item.image_height}"` : '';
      return `<img class="card-thumb" src="${escHtml(item.image_path)}" alt=""${dims} loading="lazy" draggable="false" onerror="this.outerHTML=window.stelloGlyphHTML('${glyphName}')">`;
    }
    return glyphTileHTML(glyphName, 'none');
  }
  window.stelloGlyphHTML = (name) => glyphTileHTML(name, 'none');

  function renderCard(item, idx) {
    let thumbHtml;
    const hasImage = item.has_image && item.image_path;
    const vtName = `card-${cssSlug(item.slug)}`;

    // The icon an imageless card shows; also the fallback when a cover fails to load.
    const glyph = glyphTileFor(item);
    const isNote = (!item.kind || item.kind === 'link') && !item.source_url;
    const glyphName = glyph ? glyph.icon : (isNote ? 'file-text' : (KIND_GLYPH[item.kind] || 'link'));

    if (hasImage) {
      // Emit width/height when known so the browser reserves the exact slot
      // before the image loads — eliminates the column-count reflow that
      // can otherwise visually fragment cards across columns. Falls back to
      // the CSS aspect-ratio: auto rule for items that predate dimension
      // capture.
      const dims = (item.image_width && item.image_height)
        ? ` width="${item.image_width}" height="${item.image_height}"` : '';
      thumbHtml = `<img class="card-thumb" src="${item.image_path}" alt=""${dims} loading="lazy" style="view-transition-name:${vtName}" data-glyph="${glyphName}" onerror="window.stelloCoverFailed && window.stelloCoverFailed(this)">`;
    } else {
      // Every imageless card, text-only ones included (Arjun, 11 Nov 2026): one neutral
      // tile with its dominant category glyph. Link-less notes get a note glyph.
      thumbHtml = glyphTileHTML(glyphName, vtName);
    }

    const { urlPill, reviewBadge } = cardChrome(item);
    const kindLine = window.StelloPanel.kindLineFor(item);

    const cardClass = (hasImage ? ' card-visual' : ' card-glyph-card') + (GridSelect.has(item.slug) ? ' is-selected' : '');

    // Off-screen cards skip layout and paint (content-visibility in
    // style.css); this is the size they hold until first drawn.
    const estH = Math.round(estimateCardHeight(item));
    return `<div class="card${cardClass}" data-slug="${item.slug}" data-render-sig="${cardRenderSig(item)}" tabindex="-1" style="contain-intrinsic-block-size:auto ${estH}px">
      <div class="card-visual-area">
        ${thumbHtml}
        <div class="card-title-badge">${escHtml(item.title || '')}${kindLine ? `<span class="card-kind-line">${escHtml(kindLine)}</span>` : ''}</div>
        ${hasImage ? postBadgesHTML(item) : ''}
        ${reviewBadge}
        ${urlPill}
      </div>
    </div>`;
  }

  // A card's URL pill and review badge (the grid card, and the calendar's
  // screen-size layer in timegrid.js).
  function cardChrome(item) {
    // URL pill — bottom-right. Default: 20% color bg + white text.
    // Hover: fully opaque bg + color-tinted text (or dark if no color tag).
    const pillColor = dominantColor(item);
    const hasColorTag = pillColor !== '#ffffff';
    const pillBg = hasColorTag ? hexToRgba(pillColor, 0.2) : 'rgba(255, 255, 255, 0.2)';
    const pillBgHover = '#ffffff';
    const pillColorHover = hasColorTag ? pillColor : '#1a1a17';
    const linkLabel = window.StelloPanel.displayLink(item);
    const urlPill = linkLabel
      ? `<a class="card-url-pill"${item.source_url ? ` href="${escHtml(item.source_url).replace(/"/g, '&quot;')}" target="_blank" rel="noopener"` : ''} style="--pill-bg:${pillBg};--pill-bg-hover:${pillBgHover};--pill-color-hover:${pillColorHover}" onclick="event.stopPropagation()">${escHtml(linkLabel)}</a>`
      : '';
    const reviewBadge = isAwaitingReview(item)
      ? `<span class="card-review-badge" style="--pill-bg:${pillBg}" title="Awaiting review" aria-label="Awaiting review">${icon('eye')}<span class="card-review-label">Review</span></span>`
      : '';
    return { urlPill, reviewBadge };
  }

  // Format date as "16 Jun 2026"
  function formatHumanDate(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (isNaN(d.getTime())) return '';
    const MONTHS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return `${d.getDate()} ${MONTHS[d.getMonth()]} ${d.getFullYear()}`;
  }

  // Format week as "W16 2026" (ISO week)
  function formatWeekTag(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (isNaN(d.getTime())) return '';
    return `W${String(getISOWeek(d)).padStart(2, '0')} ${d.getFullYear()}`;
  }

  // ==== Item detail panel — exact copy of the Mac app's panel ==============
  // Card for card, the same as apple/…/Views/CardSubcards.swift (Arjun's
  // call, 2026-11-07: "exact Mac copy", no web-only extras). The layout and
  // the "every value shows once" rules live in panel-layout.js
  // (window.StelloPanel); this file only turns its cards into HTML and wires
  // the few edits the Mac panel allows: set cover, add image, accept /
  // dismiss a why-save suggestion, remove an AI tag, remove a snippet, Enrich.

  // Which image the open panel is previewing (client only; cover is server truth).
  const panelPreview = { slug: null, path: null };

  function panelLayoutFor(item) {
    const folders = window.StelloFolders ? window.StelloFolders.foldersFor(item.id) : [];
    return window.StelloPanel.layout(item, { resolveSlug: (s) => !!itemsBySlug[s], folders });
  }

  function subCardHTML(title, inner, extraClass) {
    return `<section class="sub-card${extraClass ? ' ' + extraClass : ''}">
      ${title ? `<h3 class="sub-card-title">${escHtml(title)}</h3>` : ''}
      ${inner}
    </section>`;
  }

  function factsBodyHTML(rows) {
    return `<dl class="sub-facts">${rows.map(r => `<div class="sub-fact">
      <dt>${escHtml(r.label)}</dt>
      <dd>${r.folder
        ? `<button type="button" class="sub-fact-link js-folder-path" data-path="${escAttr(r.value + (r.folder.path ? '/' + r.folder.path : ''))}" title="${escAttr(r.value + (r.folder.path ? '/' + r.folder.path : ''))}">${escHtml(r.value)}</button>`
        : r.url
        ? `<a href="${escAttr(r.url)}" target="_blank" rel="noopener" title="${escAttr(r.url)}">${escHtml(r.value)}</a>`
        : escHtml(r.value)}</dd>
    </div>`).join('')}</dl>`;
  }

  function chipsBodyHTML(chips, caption) {
    return `${caption ? `<div class="sub-caption">${escHtml(caption)}</div>` : ''}
      ${chips.length ? `<div class="sub-chips">${chips.map(c => `<span class="sub-chip">${escHtml(c)}</span>`).join('')}</div>` : ''}`;
  }

  function refsBodyHTML(refs) {
    return `<div class="sub-chips">${refs.map(r => {
      const target = r.slug && itemsBySlug[r.slug] ? r.slug : null;
      return target
        ? `<button type="button" class="sub-ref js-open-ref" data-slug="${escAttr(target)}">${escHtml(r.name)}</button>`
        : `<span class="sub-ref">${escHtml(r.name)}</span>`;
    }).join('')}</div>`;
  }

  function imagesWithRoles(item, roles) {
    return (item.images || []).filter(i => i && i.path && roles.includes(i.role || 'cover'));
  }

  // Main image + thumbnails, no edits (typed panels' top media and galleries).
  function galleryBodyHTML(item, images, height, showThumbs, key) {
    const shown = (panelPreview.slug === item.slug && images.find(i => i.path === panelPreview.path)) || images[0];
    return `<div class="sub-gallery" data-gallery="${escAttr(key)}">
      <div class="sub-gallery-main" style="height:${height}px"><img src="${escAttr(shown.path)}" alt="${escAttr(shown.label || '')}"></div>
      ${showThumbs && images.length > 1 ? `<div class="sub-thumbs">${images.map(img =>
        `<button type="button" class="sub-thumb js-preview${img.path === shown.path ? ' is-active' : ''}" data-path="${escAttr(img.path)}"><img src="${escAttr(img.path)}" alt=""></button>`
      ).join('')}</div>` : ''}
    </div>`;
  }

  // The Mac DetailImageStrip: cover (or a tinted placeholder), "Set as cover"
  // on a non-cover preview, thumbnails with a cover dot, and an Add tile.
  function imageStripHTML(item) {
    const images = (item.images || []).filter(i => i && i.path);
    const seeded = images.length === 0 && item.image_path
      ? [{ path: item.image_path, source: 'og', is_primary: true }] : images;
    const cover = seeded.find(i => i.is_primary) || seeded[0] || null;
    const shown = (panelPreview.slug === item.slug && seeded.find(i => i.path === panelPreview.path)) || cover;
    const hues = [18, 80, 38, 140, 25, 45, 12, 100];
    let h = 0; for (const ch of item.slug || '') h = (h * 31 + ch.charCodeAt(0)) | 0;
    const hue = hues[Math.abs(h) % hues.length];
    const main = shown
      ? `<img src="${escAttr(shown.path)}" alt="">`
      : `<div class="sub-strip-placeholder" style="--hue:${hue}"></div>`;
    const setCover = shown && cover && shown.path !== cover.path
      ? `<button type="button" class="sub-set-cover js-set-cover" data-path="${escAttr(shown.path)}">${icon('crosshair')}Set as cover</button>` : '';
    const thumbs = seeded.map(img => `<button type="button" class="sub-thumb js-preview${shown && img.path === shown.path ? ' is-active' : ''}" data-path="${escAttr(img.path)}" aria-label="${img === cover ? 'Cover image' : 'Image thumbnail'}">
        <img src="${escAttr(img.path)}" alt="">${img === cover ? '<span class="sub-cover-dot"></span>' : ''}
      </button>`).join('');
    return `<div class="sub-strip">
      <div class="sub-strip-main${shown ? '' : ' is-empty'}">${main}${setCover}</div>
      <div class="sub-thumbs">${thumbs}
        <label class="sub-thumb sub-add-tile" aria-label="Add image">${icon('plus')}<span>Add</span>
          <input type="file" accept="image/*" class="sr-only">
        </label>
      </div>
    </div>`;
  }

  function topImagesHTML(item, panel) {
    const typed = panel.isTyped ? imagesWithRoles(item, panel.topRoles) : [];
    const inner = typed.length
      ? galleryBodyHTML(item, typed, 220, true, 'top')
      : imageStripHTML(item);
    return `<section class="sub-card is-bleed is-full">${inner}</section>`;
  }

  function headerCardHTML(h) {
    return subCardHTML('', `<div class="sub-header">
      <h2 class="sub-header-title">${escHtml(h.title)}</h2>
      ${h.kindLine ? `<div class="sub-kind-line">${escHtml(h.kindLine)}</div>` : ''}
      ${h.showsAIArtBadge ? '<span class="sub-badge">AI art</span>' : ''}
      ${h.mainText ? `<div class="sub-main-text">
        ${h.mainIsAISummary ? '<div class="sub-ai-label">AI summary</div>' : ''}
        <p>${escHtml(h.mainText)}</p>
      </div>` : ''}
      ${h.extraTexts.map(t => `<p class="sub-extra-text">${escHtml(t)}</p>`).join('')}
    </div>`, 'is-full');
  }

  function notesBody(item) {
    if (!item.body_markdown) return '';
    const body = stripSections(item.body_markdown, [
      'Summary', 'Key Details', 'Visual Assets', 'Key Snippets', 'What Makes It Work',
    ]);
    return body ? renderMarkdown(body) : '';
  }

  function cardHTML(item, c) {
    switch (c.type) {
      case 'facts':
        return c.rows.length ? subCardHTML(c.title, factsBodyHTML(c.rows)) : '';
      case 'chips':
        return c.chips.length || c.caption ? subCardHTML(c.title, chipsBodyHTML(c.chips, c.caption)) : '';
      case 'refs':
        return subCardHTML(c.title, refsBodyHTML(c.refs));
      case 'text':
        return subCardHTML(c.title, `<p class="sub-text">${escHtml(c.text)}</p>`);
      case 'gallery': {
        const imgs = imagesWithRoles(item, c.roles);
        return imgs.length ? subCardHTML(c.title, galleryBodyHTML(item, imgs, 140, false, c.title)) : '';
      }
      case 'faqs':
        return subCardHTML(c.title, `<div class="sub-faqs">${c.items.map(f =>
          `<details><summary>${escHtml(f.question)}</summary><p>${escHtml(f.answer)}</p></details>`).join('')}</div>`);
      case 'chipsFacts':
      case 'github':
        return subCardHTML(c.title, (c.type === 'github'
          ? factsBodyHTML(c.rows) + (c.chips.length ? chipsBodyHTML(c.chips) : '')
          : (c.chips.length ? chipsBodyHTML(c.chips) : '') + (c.rows.length ? factsBodyHTML(c.rows) : '')));
      case 'tracklist':
        return subCardHTML(c.title, `<ol class="sub-tracks">${c.tracks.map(t =>
          `<li><span>${escHtml(t.name)}</span>${t.duration ? `<span class="sub-track-time">${t.duration}</span>` : ''}</li>`).join('')}</ol>`);
      case 'aiArt':
        return subCardHTML(c.title, `<dl class="sub-facts">
          ${c.model ? `<div class="sub-fact"><dt>Model</dt><dd>${escHtml(c.model)}</dd></div>` : ''}
          ${c.prompt ? `<div class="sub-fact sub-fact-copy"><div><dt>${escHtml(c.promptLabel)}</dt><dd>${escHtml(c.prompt)}</dd></div>
            <button type="button" class="sub-icon-btn js-copy-prompt" data-text="${escAttr(c.prompt)}" title="Copy prompt" aria-label="Copy prompt">${icon('copy')}</button></div>` : ''}
        </dl>`);
      case 'notes': {
        const html = notesBody(item);
        return html ? subCardHTML('Notes', `<div class="sub-notes">${html}</div>`) : '';
      }
      default: return '';
    }
  }

  function humanizeReason(r) {
    return String(r || '').replace(/[-_]/g, ' ').replace(/\b\w/g, c => c.toUpperCase());
  }

  // Why save? — the enrichment's suggested reasons not yet accepted.
  function whySavedSuggestions(item) {
    const reasons = (item.enrichment_candidates && Array.isArray(item.enrichment_candidates.reasons))
      ? item.enrichment_candidates.reasons : [];
    const have = new Set((item.tags || []).map(t => String(t.tag).toLowerCase()));
    return reasons.filter(r => r && !have.has(String(r).toLowerCase()));
  }

  function enrichmentCardsHTML(item, panel) {
    const S = window.StelloPanel;
    const tags = S.visibleTags(item.tags, panel);
    const snippets = S.visibleSnippets(item.snippets, panel);
    const suggestions = whySavedSuggestions(item);
    let out = '';

    if (suggestions.length) {
      out += subCardHTML('Why save?', `<div class="sub-chips">${suggestions.map(s => `<span class="sub-why">
        <button type="button" class="js-accept-reason" data-reason="${escAttr(s)}" aria-label="Accept ${escAttr(humanizeReason(s))}">${escHtml(humanizeReason(s))}</button>
        <button type="button" class="js-dismiss-reason" data-reason="${escAttr(s)}" aria-label="Dismiss suggestion">${icon('x')}</button>
      </span>`).join('')}</div>`);
    }

    if (tags.length) {
      out += subCardHTML('Tags', `<div class="sub-chips">${tags.map(t => {
        const ai = t.source === 'ai';
        return `<span class="sub-tag${ai ? ' is-ai' : ''}" style="opacity:${Math.max(0.55, Number(t.weight) || 0)}">
          ${ai ? '<span class="sub-tag-dot"></span>' : ''}${escHtml(t.tag)}
          ${ai ? `<button type="button" class="js-remove-tag" data-tag="${escAttr(t.tag)}" data-category="${escAttr(t.category)}" aria-label="Remove tag">${icon('x')}</button>` : ''}
        </span>`;
      }).join('')}</div>`);
    }

    if (panel.kind !== 'post') {
      const linkEmpty = panel.kind === 'link' && !panel.header.mainText && !notesBody(item)
        && !tags.length && !suggestions.length;
      if (snippets.length) {
        out += subCardHTML('Key snippets', `<div class="sub-snippets">${snippets.map(s => `<div class="sub-snippet" data-index="${s.index}">
          <p>${escHtml(s.text)}</p>
          <button type="button" class="js-remove-snippet" aria-label="Remove snippet">${icon('x')}</button>
        </div>`).join('')}</div>`);
      } else if (linkEmpty) {
        out += subCardHTML('Key snippets', '<div class="sub-empty">No snippets yet.</div>');
      }
    }

    if (item.enrichment_status !== 'pending') {
      out += subCardHTML('Actions', `<button type="button" class="sub-enrich js-enrich">${icon('sparkle')}Enrich</button>
        ${item.enrichment_error ? `<div class="sub-error">${icon('warning')}${escHtml(item.enrichment_error)}</div>` : ''}`);
    }
    return out;
  }

  // The whole panel body: top images, header, Summary, the kind's cards,
  // then Why save? / Tags / Key snippets / Actions.
  function buildPanelBodyHTML(item) {
    const panel = panelLayoutFor(item);
    return `<div class="sub-grid">
      ${topImagesHTML(item, panel)}
      ${headerCardHTML(panel.header)}
      ${panel.cards.map(c => cardHTML(item, c)).join('')}
      ${enrichmentCardsHTML(item, panel)}
    </div>`;
  }

  function escAttr(str) {
    return String(str == null ? '' : str).replace(/[&<>"']/g, c =>
      ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])
    );
  }

  // Re-render the open panel body from itemsBySlug, keeping scroll.
  function rerenderPanelBody(bodyEl, item) {
    const html = buildPanelBodyHTML(item);
    if (bodyEl.dataset.html === html) return;
    const top = bodyEl.scrollTop;
    bodyEl.innerHTML = html;
    bodyEl.dataset.html = html;
    bodyEl.scrollTop = top;
  }

  // Wires the panel body once (delegated, so re-renders keep working).
  function bindPanelBody(bodyEl, slug) {
    if (!bodyEl || bodyEl.dataset.bound) return;
    bodyEl.dataset.bound = '1';
    const refresh = (updated) => { if (updated) rerenderPanelBody(bodyEl, updated); };

    bodyEl.addEventListener('click', async (e) => {
      const item = itemsBySlug[slug];
      if (!item) return;
      const t = e.target;

      const preview = t.closest('.js-preview');
      if (preview) {
        panelPreview.slug = slug; panelPreview.path = preview.dataset.path;
        rerenderPanelBody(bodyEl, item);
        return;
      }
      // Folder row: the browser can't open Finder, so it copies the file's path
      // inside the folder (Arjun's pick, Nov 28 2026).
      const folderPath = t.closest('.js-folder-path');
      if (folderPath) {
        try { await navigator.clipboard.writeText(folderPath.dataset.path); showToast('Path copied'); }
        catch { showToast(folderPath.dataset.path); }
        return;
      }
      const setCover = t.closest('.js-set-cover');
      if (setCover) {
        refresh(await postItemUpdate(slug, { primary_image_path: setCover.dataset.path }));
        return;
      }
      const ref = t.closest('.js-open-ref');
      if (ref) { PanelManager.open(ref.dataset.slug); return; }

      const accept = t.closest('.js-accept-reason');
      if (accept) { refresh(await postItemUpdate(slug, { add_intents: [accept.dataset.reason] })); return; }
      const dismiss = t.closest('.js-dismiss-reason');
      if (dismiss) { refresh(await postItemUpdate(slug, { dismiss_reasons: [dismiss.dataset.reason] })); return; }

      const rmTag = t.closest('.js-remove-tag');
      if (rmTag) {
        refresh(await postItemUpdate(slug, { removed_tags: [{ tag: rmTag.dataset.tag, category: rmTag.dataset.category }] }));
        return;
      }
      const rmSnip = t.closest('.js-remove-snippet');
      if (rmSnip) {
        const idx = Number(rmSnip.closest('.sub-snippet')?.dataset.index);
        if (idx >= 0) refresh(await postItemUpdate(slug, { removed_snippet_ids: [idx] }));
        return;
      }
      const copy = t.closest('.js-copy-prompt');
      if (copy) {
        try { await navigator.clipboard.writeText(copy.dataset.text); showToast('Prompt copied'); } catch { /* blocked */ }
        return;
      }
      if (t.closest('.js-enrich')) enrichItem(slug);
    });

    bodyEl.addEventListener('change', async (e) => {
      if (!e.target.matches('.sub-add-tile input[type="file"]')) return;
      const file = e.target.files && e.target.files[0];
      e.target.value = '';
      if (!file) return;
      const base64 = await fileToBase64(file);
      if (!base64) return;
      const updated = await postItemUpdate(slug, {
        manual_image_upload: { base64, mime: file.type || 'image/jpeg' },
      });
      if (updated) {
        const newest = [...updated.images].reverse().find(i => i.source === 'manual');
        if (newest) { panelPreview.slug = slug; panelPreview.path = newest.path; }
        rerenderPanelBody(bodyEl, updated);
      }
    });
  }

  async function postItemUpdate(slug, payload) {
    try {
      const res = await apiFetch('/api/item-update', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ slug, ...payload }),
      });
      if (!res.ok) return null;
      const data = await res.json();
      const next = normalizeItem({ ...(itemsBySlug[slug] || {}), ...data });
      itemsBySlug[slug] = next;
      const i = allItems.findIndex(x => x.slug === slug);
      if (i >= 0) allItems[i] = next;
      folderWrite(next);
      const card = document.querySelector(`.card[data-slug="${CSS.escape(slug)}"]`);
      const thumb = card && card.querySelector('.card-thumb');
      if (thumb && next.image_path) thumb.src = next.image_path;
      return next;
    } catch (err) {
      console.warn('postItemUpdate failed', slug, err.message);
      return null;
    }
  }

  function fileToBase64(file) {
    return new Promise((resolve) => {
      const reader = new FileReader();
      reader.onload = () => {
        const dataUrl = reader.result || '';
        const comma = dataUrl.indexOf(',');
        resolve(comma >= 0 ? dataUrl.slice(comma + 1) : null);
      };
      reader.onerror = () => resolve(null);
      reader.readAsDataURL(file);
    });
  }

  // ==== Card context menu — the Mac card's right-click menu ================
  // Same items, same order as ItemCardView.swift `cardContextMenu`: Open,
  // Enrich, Share, Copy Link, Copy ▸ (Title / Details (Markdown) / Image),
  // Download ▸ (Markdown / Image / Full Item), Delete.

  async function enrichItem(slug) {
    showToast('Enriching…');
    try {
      const res = await apiFetch('/api/reenrich', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ slug }),
      });
      if (!res.ok) throw new Error('Enrich request failed');
      pollForEnrichment(slug);
    } catch (err) {
      showToast('Enrich failed: ' + (err.message || 'unknown'));
    }
  }

  async function deleteItem(slug, opts) {
    const quiet = opts && opts.quiet;
    try {
      const res = await apiFetch('/api/item-delete', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ slug }),
      });
      if (!res.ok) throw new Error('Delete failed');
      if (PanelManager.getOpenSlug() === slug) PanelManager.close();
      const card = document.querySelector(`.card[data-slug="${CSS.escape(slug)}"]`);
      if (card) card.remove();
      const idx = allItems.findIndex(i => i.slug === slug);
      const gone = idx >= 0 ? allItems[idx] : itemsBySlug[slug];
      if (idx >= 0) allItems.splice(idx, 1);
      delete itemsBySlug[slug];
      if (gone && window.StelloFolders && window.StelloFolders.supported) window.StelloFolders.itemDeleted(gone.id);
      renderStats();
      GridSelect.forget(slug);
      if (!quiet) showToast('Deleted');
      return true;
    } catch (err) {
      if (!quiet) showToast('Delete failed: ' + (err.message || 'unknown'));
      return false;
    }
  }

  function exportBaseName(item) {
    const base = (item.slug || item.title || '').replace(/\//g, '-').trim();
    return base || 'item';
  }

  // The Mac `markdownExport()`: title, summary, URL / domain / saved / tags, notes.
  function itemMarkdown(item) {
    const lines = [];
    if (item.title) lines.push(`# ${item.title}`, '');
    if (item.summary) lines.push(item.summary, '');
    const meta = [];
    if (item.source_url) meta.push(`- **URL:** ${item.source_url}`);
    if (item.domain) meta.push(`- **Domain:** ${item.domain}`);
    const saved = item.added_at ? new Date(item.added_at) : null;
    if (saved && !isNaN(saved)) {
      meta.push(`- **Saved:** ${saved.toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })}`);
    }
    const tagNames = (item.tags || []).map(t => t.tag).filter(Boolean);
    if (tagNames.length) meta.push(`- **Tags:** ${tagNames.join(', ')}`);
    if (meta.length) lines.push(...meta, '');
    const snippets = (item.snippets || []).filter(s => s && s.text);
    if (snippets.length) {
      lines.push('## Notes', '');
      for (const s of snippets) lines.push(`- ${s.text}`);
    }
    return lines.join('\n').trim();
  }

  async function copyText(text, label) {
    try { await navigator.clipboard.writeText(text); showToast(`${label} copied`); }
    catch { showToast('Copy failed'); }
  }

  async function fetchBlob(path) {
    const res = await fetch(path, { credentials: 'same-origin' });
    if (!res.ok) throw new Error('Image fetch failed');
    return res.blob();
  }

  // The clipboard takes PNG everywhere; other types are re-encoded through a canvas.
  async function toPngBlob(blob) {
    if (blob.type === 'image/png') return blob;
    const bmp = await createImageBitmap(blob);
    const canvas = document.createElement('canvas');
    canvas.width = bmp.width; canvas.height = bmp.height;
    canvas.getContext('2d').drawImage(bmp, 0, 0);
    return new Promise((resolve, reject) => canvas.toBlob(b => (b ? resolve(b) : reject(new Error('encode'))), 'image/png'));
  }

  async function copyImage(item) {
    try {
      const png = await toPngBlob(await fetchBlob(item.image_path));
      await navigator.clipboard.write([new ClipboardItem({ 'image/png': png })]);
      showToast('Image copied');
    } catch { showToast('Copy image failed'); }
  }

  function downloadBlob(blob, filename) {
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url; a.download = filename;
    document.body.appendChild(a); a.click(); a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  function imageExt(blob) {
    const t = ((blob.type || '').split('/')[1] || 'png').split('+')[0];
    return t === 'jpeg' ? 'jpg' : t.replace(/[^a-z0-9]/gi, '') || 'png';
  }

  async function downloadImage(item) {
    try {
      const blob = await fetchBlob(item.image_path);
      downloadBlob(blob, `${exportBaseName(item)}.${imageExt(blob)}`);
    } catch { showToast('Download failed'); }
  }

  // ---- Minimal zip writer (stored, no compression) for "Download Full Item" ----
  const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
      let c = n;
      for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
      t[n] = c >>> 0;
    }
    return t;
  })();
  function crc32(bytes) {
    let c = 0xFFFFFFFF;
    for (let i = 0; i < bytes.length; i++) c = CRC_TABLE[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
    return (c ^ 0xFFFFFFFF) >>> 0;
  }
  function zipFiles(files) {
    const enc = new TextEncoder();
    const parts = [];
    const central = [];
    let offset = 0;
    for (const f of files) {
      const name = enc.encode(f.name);
      const data = f.data;
      const crc = crc32(data);
      const local = new DataView(new ArrayBuffer(30));
      local.setUint32(0, 0x04034b50, true); local.setUint16(4, 20, true); local.setUint16(6, 0x0800, true);
      local.setUint32(14, crc, true); local.setUint32(18, data.length, true); local.setUint32(22, data.length, true);
      local.setUint16(26, name.length, true);
      parts.push(new Uint8Array(local.buffer), name, data);
      const cen = new DataView(new ArrayBuffer(46));
      cen.setUint32(0, 0x02014b50, true); cen.setUint16(4, 20, true); cen.setUint16(6, 20, true); cen.setUint16(8, 0x0800, true);
      cen.setUint32(16, crc, true); cen.setUint32(20, data.length, true); cen.setUint32(24, data.length, true);
      cen.setUint16(28, name.length, true); cen.setUint32(42, offset, true);
      central.push(new Uint8Array(cen.buffer), name);
      offset += 30 + name.length + data.length;
    }
    const cenSize = central.reduce((n, p) => n + p.length, 0);
    const end = new DataView(new ArrayBuffer(22));
    end.setUint32(0, 0x06054b50, true); end.setUint16(8, files.length, true); end.setUint16(10, files.length, true);
    end.setUint32(12, cenSize, true); end.setUint32(16, offset, true);
    return new Blob([...parts, ...central, new Uint8Array(end.buffer)], { type: 'application/zip' });
  }

  // The Mac `ItemBundleExporter`: <name>/<name>.md, snippets/snippet-N.txt, images/image-N.ext.
  async function downloadFullItem(item) {
    const name = exportBaseName(item);
    const enc = new TextEncoder();
    const files = [{ name: `${name}/${name}.md`, data: enc.encode(itemMarkdown(item)) }];
    (item.snippets || []).filter(s => s && s.text).forEach((s, i) =>
      files.push({ name: `${name}/snippets/snippet-${i + 1}.txt`, data: enc.encode(s.text) }));
    const paths = (item.images || []).map(i => i && i.path).filter(Boolean);
    if (!paths.length && item.image_path) paths.push(item.image_path);
    let n = 0;
    for (const p of paths) {
      try {
        const blob = await fetchBlob(p);
        n++;
        files.push({ name: `${name}/images/image-${n}.${imageExt(blob)}`, data: new Uint8Array(await blob.arrayBuffer()) });
      } catch { /* skip an image that won't load */ }
    }
    downloadBlob(zipFiles(files), `${name}.zip`);
  }

  // --- Offline (offline.js + sw.js) ---
  // The status pill, the "Save Offline" toggle, the "changes need a
  // connection" toast, and keeping the device copy fresh.
  const OfflineUI = (function () {
    let $pill = null;
    let lastBlockedToast = 0;
    let lastSave = 0;
    const SAVE_EVERY_MS = 5 * 60 * 1000;

    function renderPill() {
      const offline = navigator.onLine === false;
      const show = offline || !!loadedFromDevice;
      if (!show) { if ($pill) { $pill.remove(); $pill = null; } return; }
      if (!$pill) {
        $pill = document.createElement('div');
        $pill.className = 'offline-pill';
        $pill.setAttribute('role', 'status');
        document.body.appendChild($pill);
      }
      const when = loadedFromDevice ? ` from ${new Date(loadedFromDevice).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}` : '';
      if (offline) {
        const what = loadedFromDevice ? `your saved copy${when}` : 'changes need a connection';
        $pill.innerHTML = `<span class="offline-dot" aria-hidden="true"></span>Offline · ${escHtml(what)}`;
      } else {
        // Opened from the device copy but the browser says it's online
        // (network back, or a connection that can't reach Stello): offer the live library.
        $pill.innerHTML = `<span class="offline-dot is-online" aria-hidden="true"></span>Your saved copy${escHtml(when)} <button type="button" class="offline-refresh">Refresh</button>`;
        $pill.querySelector('.offline-refresh').addEventListener('click', () => location.reload());
      }
    }

    async function togglePin(item) {
      const O = window.StelloOffline;
      if (!O) return;
      const on = !O.isPinned(item.slug);
      await O.setPinned(item.slug, on);
      if (on) {
        const set = O.pickOfflineSet(allItems, await O.loadPins());
        if (set.dropped.includes(item.slug)) {
          await O.setPinned(item.slug, false);
          showToast(`Offline is full (${O.OFFLINE_CAP.toLocaleString()} items). Remove an offline copy first.`);
          return;
        }
        showToast(navigator.onLine === false ? 'Saved offline. Images download when you’re back online' : 'Saved offline');
      } else {
        const now = Date.now();
        const recent = Date.parse(item.added_at) >= now - O.RECENT_DAYS * 86400000;
        const opened = Date.parse(item.last_opened_at) >= now - O.OPENED_DAYS * 86400000;
        showToast(recent ? 'Offline copy removed. Items from the last 4 weeks stay offline'
          : opened ? 'Offline copy removed. Items opened in the last 30 days stay offline while there\u2019s room'
          : 'Offline copy removed');
      }
      await O.syncImages(allItems);
      if (offlineOnly) renderGrid();
    }

    function saveSoon() {
      const O = window.StelloOffline;
      if (!O || !libraryComplete || Date.now() - lastSave < SAVE_EVERY_MS) return;
      lastSave = Date.now();
      O.saveLibrary(Stello.getUserId(), allItems).catch(() => {});
    }

    function init() {
      const O = window.StelloOffline;
      if (!O) return;
      O.loadPins();
      O.registerServiceWorker();
      renderPill();
      window.addEventListener('online', () => { renderPill(); if (libraryComplete) O.syncImages(allItems); });
      window.addEventListener('offline', renderPill);
      window.addEventListener('stello:offline-blocked', () => {
        if (Date.now() - lastBlockedToast < 4000) return;
        lastBlockedToast = Date.now();
        showToast('You’re offline. Changes need a connection');
      });
      window.addEventListener('stello:offline-set', () => { if (offlineOnly) renderGrid(); });
      // Keep the device copy close to what's on screen (edits, new saves).
      document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') saveSoon(); });
    }

    return { init, togglePin };
  })();

  const CardMenu = (function () {
    let $menu = null;
    let slug = null;
    // The canvas opens this same menu for its cards, with its own entries in
    // place of the canvas and delete ones (`extra`, see canvas.js).
    let extra = null;

    const ICON_FOR = {
      open: 'arrow-up-right', enrich: 'sparkle', share: 'share', 'copy-link': 'link',
      copy: 'copy', download: 'download', delete: 'trash', offline: 'cloud-arrow-down', canvas: 'graph',
      select: 'check-circle', 'open-links': 'arrow-up-right', tags: 'tag', reviewed: 'eye', figma: 'figma',
      'copy-links': 'link', 'copy-md': 'copy',
    };
    // Bulk mode: the menu acts on the grid selection (GridSelect), not one card.
    let bulk = false;

    function entries(item) {
      const hasURL = !!item.source_url;
      const hasImage = !!item.image_path;
      const list = [
        { id: 'open', label: 'Open' },
        ...(extra ? [] : [{ id: 'select', label: 'Select' }]),
        ...(extra ? extra.top || [] : window.StelloCanvas ? [{ id: 'canvas', label: window.StelloCanvas.has(item.slug) ? 'Show on Canvas' : 'Add to Canvas' }] : []),
        { id: 'enrich', label: 'Enrich' },
      ];
      if (hasURL && navigator.share) list.push({ id: 'share', label: 'Share' });
      if (hasURL) list.push({ id: 'copy-link', label: 'Copy Link' });
      list.push({ id: 'copy', label: 'Copy', sub: [
        { id: 'copy-title', label: 'Copy Title' },
        { id: 'copy-md', label: 'Copy Details (Markdown)' },
        ...(hasImage ? [{ id: 'copy-image', label: 'Copy Image' }] : []),
      ] });
      if (window.StelloOffline) {
        list.push({ id: 'offline', label: StelloOffline.isPinned(item.slug) ? 'Remove Offline Copy' : 'Save Offline' });
      }
      list.push({ id: 'download', label: 'Download', sub: [
        { id: 'dl-md', label: 'Download Markdown' },
        ...(hasImage ? [{ id: 'dl-image', label: 'Download Image' }] : []),
        { id: 'dl-full', label: 'Download Full Item' },
      ] });
      if (extra) list.push(...(extra.bottom || []));
      else list.push({ divider: true }, { id: 'delete', label: 'Delete', danger: true });
      return list;
    }

    const CHECK = '<svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
    function itemHTML(e) {
      if (e.divider) return '<div class="card-menu-divider" role="separator"></div>';
      const ic = e.checked ? `<span class="card-menu-icon">${CHECK}</span>`
        : ICON_FOR[e.id] ? `<span class="card-menu-icon">${icon(ICON_FOR[e.id])}</span>` : '<span class="card-menu-icon"></span>';
      if (e.sub) {
        return `<div class="card-menu-group">
          <button type="button" class="card-menu-item has-sub" role="menuitem" aria-haspopup="true" data-action="${e.id}">${ic}<span>${escHtml(e.label)}</span><span class="card-menu-chevron">›</span></button>
          <div class="card-menu card-menu-sub" role="menu">${e.sub.map(itemHTML).join('')}</div>
        </div>`;
      }
      return `<button type="button" class="card-menu-item${e.danger ? ' is-danger' : ''}" role="menuitem" data-action="${e.id}">${ic}<span>${escHtml(e.label)}</span></button>`;
    }

    function close() {
      if ($menu) { $menu.remove(); $menu = null; slug = null; extra = null; bulk = false; }
    }

    function place(x, y, opts) {
      document.body.appendChild($menu);
      const r = $menu.getBoundingClientRect();
      if (opts && opts.alignRight) x -= r.width;
      if (opts && opts.above) y -= r.height;
      const left = Math.min(x, window.innerWidth - r.width - 8);
      const top = Math.min(y, window.innerHeight - r.height - 8);
      $menu.style.left = Math.max(8, left) + 'px';
      $menu.style.top = Math.max(8, top) + 'px';
      if (left + r.width * 2 > window.innerWidth) $menu.classList.add('subs-left');
      $menu.querySelector('.card-menu-item')?.focus();
      $menu.addEventListener('click', onClick);
    }

    // The selection's menu: right-click a selected card, or the bar's ⋯ button.
    function openBulk(x, y, opts) {
      if (!GridSelect.isOn()) return;
      close();
      bulk = true;
      $menu = document.createElement('div');
      $menu.className = 'card-menu card-menu-bulk';
      $menu.setAttribute('role', 'menu');
      $menu.innerHTML = `<div class="card-menu-head">${GridSelect.count()} selected</div>` + GridSelect.entries().map(itemHTML).join('');
      place(x, y, opts);
    }

    function openAt(cardSlug, x, y, more) {
      const item = itemsBySlug[cardSlug];
      if (!item) return;
      close();
      slug = cardSlug;
      extra = more || null;
      $menu = document.createElement('div');
      $menu.className = 'card-menu';
      $menu.setAttribute('role', 'menu');
      $menu.innerHTML = entries(item).map(itemHTML).join('');
      place(x, y);
    }

    async function onClick(e) {
      const btn = e.target.closest('.card-menu-item');
      if (!btn || btn.classList.contains('has-sub')) return;
      if (bulk) { const a = btn.dataset.action; close(); GridSelect.run(a); return; }
      const item = itemsBySlug[slug];
      const action = btn.dataset.action;
      const ext = extra;
      close();
      if (!item) return;
      if (ext && ext.onAction && ext.onAction(action, item.slug)) return;
      switch (action) {
        case 'open': PanelManager.open(item.slug); break;
        case 'select': GridSelect.toggle(item.slug); break;
        case 'canvas': window.StelloCanvas && window.StelloCanvas.addAuto(item.slug); break;
        case 'enrich': enrichItem(item.slug); break;
        case 'share': navigator.share({ title: item.title || '', url: item.source_url }).catch(() => {}); break;
        case 'copy-link': copyText(item.source_url, 'Link'); break;
        case 'copy-title': copyText(item.title || '', 'Title'); break;
        case 'copy-md': copyText(itemMarkdown(item), 'Details'); break;
        case 'copy-image': copyImage(item); break;
        case 'dl-md': downloadBlob(new Blob([itemMarkdown(item)], { type: 'text/markdown' }), `${exportBaseName(item)}.md`); break;
        case 'dl-image': downloadImage(item); break;
        case 'dl-full': downloadFullItem(item); break;
        case 'delete': deleteItem(item.slug); break;
        case 'offline': OfflineUI.togglePin(item); break;
        default: break;
      }
    }

    function init() {
      document.addEventListener('contextmenu', (e) => {
        const card = e.target.closest && e.target.closest('.card[data-slug]');
        if (!card) { close(); return; }
        e.preventDefault();
        // Touch: a long press selects the card (GridSelect), it doesn't open a menu.
        if (GridSelect.touchHold()) return;
        if (GridSelect.has(card.dataset.slug)) { openBulk(e.clientX, e.clientY); return; }
        openAt(card.dataset.slug, e.clientX, e.clientY);
      });
      // Keyboard: the Menu key or Shift+F10 on a focused card.
      document.addEventListener('keydown', (e) => {
        if ($menu && e.key === 'Escape') { e.stopPropagation(); close(); return; }
        if (e.key === 'ContextMenu' || (e.shiftKey && e.key === 'F10')) {
          const card = document.activeElement && document.activeElement.closest && document.activeElement.closest('.card[data-slug]');
          if (!card) return;
          e.preventDefault();
          const r = card.getBoundingClientRect();
          if (GridSelect.has(card.dataset.slug)) { openBulk(r.left + 16, r.top + 16); return; }
          openAt(card.dataset.slug, r.left + 16, r.top + 16);
        }
      }, true);
      document.addEventListener('pointerdown', (e) => { if ($menu && !$menu.contains(e.target)) close(); });
      window.addEventListener('scroll', close, true);
      window.addEventListener('resize', close);
      window.addEventListener('blur', close);
    }

    return { init, close, openAt, openBulk };
  })();

  // ---- Grid selection + bulk actions ----
  // Drag across the grid (or ⌘/Ctrl-click, Shift-click, ⌘A) to select items;
  // right-click a selected card, or use the bar at the bottom, for actions on
  // all of them. Touch: press and hold a card, let go, then tap more.
  // Selection is a Set of slugs; only cards on screen are touched, so the cost
  // follows what's visible, never the library size.
  const GridSelect = (function () {
    const selected = new Set();
    let anchor = null;            // last clicked slug, for Shift-click ranges
    let lastPointer = 'mouse';
    let $bar = null;
    // The click that ends a drag or a hold isn't a tap: eat that one click.
    function eatNextClick() {
      const eat = (ev) => { ev.preventDefault(); ev.stopImmediatePropagation(); done(); };
      const done = () => { window.removeEventListener('click', eat, true); clearTimeout(t); };
      const t = setTimeout(done, 400);
      window.addEventListener('click', eat, true);
    }
    const html = document.documentElement;

    const has = (slug) => selected.has(slug);
    const count = () => selected.size;
    const isOn = () => selected.size > 0;
    const gridVisible = () => !html.classList.contains('view-canvas');
    const isSplit = () => html.classList.contains('view-split');
    const cardEl = (slug) => $grid.querySelector(`.card[data-slug="${cssSelectorEscape(slug)}"]`);
    const items = () => [...selected].map(s => itemsBySlug[s]).filter(Boolean);
    const plural = (n, one, many) => `${n} ${n === 1 ? one : (many || one + 's')}`;

    function paint(slug, on) {
      const el = cardEl(slug);
      if (el) el.classList.toggle('is-selected', on);
    }

    function changed() {
      const on = isOn();
      html.classList.toggle('is-selecting', on);
      if (!$bar) return;
      $bar.parentElement.classList.toggle('is-selecting', on);
      $bar.querySelector('.select-count').textContent = on ? `${selected.size} selected` : '';
      const all = on && selected.size >= filteredCache.length && filteredCache.every(i => selected.has(i.slug));
      const btn = $bar.querySelector('.select-all');
      btn.textContent = all ? 'Select None' : 'Select All';
      btn.dataset.all = all ? '1' : '';
    }

    // Big changes (select all) walk the rendered cards once instead of
    // looking each card up.
    function repaintAll() {
      $grid.querySelectorAll('.card[data-slug]').forEach(el => el.classList.toggle('is-selected', selected.has(el.dataset.slug)));
    }
    function set(slugs) {
      const next = slugs instanceof Set ? slugs : new Set(slugs);
      const added = [], removed = [];
      selected.forEach(s => { if (!next.has(s)) removed.push(s); });
      next.forEach(s => { if (!selected.has(s)) added.push(s); });
      if (!added.length && !removed.length) return;
      removed.forEach(s => selected.delete(s));
      added.forEach(s => selected.add(s));
      if (added.length + removed.length > 48) repaintAll();
      else { removed.forEach(s => paint(s, false)); added.forEach(s => paint(s, true)); }
      changed();
    }
    function toggle(slug) {
      if (selected.has(slug)) { selected.delete(slug); paint(slug, false); }
      else { selected.add(slug); paint(slug, true); }
      anchor = slug;
      changed();
    }
    function clear() {
      if (!isOn()) return;
      selected.clear();
      $grid.querySelectorAll('.card.is-selected').forEach(el => el.classList.remove('is-selected'));
      anchor = null;
      changed();
      document.dispatchEvent(new CustomEvent('stello:selection-cleared'));
    }
    function selectAll() { set(filteredCache.map(i => i.slug)); }
    // Shift-click: everything between the last clicked card and this one, in grid order.
    function range(slug) {
      const order = filteredCache.map(i => i.slug);
      const a = anchor ? order.indexOf(anchor) : -1, b = order.indexOf(slug);
      if (a < 0 || b < 0) { toggle(slug); return; }
      const [lo, hi] = a < b ? [a, b] : [b, a];
      const next = new Set(selected);
      for (let i = lo; i <= hi; i++) next.add(order[i]);
      set(next);
    }
    // Drop what the grid no longer shows (filters, search, deletes).
    function prune() {
      if (!isOn()) return;
      const shown = new Set(filteredCache.map(i => i.slug));
      let drop = false;
      selected.forEach(s => { if (!shown.has(s)) { selected.delete(s); drop = true; } });
      if (drop) changed();
    }
    // Touch hold while selecting: the held card joins the selection, then its menu.
    function holdAt(slug, x, y) {
      if (!selected.has(slug)) toggle(slug);
      CardMenu.openBulk(x, y);
    }
    function forget(slug) { if (selected.delete(slug)) changed(); }

    // ---- Drag a box across the grid (mouse and pen) ----
    function bindMarquee() {
      const mc = document.querySelector('.main-content');
      const container = document.querySelector('.grid-container');
      if (!mc || !container) return;
      mc.addEventListener('pointerdown', (e) => {
        if (e.pointerType === 'touch' || e.button !== 0 || !e.isPrimary || !gridVisible()) return;
        if (!container.contains(e.target) || e.target.closest('.timeline, button, a, input, textarea, .bottom-bar')) return;
        const startCard = e.target.closest('.card[data-slug]');
        // Split view: dragging a card carries it to the canvas, so a box starts only between cards.
        if (startCard && isSplit()) return;
        // No text selection or image drag from a press on the grid.
        e.preventDefault();
        const keep = e.shiftKey || e.metaKey || e.ctrlKey;
        const base = keep ? new Set(selected) : new Set();
        const cRect0 = container.getBoundingClientRect();
        const sx = e.clientX - cRect0.left, sy = e.clientY - cRect0.top;
        const id = e.pointerId;
        let box = null, rects = null, rectsFor = -1, rectsAt = 0, lastEv = e, raf = 0;
        // Card boxes in grid coordinates, read once and again only when more
        // cards have streamed in (at most every 300 ms while auto-scrolling).
        const measure = () => {
          const cr = container.getBoundingClientRect();
          rects = [];
          $grid.querySelectorAll('.card[data-slug]').forEach(el => {
            const r = el.getBoundingClientRect();
            rects.push({ slug: el.dataset.slug, l: r.left - cr.left, t: r.top - cr.top, r: r.right - cr.left, b: r.bottom - cr.top });
          });
          rectsFor = renderedCount; rectsAt = performance.now();
        };
        const update = () => {
          const cr = container.getBoundingClientRect();
          const x = lastEv.clientX - cr.left, y = lastEv.clientY - cr.top;
          const l = Math.min(sx, x), t = Math.min(sy, y), r = Math.max(sx, x), b = Math.max(sy, y);
          box.style.transform = `translate(${l}px,${t}px)`;
          box.style.width = (r - l) + 'px';
          box.style.height = (b - t) + 'px';
          if (!rects || (rectsFor !== renderedCount && performance.now() - rectsAt > 300)) measure();
          const next = new Set(base);
          for (const c of rects) {
            if (c.r < l || c.l > r || c.b < t || c.t > b) continue;
            if (e.metaKey || e.ctrlKey) { if (base.has(c.slug)) next.delete(c.slug); else next.add(c.slug); }
            else next.add(c.slug);
          }
          set(next);
        };
        // Near the top or bottom edge, the grid scrolls on its own.
        const autoScroll = () => {
          raf = 0;
          if (!box) return;
          const mr = mc.getBoundingClientRect(), E = 64;
          let dy = 0;
          if (lastEv.clientY < mr.top + E) dy = -Math.ceil((mr.top + E - lastEv.clientY) / 4);
          else if (lastEv.clientY > mr.bottom - E) dy = Math.ceil((lastEv.clientY - (mr.bottom - E)) / 4);
          if (dy) { mc.scrollTop += Math.max(-24, Math.min(24, dy)); update(); }
          raf = requestAnimationFrame(autoScroll);
        };
        const move = (ev) => {
          if (ev.pointerId !== id) return;
          lastEv = ev;
          if (!box) {
            if (Math.hypot(ev.clientX - e.clientX, ev.clientY - e.clientY) < 6) return;
            CardMenu.close();
            box = document.createElement('div');
            box.className = 'select-marquee';
            container.appendChild(box);
            try { mc.setPointerCapture(id); } catch (_) {}
          }
          ev.preventDefault();
          update();
          if (!raf) raf = requestAnimationFrame(autoScroll);
        };
        const up = (ev) => {
          if (ev.pointerId !== id) return;
          window.removeEventListener('pointermove', move);
          window.removeEventListener('pointerup', up);
          window.removeEventListener('pointercancel', up);
          if (raf) cancelAnimationFrame(raf);
          if (!box) return;
          box.remove(); box = null;
          eatNextClick();
          const last = rects && [...selected].pop();
          if (last) anchor = last;
        };
        window.addEventListener('pointermove', move);
        window.addEventListener('pointerup', up);
        window.addEventListener('pointercancel', up);
      });
      // No browser image drag or text selection while a box could start.
      mc.addEventListener('dragstart', (e) => { if (!isSplit() && e.target.closest && e.target.closest('.grid-container .card')) e.preventDefault(); });
    }

    // ---- Touch: press and hold a card, let go to select it ----
    function bindTouchHold() {
      const mc = document.querySelector('.main-content');
      if (!mc) return;
      let t = 0, start = null, held = false;
      mc.addEventListener('pointerdown', (e) => {
        lastPointer = e.pointerType;
        if (e.pointerType === 'mouse' || !gridVisible()) return;
        const card = e.target.closest('.grid-container .card[data-slug]');
        if (!card) return;
        start = { x: e.clientX, y: e.clientY, slug: card.dataset.slug, id: e.pointerId };
        held = false;
        clearTimeout(t);
        t = setTimeout(() => { held = true; }, 450);
      });
      mc.addEventListener('pointermove', (e) => {
        if (start && e.pointerId === start.id && Math.hypot(e.clientX - start.x, e.clientY - start.y) > 10) { clearTimeout(t); start = null; }
      });
      const end = (e) => {
        clearTimeout(t);
        if (!start || e.pointerId !== start.id) { start = null; return; }
        const s = start; start = null;
        // A hold that didn't travel. Where the canvas owns the hold (phone grid,
        // split view) it opens the menu itself, through StelloApp.openCardMenu.
        if (!held || e.type === 'pointercancel' || !gridVisible()) return;
        held = false;
        if (window.StelloCanvas && window.StelloCanvas.ownsTouchHold && window.StelloCanvas.ownsTouchHold()) return;
        eatNextClick();
        if (navigator.vibrate) navigator.vibrate(8);
        if (isOn()) holdAt(s.slug, e.clientX, e.clientY);
        else CardMenu.openAt(s.slug, e.clientX, e.clientY);
      };
      mc.addEventListener('pointerup', end);
      mc.addEventListener('pointercancel', end);
    }

    // ---- Clicks: modifiers, or a plain tap while selecting ----
    function bindClicks() {
      $grid.addEventListener('click', (e) => {
        const card = e.target.closest('.card[data-slug]');
        if (!card) return;
        const slug = card.dataset.slug;
        if (e.shiftKey && (isOn() || anchor)) { e.preventDefault(); e.stopImmediatePropagation(); range(slug); anchor = slug; return; }
        if (e.metaKey || e.ctrlKey) { e.preventDefault(); e.stopImmediatePropagation(); toggle(slug); return; }
        if (isOn()) { e.preventDefault(); e.stopImmediatePropagation(); toggle(slug); }
        else anchor = slug;
      }, true);
      // A click on empty grid space ends the selection.
      document.querySelector('.grid-container')?.addEventListener('click', (e) => {
        if (!isOn()) return;
        if (e.target.closest('.card, .timeline, button, a, input')) return;
        clear();
      });
    }

    function bindKeys() {
      document.addEventListener('keydown', (e) => {
        const typing = e.target && e.target.matches && e.target.matches('input, textarea, [contenteditable], [contenteditable] *');
        if (typing || document.querySelector('.card-menu, .bulk-dialog')) return;
        if ((e.metaKey || e.ctrlKey) && !e.altKey && e.key.toLowerCase() === 'a' && gridVisible()) {
          if (document.querySelector('.main-layout .panel:focus-within')) return;
          e.preventDefault(); selectAll(); return;
        }
        if (!isOn()) return;
        if (e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); clear(); return; }
        if ((e.key === 'Delete' || e.key === 'Backspace') && !e.metaKey) { e.preventDefault(); run('delete'); }
      }, true);
    }

    // ---- The bar that stands in for the bottom bar while selecting ----
    function buildBar() {
      const host = document.querySelector('.bottom-bar');
      if (!host) return;
      $bar = document.createElement('div');
      $bar.className = 'select-bar';
      $bar.setAttribute('role', 'toolbar');
      $bar.setAttribute('aria-label', 'Selected items');
      $bar.innerHTML = `<button type="button" class="bar-btn select-done" title="Done (Esc)" aria-label="Done">${icon('x')}</button>
        <div class="bar-search select-pill"><span class="select-count" aria-live="polite"></span><button type="button" class="select-all">Select All</button></div>
        <button type="button" class="bar-btn select-more" title="Actions" aria-label="Actions" aria-haspopup="menu">${icon('dots-three')}</button>
        <button type="button" class="bar-btn select-delete" title="Delete" aria-label="Delete selected items">${icon('trash')}</button>`;
      host.appendChild($bar);
      $bar.querySelector('.select-done').addEventListener('click', clear);
      $bar.querySelector('.select-all').addEventListener('click', (e) => { if (e.currentTarget.dataset.all) clear(); else selectAll(); });
      $bar.querySelector('.select-delete').addEventListener('click', () => run('delete'));
      $bar.querySelector('.select-more').addEventListener('click', (e) => {
        e.stopPropagation();
        const r = e.currentTarget.getBoundingClientRect();
        CardMenu.openBulk(r.right, r.top - 8, { above: true, alignRight: true });
      });
    }

    function init() {
      buildBar();
      bindMarquee();
      bindTouchHold();
      bindClicks();
      bindKeys();
      document.addEventListener('stello:results', prune);
      changed();
    }

    // The actions themselves live in BulkActions, which works on any list of items.
    const entries = () => BulkActions.entries(items());
    const run = (action) => BulkActions.run(action, items());

    return { init, has, count, isOn, toggle, clear, selectAll, entries, run, forget, items, holdAt, touchHold: () => lastPointer === 'touch' };
  })();

  // ---- Bulk actions on a list of items: open links, canvas, tags, review,
  // Copy to Figma, copy, share, delete. Knows nothing about how items were
  // selected, so any selection UI (grid, calendar) can call it.
  const BulkActions = (function () {
    const plural = (n, one, many) => `${n} ${n === 1 ? one : (many || one + 's')}`;
    const cardEl = (slug) => $grid.querySelector(`.card[data-slug="${cssSelectorEscape(slug)}"]`);


    // ---- Menu entries (shared by right-click and the ⋯ button) ----
    function entries(list) {
      const n = list.length;
      const links = list.filter(i => i.source_url);
      const out = [];
      if (links.length) out.push({ id: 'open-links', label: links.length === 1 ? 'Open Link' : `Open ${links.length} Links` });
      if (window.StelloCanvas) out.push({ id: 'canvas', label: 'Add to Canvas' });
      out.push({ id: 'tags', label: 'Edit Tags…' });
      if (list.some(isAwaitingReview)) out.push({ id: 'reviewed', label: 'Mark Reviewed' });
      out.push({ divider: true });
      out.push({ id: 'figma', label: 'Copy to Figma' });
      if (links.length) out.push({ id: 'copy-links', label: links.length === 1 ? 'Copy Link' : 'Copy Links' });
      out.push({ id: 'copy-md', label: 'Copy Details (Markdown)' });
      if (links.length && navigator.share) out.push({ id: 'share', label: 'Share Links' });
      out.push({ divider: true });
      out.push({ id: 'delete', label: n === 1 ? 'Delete 1 Item' : `Delete ${n} Items`, danger: true });
      return out;
    }

    // Up to `limit` at a time, for the per-item API calls.
    async function pool(list, limit, fn) {
      let i = 0, ok = 0;
      const worker = async () => { while (i < list.length) { const x = list[i++]; if (await fn(x)) ok++; } };
      await Promise.all(Array.from({ length: Math.min(limit, list.length) }, worker));
      return ok;
    }

    function refreshCard(slug) {
      const el = cardEl(slug), item = itemsBySlug[slug];
      if (el && item && el.dataset.renderSig !== cardRenderSig(item)) el.outerHTML = renderCard(item, 0);
    }

    async function run(action, list) {
      list = (list || []).filter(Boolean);
      if (!list.length) return;
      const n = list.length;
      switch (action) {
        case 'open-links': return openLinks(list.filter(i => i.source_url));
        case 'canvas':
          if (window.StelloCanvas && window.StelloCanvas.addMany) window.StelloCanvas.addMany(list.map(i => i.slug));
          return;
        case 'tags': return TagEditor.open(() => list.map(i => itemsBySlug[i.slug]).filter(Boolean));
        case 'reviewed': {
          const due = list.filter(isAwaitingReview);
          const ok = await pool(due, 6, async (i) => !!(await postItemUpdate(i.slug, { mark_reviewed: true })));
          due.forEach(i => refreshCard(i.slug));
          showToast(ok === due.length ? `Marked ${plural(ok, 'item')} reviewed` : `Marked ${ok} of ${due.length} reviewed`);
          return;
        }
        case 'figma': return copyForFigma(list);
        case 'copy-links': return copyText(list.filter(i => i.source_url).map(i => i.source_url).join('\n'), n === 1 ? 'Link' : 'Links');
        case 'copy-md': return copyText(list.map(itemMarkdown).join('\n\n---\n\n'), 'Details');
        case 'share': {
          const urls = list.filter(i => i.source_url).map(i => i.source_url);
          navigator.share({ text: urls.join('\n') }).catch(() => {});
          return;
        }
        case 'delete': {
          const folders = window.StelloFolders && window.StelloFolders.supported && window.StelloFolders.list().length > 0;
          const yes = await confirmDialog({
            title: n === 1 ? 'Delete 1 item?' : `Delete ${n} items?`,
            body: folders ? 'Their files move to the .trash folder inside your Stello folder.' : 'You can’t undo this.',
            ok: 'Delete', danger: true,
          });
          if (!yes) return;
          const slugs = list.map(i => i.slug);
          const ok = await pool(slugs, 6, (s) => deleteItem(s, { quiet: true }));
          showToast(ok === n ? `Deleted ${plural(n, 'item')}` : `Deleted ${ok} of ${n}. Try the rest again.`);
          return;
        }
        default: return;
      }
    }

    function openLinks(list) {
      const go = () => {
        let blocked = 0;
        list.forEach(i => {
          const w = window.open(i.source_url, '_blank');
          if (w) { try { w.opener = null; } catch (_) {} } else blocked++;
        });
        if (blocked) showToast(`Your browser stopped ${plural(blocked, 'tab')}. Allow pop-ups for Stello, then try again.`);
      };
      if (list.length <= 12) return go();
      confirmDialog({ title: `Open ${list.length} links?`, body: 'Each one opens in a new tab.', ok: 'Open' }).then(yes => { if (yes) go(); });
    }

    // ---- Copy to Figma: one SVG with every image laid out as a moodboard.
    // Figma turns pasted SVG into layers; each item is a group named after it.
    const FIGMA_MAX = 60, FIG_W = 360, FIG_GAP = 24;
    function blobToDataURL(blob) {
      return new Promise((resolve, reject) => { const r = new FileReader(); r.onload = () => resolve(r.result); r.onerror = reject; r.readAsDataURL(blob); });
    }
    function figmaSrc(path) {
      if (!path) return '';
      if (path.startsWith('/img/')) return path + (path.includes('?') ? '&' : '?') + 'format=figma';
      return path;
    }
    function xmlEsc(s) { return String(s || '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c])); }
    async function figmaSVG(list) {
      const cols = Math.max(1, Math.min(4, Math.ceil(Math.sqrt(list.length))));
      const colY = new Array(cols).fill(0);
      const imgs = new Array(list.length);
      await pool(list.map((it, k) => ({ it, k })), 6, async ({ it, k }) => {
        if (!it.has_image || !it.image_path) return false;
        try {
          const res = await fetch(figmaSrc(it.image_path), { credentials: 'same-origin' });
          if (!res.ok) throw new Error('img');
          imgs[k] = await blobToDataURL(await res.blob());
          return true;
        } catch { return false; }
      });
      const parts = list.map((it, k) => {
        let c = 0;
        for (let i = 1; i < cols; i++) if (colY[i] < colY[c]) c = i;
        const x = c * (FIG_W + FIG_GAP), y = colY[c];
        const name = xmlEsc((it.title || it.domain || it.slug).slice(0, 120));
        let h, inner;
        if (imgs[k]) {
          h = Math.round(FIG_W * ((it.image_height && it.image_width) ? it.image_height / it.image_width : 0.625));
          inner = `<image x="${x}" y="${y}" width="${FIG_W}" height="${h}" preserveAspectRatio="xMidYMid slice" href="${imgs[k]}"/>`;
        } else {
          h = 200;
          const lines = wrapWords(it.title || it.domain || '', 30).slice(0, 4);
          inner = `<rect x="${x}" y="${y}" width="${FIG_W}" height="${h}" rx="4" fill="#1F1F1C"/>` +
            `<text x="${x + 20}" y="${y + 40}" fill="#F2F2EE" font-family="Karst, Inter, sans-serif" font-size="20">` +
            lines.map((l, i) => `<tspan x="${x + 20}" dy="${i ? 26 : 0}">${xmlEsc(l)}</tspan>`).join('') + '</text>' +
            (it.domain ? `<text x="${x + 20}" y="${y + h - 20}" fill="#8F8F8A" font-family="Karst, Inter, sans-serif" font-size="14">${xmlEsc(it.domain)}</text>` : '');
        }
        colY[c] = y + h + FIG_GAP;
        return `<g id="${name}">${inner}</g>`;
      });
      const w = cols * FIG_W + (cols - 1) * FIG_GAP, h = Math.max(...colY) - FIG_GAP;
      return `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${parts.join('')}</svg>`;
    }
    function wrapWords(text, max) {
      const out = []; let line = '';
      String(text).split(/\s+/).forEach(word => {
        if ((line + ' ' + word).trim().length > max && line) { out.push(line); line = word; }
        else line = (line + ' ' + word).trim();
      });
      if (line) out.push(line);
      return out;
    }
    async function copyForFigma(all) {
      const list = all.slice(0, FIGMA_MAX);
      showToast(`Preparing ${plural(list.length, 'item')} for Figma…`);
      const svgP = figmaSVG(list);
      const done = () => showToast(all.length > FIGMA_MAX
        ? `Copied the first ${FIGMA_MAX}. Paste in Figma.`
        : `Copied ${plural(list.length, 'item')}. Paste in Figma.`);
      try {
        // A promised clipboard item keeps Safari's click permission while the images load.
        if (window.ClipboardItem && navigator.clipboard && navigator.clipboard.write) {
          await navigator.clipboard.write([new ClipboardItem({ 'text/plain': svgP.then(s => new Blob([s], { type: 'text/plain' })) })]);
        } else {
          await navigator.clipboard.writeText(await svgP);
        }
        done();
      } catch {
        try { await navigator.clipboard.writeText(await svgP); done(); }
        catch { showToast('Copy failed'); }
      }
    }


    return { entries, run, pool, openLinks, copyForFigma, figmaSVG };
  })();

  // ---- Edit Tags (for the grid selection): add a tag to all, or remove one from all ----
  const TagEditor = (function () {
    let $el = null, showAll = false;
    let source = () => GridSelect.items();   // the items being edited, read fresh each time
    function close() { if ($el) { $el.remove(); $el = null; } }
    function union(list) {
      const map = new Map();
      list.forEach(it => (it.tags || []).forEach(t => {
        if (!t || !t.tag || t.category === 'collection') return;
        const key = `${t.category}:${t.tag}`;
        const e = map.get(key) || { tag: t.tag, category: t.category, n: 0 };
        e.n++; map.set(key, e);
      }));
      return [...map.values()].sort((a, b) => b.n - a.n || a.tag.localeCompare(b.tag));
    }
    function suggestions(q, list) {
      const lower = q.toLowerCase();
      const have = new Set(union(list).filter(t => t.n === list.length).map(t => t.tag.toLowerCase()));
      const out = [];
      const all = collectTags();
      Object.entries(all).forEach(([cat, tags]) => Object.entries(tags).forEach(([tag, n]) => {
        if (cat === 'color' || have.has(tag.toLowerCase())) return;
        if (!lower || tag.toLowerCase().includes(lower)) out.push({ tag, category: cat, n });
      }));
      out.sort((a, b) => (b.tag.toLowerCase().startsWith(lower) - a.tag.toLowerCase().startsWith(lower)) || b.n - a.n);
      return out.slice(0, 6);
    }
    function render() {
      const list = source();
      if (!$el || !list.length) { close(); return; }
      const tags = union(list);
      const q = $el.querySelector('.tag-editor-input').value.trim();
      const sug = suggestions(q, list);
      const exact = q && sug.some(s => s.tag.toLowerCase() === q.toLowerCase());
      $el.querySelector('.tag-editor-title').textContent = `Tags on ${list.length === 1 ? '1 item' : list.length + ' items'}`;
      $el.querySelector('.tag-editor-sug').innerHTML =
        (q && !exact ? `<button type="button" class="tag-editor-opt" data-tag="${escAttr(q)}" data-category="subject"><span>Add “${escHtml(q)}”</span><span class="tag-editor-cat">New tag</span></button>` : '') +
        sug.map(s => `<button type="button" class="tag-editor-opt" data-tag="${escAttr(s.tag)}" data-category="${escAttr(s.category)}"><span>${escHtml(s.tag)}</span><span class="tag-editor-cat">${escHtml(CATEGORY_LABELS[s.category] || s.category)}</span></button>`).join('');
      const shown = showAll ? tags : tags.slice(0, 16);
      $el.querySelector('.tag-editor-label').hidden = !tags.length;
      const more = $el.querySelector('.tag-editor-more');
      more.hidden = showAll || tags.length <= 16;
      more.textContent = `Show all ${tags.length}`;
      $el.querySelector('.tag-editor-list').innerHTML = tags.length
        ? shown.map(t => `<span class="tag-editor-chip" title="${escAttr(CATEGORY_LABELS[t.category] || t.category)}">${escHtml(t.tag)}${t.n < list.length ? `<span class="tag-editor-n">${t.n}</span>` : ''}<button type="button" data-tag="${escAttr(t.tag)}" data-category="${escAttr(t.category)}" aria-label="Remove ${escAttr(t.tag)} from these items">${icon('x')}</button></span>`).join('')
        : '<p class="tag-editor-empty">No tags yet.</p>';
    }
    async function apply(tag, category, add) {
      const list = source();
      const key = tag.toLowerCase();
      const todo = list.filter(it => {
        const hasIt = (it.tags || []).some(t => (add ? String(t.tag).toLowerCase() === key : (t.tag === tag && t.category === category)));
        return add ? !hasIt : hasIt;
      });
      if (!todo.length) return;
      $el && $el.classList.add('is-busy');
      let i = 0, ok = 0;
      const worker = async () => {
        while (i < todo.length) {
          const it = todo[i++];
          const res = await postItemUpdate(it.slug, add ? { add_tags: [{ tag, category }] } : { removed_tags: [{ tag, category }] });
          if (res) ok++;
        }
      };
      await Promise.all(Array.from({ length: Math.min(6, todo.length) }, worker));
      $el && $el.classList.remove('is-busy');
      showToast(add ? `Added “${tag}” to ${ok === 1 ? '1 item' : ok + ' items'}` : `Removed “${tag}” from ${ok === 1 ? '1 item' : ok + ' items'}`);
      render();
      if (activeTags.length) renderGrid({ minCount: renderedCount, stagger: false });
    }
    function open(getList) {
      close();
      source = typeof getList === 'function' ? getList : () => GridSelect.items();
      showAll = false;
      $el = document.createElement('div');
      $el.className = 'tag-editor bulk-dialog';
      $el.setAttribute('role', 'dialog');
      $el.setAttribute('aria-label', 'Edit tags');
      $el.innerHTML = `<div class="tag-editor-head"><span class="tag-editor-title"></span><button type="button" class="tag-editor-close" aria-label="Close">${icon('x')}</button></div>
        <input type="text" class="tag-editor-input" placeholder="Add a tag" aria-label="Add a tag" autocomplete="off" maxlength="80">
        <div class="tag-editor-sug"></div>
        <p class="tag-editor-label">On these items</p>
        <div class="tag-editor-list"></div>
        <button type="button" class="tag-editor-more" hidden></button>`;
      document.body.appendChild($el);
      const input = $el.querySelector('.tag-editor-input');
      input.addEventListener('input', render);
      input.addEventListener('keydown', (e) => {
        if (e.key === 'Escape') { e.stopPropagation(); close(); }
        if (e.key === 'Enter') {
          e.preventDefault();
          const first = $el.querySelector('.tag-editor-opt');
          if (first) first.click();
        }
      });
      $el.addEventListener('click', (e) => {
        if (e.target.closest('.tag-editor-close')) { close(); return; }
        if (e.target.closest('.tag-editor-more')) { showAll = true; render(); return; }
        const opt = e.target.closest('.tag-editor-opt');
        if (opt) { input.value = ''; apply(opt.dataset.tag, opt.dataset.category, true); return; }
        const rm = e.target.closest('.tag-editor-chip button');
        if (rm) apply(rm.dataset.tag, rm.dataset.category, false);
      });
      $el.addEventListener('keydown', (e) => { if (e.key === 'Escape') { e.stopPropagation(); close(); } });
      render();
      input.focus();
    }
    document.addEventListener('pointerdown', (e) => { if ($el && !$el.contains(e.target) && !e.target.closest('.select-bar, .card-menu')) close(); });
    document.addEventListener('stello:selection-cleared', close);
    return { open, close };
  })();

  // A small in-app confirm (browser dialogs block the page). Resolves true/false.
  function confirmDialog({ title, body, ok, danger }) {
    return new Promise((resolve) => {
      const wrap = document.createElement('div');
      wrap.className = 'bulk-confirm-overlay';
      wrap.innerHTML = `<div class="bulk-confirm bulk-dialog" role="alertdialog" aria-modal="true" aria-labelledby="bulk-confirm-title">
        <h2 id="bulk-confirm-title">${escHtml(title)}</h2>
        ${body ? `<p>${escHtml(body)}</p>` : ''}
        <div class="bulk-confirm-actions">
          <button type="button" class="bulk-confirm-cancel">Cancel</button>
          <button type="button" class="bulk-confirm-ok${danger ? ' is-danger' : ''}">${escHtml(ok || 'OK')}</button>
        </div></div>`;
      document.body.appendChild(wrap);
      const done = (v) => { wrap.remove(); document.removeEventListener('keydown', onKey, true); resolve(v); };
      const onKey = (e) => {
        if (e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); done(false); }
        else if (e.key === 'Enter') { e.preventDefault(); e.stopImmediatePropagation(); done(true); }
      };
      document.addEventListener('keydown', onKey, true);
      wrap.addEventListener('click', (e) => {
        if (e.target === wrap || e.target.closest('.bulk-confirm-cancel')) done(false);
        else if (e.target.closest('.bulk-confirm-ok')) done(true);
      });
      wrap.querySelector(danger ? '.bulk-confirm-cancel' : '.bulk-confirm-ok').focus();
    });
  }

  // ---- Capture queue (sequential panel curation) ----
  // Slugs of freshly captured items that deserve a curation panel. We
  // open the first immediately; when its panel closes, notifyCaptureSlugClosed
  // pulls the next off the queue.
  const captureQueue = [];
  const captureFlowSlugs = new Set();

  function enqueueForCuration(slug) {
    if (!slug) return;
    // The calendar: a new save lands at the top of today; a toast offers to show it (no panel, no fly)
    const cal = window.StelloCalendar;
    if (cal && cal.active && cal.active()) {
      showToast('Saved', { label: 'Show', run: () => { if (!cal.openItem(slug)) PanelManager.open(slug); } });
      if (typeof pollForEnrichment === 'function') pollForEnrichment(slug);
      return;
    }
    captureQueue.push(slug);
    if (captureFlowSlugs.size === 0) advanceCaptureQueue();
  }

  function advanceCaptureQueue() {
    const next = captureQueue.shift();
    if (!next) return;
    captureFlowSlugs.add(next);
    PanelManager.open(next);
    // Existing poller refreshes the panel live as enrichment lands.
    if (typeof pollForEnrichment === 'function') pollForEnrichment(next);
    if (captureQueue.length) {
      showToast(`${captureQueue.length} more to curate`);
    }
  }

  function notifyCaptureSlugClosed(slug) {
    // Mac parity: leaving an item's panel marks it reviewed.
    const closedItem = itemsBySlug[slug];
    if (closedItem && closedItem.needs_review === true) postItemUpdate(slug, { mark_reviewed: true });
    if (!captureFlowSlugs.has(slug)) return;
    captureFlowSlugs.delete(slug);
    if (captureFlowSlugs.size === 0) advanceCaptureQueue();
  }

  // --- Active filter pills ---
  function renderActiveFilters() {
    updateFilterButtonState();
    if (activeTags.length === 0 && !selectedWeek && !needsReviewOnly && !offlineOnly) {
      $activeFilters.innerHTML = '';
      return;
    }
    const reviewPill = needsReviewOnly
      ? `<span class="active-filter-pill active-filter-review" data-review="1">Needs review <span class="x">&times;</span></span>`
      : '';
    const offlinePill = offlineOnly
      ? `<span class="active-filter-pill active-filter-offline" data-offline="1">Available offline <span class="x">&times;</span></span>`
      : '';
    const weekPill = selectedWeek
      ? `<span class="active-filter-pill active-filter-week" data-week="${selectedWeek}">${escHtml(weekLabelFor(selectedWeek))} <span class="x">&times;</span></span>`
      : '';
    $activeFilters.innerHTML = reviewPill + offlinePill + weekPill + activeTags.map((at, i) =>
      `<span class="active-filter-pill" data-idx="${i}">${escHtml(at)} <span class="x">&times;</span></span>`
    ).join('') + `<button class="clear-filters-btn" id="clear-filters">Clear all</button>`;
  }

  // --- Related card highlighting ---
  // Triggered on panel open/close only (no hover-delayed highlight) to keep
  // class mutations rare and predictable. Updates are diff-based — only the
  // cards whose focused state actually changes get touched — so Safari
  // can't blame the highlight for a mass DOM mutation that would otherwise
  // briefly invalidate its column-count layout.
  function highlightRelated(slugs) {
    if (!Array.isArray(slugs)) slugs = [slugs];
    const next = new Set();
    slugs.forEach(s => {
      if (!s) return;
      next.add(s);
      relatedOf(s).forEach(r => next.add(r));
    });
    const prev = new Set();
    $grid.querySelectorAll('.card.card-focused').forEach(c => {
      if (c.dataset.slug) prev.add(c.dataset.slug);
    });
    // Remove cards that fell out of the related set.
    prev.forEach(slug => {
      if (next.has(slug)) return;
      const card = $grid.querySelector(`.card[data-slug="${cssSelectorEscape(slug)}"]`);
      if (card) card.classList.remove('card-focused');
    });
    // Add cards that newly entered the related set.
    next.forEach(slug => {
      if (prev.has(slug)) return;
      const card = $grid.querySelector(`.card[data-slug="${cssSelectorEscape(slug)}"]`);
      if (card) card.classList.add('card-focused');
    });
  }

  function clearHighlight() {
    $grid.querySelectorAll('.card-focused').forEach(c => c.classList.remove('card-focused'));
  }

  // Re-highlight based on open panels (called after panel open/close)
  function syncHighlightsToOpenPanels(panelSlugs) {
    if (panelSlugs && panelSlugs.length > 0) {
      highlightRelated(panelSlugs);
    } else {
      clearHighlight();
    }
  }

  // --- Markdown helpers ---
  function stripSections(md, names) {
    const pattern = new RegExp('^##\\s+(' + names.join('|') + ')\\s*$', 'i');
    const lines = md.split('\n');
    const result = [];
    let skipping = false;
    for (const line of lines) {
      if (/^##\s/.test(line)) {
        skipping = pattern.test(line);
      }
      if (!skipping) result.push(line);
    }
    return result.join('\n').trim();
  }

  function renderMarkdown(md) {
    let html = md;
    html = html.replace(/!\[([^\]]*)\]\(([^)]+)\)/g, '<img src="$2" alt="$1">');
    html = html.replace(/\[([^\]]+)\]\(([^)]+)\)/g, '<a href="$2" target="_blank" rel="noopener">$1</a>');
    html = html.replace(/^#### (.+)$/gm, '<h4>$1</h4>');
    html = html.replace(/^### (.+)$/gm, '<h3>$1</h3>');
    html = html.replace(/^## (.+)$/gm, '<h2>$1</h2>');
    html = html.replace(/^# (.+)$/gm, '<h1>$1</h1>');
    html = html.replace(/^---$/gm, '<hr>');
    html = html.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
    html = html.replace(/\*([^*]+)\*/g, '<em>$1</em>');
    html = html.replace(/`([^`]+)`/g, '<code>$1</code>');
    html = html.replace(/^- (.+)$/gm, '<li>$1</li>');
    html = html.replace(/((?:<li>.*<\/li>\n?)+)/g, '<ul>$1</ul>');
    html = html.split('\n\n').map(block => {
      block = block.trim();
      if (!block) return '';
      if (block.startsWith('<')) return block;
      return `<p>${block.replace(/\n/g, '<br>')}</p>`;
    }).join('\n');
    return html;
  }

  // --- Events ---
  function bindEvents() {
    let searchTimer = 0;
    $search.addEventListener('input', function () {
      const v = this.value.trim();
      clearTimeout(searchTimer);
      searchTimer = setTimeout(() => {
        if (v === searchQuery) return;
        searchQuery = v;
        renderGrid({ stagger: false });
      }, 120);
    });
    $search.addEventListener('keydown', function (e) {
      if (e.key === 'Escape') { this.value = ''; this.dispatchEvent(new Event('input')); this.blur(); }
    });

    // Scrollbar auto-hide for the grid column: flash in while actively
    // scrolling, fade out ~700ms after the last scroll event.
    const mainContent = document.querySelector('.main-content');
    if (mainContent) {
      let scrollTimer;
      // Header glass thins over the first 48px of scroll, as on the Mac.
      const setHeaderScroll = () => {
        const p = Math.min(Math.max(mainContent.scrollTop, 0) / 48, 1);
        document.documentElement.style.setProperty('--header-scroll', p.toFixed(3));
      };
      setHeaderScroll();
      mainContent.addEventListener('scroll', () => {
        setHeaderScroll();
        mainContent.classList.add('is-scrolling');
        clearTimeout(scrollTimer);
        scrollTimer = setTimeout(() => mainContent.classList.remove('is-scrolling'), 700);
      }, { passive: true });
    }

    // Tool panel toggles (Filters, Import, Settings)
    document.getElementById('filter-panel-btn')?.addEventListener('click', () => PanelManager.openTool('filters'));
    document.getElementById('import-btn')?.addEventListener('click', () => PanelManager.openTool('import'));
    document.getElementById('settings-btn')?.addEventListener('click', () => PanelManager.openTool('settings'));

    // Render tool bodies when the tool panel opens
    document.addEventListener('toolpanel:rendered', (e) => {
      const { type } = e.detail;
      if (type === 'filters') {
        renderTagDrawer();
        bindFilterPanelBody();
      } else if (type === 'settings') {
        loadSettingsIntoPanel();
      } else if (type === 'import') {
        bindImportPanelBody();
      }
    });

    // Delegated clicks for tag chips + category headers (tool panel bodies re-render)
    document.addEventListener('click', (e) => {
      const header = e.target.closest('.tag-category-header');
      if (header) {
        const cat = header.dataset.cat;
        if (expandedCategories.has(cat)) expandedCategories.delete(cat);
        else expandedCategories.add(cat);
        renderTagDrawer();
        return;
      }
      const chipInDrawer = e.target.closest('#filter-tag-drawer .tag-chip');
      if (!chipInDrawer) return;
      const tag = chipInDrawer.dataset.tag;
      const idx = activeTags.indexOf(tag);
      if (idx >= 0) activeTags.splice(idx, 1);
      else activeTags.push(tag);
      renderTagDrawer();
      renderActiveFilters();
      renderGrid();
    });

    $activeFilters.addEventListener('click', function (e) {
      if (e.target.id === 'clear-filters' || e.target.closest('#clear-filters')) {
        activeTags = [];
        needsReviewOnly = false;
        offlineOnly = false;
        syncReviewToggle();
        renderTagDrawer();
        if (selectedWeek) { setWeekFilter(null); return; }
        renderActiveFilters();
        renderGrid();
        return;
      }
      const pill = e.target.closest('.active-filter-pill');
      if (!pill) return;
      if (pill.dataset.week) { setWeekFilter(null); return; }
      if (pill.dataset.offline) { setOfflineOnly(false); return; }
      if (pill.dataset.review) { setNeedsReview(false); return; }
      const idx = parseInt(pill.dataset.idx, 10);
      activeTags.splice(idx, 1);
      renderTagDrawer();
      renderActiveFilters();
      renderGrid();
    });

    // Card click -> open item in the side panel
    $grid.addEventListener('click', function (e) {
      if (e.target.closest('a')) return;
      const card = e.target.closest('.card');
      if (!card || !card.dataset.slug) return;
      PanelManager.open(card.dataset.slug, { originCard: card });
    });
  }

  // --- Utility ---
  function renderTagPill(tag, category, shared) {
    const cls = CAT_CLASS[category] || 'tag-format';
    const sharedCls = shared ? ' tag-shared' : '';
    if (category === 'color') {
      const hex = COLOR_MAP[tag] || COLOR_MAP[tag.replace(/[-_\s]/g, '_')] || '#888';
      return `<span class="card-tag ${cls}${sharedCls}"><span class="color-dot" style="background:${hex}"></span>${tag}</span>`;
    }
    return `<span class="card-tag ${cls}${sharedCls}">${tag}</span>`;
  }

  function escHtml(str) {
    const d = document.createElement('div');
    d.textContent = str;
    return d.innerHTML;
  }

  // --- Capture: Paste handler ---
  function bindPasteHandler() {
    document.addEventListener('paste', (e) => {
      // Skip if any input or textarea is focused (search, settings, import modal)
      const active = document.activeElement;
      if (active && (active.tagName === 'INPUT' || active.tagName === 'TEXTAREA')) return;
      // Skip if any tool panel is open (user might be interacting with it)
      if (document.querySelector('.panel-tool')) return;

      const text = e.clipboardData.getData('text/plain');
      const files = e.clipboardData.files;

      const urls = text ? text.match(/https?:\/\/[^\s<>"']+/g) : null;

      if (files && files.length > 0) {
        for (const file of files) {
          if (file.type.startsWith('image/')) captureImage(file);
        }
        e.preventDefault();
      } else if (urls && urls.length > 0) {
        e.preventDefault();
        if (urls.length === 1) captureURL(urls[0]);
        else captureBulkURLs(urls);
      } else if (text && text.trim() && text.trim().length > 5) {
        e.preventDefault();
        captureText(text.trim());
      }
    });
  }

  function insertPlaceholder(id) {
    // Target the first `.masonry-col` so the placeholder sits inside a
    // flex column track (correct width). Direct prepend onto the section
    // would make the card a sibling flex-track with no `flex: 1 1 0`
    // constraint \u2014 it then consumes its image's natural width, visible
    // as an oversized "Adding\u2026" card.
    const firstCol = $grid.querySelector('.masonry-section .masonry-col');
    if (!firstCol) return;
    const ph = document.createElement('div');
    ph.className = 'card card-adding';
    ph.dataset.placeholderId = id;
    ph.innerHTML = `<div class="card-visual-area"><div class="card-placeholder adding-pulse"><span>Adding\u2026</span></div></div>`;
    firstCol.prepend(ph);
  }

  function replacePlaceholder(id, rawItem) {
    // Always normalize so the grid card, panel, and refresh paths see
    // the same shape (tags array, images[], snippets[], image_path).
    const item = normalizeItem(rawItem || {});

    const ph = $grid.querySelector(`[data-placeholder-id="${id}"]`);
    if (ph) {
      ph.outerHTML = renderCard(item, 0);
    } else {
      // Fallback: prepend to the first masonry column (same reason as
      // insertPlaceholder — must live inside a .masonry-col, not directly
      // under .masonry-section).
      const firstCol = $grid.querySelector('.masonry-section .masonry-col');
      if (firstCol) firstCol.insertAdjacentHTML('afterbegin', renderCard(item, 0));
    }
    // Keep both the array and the lookup in sync
    allItems.unshift(item);
    itemsBySlug[item.slug] = item;
    folderWrite(item);
    renderStats();
  }

  // Returns the saved item (or the one you already had), or null. `quiet`: no toast.
  async function captureURL(urlStr, quiet) {
    const id = 'ph-' + Date.now() + Math.random();
    insertPlaceholder(id);
    try {
      const res = await apiFetch('/api/capture', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ type: 'url', content: urlStr }),
      });
      const item = await res.json();
      if (res.status === 409) {
        removePlaceholder(id);
        if (!quiet) showToast('Item already exists: ' + (item.existing?.title || urlStr));
        return item.existing || null;
      }
      if (!res.ok) {
        removePlaceholder(id);
        showToast('Capture failed');
        return null;
      }
      replacePlaceholder(id, item);
      if (!quiet) { showToast('Added: ' + item.title); enqueueForCuration(item.slug); }
      return item;
    } catch (err) {
      removePlaceholder(id);
      showToast('Error: ' + err.message);
      return null;
    }
  }

  async function captureImage(file, title, quiet) {
    const id = 'ph-' + Date.now() + Math.random();
    insertPlaceholder(id);
    try {
      const buf = await file.arrayBuffer();
      const q = title ? `?title=${encodeURIComponent(title)}` : '';
      const res = await apiFetch('/api/upload-image' + q, {
        method: 'POST',
        headers: { 'Content-Type': file.type },
        body: buf,
      });
      const item = await res.json();
      if (!res.ok) { removePlaceholder(id); showToast('Image capture failed'); return null; }
      replacePlaceholder(id, item);
      if (!quiet) { showToast('Added image'); enqueueForCuration(item.slug); }
      return item;
    } catch (err) {
      removePlaceholder(id);
      showToast('Error: ' + err.message);
      return null;
    }
  }

  async function captureText(text, title) {
    const id = 'ph-' + Date.now() + Math.random();
    insertPlaceholder(id);
    try {
      const res = await apiFetch('/api/capture', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ type: 'text', content: text, ...(title ? { title } : {}) }),
      });
      const item = await res.json();
      if (!res.ok) { removePlaceholder(id); showToast('Text capture failed'); return; }
      replacePlaceholder(id, item);
      showToast('Added note: ' + item.title);
      enqueueForCuration(item.slug);
    } catch (err) {
      removePlaceholder(id);
      showToast('Error: ' + err.message);
    }
  }

  function removePlaceholder(id) {
    const ph = $grid.querySelector(`[data-placeholder-id="${id}"]`);
    if (ph) ph.remove();
  }

  // --- Bulk capture (polling-based for serverless) ---
  async function captureBulkURLs(urls) {
    const ids = urls.map((_, i) => 'bulk-' + Date.now() + '-' + i);
    ids.forEach(id => insertPlaceholder(id));
    showToast(`Adding ${urls.length} items...`);

    try {
      const res = await apiFetch('/api/capture-bulk', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ urls }),
      });
      const { batchId, completed: initialCompleted, status: initialStatus } = await res.json();

      // Handle results from inline processing
      if (initialCompleted > 0) {
        const statusRes = await apiFetch(`/api/batch-status?id=${batchId}`);
        const statusData = await statusRes.json();
        processResults(statusData.results, ids);
      }

      // If all done inline, no need to poll
      if (initialStatus === 'completed') {
        showToast(`Done! Added ${urls.length} items.`);
        return;
      }

      // Poll for remaining items
      const processed = new Set();
      const poll = setInterval(async () => {
        try {
          const statusRes = await apiFetch(`/api/batch-status?id=${batchId}`);
          const data = await statusRes.json();
          processResults(data.results, ids, processed);

          if (data.status === 'completed' || data.status === 'failed') {
            clearInterval(poll);
            showToast(`Done! Added ${data.completed} items.`);
            // Clean any remaining placeholders
            ids.forEach(id => removePlaceholder(id));
          }
        } catch {
          clearInterval(poll);
          ids.forEach(id => removePlaceholder(id));
        }
      }, 3000);
    } catch (err) {
      ids.forEach(id => removePlaceholder(id));
      showToast('Bulk capture failed');
    }
  }

  function processResults(results, ids, processed) {
    if (!results) return;
    const seen = processed || new Set();
    for (const r of results) {
      if (seen.has(r.index)) continue;
      seen.add(r.index);
      const phId = ids[r.index];
      if (r.item && !r.item.is_duplicate && !r.error) {
        const item = normalizeItem(r.item);
        replacePlaceholder(phId, item);
        enqueueForCuration(item.slug);
      } else {
        removePlaceholder(phId);
      }
    }
  }

  // --- Enrichment polling ---
  // Active polls, keyed by slug, so we don't stack them when a panel
  // re-renders or an item is captured twice in quick succession.
  const activePolls = new Map();

  /**
   * Watch an item in the DB until enrichment lands (or times out).
   *
   * The capture API returns with `enrichment_status='text_done'`. As the
   * server runs vision and candidate extraction, the status advances to
   * 'vision_done' and finally 'candidates_done'. Each tick re-renders the
   * grid card and diffs any open panel so new tags, image candidates, and
   * snippet candidates appear without a reload.
   *
   * Polls every 3s up to maxAttempts (default 14 → ~42s, generous to cover
   * the extra HTML-fetch + Claude call the candidates phase adds). Stops
   * early on `candidates_done` / `error`, or if the item is deleted.
   */
  function pollForEnrichment(slug, { maxAttempts = 14, interval = 3000 } = {}) {
    if (!slug) return null;
    const existing = activePolls.get(slug);
    if (existing) return existing;

    let attempts = 0;
    let timer = null;
    let cancelled = false;
    // Track the appearance we last rendered so ticks that don't change the
    // card skip the DOM replacement — the unconditional per-tick re-render was
    // re-creating each <img> every few seconds, i.e. the grid "blinking".
    let lastRenderedSig = $grid.querySelector(`.card[data-slug="${slug}"]`)?.dataset.renderSig ?? null;

    const stop = () => {
      cancelled = true;
      if (timer) { clearTimeout(timer); timer = null; }
      activePolls.delete(slug);
    };

    const tick = async () => {
      if (cancelled) return;
      attempts++;
      try {
        const data = (await Stello.apiGet(`/api/item?slug=${encodeURIComponent(slug)}`))?.item;
        if (!data) { stop(); return; }

        const item = normalizeItem(data);
        const idx = allItems.findIndex(i => i.slug === slug);
        if (idx >= 0) allItems[idx] = item;
        itemsBySlug[slug] = item;
        folderWrite(item);

        // Only mutate the DOM when the card's visible state actually changed.
        const sig = cardRenderSig(item);
        if (sig !== lastRenderedSig) {
          lastRenderedSig = sig;

          // Rebuild the related-items index so tag-based recommendations
          // reflect the new vision tags immediately.
          buildRelatedIndex();

          // Re-render the in-grid card (image + text content may have changed)
          const cardEl = $grid.querySelector(`.card[data-slug="${slug}"]`);
          if (cardEl) cardEl.outerHTML = renderCard(item, 0);

          // Push live updates into any open panel for this slug.
          PanelManager.refreshItem(slug);
        }

        const status = item.enrichment_status;
        if (status === 'candidates_done' || status === 'error' || attempts >= maxAttempts) {
          stop();
          return;
        }
      } catch {
        // Transient — keep polling until maxAttempts.
      }
      if (!cancelled) timer = setTimeout(tick, interval);
    };

    timer = setTimeout(tick, interval);
    const controller = { slug, stop };
    activePolls.set(slug, controller);
    return controller;
  }

  // Back-compat alias retained in case legacy call sites exist.
  const pollForReview = pollForEnrichment;

  // --- Toast notifications ---
  // `action`: { label, run } adds a button (the calendar's "Saved · Show").
  function showToast(msg, action) {
    let toast = document.getElementById('toast');
    if (!toast) {
      toast = document.createElement('div');
      toast.id = 'toast';
      toast.className = 'toast';
      document.body.appendChild(toast);
    }
    toast.textContent = msg;
    toast.classList.toggle('has-action', !!action);
    if (action) {
      const b = document.createElement('button');
      b.type = 'button'; b.className = 'toast-action'; b.textContent = action.label;
      b.addEventListener('click', () => { toast.classList.remove('toast-visible'); action.run(); });
      toast.appendChild(b);
    }
    toast.classList.add('toast-visible');
    clearTimeout(toast._timer);
    toast._timer = setTimeout(() => toast.classList.remove('toast-visible'), action ? 6000 : 3000);
  }

  // --- Import tool panel body (wired when the panel opens) ---
  // --- Filters tool panel body (wire the search input when the panel opens) ---
  function setNeedsReview(on) {
    needsReviewOnly = !!on;
    syncReviewToggle();
    renderActiveFilters();
    renderGrid();
  }
  function syncReviewToggle() {
    const t = document.getElementById('filter-needs-review');
    if (t) {
      t.classList.toggle('is-on', needsReviewOnly);
      t.setAttribute('aria-pressed', needsReviewOnly ? 'true' : 'false');
    }
    const o = document.getElementById('filter-offline');
    if (o) {
      o.classList.toggle('is-on', offlineOnly);
      o.setAttribute('aria-pressed', offlineOnly ? 'true' : 'false');
    }
  }
  function setOfflineOnly(on) {
    offlineOnly = !!on;
    syncReviewToggle();
    renderActiveFilters();
    renderGrid();
  }

  function bindFilterPanelBody() {
    const $review = document.getElementById('filter-needs-review');
    if ($review) {
      syncReviewToggle();
      $review.addEventListener('click', () => setNeedsReview(!needsReviewOnly));
    }
    const $offline = document.getElementById('filter-offline');
    if ($offline) $offline.addEventListener('click', () => setOfflineOnly(!offlineOnly));
    const $search = document.getElementById('filter-search');
    if (!$search) return;
    $search.value = tagSearchQuery;
    $search.addEventListener('input', () => {
      tagSearchQuery = $search.value;
      renderTagDrawer();
    });
  }

  function bindImportPanelBody() {
    const $importSubmit = document.querySelector('.panel-tool[data-tool="import"] .import-submit');
    const $importText = document.querySelector('.panel-tool[data-tool="import"] .import-textarea');
    if ($importSubmit && $importText) {
      $importSubmit.addEventListener('click', () => {
        const text = $importText.value;
        const urls = text.match(/https?:\/\/[^\s<>"']+/g);
        if (urls && urls.length > 0) {
          captureBulkURLs(urls);
          $importText.value = '';
          PanelManager.closeTool();
        } else {
          showToast('No URLs found');
        }
      });
    }

    const $fileInput = document.querySelector('.panel-tool[data-tool="import"] .import-file');
    if ($fileInput) {
      $fileInput.addEventListener('change', (e) => {
        const file = e.target.files[0];
        if (!file) return;
        const reader = new FileReader();
        reader.onload = () => {
          const text = reader.result;
          const urls = text.match(/https?:\/\/[^\s<>"')]+/g);
          if (urls && urls.length > 0) {
            const unique = [...new Set(urls)];
            captureBulkURLs(unique);
            PanelManager.closeTool();
            showToast(`Importing ${unique.length} URLs from file...`);
          } else {
            showToast('No URLs found in file');
          }
        };
        reader.readAsText(file);
        e.target.value = '';
      });
    }

    // Choose Photo (Mac CaptureSheet): each picked image becomes an item.
    const $photoInput = document.querySelector('.panel-tool[data-tool="import"] .import-photo-input');
    if ($photoInput) {
      $photoInput.addEventListener('change', (e) => {
        const files = [...(e.target.files || [])];
        e.target.value = '';
        if (!files.length) return;
        PanelManager.closeTool();
        DropManager.importFiles(files);
      });
    }

    const $dropZone = document.querySelector('.panel-tool[data-tool="import"] .import-drop-zone');
    if ($dropZone) {
      $dropZone.addEventListener('dragover', (e) => { e.preventDefault(); $dropZone.classList.add('drag-over'); });
      $dropZone.addEventListener('dragleave', () => $dropZone.classList.remove('drag-over'));
      $dropZone.addEventListener('drop', (e) => {
        e.preventDefault();
        e.stopPropagation(); // a list file here imports its URLs, not a new note
        $dropZone.classList.remove('drag-over');
        const file = e.dataTransfer.files[0];
        if (file) {
          const reader = new FileReader();
          reader.onload = () => {
            const urls = reader.result.match(/https?:\/\/[^\s<>"')]+/g);
            if (urls) {
              const unique = [...new Set(urls)];
              captureBulkURLs(unique);
              PanelManager.closeTool();
            }
          };
          reader.readAsText(file);
        }
      });
    }
  }

  // --- Profile (the Mac's UserProfileStore: name, designation, photo) ---
  // Lives in the account (/api/me/profile), so every browser shows the same one.
  // The photo replaces the bottom bar's person icon, as on the Mac.
  const ProfileManager = (() => {
    let profile = { name: '', designation: '', avatar_path: null };
    let loaded = null;

    function paintBar() {
      const $btn = document.getElementById('settings-btn');
      if (!$btn) return;
      if (profile.avatar_path) {
        $btn.innerHTML = `<img class="bar-avatar-img" src="${escHtml(profile.avatar_path)}" alt="">`;
        $btn.classList.add('has-photo');
      } else if ($btn.classList.contains('has-photo')) {
        $btn.classList.remove('has-photo');
        $btn.innerHTML = icon('user-circle');
      }
    }

    function paintPanel($panel) {
      const $img = $panel.querySelector('.profile-avatar-img');
      if ($img) {
        $img.innerHTML = profile.avatar_path
          ? `<img src="${escHtml(profile.avatar_path)}" alt="">`
          : icon('user-circle');
        $img.parentElement.classList.toggle('has-photo', !!profile.avatar_path);
      }
      const $name = $panel.querySelector('.profile-name');
      const $des = $panel.querySelector('.profile-designation');
      if ($name && document.activeElement !== $name) $name.value = profile.name || '';
      if ($des && document.activeElement !== $des) $des.value = profile.designation || '';
    }

    async function load() {
      if (!loaded) {
        loaded = (async () => {
          try {
            const res = await apiFetch('/api/me/profile');
            if (res.ok) profile = await res.json();
          } catch { /* signed out or offline: keep the empty profile */ }
          paintBar();
        })();
      }
      return loaded;
    }

    async function saveText(patch) {
      const res = await apiFetch('/api/me/profile', {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(patch),
      });
      if (res.ok) profile = await res.json();
    }

    async function savePhoto(file, $panel) {
      if (!file || !file.type.startsWith('image/')) return;
      $panel.querySelector('.profile-avatar')?.classList.add('is-busy');
      try {
        const res = await apiFetch('/api/me/profile', {
          method: 'POST',
          headers: { 'Content-Type': file.type },
          body: file,
        });
        if (!res.ok) throw new Error('upload failed');
        profile = await res.json();
        paintBar();
        paintPanel($panel);
      } catch {
        showToast('Couldn\u2019t save the photo');
      } finally {
        $panel.querySelector('.profile-avatar')?.classList.remove('is-busy');
      }
    }

    // Wires the settings panel's profile header (called each time it opens).
    async function bindPanel($panel) {
      await load();
      paintPanel($panel);
      const $input = $panel.querySelector('.profile-avatar-input');
      if ($input) $input.addEventListener('change', () => { savePhoto($input.files[0], $panel); $input.value = ''; });
      for (const [sel, key] of [['.profile-name', 'name'], ['.profile-designation', 'designation']]) {
        const $f = $panel.querySelector(sel);
        if (!$f) continue;
        const commit = () => {
          const v = $f.value.trim();
          if (v !== (profile[key] || '')) saveText({ [key]: v }).catch(() => showToast('Couldn\u2019t save the profile'));
        };
        $f.addEventListener('blur', commit);
        $f.addEventListener('keydown', (e) => {
          if (e.key === 'Enter') { e.preventDefault(); $f.blur(); }
          if (e.key === 'Escape') { $f.value = profile[key] || ''; $f.blur(); }
        });
      }
    }

    return { init: load, bindPanel };
  })();

  // --- Settings tool panel body (wired when the panel opens) ---
  async function loadSettingsIntoPanel() {
    const $panel = document.querySelector('.panel-tool[data-tool="settings"]');
    if (!$panel) return;
    ProfileManager.bindPanel($panel);
    const $keyInput = $panel.querySelector('.settings-key');
    const $profileInput = $panel.querySelector('.settings-profile');
    const $status = $panel.querySelector('.settings-status');

    try {
      const res = await apiFetch('/api/config');
      const config = await res.json();
      if (config.active_profile && config.profiles[config.active_profile]) {
        const p = config.profiles[config.active_profile];
        $keyInput.placeholder = p.has_key ? `Key: ${p.key_preview}` : 'Enter API key...';
        $profileInput.value = config.active_profile;
      }
      $status.textContent = config.active_profile ? `Active: ${config.active_profile}` : 'No API key configured';
    } catch { /* silent */ }

    const $save = $panel.querySelector('.settings-save');
    if ($save) {
      $save.addEventListener('click', async () => {
        const key = $keyInput.value;
        const profile = $profileInput.value || 'default';
        if (!key) { showToast('Enter an API key'); return; }
        try {
          await apiFetch('/api/config', {
            method: 'PUT',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ profile, key }),
          });
          $keyInput.value = '';
          $status.textContent = `Saved! Active: ${profile}`;
          showToast('API key saved');
        } catch {
          showToast('Failed to save key');
        }
      });
    }

    // --- Theme controls ---

    // Mode toggle (System / Light / Dark) + the current mode's six accents.
    const $modeToggle = $panel.querySelector('#theme-mode-toggle');
    const $swatches = $panel.querySelector('#accent-swatches');
    const renderThemeControls = () => {
      const p = ThemeManager.load();
      if ($modeToggle) {
        const mode = p.mode === 'light' || p.mode === 'dark' ? p.mode : 'system';
        $modeToggle.querySelectorAll('.theme-toggle-option').forEach(o =>
          o.classList.toggle('active', o.dataset.mode === mode));
      }
      if ($swatches) {
        const current = ThemeManager.resolvedAccent(p);
        $swatches.innerHTML = ThemeManager.ACCENTS[ThemeManager.resolvedMode(p)].map(a => {
          const label = a.charAt(0).toUpperCase() + a.slice(1);
          return `<button class="accent-swatch${a === current ? ' active' : ''}" data-accent="${a}" type="button" style="background:${ThemeManager.SWATCH[a]}" aria-label="${label} accent" aria-pressed="${a === current}" title="${label}"></button>`;
        }).join('');
      }
    };
    renderThemeControls();
    if ($modeToggle) {
      $modeToggle.addEventListener('click', (e) => {
        const opt = e.target.closest('[data-mode]');
        if (!opt) return;
        ThemeManager.setMode(opt.dataset.mode);
        renderThemeControls();
      });
    }
    if ($swatches) {
      $swatches.addEventListener('click', (e) => {
        const sw = e.target.closest('.accent-swatch');
        if (!sw) return;
        ThemeManager.setAccent(sw.dataset.accent);
        renderThemeControls();
      });
    }
    const onThemeChange = () => {
      if (!$panel.isConnected) { document.removeEventListener('stello:themechange', onThemeChange); return; }
      renderThemeControls();
    };
    document.addEventListener('stello:themechange', onThemeChange);

    // Grid columns stepper.
    const $cols = $panel.querySelector('#grid-columns');
    if ($cols) {
      const $label = $cols.querySelector('.grid-columns-label');
      const paint = () => {
        $label.textContent = zoomCols === 0 ? 'Auto' : `${zoomCols} column${zoomCols === 1 ? '' : 's'}`;
        $cols.querySelector('[data-step="-1"]').disabled = zoomCols === 0;
        $cols.querySelector('[data-step="1"]').disabled = zoomCols === MAX_COLS;
      };
      paint();
      $cols.addEventListener('click', (e) => {
        const b = e.target.closest('[data-step]');
        if (!b) return;
        setGridColumns(Math.max(0, Math.min(MAX_COLS, zoomCols + Number(b.dataset.step))));
        paint();
      });
    }

    // Account: which sign-in methods are linked, link Apple ID.
    (async () => {
      const session = await Stello.getSession();
      const cfg = await Stello.getAuthConfig();
      if (!session) return;
      const $email = $panel.querySelector('.settings-account-email');
      const $link = $panel.querySelector('.settings-link-apple');
      const $acctStatus = $panel.querySelector('.settings-account-status');
      const providers = new Set((session.identities || []).map(i => i.provider));
      if ($email) $email.textContent = session.user.email || 'Apple ID';
      if ($acctStatus) $acctStatus.textContent = providers.has('apple') ? 'Apple ID linked' : '';
      if ($link && cfg.apple && !providers.has('apple')) {
        $link.hidden = false;
        $link.addEventListener('click', () => Stello.signInWithApple({ link: true }));
      }
    })();

    // Folders (folder engine plan 4b): the folders Stello reads and writes, with add /
    // replace / remove and the one that takes new saves. The grid still comes from D1.
    const $folders = $panel.querySelector('.settings-folders');
    if ($folders) {
      const F = window.StelloFolders;
      const $list = $folders.querySelector('.settings-folders-list');
      const $add = $folders.querySelector('.settings-folder-add');
      const $hint = $folders.querySelector('.settings-folders-hint');
      const TIDY = 'Stello may tidy this folder and add Markdown files and folders to it. Nothing already in it is lost or removed.';
      const paint = () => {
        if (!$folders.isConnected) { document.removeEventListener('stello:folderschange', paint); return; }
        if (!F || !F.supported) {
          $list.innerHTML = '';
          $add.hidden = true;
          $hint.textContent = 'Folders open in Chrome, Edge or Arc on a computer. Google Drive and Dropbox come next.';
          return;
        }
        const rows = F.list();
        $list.innerHTML = rows.map(f => {
          const state = f.reading ? 'Reading…'
            : f.status === 'needs-access' ? 'Not reachable: allow access again'
            : f.status === 'error' ? (f.error || 'Couldn’t read this folder')
            : `${(f.count || 0).toLocaleString()} item${f.count === 1 ? '' : 's'} · read ${F.agoLabel(f.scannedAt)}`;
          const saves = f.takesSaves ? '<span class="settings-folder-saves">New saves go here</span>'
            : rows.length > 1 ? '<button type="button" class="settings-folder-action settings-folder-saves-btn" data-act="saves">Use for new saves</button>' : '';
          // Part 3: per folder, Stello items only or also the person's own files.
          const reads = `<span class="settings-folder-meta">${f.ingest ? 'Stello items and other files' : 'Stello items only'}</span>
              <button type="button" class="settings-folder-action settings-folder-saves-btn" data-act="ingest">${f.ingest ? 'Only read Stello items' : 'Also read other files'}</button>`;
          return `<div class="settings-theme-row settings-folder" data-folder="${escAttr(f.id)}">
            <div class="settings-folder-text">
              <span class="settings-folder-name">${escHtml(f.name)}</span>
              <span class="settings-folder-meta">${escHtml(state)}</span>
              ${saves}
              ${reads}
            </div>
            <div class="settings-folder-actions">
              ${f.status === 'needs-access' ? '<button type="button" class="settings-folder-action" data-act="reconnect">Allow</button>' : ''}
              <button type="button" class="settings-folder-action" data-act="replace">Replace</button>
              <button type="button" class="settings-folder-action" data-act="remove">Remove</button>
            </div>
          </div>`;
        }).join('');
        $hint.textContent = rows.length
          ? `${TIDY} Removing a folder only hides it here; its files stay as they are.`
          : 'Stello shows only the items in the folders you add here, such as iCloud Drive/Stello.';
        paintMissing(rows);
      };
      // The check (grid part 1): items saved in Stello that none of the folders holds.
      // They don't show in the grid; they can be written back into the new-saves folder.
      const $missing = $folders.querySelector('.settings-folders-missing');
      let missingOpen = false;
      const missingItems = () => allItems.filter(i => !F.holds(i.id));
      const paintMissing = (rows) => {
        if (!$missing) return;
        const busy = rows.some(f => f.reading);
        const saves = rows.find(f => f.takesSaves && f.status === 'granted');
        const list = rows.length && libraryComplete && !busy ? missingItems() : [];
        $missing.hidden = !list.length;
        if (!list.length) { $missing.innerHTML = ''; return; }
        const n = list.length.toLocaleString();
        $missing.innerHTML = `<p class="settings-folders-missing-text">${n} item${list.length === 1 ? ' is' : 's are'} saved in Stello but not in any of these folders, so ${list.length === 1 ? 'it doesn’t' : 'they don’t'} show.</p>
          <div class="settings-folders-missing-buttons">
            <button type="button" class="settings-folder-action" data-missing="show">${missingOpen ? 'Hide the list' : 'Show them'}</button>
            ${saves ? `<button type="button" class="settings-folder-action" data-missing="put">Add them to ${escHtml(saves.name)}</button>` : ''}
          </div>
          ${missingOpen ? `<ul class="settings-folders-missing-list">${list.slice(0, 200).map(i => `<li>${escHtml(i.title || i.source_url || i.slug)}</li>`).join('')}${list.length > 200 ? `<li>and ${(list.length - 200).toLocaleString()} more</li>` : ''}</ul>` : ''}`;
      };
      if ($missing) $missing.addEventListener('click', async (e) => {
        const b = e.target.closest('[data-missing]');
        if (!b) return;
        if (b.dataset.missing === 'show') { missingOpen = !missingOpen; paint(); return; }
        b.disabled = true;
        const n = await F.putBack(missingItems());
        showToast(n ? `Added ${n.toLocaleString()} item${n === 1 ? '' : 's'} to the folder` : 'Couldn’t write to the folder');
      });
      const folderClashToast = (r) => {
        if (r.duplicate) showToast(`${r.duplicate.name} is already added`);
        else if (r.covered) showToast(`Already covered by ${r.covered.name}`);
        else if (r.covers) showToast(`That folder holds ${r.covers.name}, which is already added`);
      };
      document.addEventListener('stello:folderschange', paint);
      if (F && F.supported) F.load().then(paint); else paint();
      // Asked once per folder, right after picking it: Stello items only, or also its other files.
      const OTHER_FILES = 'Markdown, text, CSV, bookmark and link files';
      const chooseReads = (name) => new Promise((resolve) => {
        const $ask = document.createElement('div');
        $ask.className = 'settings-folder-ask';
        $ask.innerHTML = `<span class="settings-folder-name">What should Stello read from ${escHtml(name)}?</span>
          <div class="settings-actions">
            <button type="button" class="settings-save" data-reads="items">Stello items only</button>
            <button type="button" class="settings-save" data-reads="all">Also its other files</button>
            <button type="button" class="settings-folder-action" data-reads="cancel">Cancel</button>
          </div>
          <p class="settings-hint">Other files are its ${OTHER_FILES}: each web address in them becomes an item, saved as a Markdown file in this folder. ${TIDY}</p>`;
        $list.after($ask);
        $add.hidden = true;
        $ask.addEventListener('click', (e) => {
          const b = e.target.closest('[data-reads]');
          if (!b) return;
          $ask.remove();
          $add.hidden = false;
          resolve(b.dataset.reads === 'cancel' ? null : b.dataset.reads === 'all');
        });
      });
      $add.addEventListener('click', async () => {
        try {
          const r = await F.add(chooseReads);
          if (r) folderClashToast(r);
        } catch { showToast('Couldn’t open that folder'); }
      });
      $list.addEventListener('click', async (e) => {
        const b = e.target.closest('[data-act]');
        const row = b && b.closest('[data-folder]');
        if (!row) return;
        const id = row.dataset.folder;
        try {
          if (b.dataset.act === 'reconnect') await F.reconnect(id);
          if (b.dataset.act === 'saves') await F.setSavesFolder(id);
          if (b.dataset.act === 'ingest') {
            const on = !F.list().find(f => f.id === id)?.ingest;
            await F.setIngest(id, on);
            showToast(on ? 'Reading its other files: their links become items' : 'Stello items only. Items already made stay.');
          }
          if (b.dataset.act === 'replace') {
            const r = await F.replace(id);
            if (r) folderClashToast(r);
          }
          if (b.dataset.act === 'remove') { await F.remove(id); showToast('Folder removed. Its files are untouched.'); }
        } catch { showToast('Couldn’t change that folder'); }
      });
    }

    // Bookmarklet (the web's Share Extension): opens save.html in a small window with
    // the page's link and title. Dragged to the bookmarks bar; a click here does nothing.
    const $bm = $panel.querySelector('.settings-bookmarklet-link');
    if ($bm) {
      const target = JSON.stringify(location.origin + '/save.html');
      $bm.href = 'javascript:(function(){window.open(' + target +
        "+'?url='+encodeURIComponent(location.href)+'&title='+encodeURIComponent(document.title)," +
        "'stello-save','width=420,height=300')})()";
      $bm.addEventListener('click', e => e.preventDefault());
    }

    // Logout — ends the session and redirects to the login page
    const $logout = $panel.querySelector('.settings-logout');
    if ($logout) {
      $logout.addEventListener('click', () => {
        if (window.Stello && Stello.signOut) Stello.signOut();
      });
    }

    // Version check
    if (window.Stello && Stello.checkForUpdate) {
      const update = await Stello.checkForUpdate(APP_VERSION);
      if (update && update.available) {
        const banner = document.createElement('div');
        banner.className = 'settings-update-banner';
        banner.innerHTML = `
          <div class="update-title">Update available: ${escHtml(update.latest)}</div>
          <div class="update-changelog">${escHtml(update.changelog || '')}</div>
          ${update.migration ? '<div class="update-migration">Migration required — see changelog</div>' : '<div class="update-migration">No migration needed</div>'}
          <div class="update-instructions"><code>git pull upstream main && git push</code></div>
          <div class="update-versions">Current: ${escHtml(update.current)} &middot; Latest: ${escHtml(update.latest)}</div>
        `;
        $panel.prepend(banner);

        // Show badge on settings button
        const $settingsBtn = document.getElementById('settings-btn');
        if ($settingsBtn && !$settingsBtn.querySelector('.update-badge')) {
          const badge = document.createElement('span');
          badge.className = 'update-badge';
          $settingsBtn.appendChild(badge);
        }
      }
    }
  }

  // =========================================================================
  // === PanelManager — owns ONE side panel (item OR tool) ===================
  // Dual-panel comparison was removed; it'll return on the item detail page
  // later (see BACKLOG.md). Item and tool panels are mutually exclusive on
  // the home grid — opening either implicitly closes the other so the grid
  // never has to compete with two panels for width.
  // =========================================================================
  const PanelManager = (function () {
    const MIN_WIDTH = 360;
    const MAX_WIDTH = 480;
    const STORAGE_KEY = 'stello.panels';

    const state = {
      slug: null,         // open item slug, or null
      tool: null,         // 'filters' | 'settings' | 'import' | null
      originSlug: null,   // card slug that triggered the item panel (for focus return)
    };

    let $container, $announcer;

    // Panel width is always 25% of viewport (rounded), clamped to [320, 480].
    // No user-resize affordance — viewport drives it, simple and predictable.
    // Plus `getPanelExtra()`: with fixed card sizes the grid drops a column
    // when the panel opens, and the panel absorbs the leftover strip.
    function computePanelWidth() {
      return Math.max(MIN_WIDTH, Math.min(MAX_WIDTH, Math.round(window.innerWidth * 0.25))) + getPanelExtra();
    }
    function applyWidth() {
      const panel = $container && $container.querySelector('.panel');
      if (panel) panel.style.setProperty('--panel-width', computePanelWidth() + 'px');
    }

    // ---- State <-> URL ----
    // `panel1` is read for back-compat with bookmarks from the dual-panel era;
    // writes only ever emit the new `panel` key.
    function syncFromURL() {
      const params = new URLSearchParams(window.location.search);
      const s = params.get('panel') || params.get('panel1');
      if (s && itemsBySlug[s]) { state.slug = s; return true; }
      return false;
    }
    function syncToURL(push) {
      const params = new URLSearchParams(window.location.search);
      params.delete('panel'); params.delete('panel1'); params.delete('panel2');
      if (state.slug) params.set('panel', state.slug);
      const query = params.toString();
      const newURL = window.location.pathname + (query ? '?' + query : '') + window.location.hash;
      history[push ? 'pushState' : 'replaceState']({ panel: state.slug }, '', newURL);
    }

    // ---- State <-> localStorage ----
    // Stores only the open slug now — panel width is derived from viewport
    // at render time. Tolerates legacy keys (`slugs[]`, `width`, `widths[]`,
    // `toolWidth`) on read so old localStorage entries rehydrate cleanly.
    function syncFromStorage() {
      try {
        const raw = localStorage.getItem(STORAGE_KEY);
        if (!raw) return false;
        const data = JSON.parse(raw);
        if (typeof data.slug === 'string' && itemsBySlug[data.slug]) {
          state.slug = data.slug;
        } else if (Array.isArray(data.slugs) && data.slugs[0] && itemsBySlug[data.slugs[0]]) {
          state.slug = data.slugs[0];
        }
        return !!state.slug;
      } catch { return false; }
    }
    function syncToStorage() {
      try {
        localStorage.setItem(STORAGE_KEY, JSON.stringify({
          slug: state.slug,
        }));
      } catch { /* silent */ }
    }

    // ---- Active card color line ----
    function updateActiveCards() {
      // Touch only the cards whose state changes, not every rendered card.
      document.querySelectorAll('.card.card-active').forEach(card => {
        if (card.dataset.slug === state.slug) return;
        card.classList.remove('card-active');
        card.style.removeProperty('--card-active-color');
      });
      if (!state.slug) return;
      const color = dominantColor(itemsBySlug[state.slug]);
      document.querySelectorAll(`.card[data-slug="${cssSelectorEscape(state.slug)}"]`).forEach(card => {
        card.classList.add('card-active');
        card.style.setProperty('--card-active-color', color);
      });
    }

    // ---- Render ----
    function render() {
      if (!$container) return;

      // Tear down whatever's currently mounted. At most one panel can be open
      // at a time (item OR tool), so this is a single create-and-replace pass.
      Array.from($container.children).forEach(el => el.remove());

      if (state.tool) {
        const toolPanel = renderToolPanel(state.tool);
        if (toolPanel) $container.appendChild(toolPanel);
        syncHighlightsToOpenPanels([]);
        return;
      }

      if (!state.slug) { syncHighlightsToOpenPanels([]); return; }
      const item = itemsBySlug[state.slug];
      if (!item) { syncHighlightsToOpenPanels([]); return; }

      // Mac panel: no header bar. The cover bleeds to the top and a
      // floating glass close button sits over it (top-right).
      const panel = document.createElement('aside');
      panel.className = 'panel panel-item';
      panel.dataset.slug = state.slug;
      panel.setAttribute('role', 'region');
      panel.setAttribute('aria-label', `Item detail: ${item.title || state.slug}`);
      panel.setAttribute('tabindex', '-1');
      panel.style.setProperty('--panel-width', computePanelWidth() + 'px');

      const closeBtn = document.createElement('button');
      closeBtn.className = 'panel-float-close';
      closeBtn.type = 'button';
      closeBtn.setAttribute('aria-label', 'Close panel');
      closeBtn.title = 'Close';
      closeBtn.innerHTML = icon('x');
      closeBtn.addEventListener('click', close);
      panel.appendChild(closeBtn);

      const body = document.createElement('div');
      body.className = 'panel-body';
      panel.appendChild(body);
      $container.appendChild(panel);

      if (panelPreview.slug !== state.slug) { panelPreview.slug = state.slug; panelPreview.path = null; }
      rerenderPanelBody(body, item);
      bindPanelBody(body, state.slug);

      syncHighlightsToOpenPanels([state.slug]);
    }

    // ---- Tool panel rendering ----
    const TOOL_TITLES = { filters: 'Filters', settings: 'Settings', import: 'Import URLs' };
    const TOOL_TEMPLATES = { filters: 'tpl-filters', settings: 'tpl-settings', import: 'tpl-import' };

    function renderToolPanel(type) {
      const tpl = document.getElementById(TOOL_TEMPLATES[type]);
      if (!tpl) return null;

      const panel = document.createElement('aside');
      panel.className = 'panel panel-tool';
      panel.dataset.tool = type;
      panel.setAttribute('role', 'region');
      panel.setAttribute('aria-label', TOOL_TITLES[type]);
      panel.setAttribute('tabindex', '-1');
      panel.style.setProperty('--panel-width', computePanelWidth() + 'px');

      const header = document.createElement('header');
      header.className = 'panel-header';
      const title = document.createElement('div');
      title.className = 'panel-tool-title';
      title.textContent = TOOL_TITLES[type];
      header.appendChild(title);

      const actions = document.createElement('div');
      actions.className = 'panel-header-actions';
      const closeBtn = document.createElement('button');
      closeBtn.className = 'panel-close';
      closeBtn.type = 'button';
      closeBtn.setAttribute('aria-label', 'Close panel');
      closeBtn.innerHTML = icon('x');
      closeBtn.addEventListener('click', closeTool);
      actions.appendChild(closeBtn);
      header.appendChild(actions);
      panel.appendChild(header);

      const body = document.createElement('div');
      body.className = 'panel-body';
      body.appendChild(tpl.content.cloneNode(true));
      panel.appendChild(body);

      // Notify listeners the tool body was freshly rendered
      requestAnimationFrame(() => {
        document.dispatchEvent(new CustomEvent('toolpanel:rendered', { detail: { type, body } }));
      });

      return panel;
    }

    function openTool(type) {
      if (state.tool === type) { closeTool(); return; }
      // Mutually exclusive with item panels.
      const previousItem = state.slug;
      state.slug = null;
      state.originSlug = null;
      state.tool = type;
      syncToURL(true);
      syncToStorage();
      render();
      updateActiveCards();
      updateToolButtons();
      announce(`${TOOL_TITLES[type]} opened`);
      if (previousItem) notifyCaptureSlugClosed(previousItem);
    }

    function closeTool() {
      if (!state.tool) return;
      state.tool = null;
      syncToStorage();
      render();
      updateToolButtons();
      announce('Tool panel closed');
    }

    function updateToolButtons() {
      ['filter-panel-btn', 'import-btn', 'settings-btn'].forEach(id => {
        const el = document.getElementById(id);
        if (el) el.classList.remove('is-active');
      });
      const activeId = state.tool === 'filters' ? 'filter-panel-btn'
        : state.tool === 'import' ? 'import-btn'
        : state.tool === 'settings' ? 'settings-btn'
        : null;
      if (activeId) document.getElementById(activeId)?.classList.add('is-active');
    }

    // ---- Announce ----
    function announce(msg) {
      if (!$announcer) return;
      $announcer.textContent = '';
      // Force re-read
      requestAnimationFrame(() => { $announcer.textContent = msg; });
    }

    // ---- Open / close / replace ----
    function open(slug, opts) {
      opts = opts || {};
      if (!itemsBySlug[slug]) return;

      // Same item already open? Flash + focus.
      if (state.slug === slug) {
        const card = document.querySelector(`.card[data-slug="${cssSelectorEscape(slug)}"]`);
        if (card) {
          card.classList.add('card-flash');
          setTimeout(() => card.classList.remove('card-flash'), 400);
        }
        focus();
        return;
      }

      // Opening an item closes any open tool panel (mutually exclusive).
      if (state.tool) {
        state.tool = null;
        updateToolButtons();
      }

      const previousSlug = state.slug;
      state.slug = slug;
      state.originSlug = opts.originCard ? opts.originCard.dataset.slug : null;

      syncToURL(true);
      syncToStorage();
      render();
      updateActiveCards();
      announce(`Panel opened: ${itemsBySlug[slug].title || slug}`);
      focus();

      if (previousSlug && previousSlug !== slug) notifyCaptureSlugClosed(previousSlug);
      recordOpen(slug);
    }

    // Revisit tracking, once per item per page load (Apple: StelloStore.recordOpen).
    const openedThisSession = new Set();
    function recordOpen(slug) {
      // Offline: nothing to send (and no "changes need a connection" toast for a read).
      if (openedThisSession.has(slug) || navigator.onLine === false) return;
      openedThisSession.add(slug);
      postItemUpdate(slug, { record_open: true });
      // Opened items stay offline for 30 days (offline.js); pick this one up now.
      const item = itemsBySlug[slug];
      if (item && window.StelloOffline && libraryComplete) {
        item.last_opened_at = new Date().toISOString();
        StelloOffline.syncImages(allItems);
      }
    }

    function close() {
      if (!state.slug) return;
      const closedSlug = state.slug;
      const originSlug = state.originSlug;
      state.slug = null;
      state.originSlug = null;

      syncToURL(true);
      syncToStorage();
      render();
      updateActiveCards();
      announce('Panel closed');

      if (originSlug) {
        const card = document.querySelector(`.card[data-slug="${cssSelectorEscape(originSlug)}"]`);
        if (card) card.focus({ preventScroll: false });
      }

      notifyCaptureSlugClosed(closedSlug);
    }

    function closeFocused() {
      if (state.tool) { closeTool(); return; }
      if (state.slug) close();
    }

    function focus() {
      const panel = $container && $container.querySelector('.panel');
      if (panel) panel.focus({ preventScroll: false });
    }

    // ---- Keyboard shortcuts ----
    function bindKeys() {
      document.addEventListener('keydown', (e) => {
        if (e.target && e.target.matches && e.target.matches('input, textarea')) return;
        if (e.key === 'Escape') { closeFocused(); return; }
        if (e.key === '1') { focus(); return; }
        if (e.key === '0') {
          const first = document.querySelector('.card');
          if (first) first.focus();
        }
      });
    }

    // ---- Window resize ----
    // Panel width is 25% of viewport (clamped to [320, 480]). When the
    // viewport changes, recompute and apply to whatever panel is open.
    let resizeTimeout = null;
    function onWindowResize() {
      clearTimeout(resizeTimeout);
      resizeTimeout = setTimeout(() => {
        const panel = $container && $container.querySelector('.panel');
        if (panel) panel.style.setProperty('--panel-width', computePanelWidth() + 'px');
      }, 120);
    }

    // ---- Init ----
    function init() {
      $container = document.getElementById('panels-container');
      $announcer = document.getElementById('panel-announcer');
      if (!$container) return;

      // Load precedence: URL first, else localStorage. Tool panel is
      // session-ephemeral and never auto-restored.
      if (!syncFromURL()) syncFromStorage();

      render();
      updateActiveCards();

      window.addEventListener('popstate', () => {
        if (!syncFromURL()) { state.slug = null; state.tool = null; }
        render();
        updateActiveCards();
        updateToolButtons();
      });
      window.addEventListener('resize', onWindowResize);
      bindKeys();
    }

    function cssSelectorEscape(s) {
      if (window.CSS && CSS.escape) return CSS.escape(s);
      return String(s).replace(/([^a-zA-Z0-9_-])/g, '\\$1');
    }

    function refreshAfterGridRender() {
      updateActiveCards();
      // Also re-apply the related-items outline. `highlightRelated` only
      // ran inside `render()` (panel open/close), so cards that came into
      // existence later — when a week is expanded for the first time or a
      // capture inserts a fresh card — never picked up `.card-focused`.
      // The highlight algorithm is already diff-based, so re-running it
      // on every grid render is cheap.
      syncHighlightsToOpenPanels(state.slug ? [state.slug] : []);
    }

    function getOpenSlug() { return state.slug; }

    // Re-renders the open panel's body + footer from the current
    // itemsBySlug snapshot. Called by pollForEnrichment when background
    // vision writes land — lets tag pills and the image update live
    // without re-mounting the whole panel.
    function refreshItem(slug) {
      if (!$container || state.slug !== slug) return;
      const item = itemsBySlug[slug];
      const body = $container.querySelector('.panel-item .panel-body');
      if (item && body) rerenderPanelBody(body, item);
    }

    return {
      init, open, close, focus, applyWidth,
      openTool, closeTool,
      getOpenSlug,
      refreshAfterGridRender, refreshItem,
      state, // expose for debugging
    };
  })();


  // ==== Drag and drop — the Mac's DropImportService ========================
  // Window: images, .md and .txt files become new items (a file's name is its
  // title); dropped links are saved, other dropped text becomes a note.
  // Card or the panel's image strip: images join the item's images, and text
  // (.md / .txt files or plain text) becomes a snippet. Videos stay on the
  // Mac app (they live on the device there). Same limits as the Mac: text up
  // to 5,000 characters.
  const DropManager = (() => {
    const MAX_TEXT = 5000;
    const IMAGE_EXT = /\.(png|jpe?g|heic|webp|gif)$/i;
    const VIDEO_EXT = /\.(mp4|mov)$/i;
    const TEXT_EXT = /\.(md|markdown|txt)$/i;
    let internalDrag = false;   // a drag that started on this page (e.g. a card image)
    let current = null;         // element showing the drop highlight

    function kindOf(file) {
      if (file.type.startsWith('image/') || IMAGE_EXT.test(file.name)) return 'image';
      if (file.type.startsWith('video/') || VIDEO_EXT.test(file.name)) return 'video';
      if (file.type === 'text/plain' || file.type === 'text/markdown' || TEXT_EXT.test(file.name)) return 'text';
      return null;
    }
    function fileTitle(file) {
      const base = file.name.replace(/\.[^.]+$/, '').replace(/[-_]+/g, ' ').trim();
      return base || 'Dropped file';
    }
    function droppedText(dt) {
      const uri = dt.getData('text/uri-list');
      if (uri) return uri.split('\n').map(l => l.trim()).filter(l => l && !l.startsWith('#')).join('\n');
      return dt.getData('text/plain') || '';
    }
    function accepts(dt) {
      if (!dt || internalDrag) return false;
      const types = [...(dt.types || [])];
      return types.includes('Files') || types.includes('text/uri-list') || types.includes('text/plain');
    }
    function targetFor(el) {
      if (!el || !el.closest) return { kind: 'window' };
      if (el.closest('.import-drop-zone')) return null; // its own handler
      // Links and pictures from Safari or another app land on the canvas where dropped.
      const stage = el.closest('.lc-stage');
      if (stage && window.StelloCanvas && window.StelloCanvas.addAt) return { kind: 'canvas', el: stage };
      const strip = el.closest('.panel-item .sub-strip');
      if (strip) return { kind: 'item', slug: PanelManager.getOpenSlug(), el: strip };
      const card = el.closest('.card[data-slug]');
      if (card) return { kind: 'item', slug: card.dataset.slug, el: card };
      if (el.closest('#panels-container')) return null; // the rest of a panel isn't a target
      return { kind: 'window', el: document.querySelector('.header') };
    }
    function highlight(el) {
      if (el === current) return;
      if (current) current.classList.remove('is-drop-target');
      current = el || null;
      if (current) current.classList.add('is-drop-target');
    }
    function tooLong(text) {
      if (text.length <= MAX_TEXT) return false;
      showToast(`Text is too long (${text.length.toLocaleString()} characters; up to ${MAX_TEXT.toLocaleString()})`);
      return true;
    }

    // New items, one per file (also used by Choose Photo).
    async function importFiles(files) {
      let videos = 0;
      for (const file of files) {
        const kind = kindOf(file);
        if (kind === 'image') await captureImage(file, fileTitle(file));
        else if (kind === 'text') {
          const text = (await file.text()).trim();
          if (text && !tooLong(text)) await captureText(text, fileTitle(file));
        } else if (kind === 'video') videos++;
        else showToast(`Can't import ${file.name}`);
      }
      if (videos) showToast('Videos can only be added in the Mac app');
    }

    async function importText(text) {
      const t = text.trim();
      if (!t) return;
      const urls = t.match(/https?:\/\/[^\s<>"']+/g);
      if (urls && urls.join(' ').length >= t.replace(/\s+/g, ' ').length - 2) {
        if (urls.length === 1) captureURL(urls[0]); else captureBulkURLs([...new Set(urls)]);
      } else if (!tooLong(t)) {
        captureText(t);
      }
    }

    // Dropped on the canvas: save each link or picture (three at a time), then place them
    // together at the drop point. Links you already have are placed, not saved again.
    async function toCanvas(files, text, x, y) {
      const urls = [...new Set((text.match(/https?:\/\/[^\s<>"']+/g) || []))].slice(0, 200);
      const images = files.filter(f => kindOf(f) === 'image');
      const jobs = [...images.map(f => () => captureImage(f, fileTitle(f), true)), ...urls.map(u => () => captureURL(u, true))];
      if (!jobs.length) { if (text.trim() && !tooLong(text.trim())) importText(text); return; }
      showToast(jobs.length > 1 ? `Saving ${jobs.length} to the canvas…` : 'Saving to the canvas…');
      const out = new Array(jobs.length).fill(null);
      let next = 0;
      await Promise.all([0, 1, 2].map(async () => {
        while (next < jobs.length) { const i = next++; out[i] = await jobs[i](); }
      }));
      const slugs = [...new Set(out.filter(Boolean).map(i => i.slug))].filter(s => itemsBySlug[s]);
      if (!slugs.length) { showToast('Couldn’t save that'); return; }
      window.StelloCanvas.addAt(slugs, x, y);
    }

    // Attach to an existing item (card or panel strip).
    async function attach(slug, files, text) {
      if (!slug || !itemsBySlug[slug]) return;
      let updated = null, images = 0, snippets = 0, videos = 0;
      for (const file of files) {
        const kind = kindOf(file);
        if (kind === 'image') {
          const base64 = await fileToBase64(file);
          if (!base64) continue;
          const r = await postItemUpdate(slug, { manual_image_upload: { base64, mime: file.type || 'image/jpeg' } });
          if (r) { updated = r; images++; }
        } else if (kind === 'text') {
          const t = (await file.text()).trim();
          if (!t || tooLong(t)) continue;
          const r = await postItemUpdate(slug, { new_snippets: [t] });
          if (r) { updated = r; snippets++; }
        } else if (kind === 'video') videos++;
      }
      if (!files.length && text.trim() && !tooLong(text.trim())) {
        const r = await postItemUpdate(slug, { new_snippets: [text.trim()] });
        if (r) { updated = r; snippets++; }
      }
      if (videos) showToast('Videos can only be added in the Mac app');
      if (!updated) { if (!videos) showToast('Couldn’t add to this item'); return; }
      if (images) {
        const newest = [...updated.images].reverse().find(i => i.source === 'manual');
        if (newest && PanelManager.getOpenSlug() === slug) { panelPreview.slug = slug; panelPreview.path = newest.path; }
      }
      PanelManager.refreshItem(slug);
      const parts = [];
      if (images) parts.push(images === 1 ? 'image' : `${images} images`);
      if (snippets) parts.push(snippets === 1 ? 'snippet' : `${snippets} snippets`);
      showToast(`Added ${parts.join(' and ')}`);
    }

    function init() {
      document.addEventListener('dragstart', () => { internalDrag = true; });
      document.addEventListener('dragend', () => { internalDrag = false; highlight(null); });
      document.addEventListener('dragover', (e) => {
        if (!accepts(e.dataTransfer)) return;
        const t = targetFor(e.target);
        if (!t) { highlight(null); return; }
        e.preventDefault();
        e.dataTransfer.dropEffect = 'copy';
        highlight(t.el);
      });
      document.addEventListener('dragleave', (e) => {
        if (!e.relatedTarget) highlight(null); // left the window
      });
      document.addEventListener('drop', (e) => {
        if (!accepts(e.dataTransfer)) return;
        const t = targetFor(e.target);
        highlight(null);
        if (!t) return;
        e.preventDefault();
        const files = [...(e.dataTransfer.files || [])];
        const text = files.length ? '' : droppedText(e.dataTransfer);
        if (t.kind === 'canvas') toCanvas(files, text, e.clientX, e.clientY);
        else if (t.kind === 'item') attach(t.slug, files, text);
        else if (files.length) importFiles(files);
        else importText(text);
      });
    }

    return { init, importFiles };
  })();

  // --- Start ---
  document.addEventListener('DOMContentLoaded', () => {
    init();
    bindPasteHandler();
  });
})();
