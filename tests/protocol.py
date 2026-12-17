"""Runs the installed program on a pseudo terminal that plays /dev/dom.

The fake page checks every line against the protocol, keeps the elements, and
presses keys like a user. Only the Python standard library is needed.
TEST_SHELL names another shell for the start script, e.g. "busybox sh".
"""

import os
import pty
import re
import select
import shlex
import subprocess
import tempfile
import time
import tty
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SHELL = shlex.split(os.environ.get("TEST_SHELL", "sh"))
ID = r"[A-Za-z][A-Za-z0-9_-]*"
TIMEOUT = 10


def unescape(text):
    return re.sub(r"\\([\\n])", lambda m: "\n" if m[1] == "n" else "\\", text)


class Page:
    """One session of /dev/dom, seen from the web page."""

    def __init__(self, command, **kwargs):
        self.fd, slave = pty.openpty()
        tty.setraw(slave)
        env = {**os.environ, "DOM_DEVICE": os.ttyname(slave)}
        self.process = subprocess.Popen(
            command, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, **kwargs)
        self.slave = slave  # kept open, so that the output is not lost at the end
        self.buffer = b""
        self.parent = {"root": None}
        self.text = {}
        self.attributes = {}
        self.classes = {}
        self.events = set()
        self.lines = []
        self.title = None

    def apply(self, line):
        self.lines.append(line)
        word, _, rest = line.partition(" ")
        if word == "title":
            self.title = unescape(rest)
        elif word == "css":
            css = unescape(rest)
            assert "url(" not in css and "@import" not in css
            assert css.count("{") == css.count("}")
        elif word == "add":
            m = re.fullmatch(rf"({ID}) (div|output)(?: ({ID}))?", rest)
            assert m, line
            assert m[1] not in self.parent, f"added twice: {line}"
            assert (m[3] or "root") in self.parent, f"no such parent: {line}"
            self.parent[m[1]] = m[3] or "root"
        else:
            id_, _, value = rest.partition(" ")
            assert id_ in self.parent, f"no such element: {line}"
            if word == "text":
                self.text[id_] = unescape(value)
            elif word == "class":
                self.classes[id_] = value
            elif word == "attr":
                name, _, value = value.partition(" ")
                assert name in ("role", "aria-label", "tabindex"), line
                self.attributes[id_, name] = unescape(value)
            elif word == "on":
                assert value in ("click", "keydown"), line
                self.events.add((value, id_))
            else:
                raise AssertionError(f"unexpected: {line}")

    def until(self, condition):
        """Handle output until the condition holds."""
        end = time.monotonic() + TIMEOUT
        while not condition():
            assert time.monotonic() < end, f"timeout, text is {self.text}"
            if not select.select([self.fd], [], [], 0.1)[0]:
                continue
            self.buffer += os.read(self.fd, 65536)
            *lines, self.buffer = self.buffer.split(b"\n")
            for line in lines:
                assert len(line) < 8192
                self.apply(line.decode("utf-8"))

    def shows(self, main, note=""):
        want = main, note
        self.until(lambda: (self.text.get("main"), self.text.get("note")) == want)

    def send(self, line):
        os.write(self.fd, line.encode() + b"\n")

    def click(self, label):
        id_ = next(i for i, t in self.text.items() if t == label and ("click", i) in self.events)
        self.send(f"event click {id_} ")

    def type(self, keys):
        for key in keys:
            self.send(f"event keydown calc {key}")

    def exits(self, status=0):
        out, err = self.process.communicate(timeout=TIMEOUT)
        assert self.process.returncode == status, (self.process.returncode, err)
        assert out == "", out
        os.close(self.slave)
        os.close(self.fd)
        return err


def test_calculation(command):
    page = Page(command)
    page.shows("0")
    assert page.title == "Calculator"
    assert page.attributes["calc", "tabindex"] == "0"
    for label in "0123456789.%÷×−+=±C":
        assert label in page.text.values(), label

    for label in ["1", "2", "+", "3", "×", "4"]:
        page.click(label)
    page.shows("12 + 3 × 4", "= 24")
    page.click("=")
    page.shows("24")
    assert page.text["h1"] == "12 + 3 × 4 = 24"
    page.click("=")
    page.shows("96")
    page.click("⌫")
    page.shows("24 × 4", "= 96")

    page.type(["Escape", *"0.1+0.2", "Enter"])
    page.shows("0.3")
    page.type([*"/0", "Enter"])
    page.shows("0.3 ÷ 0", "Cannot divide by zero")
    assert page.classes["note"] == "note error"
    page.type(["Backspace", "Shift", " ", "\\\\", "2", "n", "="])
    page.shows("−0.15")
    assert page.classes["note"] == "note"
    page.type([*"1234567*(2"])
    page.shows("1\u202f234\u202f567 × (2", "= 2\u202f469\u202f134")
    page.type(["Escape"])
    page.click(page.text["h3"])
    page.shows("96")

    # Nothing is sent for keys that change nothing: the next line is the one for 5.
    count = len(page.lines)
    page.type(["a", "Tab", "Enter", "5"])
    page.until(lambda: len(page.lines) > count)
    assert page.lines[count] == "text main 5"
    page.send("event close root")
    assert page.exits() == ""


def test_split_input(command):
    """An event may arrive in pieces, and several events in one read."""
    page = Page(command)
    page.shows("0")
    data = b"event keydown calc 4\nevent keydown calc 2\nevent click back \n"
    for i in range(0, len(data), 5):
        os.write(page.fd, data[i:i + 5])
        time.sleep(0.005)
    page.shows("4")
    page.send("event close root")
    page.exits()


def test_refused_line(command):
    page = Page(command)
    page.shows("0")
    page.send("error no such thing")
    page.type("7")
    page.shows("7")
    page.send("event close root ")
    assert "no such thing" in page.exits()


def test_connection_lost(command):
    """The other side goes away: end of file or an error, both ways."""
    page = Page(command)
    page.shows("0")
    os.close(page.fd)
    os.close(page.slave)
    assert page.process.wait(TIMEOUT) == 0
    assert page.process.stderr.read() == ""


def test_write_error(lua):
    """Reading still works, writing gives EPIPE; without SIGPIPE it ends quietly."""
    in_read, in_write = os.pipe()
    out_read, out_write = os.pipe()
    process = subprocess.Popen(lua, stdin=in_read, stdout=out_write, stderr=subprocess.PIPE,
                               restore_signals=False)
    os.close(in_read)
    os.close(out_write)
    os.read(out_read, 65536)
    os.close(out_read)
    os.write(in_write, b"event keydown calc 1\nevent keydown calc 2\n")
    assert process.wait(TIMEOUT) == 0
    assert process.stderr.read() == b""
    os.close(in_write)


def test_no_device(command):
    for device, message in (("/nonexistent/dom", "there is no"), ("/", "cannot open")):
        result = subprocess.run(command, env={**os.environ, "DOM_DEVICE": device},
                                stdin=subprocess.DEVNULL, capture_output=True, text=True)
        assert result.returncode == 1
        assert message in result.stderr and device in result.stderr, result.stderr


def main():
    with tempfile.TemporaryDirectory() as prefix:
        subprocess.run(["make", "-s", "-C", ROOT, "install", f"prefix={prefix}", "DESTDIR="],
                       check=True)
        command = [*SHELL, f"{prefix}/bin/calculator"]
        test_calculation(command)
        test_split_input(command)
        test_refused_line(command)
        test_connection_lost(command)
        test_write_error(["lua", f"{prefix}/share/dom-calculator/main.lua"])
        test_no_device(command)
    print("protocol: 6 tests passed")


if __name__ == "__main__":
    main()
