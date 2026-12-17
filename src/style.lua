-- The look. Each entry becomes one css command, so each stays below 8192 bytes.
-- The rules only apply inside the window of this program. The --io-... properties
-- are the colours and the font of the page, so the calculator matches it; the
-- second value is used where the page does not set them.

return {
  [[
#root { padding: 0; }
#root:focus-visible { box-shadow: inset 0 0 0 2px var(--accent); border-radius: 0 0 7px 7px; }
#root {
  --accent: var(--io-accent, #d9a441); --ink: var(--io-ink, #e8e6df); --quiet: var(--io-soft, #98a6aa);
  --key: var(--io-raised, #2a363c); --hover: var(--io-line, #35434a); --down: var(--io-line-strong, #52646d);
}
.calc {
  width: 304px; max-width: 100%; padding: 8px 14px 14px;
  font: 16px/1.4 var(--io-font, system-ui, sans-serif); font-variant-numeric: tabular-nums;
  -webkit-user-select: none; user-select: none; -webkit-tap-highlight-color: transparent;
}
]],
  [[
.past, .main { display: flex; justify-content: flex-end; overflow: hidden; white-space: pre; }
.past { height: 24px; line-height: 24px; font-size: 13px; color: var(--quiet); cursor: pointer; }
.past:empty { visibility: hidden; }
.past:hover, .back:hover { color: var(--ink); }
.main { height: 48px; line-height: 48px; font-size: 38px; font-weight: 300;
  -webkit-user-select: text; user-select: text; }
.main.mid { font-size: 25px; font-weight: 400; }
.main.long { font-size: 16px; line-height: 24px; font-weight: 400; align-items: flex-end;
  text-align: right; white-space: pre-wrap; }
.line { display: flex; align-items: center; justify-content: space-between; height: 44px; margin-bottom: 6px; }
.note { font: inherit; color: var(--quiet); white-space: pre; }
.note.error { color: #f0a08c; }
.back { width: 44px; height: 44px; margin-left: -8px; line-height: 44px; text-align: center; font-size: 20px;
  color: var(--quiet); border-radius: 6px; cursor: pointer; touch-action: manipulation; }
.back:active { background: var(--key); }
]],
  [[
.pad { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; }
.key { height: 46px; line-height: 46px; text-align: center; font-size: 19px; border-radius: 6px;
  background: var(--key); cursor: pointer; touch-action: manipulation; transition: background-color 120ms; }
.key:hover { background: var(--hover); }
.key:active { background: var(--down); transition: none; }
.fn, .op { background: none; box-shadow: inset 0 0 0 1px var(--hover); }
.fn { color: var(--quiet); font-size: 16px; }
.op { color: var(--accent); font-size: 22px; }
.eq { background: var(--accent); color: #1b1508; font-size: 22px; }
.eq:hover { background: var(--accent); filter: brightness(1.1); }
.eq:active { background: var(--accent); filter: brightness(0.85); }
]],
  -- Little room: no history, and the keys in four rows of five.
  [[
@media (max-width: 699px), (max-height: 600px) {
  .calc { width: 320px; padding: 4px 12px 12px; }
  .past { display: none; }
  .main { height: 44px; line-height: 44px; font-size: 32px; }
  .main.long { line-height: 22px; }
  .line { margin: -2px 0 0 -2px; }
  .pad { grid-template-columns: repeat(5, 1fr); }
  .key { height: 44px; line-height: 44px; }
  #n7, #n8, #n9 { order: 1; } #div { order: 2; } #clear { order: 3; }
  #n4, #n5, #n6 { order: 4; } #mul { order: 5; } #paren { order: 6; }
  #n1, #n2, #n3 { order: 7; } #sub { order: 8; } #percent { order: 9; }
  #sign, #n0, #point { order: 10; } #add { order: 11; } #equals { order: 12; }
}
]],
}
