-- Two alternating, data-only records. Never evaluate a save as Lua.
-- One record holds the whole world, so a transition is committed by a single verified write. Every world has a pair of its
-- own, and nothing here ever reads or writes two pairs in one go. World 1 keeps the names from when there was only one.
local W = require("includes/mud_and_magick/world")
local K = require("includes/mud_and_magick/codec")
local G = require("includes/mud_and_magick/grid")
local C = {}
local fs = love.filesystem
C.most = 99
--- The two files of a world.
function C.files(n)
  if (n or 1) == 1 then return {"mud_magick_a.dat","mud_magick_b.dat"} end
  return {"mud_magick_w" .. n .. "a.dat","mud_magick_w" .. n .. "b.dat"}
end
local legacyCopy = "mud_magick_phase1.dat"
local function digest(data)
  return love.data.encode("string", "hex", love.data.hash("sha256", data))
end

local function number(s, low, high)
  local n = tonumber(s)
  assert(n and n >= low and n <= high, "Invalid checkpoint field")
  return n
end

local function revision(s)
  local rev = number(s, 1, 1e12)
  assert(rev == math.floor(rev), "Invalid checkpoint revision")
  return rev
end

-- Phase 1 stored one traveller in the open field. Place the same traveller in a new world.
local function import(body)
  local fields = {}
  for field in body:gmatch("([^\n]*)\n") do fields[#fields+1] = field end
  assert(#fields == 14, "Invalid checkpoint format")
  local rev = revision(fields[2])
  assert(fields[3]:match("^%a+$") and fields[4]:match("^[%w_]+$"), "Invalid identity")
  local world = W.new(fields[3], fields[4])
  local person, place = W.lead(world)
  local function pos(i) return number(fields[i], 0, place.size) end
  person.x, person.y, person.targetx, person.targety = pos(5), pos(6), pos(7), pos(8)
  -- The river did not exist in Phase 1. Move someone standing in it to the bank.
  person.x, person.y = G.settle(W.grid(place), person.x, person.y)
  person.health = person.health*number(fields[9], 1, 100)/100
  return {revision=rev, world=world, view={cx=pos(10), cy=pos(11), zoom=number(fields[12],0.2,1.5),
    selected=number(fields[13],0,1)==1, paused=number(fields[14],0,1)==1}}
end

-- Only a failed integrity check allows fallback. Decode and upgrade the newest intact slot.
local function intactBody(bytes)
  local body, sum = bytes:match("^(.*\n)(%x+)$")
  if body and digest(body) == sum then return body end
end

local function unpackRecord(body,bytes)
  if body:sub(1,4) == "MM1\n" then
    local record = import(body)
    record.legacy = bytes
    return record
  end
  local rev, payload = body:match("^MM2\n(%d+)\n(.*)\n$")
  local data = K.decode(assert(payload, "Invalid checkpoint format"))
  assert(type(data) == "table" and type(data.world) == "table", "Invalid world record")
  if data.world.known == nil and not data.world.format then data.world.known = {} end   -- worlds from 0.2.0 have no exploration record
  return {revision=revision(rev), world=data.world, view=data.view}
end

local function validate(record)
  W.check(W.upgrade(record.world))
  local v, _, place = record.view, W.lead(record.world)
  local size = place.size
  assert(type(v) == "table" and (type(v.selected) == "boolean" or type(v.selected) == "table") and type(v.paused) == "boolean", "Invalid view")
  number(v.cx, 0, size) number(v.cy, 0, size) number(v.zoom, 0.2, 1.5)
  return record
end

--- The newest intact record of world n, or nil when it has no files. Raises an error when they cannot be used.
function C.read(n)
  local paths = C.files(n)
  local best, found, damaged
  for i,path in ipairs(paths) do
    if fs.getInfo(path) then
      found = true
      local bytes = assert(fs.read(path), "Cannot read " .. path)
      local version = bytes:match("^MM(%d+)\n")
      if version and version ~= "1" and version ~= "2" then
        error("This save is from a newer version of Mud and Magick. The files have not been changed.", 0)
      end
      local body = intactBody(bytes)
      if not body then damaged = true
      else
        local rev = revision(body:match("^MM[12]\n(%d+)\n"))
        if not best or rev > best.revision then
          best = {slot=i,revision=rev,body=body,bytes=bytes}
        end
      end
    end
  end
  assert(best or not found, "This save is damaged and cannot be loaded. The files have not been changed.")
  if not best then return nil end
  local ok,record = pcall(function() return validate(unpackRecord(best.body,best.bytes)) end)
  if not ok then error("This save could not be loaded. The files have not been changed. Details: " .. tostring(record), 0) end
  record.slot,record.recovered,record.file = best.slot,damaged,n or 1
  return record
end

--- Whether a world has files, readable or not.
function C.exists(n) for _,path in ipairs(C.files(n)) do if fs.getInfo(path) then return true end end return false end
--- The numbers of all worlds that have files.
function C.list()
  local list = {}
  for n=1,C.most do if C.exists(n) then list[#list+1] = n end end
  return list
end
--- The first number without files. nil: there is no room for another world.
function C.free() for n=1,C.most do if not C.exists(n) then return n end end end
--- Take away what a failed start of a new world has left. Only for a number that was free before.
function C.discard(n) for _,path in ipairs(C.files(n)) do if fs.getInfo(path) then fs.remove(path) end end end

--- Remove a world the player no longer wants, readable or not. Its files are copied and compared first, and never over an
--- older copy. Returns the names of the copies. Raises an error and leaves the world alone when that is not possible.
function C.erase(n)
  local held,copies = {},{}
  for _,path in ipairs(C.files(n)) do if fs.getInfo(path) then held[#held+1] = path end end
  assert(held[1],"This world no longer exists")
  local k = 1
  local function kept(i) return "mud_magick_old" .. k .. ("ab"):sub(i,i) .. ".dat" end
  while fs.getInfo(kept(1)) or fs.getInfo(kept(2)) do k = k+1 end
  local ok,err = pcall(function()
    for i,path in ipairs(held) do
      local bytes = assert(fs.read(path),"Cannot read " .. path)
      copies[i] = kept(i)
      assert(fs.write(copies[i],bytes) and fs.read(copies[i]) == bytes,"The backup could not be written")
    end
  end)
  if not ok then
    for _,path in ipairs(copies) do if fs.getInfo(path) then fs.remove(path) end end
    error(err,0)
  end
  -- The older record goes first. If the newer one cannot go, the world is still there as it was last saved.
  local function age(path) local body = intactBody(fs.read(path)) return body and tonumber(body:match("^MM%d+\n(%d+)\n")) or 0 end
  if held[2] and age(held[1]) > age(held[2]) then held[1],held[2] = held[2],held[1] end
  for _,path in ipairs(held) do assert(fs.remove(path) and not fs.getInfo(path),"The save files could not be deleted. A backup was made") end
  return copies
end

--- s: slot, revision and file, the number of the world, of the record this one follows.
function C.write(s, world, view)
  local paths = C.files(s.file)
  local body = "MM2\n" .. string.format("%.0f", s.revision+1) .. "\n" .. K.encode({world=world, view=view}) .. "\n"
  local bytes = body .. digest(body)
  validate(unpackRecord(assert(intactBody(bytes)),bytes))
  if s.legacy then
    if fs.read(legacyCopy) ~= s.legacy then
      assert(fs.write(legacyCopy, s.legacy) and fs.read(legacyCopy) == s.legacy, "The old save could not be backed up")
    end
    s.legacy = nil
  end
  local slot = s.slot == 1 and 2 or 1
  assert(fs.write(paths[slot],bytes), "The save file could not be written")
  assert(fs.read(paths[slot]) == bytes, "The save file was not written correctly")
  s.slot, s.revision = slot, s.revision+1
end
return C
