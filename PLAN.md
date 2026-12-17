# Calculator: plan

## Goal

A simple, well-made calculator in a window of the web page. The page draws
elements and reports clicks and keys; every decision and every calculation is made
by a Lua program in Linux. The common plan is `../PLAN.md`.

## Design

    sh calculator -- opens /dev/dom, exec --> lua main.lua
      main.lua     connects the parts
      ui.lua       elements, formatting, events to keys
      style.lua    CSS
      dom.lua      lines of /dev/dom: escape, send, receive
      engine.lua   tokens, editing, parser; no input or output
      decimal.lua  arithmetic

Decisions:

- **Expression with the usual precedence**, not immediate execution: `2 + 3 × 4`
  is 14. The whole expression stays visible, with its value so far below it.
- **Decimal arithmetic.** Binary floating point makes 0.1 + 0.2 wrong, and rounding
  the output only hides it (1 − 0.9 − 0.1). Numbers have 17 decimal digits in a
  64-bit integer and an exponent; 14 digits are shown and can be typed.
  Results over 10^100 are refused, under 10^-99 they are 0.
- **The expression is a list of tokens**, changed key by key, so it is always
  well-formed up to its open end. A recursive descent parser computes it; `load()`
  is never used. At most about 64 tokens.
- **Percent as on a pocket calculator**: 200 + 10 % = 220, otherwise x % = x/100.
- **`=` again** repeats the last operation outside parentheses. Backspace after `=`
  brings the expression back. An error leaves the expression in place to correct.
- **`−`** after `×`, `÷`, `(` or at the start begins a negative number; after `+` or
  `−` it replaces the operator.
- **Keys are `div`s with `role=button`.** A real button takes the focus when
  clicked, and Enter would press it again as well as mean `=`. This way the focus
  goes to `root`, which handles the whole keyboard.
- **Only changes are sent**: usually one or two lines for a key.
- **Colours and font come from the page** (`--io-...` properties), with fallbacks.
  With little room (under 700 px wide or 600 px high) the keys form 4 rows of 5 and
  the history is hidden.

## Steps

1. Decimal arithmetic and engine, with unit tests. Done.
2. Protocol, window, start script, protocol test. Done.
3. Test in Chromium with the page code of `linux-domio`, design by screenshots. Done.
4. Recipe in the layer, test in the booted image. Part of the integration.

## Tests

`make test` runs three programs:

| Test | What it covers | Needs |
|---|---|---|
| `tests/engine.lua` | Key sequences, formatting, 20000 random calculations compared with binary floating point and integers | Lua |
| `tests/protocol.py` | The installed command on a pseudo terminal in place of `/dev/dom`; a strict fake page checks each line; split input, lost connection, write error, missing device | Python 3 |
| `tests/page.ts` | The program with the real `domio.ts` in Chromium: mouse, keyboard, focus, size of the keys at 390 px, close button; no line refused | Node 26, Chromium, `../linux-domio` |

The first two also passed on Alpine (musl, BusyBox ash, Lua 5.5.0).

## State

Complete. Runs on `/dev/dom` in the image `snowglobe26` of meta-mueller-embedded: mouse, keyboard and the
close button were tested there in Chromium.

Known limits:

- A screen reader can press the keys, but Tab does not stop at each of them; the
  keyboard has a key for everything instead.
- The history is gone when the window is closed.
