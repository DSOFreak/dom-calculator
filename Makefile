# Nothing is compiled: install copies the Lua files and puts their place into the
# start script.

prefix ?= /usr
bindir ?= $(prefix)/bin
datadir ?= $(prefix)/share
DESTDIR ?=
INSTALL ?= install

LUA ?= lua
PYTHON ?= python3
NODE ?= node

pkgdir = $(datadir)/dom-calculator
modules = main.lua engine.lua decimal.lua ui.lua style.lua dom.lua

all:

install:
	$(INSTALL) -d $(DESTDIR)$(bindir) $(DESTDIR)$(pkgdir)
	sed 's|@datadir@|$(pkgdir)|' src/calculator.sh > $(DESTDIR)$(bindir)/calculator
	chmod 755 $(DESTDIR)$(bindir)/calculator
	$(INSTALL) -m 644 $(addprefix src/,$(modules)) $(DESTDIR)$(pkgdir)/

uninstall:
	rm -f $(DESTDIR)$(bindir)/calculator $(addprefix $(DESTDIR)$(pkgdir)/,$(modules))
	-rmdir $(DESTDIR)$(pkgdir)

test: test-engine test-protocol test-page

test-engine:
	$(LUA) tests/engine.lua

test-protocol:
	$(PYTHON) tests/protocol.py

# In Chromium with the page code of ../linux-domio; skipped if either is missing.
test-page:
	$(NODE) --disable-warning=ExperimentalWarning tests/page.ts

.PHONY: all install uninstall test test-engine test-protocol test-page
