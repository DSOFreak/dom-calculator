-- Decimal floating point numbers with 17 significant digits.
--
-- Binary floating point cannot represent 0.1, which is why 0.1 + 0.2 is not 0.3
-- there. A number here is  c * 10^e  with an integer c < 10^17, so what the user
-- types is stored exactly. Only 64-bit integer arithmetic is used, and no
-- intermediate value reaches 2^63. Seventeen digits are kept and fourteen are
-- shown, so 1 / 3 * 3 is 1.
--
-- Numbers are immutable tables { neg = boolean, c = integer, e = integer }.
-- Operations raise the strings D.OVERFLOW or D.DIVZERO.

local D = {}

D.OVERFLOW = "overflow"
D.DIVZERO = "division by zero"

local P = 17           -- digits kept
local MAX_EXP = 99     -- largest exponent in scientific notation
local SHOWN = 14       -- digits shown
local MAX_DECIMALS = 16 -- longer fractions are shown in scientific notation

local pow10 = { [0] = 1 }
for i = 1, 18 do pow10[i] = pow10[i - 1] * 10 end
local LIMIT = pow10[P]

D.DIGITS = SHOWN

local function digits(n)
  local k = 0
  while k <= 18 and n >= pow10[k] do k = k + 1 end
  return k
end

local ZERO = { neg = false, c = 0, e = 0 }
D.ZERO = ZERO

-- Drop trailing zeros and check the range.
local function make(neg, c, e)
  if c == 0 then return ZERO end
  while c % 10 == 0 do c, e = c // 10, e + 1 end
  local exponent = e + digits(c) - 1
  if exponent > MAX_EXP then error(D.OVERFLOW, 0) end
  if exponent < -MAX_EXP then return ZERO end
  return { neg = neg, c = c, e = e }
end

-- Remove the last k digits of c, rounding half up.
local function cut(c, k)
  local q, r = c // pow10[k], c % pow10[k]
  if r >= pow10[k] - r then q = q + 1 end
  return q
end

-- (hi * 10^P + lo) * 10^e, rounded to P digits. hi < 10^18, lo < 10^P.
local function from_pair(neg, hi, lo, e)
  if hi == 0 then return make(neg, lo, e) end
  local k = digits(hi)
  if k > P then return make(neg, cut(hi, 1), e + P + 1) end
  local c = hi * pow10[P - k] + lo // pow10[k]
  local r = lo % pow10[k]
  if r >= pow10[k] - r then c = c + 1 end
  return make(neg, c, e + k)
end

-- Coefficient with exactly P digits, and its exponent.
local function widen(x)
  local k = P - digits(x.c)
  return x.c * pow10[k], x.e - k
end

function D.is_zero(x) return x.c == 0 end

function D.abs(x) return x.neg and { neg = false, c = x.c, e = x.e } or x end

function D.neg(x)
  if x.c == 0 then return x end
  return { neg = not x.neg, c = x.c, e = x.e }
end

function D.add(a, b)
  if a.c == 0 then return b end
  if b.c == 0 then return a end
  local ca, ea = widen(a)
  local cb, eb = widen(b)
  if eb > ea or (eb == ea and cb > ca) then
    a, b, ca, ea, cb, eb = b, a, cb, eb, ca, ea
  end
  local d = ea - eb
  if d > P then return a end
  -- a = ca * 10^P and b = hi * 10^P + lo, both times 10^(ea - P)
  local hi, lo = cb // pow10[d], (cb % pow10[d]) * pow10[P - d]
  if a.neg == b.neg then
    hi = ca + hi
  else
    hi, lo = ca - hi, -lo
    if lo < 0 then hi, lo = hi - 1, lo + LIMIT end
  end
  return from_pair(a.neg, hi, lo, ea - P)
end

function D.sub(a, b) return D.add(a, D.neg(b)) end

function D.mul(a, b)
  local S = pow10[9]
  local a1, a0, b1, b0 = a.c // S, a.c % S, b.c // S, b.c % S
  local mid = a1 * b0 + a0 * b1
  local lo = (mid % pow10[8]) * S + a0 * b0
  local hi = a1 * b1 * 10 + mid // pow10[8] + lo // LIMIT
  return from_pair(a.neg ~= b.neg, hi, lo % LIMIT, a.e + b.e)
end

function D.div(a, b)
  if b.c == 0 then error(D.DIVZERO, 0) end
  if a.c == 0 then return ZERO end
  local ca, ea = widen(a)
  local cb, eb = widen(b)
  local e = ea - eb
  if ca < cb then ca, e = ca * 10, e - 1 end
  -- Long division: the first digit is 1..9, then P - 1 more.
  local q = ca // cb
  local r = ca % cb
  for _ = 2, P do
    r = r * 10
    q = q * 10 + r // cb
    r = r % cb
  end
  if r >= cb - r then q = q + 1 end
  return make(a.neg ~= b.neg, q, e - P + 1)
end

-- x / 100, exactly.
function D.percent(x) return make(x.neg, x.c, x.e - 2) end

-- "12", "12.", "0.50"; at most P digits after leading zeros.
function D.parse(text)
  local int, frac = text:match("^(%d+)%.?(%d*)$")
  if not int then return nil end
  local all = (int .. frac):gsub("^0+", "")
  if #all > P then return nil end
  return make(false, all == "" and 0 or math.tointeger(tonumber(all)), -#frac)
end

-- Plain notation if it is short enough, else like "1.5e20" or "2e-30".
function D.format(x)
  if x.c == 0 then return "0" end
  local c, e = x.c, x.e
  local k = digits(c)
  if k > SHOWN then
    c, e = cut(c, k - SHOWN), e + k - SHOWN
    while c % 10 == 0 do c, e = c // 10, e + 1 end
    k = digits(c)
  end
  local s, exponent = tostring(c), e + k - 1
  if exponent >= SHOWN or -e > MAX_DECIMALS then
    if k > 1 then s = s:sub(1, 1) .. "." .. s:sub(2) end
    s = s .. "e" .. exponent
  elseif e >= 0 then
    s = s .. ("0"):rep(e)
  elseif exponent >= 0 then
    s = s:sub(1, exponent + 1) .. "." .. s:sub(exponent + 2)
  else
    s = "0." .. ("0"):rep(-exponent - 1) .. s
  end
  return (x.neg and "-" or "") .. s
end

return D
