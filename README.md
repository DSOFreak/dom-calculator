# dom-calculator

A calculator in a window of the web page that Linux runs in. It is a Lua program:
the page only draws and reports clicks, the arithmetic happens in Linux.

    calculator        # in the foreground until its window is closed
    calculator &      # or beside the shell

## Use

The usual precedence applies: `2 + 3 × 4` is 14. `( )` opens or closes a
parenthesis, whichever fits. `200 + 10 %` is 220. Another `=` repeats the last
operation, and `⌫` after `=` brings the expression back to change it. A click on a
line of the history uses its result. `C` on an empty display clears the history.

Keyboard, after a click on the window: digits `.` `,` `+` `-` `*` `/` `(` `)` `%`,
`=` or Enter, Backspace, Escape (clear), `n` or F9 (change the sign).

## How a program uses /dev/dom

`/dev/dom` is a character device like a serial port, but with a web page at the
other end. Opening it opens a window, writing lines creates and changes elements in
it, and reading gives the events. When the file is closed, the window disappears,
even if the program crashed: the kernel closes its files.

Try it in a shell. `exec 3<>` opens the device for reading and writing as file 3:

    exec 3<>/dev/dom
    echo 'title Hello'         >&3
    echo 'add b button'        >&3      # an element with the ID b
    echo 'text b Press me'     >&3
    echo 'on b click'          >&3      # report clicks on b
    head -n 1 <&3                       # waits, then prints: event click b
    exec 3>&-                           # close: the window is gone

It has to be one `open` for both directions. Each `open` is a window of its own, so
`echo ... >/dev/dom` alone shows a window only for a moment.

A larger program is a loop, like the main loop of firmware that waits for an
interrupt:

    build the elements and show the state
    repeat
        read a line                     (sleeps until something happens)
        change the state
        write the lines for what changed
    until "event close root" or end of file

In this program:

- `src/calculator.sh` opens the device once and makes it the standard input *and*
  output of Lua: `exec lua main.lua <>/dev/dom >&0`. Lua's standard library cannot
  open a file for both directions without seeking in it.
- `src/ui.lua` has the loop (`UI:run`), the elements (`UI:build`) and the output
  (`UI:render`).
- `src/dom.lua` splits and escapes the lines. Output is collected and written with
  one `flush` per event.
- `src/engine.lua` and `src/decimal.lua` know nothing of all this, so they can be
  tested without a page.

When the window is closed, the program gets `event close root` and returns. If the
connection breaks, reading gives end of file and writing fails; the start script
ignores `SIGPIPE`, so this too is an ordinary end.

The complete list of commands and events is in the [linux-domio](https://github.com/DSOFreak/linux-domio) repository.

## Install

    make install DESTDIR=... prefix=/usr

Nothing is compiled. Installed are `bin/calculator` and the Lua files in
`share/dom-calculator/`. Needed at run time: a POSIX shell, `lua` (5.4 or 5.5, standard
libraries only) in the `PATH`, and a kernel with `/dev/dom`.

Environment: `DOM_DEVICE` names another device (the tests use it),
`CALCULATOR_DIR` another directory with the Lua files.

## Test

    make test

See [PLAN.md](PLAN.md) for the design and what the tests need. With
`SCREENSHOTS=dir`, `make test-page` also writes pictures.

MIT licence, see [LICENSE](LICENSE).
