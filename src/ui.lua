-- The window of the calculator: builds the elements, shows the state of the
-- engine and turns events into keys.

local D = require "decimal"
local style = require "style"

local UI = {}
UI.__index = UI

-- Four to a row: id, label, key of the engine, classes, name for screen readers.
local KEYS = {
  { "clear", "C", "clear", "key fn", "Clear" },
  { "paren", "( )", "()", "key fn", "Parenthesis" },
  { "percent", "%", "%", "key fn", "Percent" },
  { "div", "÷", "/", "key op", "Divide" },
  { "n7", "7", "7", "key" }, { "n8", "8", "8", "key" }, { "n9", "9", "9", "key" },
  { "mul", "×", "*", "key op", "Multiply" },
  { "n4", "4", "4", "key" }, { "n5", "5", "5", "key" }, { "n6", "6", "6", "key" },
  { "sub", "−", "-", "key op", "Subtract" },
  { "n1", "1", "1", "key" }, { "n2", "2", "2", "key" }, { "n3", "3", "3", "key" },
  { "add", "+", "+", "key op", "Add" },
  { "sign", "±", "sign", "key", "Change sign" },
  { "n0", "0", "0", "key" },
  { "point", ".", ".", "key", "Decimal point" },
  { "equals", "=", "=", "key eq", "Equals" },
}

-- Names of keyboard keys that are not the engine's own.
local KEYBOARD = {
  Enter = "=", Escape = "clear", Delete = "clear", Backspace = "back",
  [","] = ".", [":"] = "/", ["×"] = "*", ["÷"] = "/", n = "sign", F9 = "sign",
}
for key in ("0123456789.+-*/%()="):gmatch(".") do KEYBOARD[key] = key end

local HISTORY = 3

------------------------------------------------------------------ formatting

local THIN = "\u{202F}" -- narrow no-break space
local MINUS = "−"
local GLYPH = { ["+"] = "+", ["-"] = MINUS, ["*"] = "×", ["/"] = "÷" }

-- "-1234.5" to "−1 234.5"
function UI.number(text)
  local sign, int, rest = text:match("^(%-?)(%d+)(.*)$")
  if not int then return text end
  int = int:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""):gsub(" ", THIN)
  return (sign == "-" and MINUS or "") .. int .. rest:gsub("e%-", "e" .. MINUS)
end

function UI.expression(tokens)
  local out = {}
  for i, token in ipairs(tokens) do
    local text
    if token.kind == "num" then text = UI.number(token.text)
    elseif token.kind == "op" then
      text = " " .. GLYPH[token.op] .. (i < #tokens and " " or "")
    else text = token.kind end
    out[i] = (token.neg and MINUS or "") .. text
  end
  return table.concat(out)
end

-- The end of a text that is longer than max characters. The mark matters: a number
-- cut off without one would read as a different number.
function UI.tail(text, max)
  local length = utf8.len(text)
  if length <= max then return text end
  local start = utf8.offset(text, length - max + 2) -- 5.5 also returns the end
  return "…" .. text:sub(start)
end

--------------------------------------------------------------------- window

function UI.new(dom, engine)
  return setmetatable({ dom = dom, engine = engine, keys = {} }, UI)
end

function UI:element(id, tag, parent, class)
  self.dom:send("add", id, tag, parent)
  if class then self.dom:set("class", id, class) end
end

function UI:button(id, parent, class, name)
  -- Not a <button>: that would take the keyboard focus when clicked, and Enter
  -- would then press it again. This way the focus goes to root.
  self:element(id, "div", parent, class)
  self.dom:send("attr", id, "role", "button")
  if name then self.dom:send("attr", id, "aria-label", name) end
  self.dom:send("on", id, "click")
end

function UI:build()
  local dom = self.dom
  dom:send("title", "Calculator")
  for _, rules in ipairs(style) do dom:send("css", rules) end

  -- root gets the keyboard focus when the window is clicked; with a tabindex the
  -- Tab key reaches it as well.
  dom:send("attr", "root", "tabindex", "0")
  dom:send("attr", "root", "role", "group")
  dom:send("attr", "root", "aria-label", "Calculator")
  dom:send("on", "root", "keydown")

  self:element("calc", "div", "root", "calc")
  self:element("screen", "div", "calc", "screen")
  for i = HISTORY, 1, -1 do self:button("h" .. i, "screen", "past") end
  self:element("main", "div", "screen", "main")
  self:element("line", "div", "screen", "line")
  self:button("back", "line", "back", "Delete last character")
  dom:send("text", "back", "⌫")
  self:element("note", "output", "line", "note")

  self:element("pad", "div", "calc", "pad")
  for _, key in ipairs(KEYS) do
    local id, label, action, class, name = table.unpack(key)
    self:button(id, "pad", class, name)
    dom:send("text", id, label)
    self.keys[id] = action
  end
  self.keys.back = "back"
end

-- Only what has changed is sent.
function UI:render()
  local dom, engine = self.dom, self.engine
  for i = 1, HISTORY do
    local entry = engine.history[i]
    dom:set("text", "h" .. i, entry and UI.tail(UI.expression(entry.tokens)
      .. " = " .. UI.number(D.format(entry.value)), 36) or "")
  end

  local main = UI.tail(UI.expression(engine.tokens), 40)
  if main == "" then main = "0" end
  local length = utf8.len(main)
  dom:set("class", "main", length <= 11 and "main" or length <= 19 and "main mid" or "main long")
  dom:set("text", "main", main)

  local value = engine:preview()
  dom:set("class", "note", engine.message and "note error" or "note")
  dom:set("text", "note", engine.message or value and "= " .. UI.number(D.format(value)) or "")
end

function UI:event(event, id, data)
  if event == "keydown" then
    local key = KEYBOARD[data]
    if key then self.engine:press(key) end
  elseif event == "click" then
    local past = id:match("^h(%d)$")
    if past then
      self.engine:recall(tonumber(past))
    elseif self.keys[id] then
      self.engine:press(self.keys[id])
    end
  end
end

-- Until the window is closed or the connection ends.
function UI:run()
  self:build()
  self:render()
  while self.dom:flush() do
    local kind, event, id, data = self.dom:receive()
    if not kind or (kind == "event" and event == "close" and id == "root") then return end
    if kind == "event" then
      self:event(event, id, data)
      self:render()
    elseif kind == "error" then
      io.stderr:write("calculator: the page refused a line: ", event, "\n")
    end
  end
end

return UI
