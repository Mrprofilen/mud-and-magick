-- Deterministic data-only encoding for checkpoints. Accepts booleans, finite numbers, strings and
-- plain tables. Decoding builds values and never evaluates text as Lua.
local K = {}
local maxDepth = 16

local function order(a,b)
  if type(a) ~= type(b) then return type(a) == "number" end
  return a < b
end

local function encode(v,out,depth)
  local t = type(v)
  if t == "string" then out[#out+1] = "s" .. #v .. ":" .. v
  elseif t == "boolean" then out[#out+1] = v and "t" or "f"
  elseif t == "number" then
    assert(v == v and math.abs(v) < math.huge, "Cannot store a non-finite number")
    out[#out+1] = "n" .. string.format("%.17g",v) .. ";"
  elseif t == "table" then
    assert(depth < maxDepth and getmetatable(v) == nil, "Cannot store this table")
    local keys = {}
    for key in pairs(v) do
      assert(type(key) == "string" or type(key) == "number", "Cannot store this key")
      keys[#keys+1] = key
    end
    table.sort(keys,order)
    out[#out+1] = "{"
    for _,key in ipairs(keys) do
      encode(key,out,depth+1)
      encode(v[key],out,depth+1)
    end
    out[#out+1] = "}"
  else
    error("Cannot store a " .. t)
  end
end

function K.encode(value)
  local out = {}
  encode(value,out,0)
  return table.concat(out)
end

function K.decode(text)
  local at = 1
  local function read(depth)
    local tag = text:sub(at,at)
    at = at+1
    if tag == "t" then return true end
    if tag == "f" then return false end
    if tag == "n" then
      local raw,stop = text:match("^([%d%.eE+-]+);()",at)
      local n = tonumber(raw)
      assert(n and math.abs(n) < math.huge, "Malformed number")
      at = stop
      return n
    elseif tag == "s" then
      local size,start = text:match("^(%d+):()",at)
      size = assert(tonumber(size), "Malformed string")
      assert(start+size-1 <= #text, "Malformed string")
      at = start+size
      return text:sub(start,at-1)
    elseif tag == "{" then
      assert(depth < maxDepth, "Nested too deeply")
      local t = {}
      while text:sub(at,at) ~= "}" do
        local key = read(depth+1)
        assert((type(key) == "string" or type(key) == "number") and t[key] == nil, "Malformed key")
        t[key] = read(depth+1)
      end
      at = at+1
      return t
    end
    error("Malformed value")
  end
  local value = read(0)
  assert(at == #text+1, "Trailing data")
  return value
end
return K
