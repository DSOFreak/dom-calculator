-- Unit tests of the arithmetic, the engine and the formatting.

local dir = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = dir .. "/../src/?.lua"

local D = require "decimal"
local Engine = require "engine"
local UI = require "ui"

local passed, failed = 0, 0

local function check(name, got, want)
  if got == want then
    passed = passed + 1
  else
    failed = failed + 1
    print(("FAIL %s: got %s, want %s"):format(name, got, want))
  end
end

-- Keys separated by spaces; a number is typed digit by digit.
local function play(engine, keys)
  for key in keys:gmatch("%S+") do
    if key:find("^[%d.]+$") then
      for c in key:gmatch(".") do engine:press(c) end
    elseif key:find("^recall%d$") then
      engine:recall(tonumber(key:sub(-1)))
    else
      engine:press(key)
    end
  end
  return engine
end

local function shown(engine)
  return engine.message or (UI.expression(engine.tokens):gsub("\u{202F}", "_"))
end

local function keys(sequence, want)
  check(sequence, shown(play(Engine.new(), sequence)), want)
end

local function preview(sequence, want)
  local value = play(Engine.new(), sequence):preview()
  check("preview of " .. sequence, value and D.format(value) or "none", want)
end

-- plain arithmetic
keys("2 + 3 =", "5")
keys("2 + 3 * 4 =", "14")
keys("2 * 3 + 4 * 5 =", "26")
keys("10 - 4 - 3 =", "3")
keys("100 / 10 / 5 =", "2")
keys("0.1 + 0.2 =", "0.3")
keys("1 - 0.9 - 0.1 =", "0")
keys("1 / 3 * 3 =", "1")
keys("1 / 3 = * 3 =", "1")
keys("2 / 3 =", "0.66666666666667")
keys("1.10 * 3 =", "3.3")
keys("5 - 8 =", "−3")
keys("1 / 7 * 7 - 1 =", "0")

-- parentheses
keys("( 2 + 3 ) * 4 =", "20")
keys("() 2 + 3 () * 4 =", "20")
keys("2 * ( 3 + ( 4 - 1 =", "12")
keys("2 ( 3 ) 4 =", "24")
keys("2 ( 3", "2 × (3")
keys("( ) ) 5 )", "(5)")
keys("( ( 5 () ()", "((5))")
keys("2 )", "2")

-- percent
keys("50 % =", "0.5")
keys("200 + 10 % =", "220")
keys("200 - 10 % =", "180")
keys("200 * 10 % =", "20")
keys("20 / 10 % =", "200")
keys("100 + 20 + 10 % =", "132")
keys("200 + 10 % * 2 =", "200.2")
keys("5 % %", "5%")
keys("%", "")
keys("5 % 2", "5% × 2")

-- sign
keys("5 sign", "−5")
keys("5 sign sign", "5")
keys("sign 5 + 8 =", "3")
keys("- 5 + 8 =", "3")
keys("3 * - 5 =", "−15")
keys("3 + 5 sign =", "−2")
keys("3 - 5 sign =", "8")
keys("( 2 + 3 ) sign =", "−5")
keys("- ( 2 + 3 ) * 2 =", "−10")
keys("2 + 3 = sign", "−5")
keys("2 + 3 = sign + 1 =", "−4")
keys("50 % sign", "−50%")
keys("( ( 1 ) + 2 ) % sign", "−((1) + 2)%")
keys("- -", "−")
keys("- +", "")
keys("3 * - +", "3 +")
keys("sign sign", "")
keys("0 sign =", "0")

-- typing numbers
keys("0007", "7")
keys("000", "0")
keys("0.5", "0.5")
keys(".5", "0.5")
keys("1..5", "1.5")
keys("00.05", "0.05")
keys("5 . =", "5")
keys("- . 5", "−0.5")
keys("1234567", "1_234_567")
keys("1234.5678", "1_234.5678")
keys("123456", "123_456")
keys("12345678901234567890", "12_345_678_901_234")
keys("0.000000000000012", "0.00000000000001")

-- operators
keys("5 + *", "5 ×")
keys("5 + -", "5 −")
keys("+", "")
keys("* /", "")
keys("5 + =", "5")
keys("5 * ( =", "5")
keys("=", "")
keys("( (", "((")
keys("( ( =", "((")

-- after a result
keys("2 + 3 = =", "8")
keys("2 + 3 = = =", "11")
keys("2 + 3 * 4 = =", "56")
keys("2 * ( 3 + 4 ) = =", "98")
keys("( 2 + 3 ) = =", "5")
keys("200 + 10 % = =", "242")
keys("5 = =", "5")
keys("2 + 3 = 7", "7")
keys("2 + 3 = .", "0.")
keys("2 + 3 = * 2 =", "10")
keys("2 + 3 = - 2 =", "3")
keys("2 + 3 = ( 1", "(1")
keys("2 + 3 = %", "5%")
keys("2 + 3 = sign =", "−5")
keys("2 + 3 = + 4 = =", "13")

-- backspace and clear
keys("12 back", "1")
keys("1 back", "")
keys("back", "")
keys("12 + back 3", "123")
keys("- 5 back", "−")
keys("- 5 back back", "")
keys("- ( back", "−")
keys("1.5 back", "1.")
keys("( 5 ) back", "(5")
keys("12 + 30 = back", "12 + 30")
keys("12 + 30 = back back =", "15")
keys("1 + 2 clear", "")
keys("1 + 2 = clear", "")
keys("1 + 2 = clear =", "")

-- errors leave the expression in place
keys("1 / 0 =", "Cannot divide by zero")
keys("0 / 0 =", "Cannot divide by zero")
keys("1 / ( 2 - 2 ) =", "Cannot divide by zero")
keys("1 / 0 = 5 =", "0.2")
keys("1 / 0 = back 4 =", "0.25")
keys("1 / 0 = =", "Cannot divide by zero")
keys("0 / 5 =", "0")

-- large and small results
keys("99999999999999 + 1 =", "1e14")
keys("99999999999999 * 99999999999999 =", "9.9999999999998e27")
keys("1 / 30000 =", "3.3333333333333e−5")
keys("1 / 300 =", "0.0033333333333333")
keys("1 / 8 =", "0.125")
keys("10000000000000 * 10000000000000 = = = = = = = =", "Number too large")
keys("0.0000000000001 * 0.0000000000001 = = = = = = = =", "0")

-- history and recall
local e = play(Engine.new(), "1 + 1 = 2 + 2 = 3 + 3 = 4 + 4 =")
check("history length", #e.history, 3)
check("newest first", D.format(e.history[1].value), "8")
check("oldest", D.format(e.history[3].value), "4")
play(e, "clear"); check("clear keeps the history", #e.history, 3)
play(e, "clear"); check("second clear drops it", #e.history, 0)
check("a plain number is no calculation", #play(Engine.new(), "5 =").history, 0)
keys("1 + 1 = clear 5 * recall1 =", "10")
keys("1 + 1 = clear 5 * 7 recall1", "5 × 2")
keys("1 - 4 = clear 5 - recall1 =", "8")
keys("1 + 1 = recall1 + 1 =", "3")
keys("1 + 1 = clear recall1 5", "2 × 5")
keys("1 + 1 = clear recall1 back", "")
keys("recall1", "")
keys("2 / 3 = clear 3 * recall1 =", "2")
e = play(Engine.new(), "1 / 0 = 5 clear 2 + 3 =")
play(e, "back back 9 =")
check("history is not edited", UI.expression(e.history[2].tokens), "2 + 3")

-- preview
preview("12", "none")
preview("12 +", "none")
preview("12 + 3", "15")
preview("12 + 3 *", "15")
preview("2 * ( 3 + 4", "14")
preview("1 / 0", "none")
preview("1 / 0 . 5", "2")
preview("1 + 2 =", "none")
preview("50 %", "0.5")

-- input is bounded
e = Engine.new()
for _ = 1, 1000 do e:press("("); end
check("parentheses are limited", #e.tokens <= 70, true)
e = Engine.new()
for i = 1, 1000 do e:press("1"); e:press("+") end
check("terms are limited", #e.tokens <= 70, true)
e:press("="); check("and still add up", D.format(e.tokens[1].value), "32")
e = Engine.new(); e:press("bogus"); check("unknown key", #e.tokens, 0)

-- formatting
check("number", UI.number("-1234567.891"), "−1\u{202F}234\u{202F}567.891")
check("three digits", UI.number("123"), "123")

check("tail", UI.tail("1 × 2 − 3", 5), "… − 3")
check("tail of a short text", UI.tail("−1", 2), "−1")

-- Decimal arithmetic against exact integers, and against binary floating point.
math.randomseed(20261217)
local function random_decimal()
  local c, places = math.random(0, 10 ^ math.random(1, 14) // 1), math.random(0, 13)
  local s = ("%0" .. places + 1 .. "d"):format(c)
  local x = D.parse(s:sub(1, #s - places) .. "." .. s:sub(#s - places + 1))
  if math.random(2) == 1 then x = D.neg(x) end
  return x
end
local function float(x) return tonumber((x.neg and "-" or "") .. x.c .. "e" .. x.e) end
local bad = 0
for _ = 1, 20000 do
  local a, b = random_decimal(), random_decimal()
  local fa, fb = float(a), float(b)
  local scale = math.abs(fa) + math.abs(fb)
  local ok = math.abs(float(D.add(a, b)) - (fa + fb)) <= scale * 1e-15
    and math.abs(float(D.sub(a, b)) - (fa - fb)) <= scale * 1e-15
    and math.abs(float(D.mul(a, b)) - fa * fb) <= math.abs(fa * fb) * 1e-15
  if b.c ~= 0 then
    local q = D.div(a, b)
    ok = ok and math.abs(float(q) - fa / fb) <= math.abs(fa / fb) * 1e-15
      and D.format(D.mul(q, b)) == D.format(a)
  end
  local i, j = math.random(-10 ^ 15 // 1, 10 ^ 15 // 1), math.random(-10 ^ 15 // 1, 10 ^ 15 // 1)
  local function int(n) local x = D.parse(tostring(math.abs(n))); return n < 0 and D.neg(x) or x end
  local sum = D.add(int(i), int(j))
  ok = ok and (sum.neg and -1 or 1) * sum.c * math.tointeger(10 ^ sum.e) == i + j
  if not ok then bad = bad + 1 end
end
check("random arithmetic, wrong results", bad, 0)

print(("engine: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0)
