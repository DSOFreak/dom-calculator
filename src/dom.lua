-- The line protocol of /dev/dom: one command or event per line, fields separated
-- by one space, "\n" and "\\" as escapes in the last field.

local Dom = {}
Dom.__index = Dom

Dom.MAX_LINE = 8192 -- bytes, with the newline

local ESCAPE = { ["\\"] = "\\\\", ["\n"] = "\\n" }
local UNESCAPE = { ["\\\\"] = "\\", ["\\n"] = "\n" }

function Dom.escape(text) return (text:gsub("[\\\n]", ESCAPE)) end
function Dom.unescape(text) return (text:gsub("\\[\\n]", UNESCAPE)) end

-- input and output are files, or tables with read and write, flush.
function Dom.new(input, output)
  return setmetatable({ input = input, output = output, shown = {} }, Dom)
end

-- send("text", "result", "42"): all fields but the last are words without spaces.
-- Output is buffered until the next flush. A write error ends up in self.failed.
function Dom:send(...)
  local fields = table.pack(...)
  fields[fields.n] = Dom.escape(tostring(fields[fields.n]))
  local line = table.concat(fields, " ") .. "\n"
  assert(#line <= Dom.MAX_LINE, "line too long")
  if not self.output:write(line) then self.failed = true end
end

-- Like send, for commands that set something: nothing is sent if it is unchanged.
function Dom:set(...)
  local fields = table.pack(...)
  local value = table.remove(fields)
  local key = table.concat(fields, " ")
  if self.shown[key] ~= value then
    self.shown[key] = value
    self:send(...)
  end
end

-- False if the window is gone.
function Dom:flush()
  if not self.output:flush() then self.failed = true end
  return not self.failed
end

-- The next message of the page: for an event  "event", type, id, data;  for other
-- lines the first word and the rest. Nil when the connection has ended.
function Dom:receive()
  local line = self.input:read("l")
  if not line then return nil end
  local event, id, data = line:match("^event (%S+) (%S+) ?(.*)$")
  if event then return "event", event, id, Dom.unescape(data) end
  local word, rest = line:match("^(%S*) ?(.*)$")
  return word, Dom.unescape(rest)
end

return Dom
