-- What the player likes: keys, text size, what is shown, when the game slows down by itself, and which world was played
-- last. One small file for all worlds. Nothing in it changes a rule, and without it everything has its usual value.
local K = require("includes/mud_and_magick/codec")
local Rules = require("includes/mud_and_magick/rules")
local P = {}
local path = "mud_magick_prefs.dat"

-- ------------------------------------------------------------ what there is
-- key: the usual one. The mode knows every action by it, so whatever else is bound arrives there as this key.
P.actions = {
  {"halt","h","Hold position","People"},{"quiet","u","Cease fire","People"},{"line","l","Formation","People"},{"sneak",",","Sneak","People"},{"lantern",".","Light or put out lantern","People"},{"everybody","tab","Select everyone","People"},
  {"weapons","x","Switch weapon set","People"},{"use","e","Use or talk","People"},{"drop","q","Drop an item","People"},
  {"inventory","i","Inventory","Windows"},{"sheet","c","Character","Windows"},{"party","f3","Party","Windows"},{"journal","j","Journal","Windows"},
  {"camp","k","Camp","Windows"},{"orders","o","Orders","Windows"},{"settings","f1","Settings","Windows"},
  {"ability1","r","Ability 1","Abilities"},{"ability2","f","Ability 2","Abilities"},{"ability3","t","Ability 3","Abilities"},{"ability4","y","Ability 4","Abilities"},
  {"ability5","z","Ability 5","Abilities"},{"ability6","v","Ability 6","Abilities"},{"ability7","b","Ability 7","Abilities"},{"abilities","n","More abilities","Abilities"},
  {"pause","space","Pause","Game"},{"save","f5","Save","Game"},{"leave","f2","Save and leave","Game"},
}
P.sizes = {{1,"Small",12},{2,"Medium",14},{3,"Large",15}}
P.shows = {
  {"odds","Chance to hit when pointing at an enemy"},{"floats","Damage and misses above people"},{"bars","Health bars above people"},
  {"signs","What enemies are doing"},{"names","Names of townsfolk"},{"orders","Movement targets and queued orders"},{"log","Log at the left edge"},
}
P.alerts = {{"contact","Enemies come into view"},{"injury","Someone in your party is hurt"},{"discovery","You find a trap or a new creature"}}
P.reactions = {{"none","Do nothing"},{"normal","Back to normal speed"},{"pause","Pause"}}
P.pack = {"alike","unused","own"}   -- the inventory: one line for several of a kind, without what is in use, only the chosen person
P.chances = {{"words","In words"},{"exact","Exact"},{"hidden","Hidden"}}   -- how good somebody is at a lock, a trap or a find
P.filters = {"All","Weapons","Armour","Supplies","Keys","Loot","Marked"}   -- of the inventory, and its orders
P.sorts = {"Carrier","Name","Condition","Weight","Value","Value per kg"}
P.intervals = {{0,"Off"},{5,"5 minutes"},{10,"10 minutes"},{20,"20 minutes"}}
-- Never bound: they close things, choose people by number, belong to a click, or to the tools of debug mode.
local fixed = {escape="because it closes windows",lshift=true,rshift=true,lctrl=true,rctrl=true,lalt=true,ralt=true,lgui=true,rgui=true,capslock=true,numlock=true,
  f6=true,f7=true,f8=true,f9=true,f10=true}
for i=0,9 do fixed[tostring(i)] = "because the number keys select people" end

local usual = {}   -- action -> key
for _,a in ipairs(P.actions) do usual[a[1]] = a[2] end
local function fresh()
  local d = {world=1,text=1,autosave=10,keys={},show={},alert={contact="normal",injury="normal",discovery="none"},pack={alike=true,unused=false,own=false},list={sort=1,filter="All"},chance="words",tours={offer=true,seen={}}}
  for id,key in pairs(usual) do d.keys[id] = key end
  for _,s in ipairs(P.shows) do d.show[s[1]] = true end
  return d
end
P.data = fresh()

-- ------------------------------------------------------------ the file
local function known(list,value) for _,v in ipairs(list) do if v[1] == value then return true end end return false end
-- Take over what makes sense. Anything else keeps its usual value, so a damaged or newer file never locks a player out.
local function adopt(raw)
  local d = fresh()
  if type(raw) ~= "table" then return d end
  if type(raw.world) == "number" and raw.world >= 1 and raw.world <= 99 and raw.world%1 == 0 then d.world = raw.world end
  if known(P.sizes,raw.text) then d.text = raw.text end
  if known(P.intervals,raw.autosave) then d.autosave = raw.autosave end
  if Rules.valid(raw.rules) then d.rules = Rules.copy(raw.rules) end
  for id in pairs(d.show) do if type(raw.show) == "table" and raw.show[id] == false then d.show[id] = false end end
  for id in pairs(d.pack) do if type(raw.pack) == "table" and type(raw.pack[id]) == "boolean" then d.pack[id] = raw.pack[id] end end
  if known(P.chances,raw.chance) then d.chance = raw.chance end
  if type(raw.list) == "table" then
    if P.sorts[raw.list.sort] then d.list.sort = raw.list.sort end
    for _,name in ipairs(P.filters) do if raw.list.filter == name then d.list.filter = name end end
  end
  for id in pairs(d.alert) do if type(raw.alert) == "table" and known(P.reactions,raw.alert[id]) then d.alert[id] = raw.alert[id] end end
  if type(raw.tours) == "table" then   -- which windows have offered their tour, and whether they may
    d.tours.offer = raw.tours.offer ~= false
    local n = 0
    for id,seen in pairs(type(raw.tours.seen) == "table" and raw.tours.seen or {}) do
      if seen == true and type(id) == "string" and #id <= 20 and id:match("^%l+$") and n < 60 then d.tours.seen[id],n = true,n+1 end
    end
  end
  if type(raw.keys) == "table" then
    local keys,taken = {},{}
    local new = {}   -- actions that did not exist when the file was written. They make room for what the player chose
    for _,a in ipairs(P.actions) do if raw.keys[a[1]] == nil then new[#new+1] = a[1] end end
    for _,id in ipairs(new) do
      local free = usual[id]
      for _,key in ipairs({free,",",".","-","'",";","f4","f11","f12","kp0","kp.","kp+","kp-"}) do
        local used = false
        for other in pairs(usual) do if other ~= id and (raw.keys[other] or usual[other]) == key then used = true end end
        if not used then free = key break end
      end
      raw.keys[id] = free
    end
    for id,key in pairs(usual) do
      key = raw.keys[id] or key
      if type(key) ~= "string" or key == "" or #key > 20 or fixed[key] or taken[key] then return d end   -- two on one key: none of it can be trusted
      keys[id],taken[key] = key,true
    end
    d.keys = keys
  end
  return d
end
local steps = {{85,"Very easy"},{65,"Easy"},{45,"Fair"},{25,"Difficult"},{0,"Very difficult"}}
--- A chance out of a hundred as the player wants to read it, with what else there is to say. unknown: what stands in its
--- place when they want it hidden.
function P.odds(n,more,unknown)
  local said = unknown
  if P.data.chance == "exact" then said = string.format("%.0f%%",n)
  elseif P.data.chance == "words" then for _,s in ipairs(steps) do if n >= s[1] then said = s[2] break end end end
  local text = said and said .. ", " .. more or more
  return text:sub(1,1):upper() .. text:sub(2)
end
local function digest(body) return love.data.encode("string","hex",love.data.hash("sha256",body)) end
--- Reads the file once for as long as the game runs. again: read it anew, for tests.
function P.load(again)
  if P.loaded and not again then return P.data end
  P.loaded = true
  local ok,raw = pcall(function()
    if not love.filesystem.getInfo(path) then return end
    local body,sum = assert(love.filesystem.read(path)):match("^MMP1\n(.*)\n(%x+)$")
    assert(body and digest(body) == sum,"damaged")
    return K.decode(body)
  end)
  if not ok then print("[Mud and Magick] The settings could not be read and are the usual ones. " .. tostring(raw)) end
  P.data = adopt(ok and raw or nil)
  return P.data
end
--- Returns whether it is on the disk. Without that the settings still hold until the game ends.
function P.save()
  local ok,done = pcall(function()
    local body = K.encode(P.data)
    local bytes = "MMP1\n" .. body .. "\n" .. digest(body)
    return love.filesystem.write(path,bytes) and love.filesystem.read(path) == bytes
  end)
  return ok and done or false
end

-- ------------------------------------------------------------ keys
--- What a pressed key means to the mode: the usual key of the action it is bound to. A usual key whose action has moved
--- away means nothing. Any other key is passed on as it is. The second result: whether an action is bound to it.
function P.meaning(key)
  for id,bound in pairs(P.data.keys) do if bound == key then return usual[id],true end end
  for id,was in pairs(usual) do if was == key then return nil,false end end
  return key,false
end
local words = {space="Space",[","]="Comma",["."]="Period",tab="Tab",["return"]="Enter",backspace="Backspace",pageup="Page up",pagedown="Page down",insert="Insert",delete="Delete",home="Home",["end"]="End",
  up="Up",down="Down",left="Left",right="Right"}
function P.word(key) return words[key] or key:sub(1,2) == "kp" and "Num " .. key:sub(3) or key:upper() end
--- How the player presses what is usually on this key.
function P.label(key)
  for id,was in pairs(usual) do if was == key then return P.word(P.data.keys[id]) end end
  return P.word(key)
end
--- What another mod does with this key while an expedition runs, by QuarterMaster's own list. nil: nothing.
function P.owner(key)
  local input = QM and QM.Input
  for _,act in ipairs(input and input.actions or {}) do
    if act.tab ~= "vanilla" and act.onTrigger and (act.primaryKey == key or act.secondaryKey == key)
        and (not input.resolveTrigger or input.resolveTrigger(act.onTrigger)) then
      return (act.tab and act.tab ~= "uncategorized" and act.tab .. ": " or "") .. tostring(act.name)
    end
  end
end
--- Put an action on a key. Whatever was there takes the old key, so nothing is ever without one. Returns whether it
--- worked and what to say.
function P.bind(id,key)
  if fixed[key] then return false,P.word(key) .. " cannot be used " .. (type(fixed[key]) == "string" and fixed[key] or "because the game needs it for something else") end
  local owner = P.owner(key)
  if owner then return false,P.word(key) .. " is already used by " .. owner end
  local keys,said = P.data.keys,nil
  for other,bound in pairs(keys) do
    if bound == key and other ~= id then
      keys[other] = keys[id]
      for _,a in ipairs(P.actions) do if a[1] == other then said = a[3] .. " now uses the key " .. P.word(keys[id]) end end
      break
    end
  end
  keys[id] = key
  return true,said
end
function P.usualKeys() for id,key in pairs(usual) do P.data.keys[id] = key end end
return P
