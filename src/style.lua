-- The look. Each entry becomes one css command, so each stays below 8192 bytes.
-- The rules only apply inside the window of this program.

return {
  [[
.calc {
  --ink: #e8edf3; --quiet: #93a1b1; --face: #1b2531; --face-hover: #243141;
  --fn: #14202b; --accent: #f0c38a; --warn: #ff9d8c;
  box-sizing: border-box; width: 312px; max-width: 100%; padding: 12px 16px 16px;
  background: #0f161f; color: var(--ink); color-scheme: dark; border-radius: 6px;
  font: 16px/1.4 system-ui, "Segoe UI", Roboto, "Helvetica Neue", sans-serif;
  font-variant-numeric: tabular-nums; outline: none;
  -webkit-user-select: none; user-select: none;
  -webkit-tap-highlight-color: transparent;
}
.calc:focus-visible { box-shadow: inset 0 0 0 2px var(--accent); }
]],
  [[
.screen { text-align: right; }
.past, .main { display: flex; justify-content: flex-end; overflow: hidden; white-space: pre; }
.past { height: 24px; line-height: 24px; font-size: 13px; color: var(--quiet); cursor: pointer; }
.past:empty { visibility: hidden; }
.past:hover { color: var(--ink); }
.main { height: 52px; line-height: 52px; font-size: 40px; font-weight: 300; letter-spacing: -0.01em;
  -webkit-user-select: text; user-select: text; }
.main.mid { font-size: 26px; font-weight: 400; }
.main.long { font-size: 17px; font-weight: 400; }
.line { display: flex; align-items: center; justify-content: space-between; height: 44px; margin-bottom: 8px; }
.note { color: var(--quiet); font-size: 16px; white-space: pre; }
.note.error { color: var(--warn); }
.back { width: 44px; height: 44px; margin-left: -8px; line-height: 44px; text-align: center; font-size: 20px;
  color: var(--quiet); border-radius: 10px; cursor: pointer; touch-action: manipulation; }
.back:hover { color: var(--ink); }
.back:active { background: var(--face); }
]],
  [[
.pad { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; }
.key { height: 48px; line-height: 48px; text-align: center; font-size: 20px; border-radius: 10px;
  background: var(--face); cursor: pointer; touch-action: manipulation; transition: background-color 120ms; }
.key:hover { background: var(--face-hover); }
.key:active { background: #33445a; transition: none; }
.fn { background: var(--fn); color: var(--quiet); font-size: 17px; }
.op { background: var(--fn); color: var(--accent); font-size: 23px; }
.eq { background: var(--accent); color: #1d1509; font-size: 23px; }
.eq:hover { background: #f7d3a5; }
.eq:active { background: #d9a96c; }
@media (prefers-reduced-motion: reduce) { .key { transition: none; } }
]],
}
