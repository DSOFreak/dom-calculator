-- The calculator without any input or output.
--
-- The state is the expression as a list of tokens, edited key by key. A token is
--   { kind = "num", text = "12.5", neg = false }   a number being typed; the text
--                                                  is empty after a lone minus
--   { kind = "num", text = ..., value = decimal }  a result, with all its digits
--   { kind = "(", neg = false }, { kind = ")" }, { kind = "%" }
--   { kind = "op", op = "+" | "-" | "*" | "/" }
-- A recursive descent parser computes the value. The usual precedence applies.

local D = require "decimal"

local Engine = {}
Engine.__index = Engine

local MAX_TOKENS = 64
local MAX_HISTORY = 3

Engine.MESSAGES = {
  [D.DIVZERO] = "Cannot divide by zero",
  [D.OVERFLOW] = "Number too large",
}

---------------------------------------------------------------- evaluation

-- expression = term { ("+" | "-") term }
-- term       = factor { ("*" | "/") factor }
-- factor     = (number | "(" expression ")") [ "%" ]
--
-- A percentage added to or taken from something is a share of it, as on a pocket
-- calculator: 200 + 10% is 220. Everywhere else x% is x / 100.
local function evaluate(tokens)
  local pos = 1
  local expression

  local function factor()
    local token = tokens[pos]
    pos = pos + 1
    local value
    if token.kind == "(" then
      value = expression()
      pos = pos + 1 -- the ")"
    else
      value = token.value or D.parse(token.text)
    end
    if token.neg then value = D.neg(value) end
    local percent = tokens[pos] and tokens[pos].kind == "%"
    if percent then
      pos = pos + 1
      value = D.percent(value)
    end
    return value, percent
  end

  local function operator(a, b)
    local token = tokens[pos]
    if token and token.kind == "op" and (token.op == a or token.op == b) then
      pos = pos + 1
      return token.op
    end
  end

  local function term()
    local value, percent = factor()
    local op = operator("*", "/")
    while op do
      value = (op == "*" and D.mul or D.div)(value, (factor()))
      percent = false
      op = operator("*", "/")
    end
    return value, percent
  end

  function expression()
    local value = term()
    local op = operator("+", "-")
    while op do
      local right, percent = term()
      if percent then right = D.mul(value, right) end
      value = (op == "+" and D.add or D.sub)(value, right)
      op = operator("+", "-")
    end
    return value
  end

  return expression()
end

-- The value, or nil and a message.
local function try(tokens)
  local ok, result = pcall(evaluate, tokens)
  if ok then return result end
  local message = Engine.MESSAGES[result]
  if not message then error(result, 0) end -- a bug, not a calculation error
  return nil, message
end

------------------------------------------------------------------- helpers

local function pending(token) -- a minus still waiting for its number
  return token and token.kind == "num" and token.text == ""
end

local function operand_end(token)
  return token and (token.kind == ")" or token.kind == "%"
    or (token.kind == "num" and token.text ~= ""))
end

local function depth(tokens)
  local n = 0
  for _, token in ipairs(tokens) do
    if token.kind == "(" then n = n + 1 elseif token.kind == ")" then n = n - 1 end
  end
  return n
end

local function copy(tokens)
  local list = {}
  for i, token in ipairs(tokens) do
    list[i] = {}
    for k, v in pairs(token) do list[i][k] = v end
  end
  return list
end

-- A copy that can be evaluated: without a dangling end, parentheses closed.
local function complete(tokens)
  local list = copy(tokens)
  while #list > 0 and not operand_end(list[#list]) do list[#list] = nil end
  for _ = 1, depth(list) do list[#list + 1] = { kind = ")" } end
  return list
end

local function value_token(value)
  local abs = D.abs(value)
  return { kind = "num", text = D.format(abs), value = abs, neg = value.neg }
end

-- The last operator outside parentheses and all that follows it.
local function last_step(tokens)
  local level = 0
  for i = #tokens, 1, -1 do
    local kind = tokens[i].kind
    if kind == ")" then level = level + 1
    elseif kind == "(" then level = level - 1
    elseif kind == "op" and level == 0 then
      return { table.unpack(tokens, i) }
    end
  end
end

-------------------------------------------------------------------- editing

function Engine.new()
  local self = setmetatable({ history = {} }, Engine)
  self:reset()
  return self
end

function Engine:reset()
  self.tokens = {}
  self.message = nil  -- why the last "=" failed
  self.source = nil   -- after "=": the expression the result came from
  self.step = nil     -- what another "=" repeats
end

function Engine:last() return self.tokens[#self.tokens] end

function Engine:push(token) self.tokens[#self.tokens + 1] = token end

-- Make room for a new operand: 2( and (2)3 are products.
function Engine:begin_operand()
  if self.source then self:reset() end
  if operand_end(self:last()) then self:push { kind = "op", op = "*" } end
end

-- From now on the result is an ordinary operand.
function Engine:keep_result() self.source, self.step = nil, nil end

function Engine:digit(d)
  local token = self:last()
  if self.source or not token or token.kind ~= "num" or token.value then
    self:begin_operand()
    token = { kind = "num", text = "", neg = false }
    self:push(token)
  end
  if token.text == "0" then token.text = "" end
  local used = token.text:gsub("^0", ""):gsub("%.", "")
  if #used < D.DIGITS then token.text = token.text .. d end
end

function Engine:point()
  local token = self:last()
  if self.source or not token or token.kind ~= "num" or token.value or token.text == "" then
    self:digit("0")
    token = self:last()
  end
  if not token.text:find(".", 1, true) then token.text = token.text .. "." end
end

function Engine:operator(op)
  self:keep_result()
  local tokens = self.tokens
  if op == "-" and not pending(self:last()) then
    local token = self:last()
    if not token or token.kind == "("
      or (token.kind == "op" and (token.op == "*" or token.op == "/")) then
      return self:push { kind = "num", text = "", neg = true }
    end
  end
  if pending(self:last()) then
    if op == "-" then return end
    tokens[#tokens] = nil
  end
  local token = self:last()
  if token and token.kind == "op" then
    token.op = op
  elseif operand_end(token) then
    self:push { kind = "op", op = op }
  end
end

function Engine:open()
  if pending(self:last()) then
    self.tokens[#self.tokens] = { kind = "(", neg = true }
  else
    self:begin_operand()
    self:push { kind = "(", neg = false }
  end
end

function Engine:close()
  if depth(self.tokens) > 0 and operand_end(self:last()) then
    self:push { kind = ")" }
  end
end

function Engine:percent()
  local token = self:last()
  if operand_end(token) and token.kind ~= "%" then
    self:keep_result()
    self:push { kind = "%" }
  end
end

function Engine:sign()
  self:keep_result()
  local tokens = self.tokens
  local i = #tokens
  if pending(tokens[i]) then
    tokens[i] = nil
  elseif operand_end(tokens[i]) then
    if tokens[i].kind == "%" then i = i - 1 end
    if tokens[i].kind == ")" then
      local level = 0
      repeat
        local kind = tokens[i].kind
        if kind == ")" then level = level + 1 elseif kind == "(" then level = level - 1 end
        i = i - 1
      until level == 0
      i = i + 1
    end
    tokens[i].neg = not tokens[i].neg
  else
    self:push { kind = "num", text = "", neg = true }
  end
end

-- After "=" this brings the expression back, otherwise it removes one character.
function Engine:back()
  if self.source then
    self.tokens = self.source
    return self:keep_result()
  end
  local tokens = self.tokens
  local token = tokens[#tokens]
  if not token then return end
  if token.kind == "num" and not token.value and token.text ~= "" then
    token.text = token.text:sub(1, -2)
    if token.text ~= "" or token.neg then return end
  elseif token.kind == "(" and token.neg then
    tokens[#tokens] = { kind = "num", text = "", neg = true }
    return
  end
  tokens[#tokens] = nil
end

-- With nothing left to clear, the history goes.
function Engine:clear()
  if #self.tokens == 0 then self.history = {} end
  self:reset()
end

function Engine:equals()
  local tokens
  if self.source then
    if not self.step then return end
    tokens = { self:last(), table.unpack(self.step) }
  else
    tokens = complete(self.tokens)
    if #tokens == 0 then return end
  end
  local value, message = try(tokens)
  if not value then
    self.message = message
    return
  end
  if #tokens > 1 then
    table.insert(self.history, 1, { tokens = copy(tokens), value = value })
    self.history[MAX_HISTORY + 1] = nil
  end
  self.source = tokens
  self.step = last_step(tokens)
  self.tokens = { value_token(value) }
end

-- Use result i of the history as an operand, instead of a number being typed.
function Engine:recall(i)
  local entry = self.history[i]
  if not entry then return end
  self.message = nil
  local token = self:last()
  if token and token.kind == "num" and not self.source then
    self.tokens[#self.tokens] = nil
  end
  self:begin_operand()
  self:push(value_token(entry.value))
end

-- The value so far, or nil if there is nothing to add to what is visible.
function Engine:preview()
  if self.source or self.message then return nil end
  local tokens = complete(self.tokens)
  if #tokens < 2 then return nil end
  return (try(tokens))
end

local ACTIONS = {
  ["."] = Engine.point, ["%"] = Engine.percent, ["="] = Engine.equals,
  ["("] = Engine.open, [")"] = Engine.close,
  sign = Engine.sign, back = Engine.back, clear = Engine.clear,
}

-- Keys: 0-9 . + - * / % ( ) = and sign, back, clear, and "()", which opens or
-- closes a parenthesis, whichever fits. Others are ignored.
function Engine:press(key)
  if key == "()" then
    key = depth(self.tokens) > 0 and operand_end(self:last()) and ")" or "("
  end
  local editing = key ~= "back" and key ~= "clear" and key ~= "="
  self.message = nil
  if editing and #self.tokens >= MAX_TOKENS and not self:last().text then
    return
  end
  if key:find("^%d$") then self:digit(key)
  elseif key:find("^[-+*/]$") then self:operator(key)
  elseif ACTIONS[key] then ACTIONS[key](self)
  end
end

return Engine
