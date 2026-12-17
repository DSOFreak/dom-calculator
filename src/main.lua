-- Started by the calculator script with standard input and output on /dev/dom.

local dir = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = dir .. "/?.lua"
package.cpath = ""

local Dom = require "dom"
local Engine = require "engine"
local UI = require "ui"

io.stdout:setvbuf("full", 4096)

-- The end of the connection is an ordinary way to finish; see run and flush.
UI.new(Dom.new(io.stdin, io.stdout), Engine.new()):run()
