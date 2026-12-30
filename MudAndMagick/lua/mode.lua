local C = require("includes/mud_and_magick/checkpoint")
local W = require("includes/mud_and_magick/world")
local F = require("includes/mud_and_magick/field")
local G = require("includes/mud_and_magick/grid")
local S = require("includes/mud_and_magick/scene")
local B = require("includes/mud_and_magick/battle")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local V = require("includes/mud_and_magick/panel")
local H = require("includes/mud_and_magick/sheet")
local T = require("includes/mud_and_magick/bar")
local Q = require("includes/mud_and_magick/growth")
local A = require("includes/mud_and_magick/magic")
local N = require("includes/mud_and_magick/mind")
local X = require("includes/mud_and_magick/camp")
local Craft = require("includes/mud_and_magick/craft")
local Sky = require("includes/mud_and_magick/sky")
local Safety = require("includes/mud_and_magick/safety")
local E = require("includes/mud_and_magick/town")
local Market = require("includes/mud_and_magick/market")
local Rest = require("includes/mud_and_magick/rest")
local L = require("includes/mud_and_magick/delve")
local J = require("includes/mud_and_magick/deeds")
local Choice = require("includes/mud_and_magick/choice")
local Journal = require("includes/mud_and_magick/journal")
local Orders = require("includes/mud_and_magick/orders")
local Atlas = require("includes/mud_and_magick/atlas")
local Look = require("includes/mud_and_magick/look")
local Roster = require("includes/mud_and_magick/roster")
local Options = require("includes/mud_and_magick/options")
local Prefs = require("includes/mud_and_magick/prefs")
local Tour = require("includes/mud_and_magick/tour")
local U = require("includes/mud_and_magick/window")
local Rules = require("includes/mud_and_magick/rules")
local Y = require("includes/mud_and_magick/lore")
local R = require("includes/mud_and_magick/record")
local Ranks = require("includes/mud_and_magick/ranks")
local hazards = require("includes/infantryHazards")
local settings = require("includes/gameSettings")
local debugMode = require("qm").debug == true
local Workshop = debugMode and require("includes/mud_and_magick/workshop") or nil
local M, session = {}, nil
-- logged: the log has this in its own words already.
local function message(text,logged)
  print("[Mud and Magick] " .. text)
  if session then
    if not logged and session.log and session.world then R.say(session.log,session.world,text) end
    session.note, session.untilTime = text, love.timer.getTime()+math.max(5,#text/14)   -- long enough to read it
  else
    ProfileStore.notice = text
  end
end

function M.active() return session ~= nil end

-- Host lists that describe a map. The mode's records own terrain, so host scenery is discarded.
local mapLists = {"bgPatch","forest","buildings","deco","leaves","rocks","particles","road","topParticles",
  "xmasLights","placeables","lootables","mineField","deployedVehicles","delayedAction","explosions",
  "groundType","losBlockers","planes","textCue","uiCue","fire"}

-- Guard by session, including setup and restoration. Preference writes use a different player.
for _,key in ipairs({"save","reset"}) do
  local original = ProfileStore[key]
  ProfileStore[key] = function(...)
    if session then return false end
    return original(...)
  end
end

-- Only one window is open at a time.
local windows = {"panel","sheet","market","rest","choice","journal","orders","atlas","look","roster","options",Workshop and "workshop"}
local function only(name)
  if name then   -- what was begun on the map with the mouse does not end under a window
    session.drag,session.turn = nil,nil
    if name == "panel" or name == "sheet" then session.bar.aim = nil end   -- these hide the abilities
  end
  for _,other in ipairs(windows) do if other ~= name then session[other]:close() end end
end
-- The window in which somebody writes, on a mark or to search, or that waits for a key to bind. Every key belongs to the text then, also those of Theatre.
local function typing()
  if not session or not session.atlas then return end
  for _,name in ipairs(windows) do if session[name].open and (session[name].typing or session[name].catch) then return session[name] end end
end

local function restore()
  local s = session
  if s.owner and Theatre.owner == s.owner then Theatre.finish() end
  for name in pairs(s.art or {}) do
    Wardrobe.setGrip("mm_" .. name,nil)
    _G["top_mm_" .. name],_G["side_mm_" .. name] = nil,nil
  end
  for id in pairs(s.kin or {}) do Wardrobe.catalog.looks[id] = nil end
  if s.bodies then s.bodies() end
  F.release()
  player, menuPage, pause, specialEvent = s.host, s.page, s.pause, s.event
  selecting,bg = s.selecting,s.bg
  if s.font then daFont = s.font end
  if s.wardrobe then
    s.wardrobe.auto_elves, s.wardrobe.test_keys = s.auto, s.keys
  end
  session = nil
end

--- The adventurer that keys and prompts refer to: the first one selected, else the leader.
local function current()
  local battle = session.battle
  local first
  for _,a in ipairs(battle.actors) do
    if not a.foe and not a.p.owner then
      if a.d.selected then return a end
      if not first or a.id == session.world.leader then first = a end
    end
  end
  return first
end

local function chosen()
  local list = {}
  for _,a in ipairs(session.battle.actors) do if not a.foe and a.d.selected then list[#list+1] = a end end
  return list
end

-- The closest visible person at a map point who passes the test.
local function under(wx,wy,test)
  local s,best,distance = session
  for id,p in pairs(s.world.people) do
    local a = s.battle.byId[id]
    local px,py = a and a.d.x or p.x,a and a.d.y or p.y
    local far = (wx-px)^2+(wy-py)^2
    if p.location == s.world.active and (not test or test(id,p,a)) and far <= math.max(25,14/Theatre.cam.z)^2
        and (not best or far < distance) and s.scene:shown(px,py) then best,distance = id,far end
  end
  return best
end
-- The person an aimed ability means. A downed one may be meant too.
local function pointed(wx,wy)
  local def = D.abilities[session.bar.aim.ability]
  return under(wx,wy,function(_,p) return p.state ~= "dead" and (def.target ~= "enemy" or p.side == "foe") and (def.target ~= "ally" or p.side == "party") end)
end

-- Keeping the right button down after such an order turns the formation toward the mouse. With Ctrl the front stays and
-- the distance to the mouse is how far apart they stand. Notes both and returns whether anything changes.
local function turned()
  local t = session.turn
  local x,y = Theatre.mouseMapPoint()
  local far = ((x-t.x)^2+(y-t.y)^2)^0.5*Theatre.cam.z
  if love.keyboard.isDown("lctrl","rctrl") then
    t.wide = true   -- from here on this pull no longer turns, whichever key goes up first
    if far >= 12 then t.spacing = Theatre.clamp(math.floor((0.6+far/100)*20+0.5)/20,Ranks.least,Ranks.most) end
  elseif not t.wide then t.face = far >= 26 and math.atan2(t.x-x,y-t.y) or nil end
  return t.face or t.spacing
end

-- The chances of those chosen to hit this enemy, and of the ability that is being aimed. Up to three by name.
function M.odds(id)
  local s,p = session,session.world.people[id]
  if p.state == "dead" then return end
  local now,who,key = love.timer.getTime(),chosen(),id .. (s.bar.aim and s.bar.aim.by .. s.bar.aim.ability or "")
  for _,a in ipairs(who) do key = key .. a.id end
  if s.sure and s.sure.key == key and now-s.sure.at < 0.2 then return s.sure.text end
  local text
  if s.bar.aim then
    local a = s.battle.byId[s.bar.aim.by]
    local def = Q.ability(a and a.p,s.bar.aim.ability)
    local way = def.strike or def.shot or def.bolt
    local weapon = def.bolt or def.strike and def.strike.shield and D.bash
    if a and way and def.target == "enemy" then
      text = string.format("%s: %.0f%% to hit",def.title,s.battle:chance(a,id,weapon or nil,false,not def.bolt and way.accuracy or nil))
    end
  elseif #who > 3 then
    local low,high = 100,0
    for _,a in ipairs(who) do local n = s.battle:chance(a,id) low,high = math.min(low,n),math.max(high,n) end
    text = string.format("Chance to hit %.0f%% to %.0f%%",low,high)
  elseif #who > 0 then
    local list = {}
    for i,a in ipairs(who) do list[i] = string.format("%s %.0f%%",a.p.name,s.battle:chance(a,id)) end
    text = "Chance to hit  " .. table.concat(list,", ")
  end
  s.sure = {key=key,at=now,text=text}
  return text
end

-- What the player wants to see only ever decides about drawing.
local function overlay()
  local g,z,show = love.graphics,Theatre.cam.z,Prefs.data.show
  F.leaves(session.world,session.battle.actors)
  session.scene:draw()
  session.battle:draw(z,show)
  local a = current()
  if not a then return end
  local over = under(Theatre.mouseMapPoint())
  local seen = over and session.world.people[over]
  if seen and (show.signs or show.odds) and seen.side == "foe" then   -- who that is and what they are up to
    local who = session.battle.byId[over]
    local text = seen.name .. ", " .. (seen.state == "up" and N.word(who) or seen.state)
    local x,y = who and who.d.x or seen.x,who and who.d.y or seen.y
    g.setFont(daFont)
    local function line(s,down)
      local width = daFont:getWidth(s)/z
      g.setColor(0.06,0.09,0.09,0.8)
      g.rectangle("fill",x-width/2-5/z,y+27+down/z,width+10/z,19/z,3/z)
      g.setColor(0.95,0.75,0.65)
      g.print(s,x-width/2,y+27+down/z,0,1/z)
    end
    if show.signs then line(text,0) end
    local odds = show.odds and M.odds(over)
    if odds then line(odds,show.signs and 19 or 0) end
  end
  local box = session.drag
  if box and box.on then
    local mx,my = Theatre.mouseMapPoint()
    local x,y,w,h = math.min(box.x,mx),math.min(box.y,my),math.abs(mx-box.x),math.abs(my-box.y)
    g.setColor(0.94,0.82,0.45,0.12)
    g.rectangle("fill",x,y,w,h)
    g.setColor(0.94,0.82,0.45,0.95)
    g.setLineWidth(1.5/z)
    g.rectangle("line",x,y,w,h)
  end
  if session.bar.aim then
    local mx,my = Theatre.mouseMapPoint()
    session.bar:preview(pointed(mx,my),mx,my,z)
  end
  local d = a.d
  local kind,_,thing = W.near(session.world,d.x,d.y,a.id)
  if kind then
    local x,y = thing.x,thing.y
    g.setColor(0.94,0.82,0.45,0.8)
    g.setLineWidth(2/z)
    g.circle("line",x,y,40)
    local use = Prefs.label("e")
    local text = use .. "  " .. W.prompt(kind,thing) .. (kind == "stairs" and L.deeper(thing) and "     Ctrl+" .. use .. "  Show info" or "")
    g.setFont(daFont)
    local width = daFont:getWidth(text)/z
    g.setColor(0.06,0.09,0.09,0.88)
    g.rectangle("fill",x-width/2-7/z,y-44-22/z,width+14/z,20/z,3/z)
    g.setColor(0.94,0.94,0.86)
    g.print(text,x-width/2,y-44-20/z,0,1/z)
  end
  for _,who in ipairs(chosen()) do
    d = who.d
    g.setColor(0.94,0.82,0.45,0.95)
    g.setLineWidth(2/z)
    g.circle("line",d.x,d.y,22)
    local aim = show.orders and who.order and session.world.people[who.order.attack or who.order.tend or who.order.lift or who.order.id]
    if aim and session.scene:shown(aim.x,aim.y) then
      if who.order.attack then g.setColor(0.95,0.3,0.25,0.9) else g.setColor(0.4,0.8,1,0.9) end
      g.circle("line",aim.x,aim.y,18)
    elseif not show.orders then
    elseif who.order and who.order.x then g.setColor(0.4,0.8,1,0.9) g.circle("line",who.order.x,who.order.y,12)
    elseif who.going then g.circle("line",d.targetx,d.targety,7) end
    local px,py = who.post[1],who.post[2]
    if who.orders.face and (who.orders.line or session.orders.open) then   -- their place in the formation and where it looks
      local face = who.orders.face+(who.orders.turn or 0)
      local fx,fy = -math.sin(face),math.cos(face)
      g.setColor(0.6,0.85,0.55,0.8)
      g.setLineWidth(2/z)
      g.line(px+fx*15-fy*7,py+fy*15+fx*7,px+fx*21,py+fy*21,px+fx*15+fy*7,py+fy*15-fx*7)
      if who.going then g.circle("line",px,py,10) end
    end
    if not who.going then px,py = d.x,d.y end
    for i,q in ipairs(show.orders and who.queue or {}) do   -- what comes next, in order
      local p = q.id and session.world.people[q.id] or q.aim and (q.aim.id and session.world.people[q.aim.id] or q.aim)
      local qx,qy = q.x or p and p.x,q.y or p and p.y
      if qx and (q.x or q.aim and q.aim.x or session.scene:shown(qx,qy)) then
        g.setColor(0.4,0.8,1,0.5)
        g.setLineWidth(1.5/z)
        g.line(px,py,qx,qy)
        if q.kind == "attack" then g.setColor(0.95,0.3,0.25,0.9) end
        g.circle("line",qx,qy,9)
        g.setFont(daFont)
        g.print(i,qx+10,qy-8,0,1/z)
        px,py = qx,qy
      end
    end
  end
  local t = session.turn
  if t and turned() then
    local living = {}
    for _,who in ipairs(t.who) do if session.battle.byId[who.id] == who then living[#living+1] = who end end
    if #living == 0 then return end
    local slots,face = session.battle:array(living,t.x,t.y,t.face or t.front,nil,t.spacing)
    g.setColor(0.6,0.85,0.55,0.95)
    g.setLineWidth(2.5/z)
    g.line(t.x,t.y,t.x-60*math.sin(face),t.y+60*math.cos(face))
    g.circle("line",t.x,t.y,8)
    for _,q in pairs(slots) do g.circle("line",q[1],q[2],10) end
    if t.spacing then
      g.setFont(daFont)
      g.print(string.format("Formation spacing: %.0f%%",t.spacing*100),t.x+14/z,t.y+10/z,0,1/z)
    end
  end
end

-- What the player has told people to keep doing, and what is easily forgotten.
local function habits()
  local sneaks,dark = false,false
  for _,a in ipairs(session.battle.actors) do if not a.foe and not a.p.owner then sneaks,dark = sneaks or a.orders.sneak,dark or a.orders.dark end end
  return (sneaks and "   |   Sneaking" or "") .. (dark and "   |   Lantern out" or "")
end
local function status()
  local world = session.world
  local place = world.locations[world.active]
  return "MUD AND MAGICK   |   " .. W.site(world,world.active) .. "   |   " .. W.time(world) .. (place.cells and "" or ", " .. Sky.word(world.clock)) .. habits() .. "   |   "
end

-- Copy live positions into the records. Conditions already live there. Returns the camera and selection.
local function sync()
  local s,cam = session,Theatre.cam
  local size = s.world.locations[s.world.active].size
  local function inside(v) return Theatre.clamp(v,0,size) end
  local selected = {}
  for _,a in ipairs(s.battle.actors) do
    local p,d = a.p,a.d
    p.x,p.y,p.facing = inside(d.x),inside(d.y),d.rotation
    p.targetx,p.targety = inside(d.targetx),inside(d.targety)
    if d.selected then selected[#selected+1] = a.id end
  end
  s.scene:store()
  return {cx=cam.x,cy=cam.y,zoom=cam.z,selected=selected,paused=Theatre.time.speed == 0}
end

-- Wardrobe has one picture for every one-handed weapon. These tell a dagger and a mace from a sword.
-- Like Wardrobe's own they are 100 pixels wide, point down and have the grip in the middle.
local painted = {}
function painted.dagger()
  local bytes = assert(Wardrobe.readFile("weapons/one_hand.png"),"Missing Wardrobe weapon one_hand")
  local sword = love.image.newImageData(love.filesystem.newFileData(bytes,"one_hand.png"))
  local small,w,h = love.image.newImageData(100,100),sword:getDimensions()
  small:mapPixel(function(x,y)
    local sx,sy = w/2+(x+0.5-50)/0.8,h/2+(y+0.5-50)/0.58
    if sx < 0 or sy < 0 or sx >= w or sy >= h then return 0,0,0,0 end
    return sword:getPixel(math.floor(sx),math.floor(sy))
  end)
  return small
end
function painted.mace()
  local image = love.image.newImageData(100,100)
  image:mapPixel(function(x,y)
    x,y = x+0.5-50,y+0.5-50
    local head = math.sqrt(x*x+(y-24)^2)
    local flange = 7+1.2*math.cos(6*math.atan2(x,y-24))
    if head < flange-1.5 then
      local light = 0.62-0.03*(x+y-24)
      return light,light,light*1.04,1
    elseif head < flange then return 0.12,0.11,0.12,1
    elseif y > -6 and y < 18 then
      if math.abs(x) < 1.5 then return 0.45,0.30,0.17,1 elseif math.abs(x) < 2.6 then return 0.13,0.09,0.06,1 end
    end
    return 0,0,0,0
  end)
  return image
end

-- Dwarves need a beard, which Wardrobe does not have. One sheet laid out like Wardrobe's own, see its layout.lua: the
-- head from above, where the face looks down, and the face of someone lying on the ground. White, for tinting.
local beard
local function paintBeard()
  if beard then return beard end
  local function shade(x,y)
    for _,b in ipairs({{40,44,17,8.5},{72,241,21,9,true}}) do   -- middle, top, length and half the width
      local u,t = math.abs(x-b[1]),(y-b[2])/b[3]
      if t >= 0 and t < 1 and u < 14 and not (b[5] and u < 3.6 and y < b[2]+4.2) then   -- the mouth stays free
        local edge = math.min(b[4]*(1-t^2.2)^0.8*(1+0.12*math.sin(t*math.pi))-u,(1-t)*b[3]*0.6)
        if edge < 0 then return end
        if edge < 1.7 and t >= 0.12 then return 0.13 end
        return 0.96-0.18*t-(math.sin((x-b[1])*2.1+math.sin(y*0.35)*0.8) > 0.45 and 0.1 or 0)
      end
    end
  end
  local image = love.image.newImageData(472,360)
  image:mapPixel(function(x,y)
    if x < 24 or x > 90 or not (y > 40 and y < 68 or y > 238 and y < 266) then return 0,0,0,0 end
    local sum,n = 0,0
    for i=0.125,1,0.25 do for j=0.125,1,0.25 do
      local v = shade(x+i,y+j)
      if v then sum,n = sum+v,n+1 end
    end end
    if n == 0 then return 0,0,0,0 end
    return sum/n,sum/n,sum/n,n/16
  end)
  beard = image:encode("png"):getString()
  return beard
end

-- Humans and dwarves for Wardrobe while this mode runs. Returns what takes them away again.
local function addBodies(kin)
  local looks,order = Wardrobe.catalog.looks,Wardrobe.catalog.order
  for id,b in pairs(D.bodies) do
    assert(not looks[id],"Look " .. id .. " exists already")
    kin[id] = true
    looks[id] = {race=b.race:gsub(":","_"),hands=b.skin,layers={skin={"skin",tint=b.skin},trousers={"trousers",tint="8a7458"},boots={"boots"},
      tunic={"tunic",tint=b.cloth},hair={b.hair,tint=b.colour},mm_beard=b.beard and {"mm_beard",tint=b.colour} or nil}}
  end
  local at = #order+1
  for i,group in ipairs(order) do if group == "hair" then at = i end end
  table.insert(order,at,"mm_beard")   -- over cloak and armour, under hair and helmet
  local read,frame,bake = Wardrobe.readFile,Wardrobe.frame,soldierRig.bake
  local short = false
  function Wardrobe.readFile(path,...)
    if path == "layers/mm_beard.png" then return paintBeard() end
    return read(path,...)
  end
  -- A dwarf is the same painted body, drawn smaller. The weapon in hand keeps its size.
  function Wardrobe.frame(key,...)
    local outer = short
    short = type(key) == "string" and key:find("mm_dwarf",1,true) ~= nil
    local ok,picture = pcall(frame,key,...)
    short = outer
    if not ok then error(picture,0) end
    return picture
  end
  function soldierRig.bake(kit,pose,...)
    if short then pose = setmetatable({scale=(pose.scale or 1)*0.88},{__index=pose}) end
    return bake(kit,pose,...)
  end
  return function()
    Wardrobe.readFile,Wardrobe.frame,soldierRig.bake = read,frame,bake
    for i=#order,1,-1 do if order[i] == "mm_beard" then table.remove(order,i) end end
  end
end

-- Weapon pictures are loaded once per process. QuarterMaster keeps every loaded image.
local pictures = {}
local function picture(file)
  if pictures[file] == nil then
    local bytes = Wardrobe.readFile("weapons/" .. file .. ".png")
    if painted[file] then pictures[file] = love.graphics.newImage(painted[file]())
    else pictures[file] = bytes and love.graphics.newImage(love.filesystem.newFileData(bytes,file .. ".png")) or false end
  end
  return pictures[file]
end

-- The size of all text of the mode, also on the map. Lines keep their distance. Fonts are made once per process.
local fonts = {}
local function resize()
  local s,size = session,12
  s.font = s.font or daFont
  for _,v in ipairs(Prefs.sizes) do if v[1] == Prefs.data.text then size = v[3] end end
  if size == 12 then daFont = s.font return end
  if not fonts[size] then
    fonts[size] = love.graphics.newFont("fonts/impact.ttf",size)
    fonts[size]:setLineHeight(s.font:getHeight()/fonts[size]:getHeight())
  end
  daFont = fonts[size]
end
-- Appearance settings and weapon pictures last for the whole session.
local function prepare()
  local s = session
  s.prefs = settings.snapshot(s.host)
  local w = QM.settings and QM.settings.fantasy_wardrobe
  if w then
    s.wardrobe,s.auto,s.keys = w,w.auto_elves,w.test_keys
    w.auto_elves,w.test_keys = false,false
  end
  -- Bodies that Wardrobe does not have: its own painted layers in other colours, for as long as this mode runs.
  s.kin = {}
  for kin,list in pairs(D.kin) do
    for i,c in ipairs(list) do
      local id = "mm_" .. kin .. i
      assert(not Wardrobe.catalog.looks[id],"Look " .. id .. " exists already")
      s.kin[id] = true
      Wardrobe.catalog.looks[id] = {race="mm_" .. kin,hands=c[1],layers={skin={"skin",tint=c[1]},trousers={"trousers",tint="5a4a3a"},
        boots={"boots"},tunic={"tunic",tint=c[2]},ears={"ears_elf",tint=c[1]}}}
    end
  end
  s.bodies = addBodies(s.kin)
  s.art = {}
  local function show(name,top,side)
    s.art[name] = true
    _G["top_mm_" .. name],_G["side_mm_" .. name] = top,side
    assert(Wardrobe.setGrip("mm_" .. name,name == "none" and "one_hand" or D.grips[name] or name))
  end
  for _,def in pairs(D.items) do
    if def.art and not s.art[def.art] then
      local top = assert(picture(def.art),"Missing Wardrobe weapon " .. def.art)
      show(def.art,top,picture(def.art .. "_side") or top)
    end
  end
  if not pictures.none then pictures.none = love.graphics.newImage(love.image.newImageData(1,1)) end
  show("none",pictures.none,pictures.none)
end

-- A host soldier for one record. The host walks and draws it. It keeps full host health and one host side
-- for everyone, so the host never starts its own fight, wounds or medical care.
local function spawn(id)
  local p = session.building.people[id]
  local d = {}
  createAlliedSoldier(d)
  d.playerControlled,d.announced,d.xp,d.rank = 1,1,0,0
  d.mm_id,d.name,d.health,d.selected = id,p.name,100,false
  B.dress(session.building,id,d)
  d.x,d.y = G.settle(session.scene:grid(),p.x,p.y)
  d.targetx,d.targety,d.rotation = p.targetx,p.targety,p.facing
  return d
end

local function sound(name,variants,at)
  local source = _G[name .. love.math.random(variants)]
  if not source or not session.scene:shown(at.x,at.y) then return end
  source = source:clone()
  source:setVolume(stepScale(at)/2)
  source:play()
end

-- Everyone in the party who is standing watches.
local function watch()
  session.scene:look(session.battle:eyes())
end

-- The game slows down or pauses by itself, if the player wants that. what: see Prefs.alerts. Injuries come in numbers, so
-- the same thing counts again only after ten seconds of the simulation.
local function alert(what,text)
  local s,want = session,Prefs.data.alert[what]
  if want == "none" or not s.eased or Theatre.time.speed == 0 then return end
  if s.eased[what] and s.world.clock-s.eased[what] < 10*W.pace then return end
  local speed = want == "pause" and 0 or 1
  if Theatre.time.speed <= speed then return end
  s.eased[what] = s.world.clock
  if Theatre.timeControlsOn() and Theatre.setSpeed then Theatre.setSpeed(speed) else Theatre.time.speed = speed end
  message(text .. (speed == 0 and ". The game was paused" or ". The game was set to normal speed"))
end
-- Enemies in view after a while without any.
local function contact()
  local s = session
  local near
  for _,a in ipairs(s.battle.actors) do if a.foe and not a.mind.role.prey and s.scene:shown(a.d.x,a.d.y) then near = near or a end end
  if near and s.apart and s.world.clock-s.apart >= 5*W.pace then alert("contact","Enemy spotted: " .. near.p.name) end
  s.apart = not near and (s.apart or s.world.clock) or false
end

-- Whoever and whatever is in view goes into the notes, a few times a second. See lore.lua.
local function observe(dt)
  local s = session
  s.glance = (s.glance or 0)-dt
  if s.glance > 0 or s.battle.fallen then return end
  s.glance = 0.25
  for _,role in ipairs(Y.watch(s.world,function(x,y) return s.scene:shown(x,y) end)) do
    R.say(s.log,s.world,"New in the bestiary: " .. D.roles[role].title)
    alert("discovery","New in the bestiary: " .. D.roles[role].title)
  end
  local traps = 0
  for _,f in pairs(s.world.locations[s.world.active].features) do if f.kind == "trap" and f.seen then traps = traps+1 end end
  if s.traps and traps > s.traps then alert("discovery","You found a trap") end
  s.traps = traps
  contact()
end

-- The host loads its 3.5 MiB background on every map setup and QuarterMaster keeps each loaded image.
-- Load it once per process and hand the same image back on later setups.
local background
local function setupHost()
  local graphics = love.graphics
  local newImage = graphics.newImage
  graphics.newImage = function(path,...)
    if path == "sprites/bg.png" and background then return background end
    return newImage(path,...)
  end
  local ok,err = pcall(preMNB2Admin)   -- also resets the host map
  graphics.newImage = newImage
  if not ok then error(err,0) end
  background = bg
end

-- Replace the live map with the active location of a world. A fresh player table drops everything
-- the host kept for the previous map. Without view the camera centres on the traveller.
local function build(world,view)
  local s = session
  local person,place = W.lead(world)
  if s.owner and Theatre.owner == s.owner then Theatre.finish() end
  specialEvent, selecting = "", false
  player = {}
  newProfile()
  settings.apply(player,s.prefs)
  player.bloop,player.gameType,player.gameState = 0,1,1
  player.mnb2SubGame,player.ui_gameStarted,player.mnb2Hardcore = 51,0,0
  setupHost()
  for _,name in ipairs(mapLists) do player[name] = {} end
  s.owner = player
  s.bar.aim,s.drag,s.turn,s.errand,s.glance = nil,nil,nil,nil,nil
  s.eased,s.apart,s.traps,s.since = nil,nil,nil,0   -- what is there on arrival is no news
  s.scene,s.building,s.fallen = S.new(world),world,nil
  Theatre.begin{w=place.size,h=place.size,
    ground=F.ground(world,world.locations[world.active].theme or W.places[world.active].theme,function() s.battle:bodies() end),
    overlay=overlay,status=status}
  player.deployedTroops = {}
  s.battle = B.new(world,s.scene,{spawn=spawn,say=message,sound=sound,search=function(by,body)
    only("panel")
    s.panel:show("Loot")
    s.panel.item = I.carried(world,body)[1]
    local prize = world.people[body].prize
    if prize and prize.till > world.clock then message("You can still harvest the " .. D.items[prize.def].title:lower() .. " from this body. Click Harvest, or press " .. Prefs.label("k") .. " and open the Harvest tab") end
    local notes = W.study(world,body)
    if notes then s.scene:recall() message(notes) end
    for _,a in ipairs(s.battle.actors) do a.d.selected = a.id == by end
  end,meet=function(by,id)
    M.panelHost.talk(id)
    for _,a in ipairs(s.battle.actors) do a.d.selected = a.id == by end
  end,disturbed=function()   -- danger ends a fast-forwarded job
    if Theatre.time.speed > 1 then Theatre.time.speed = 1 end
    message("Enemies are close, so everyone stopped working")
  end,record=function(e)
    local function eyes(id)
      local p = world.people[id]
      return p ~= nil and (p.side == "party" and p.location == world.active or p.location == world.active and s.scene:shown(p.x,p.y))
    end
    R.add(s.log,world,e,eyes)
    Y.learn(world,e,eyes)
    local p = (e.type == "wound" or e.type == "down" or e.type == "poisoned") and world.people[e.id]
    if p and p.side == "party" then alert("injury",p.name .. (e.type == "down" and " is down" or e.type == "poisoned" and " is poisoned" or " is wounded")) end
  end})
  local wanted = view and view.selected
  if type(wanted) == "table" then
    for _,id in ipairs(wanted) do if s.battle.byId[id] then s.battle.byId[id].d.selected = true end end
  else
    for _,a in ipairs(s.battle.actors) do
      a.d.selected = not a.foe and (not view or wanted and a.id == world.leader) or false
    end
  end
  watch()
  session.battle:expose()
  observe(1)
  s.eased = {}
  s.scene:store()
  player.gameState,menuPage,pause = 0,0,0
  player.dragTipTimer = 0   -- no battle group advice
  if view then
    Theatre.cam.z = view.zoom
    Theatre.lookAt(view.cx+640/view.zoom,view.cy+360/view.zoom)
    if view.paused then Theatre.time.speed = 0 end
  else
    Theatre.lookAt(person.x,person.y)
  end
  assert(Theatre.live(),"Theatre could not take control")
end

-- which: the number of a world. fresh: name, seed and rules of a new one, which gets that number.
local function enter(which,fresh)
  if session or Theatre.opts or not player or player.gameState ~= 1 then return false end
  local ok,record = true,nil
  if not fresh then ok,record = pcall(C.read,which) end
  if not ok then message(tostring(record)) return false end
  session = {file=which,host=player,page=menuPage,pause=pause,event=specialEvent,selecting=selecting,bg=bg,revision=0,log=R.new()}
  local started,err = pcall(function()
    local s = session
    resize()
    prepare()
    s.options = Options.new(M.panelHost)
    s.panel,s.sheet,s.bar = V.new(M.panelHost),H.new(M.panelHost),T.new(M.panelHost)
    s.market,s.rest = Market.new(M.panelHost),Rest.new(M.panelHost)
    s.choice,s.journal,s.orders = Choice.new(M.panelHost),Journal.new(M.panelHost),Orders.new(M.panelHost)
    s.atlas,s.look,s.roster = Atlas.new(M.panelHost),Look.new(M.panelHost),Roster.new(M.panelHost)
    if Workshop then s.workshop = Workshop.new(M.panelHost) end
    s.tour = Tour.new(M.panelHost)
    if record then
      s.slot,s.revision,s.legacy,s.world = record.slot,record.revision,record.legacy,record.world
    else
      s.world = W.new(nil,nil,fresh)
    end
    -- The last session may have closed between the end of a party and the next company.
    local lost = #W.party(s.world,true) == 0
    if lost then W.muster(s.world) end
    for _,id in ipairs(W.party(s.world)) do Q.prepare(s.world,id,I.families(s.world,id)) end
    build(s.world,not lost and record and record.view or nil)
  end)
  if not started then
    restore()
    message("The world could not be opened. " .. tostring(err))
    return false
  end
  if fresh and not M.save() then   -- a world exists once it has been written
    local why = session.note
    restore()
    menuPage,pause = 1,0
    C.discard(which)
    message("The world could not be created. " .. tostring(why))
    return false
  end
  if Prefs.data.world ~= which then Prefs.data.world = which Prefs.save() end   -- only now, so a failed switch changes nothing
  local lead = W.lead(session.world)
  message(not record and "Your expedition has begun. " .. lead.name .. " is the leader" or record.recovered and "The latest save was damaged, so the one before it was loaded"
    or "Game loaded")
  return true
end
--- The world that was played last, or else the first there is.
function M.world()
  local n = Prefs.load().world
  return C.exists(n) and n or C.list()[1] or 1
end
--- Go on in a world, the last one without a number. The card in the game's menu calls this too.
function M.open(which) return enter(type(which) == "number" and which or M.world()) end
--- What a new world is called when the player leaves the name empty.
function M.unnamed() local n = C.free() return n and n > 1 and "World " .. n or W.unnamed end
--- Start another world beside those that exist. options: name, seed and rules, each may be missing.
function M.begin(options)
  local n = C.free()
  if not n then message("You cannot have more than " .. C.most .. " worlds. Delete one first.") return false end
  Prefs.load()
  options = options or {}
  return enter(n,{name=options.name or M.unnamed(),seed=options.seed,rules=options.rules})
end

--- Delete a world, from the main menu only. Its files are kept under another name. Returns whether it is gone, and the
--- names of the copies or what went wrong.
function M.erase(n)
  if session then return false,"You cannot delete a world while you are playing" end
  return pcall(C.erase,n)
end

function M.save(auto)
  if not session or player ~= session.owner or not session.battle then return false end
  if session.battle.fallen then message("You cannot save because your whole party is down") return false end
  local ok,err = pcall(function() C.write(session,session.world,sync()) end)
  session.since = 0
  message(ok and (auto and "Saved automatically" or "Game saved") or (auto and "Automatic save failed. " or "Save failed. ") .. tostring(err))
  return ok
end

-- Saves by itself after a while of play, never in a fight or in the middle of an order.
table.insert(Theatre.preUpdates,function(dt)
  local s = session
  if not s or not s.battle or not Theatre.live() or Theatre.time.speed == 0 then return end
  s.since = (s.since or 0)+dt
  if Prefs.data.autosave == 0 or s.since < Prefs.data.autosave*60 then return end
  if s.battle.fallen or s.battle:danger(true) or s.drag or s.turn or s.bar.aim or typing() then return end
  M.save(true)
end)

local restart
function M.leave()
  -- A restart already saves the replacement company. Keep it live if that write fails.
  if session and session.battle and session.battle.fallen then
    if not restart() then return false end
  elseif not M.save() then return false end
  restore()
  menuPage,pause = 1,0
  return true
end

-- The next state is prepared on a copy, so the source world stays valid until the next checkpoint is
-- written and verified. That write is the only commit point. change(world) does the work and returns the message.
-- what: how to name it when it fails. ready(): called on the new map before it is written.
local function commit(what,change,ready)
  local s = session
  local view,speed = sync(),Theatre.time.speed
  local nextWorld,said = W.copy(s.world)
  local ok,err = pcall(function()
    said = change(nextWorld)
  end)
  if ok then
    ok,err = pcall(W.check,nextWorld)
    if not ok then err = "Something went wrong, so nothing was changed. Details: " .. tostring(err) end
  end
  if not ok then message(tostring(err)) return false end
  if not M.save() then return false end
  ok,err = pcall(function()
    s.prefs = settings.snapshot(player)
    build(nextWorld)
    Theatre.cam.z = view.zoom
    local lead = W.lead(nextWorld)
    Theatre.lookAt(lead.x,lead.y)
    for _,a in ipairs(s.battle.actors) do a.d.selected = false end
    for _,who in ipairs(view.selected) do if s.battle.byId[who] then s.battle.byId[who].d.selected = true end end
    C.write(s,nextWorld,{cx=Theatre.cam.x,cy=Theatre.cam.y,zoom=Theatre.cam.z,selected=view.selected,paused=false})
  end)
  if ok then
    s.world = nextWorld
    Theatre.time.speed = speed
    message(said)
    if ready then ready() end
    return true
  end
  local failure = tostring(err)
  -- A destination record may have reached the disk even though verification failed. Supersede it.
  if not pcall(C.write,s,s.world,view) then
    restore()
    menuPage,pause = 1,0
    message(what .. " failed and the game could not be saved. Open the world again to continue from the last good save.")
    return false
  end
  ok,err = pcall(build,s.world,view)
  if ok then
    Theatre.time.speed = speed
    message(what .. " failed. " .. failure)
  else
    restore()
    menuPage,pause = 1,0
    message(what .. " failed. Your last save is fine. " .. tostring(err))
  end
  return false
end

-- stop: the floor, for the shaft at the camp.
local function travel(id,by,stop)
  local s = session
  by = by or current().id
  local stairs,came = s.world.locations[s.world.active].features[id]
  local hunters = s.battle:hunters(stairs.x,stairs.y)
  return commit("Travel",function(world)
    local free,said = world.escaped
    said,came = W.travel(world,id,by,hunters,stop)
    if world.escaped and not free then return "You made it out of Blackroot Cavern! From now on you can use this exit in both directions" .. (said and ". " .. said or "") end
    local behind = #came > 0 and ". " .. world.people[came[1]].name .. (#came > 1 and " and " .. #came-1 .. " more" or "") .. " followed you" or ""
    return "Arrived at " .. W.site(world,world.active) .. behind .. (said and ". " .. said or "")
  end,function() session.battle:pursue(came) end)
end

-- Hours pass at once. before(world) may pay for a bed first.
local function rest(plan,before)
  local s = session
  if s.battle.fallen then return false end
  if s.battle:danger(true) then message("You cannot rest or wait while enemies are close") return false end
  local report
  local done = commit("Rest",function(world)
    if before then before(world) end
    report = X.rest(world,plan)
    if #W.party(world,true) == 0 then error("You cannot rest, because everyone would die of their wounds. Treat the wounded first",0) end
    return X.tell(world,report,plan.kind)
  end,function()
    local attack = report.attack
    if not attack then return end
    local b,camp = session.battle,session.world.people[plan.by]
    Theatre.time.speed = 1
    for _,id in ipairs(attack.asleep) do   -- getting up takes a moment, longer without a warning
      if b.byId[id] then b:busy(b.byId[id],attack.warning == "early" and 0.8 or attack.warning == "late" and 1.6 or 2.6) end
    end
    for _,id in ipairs(attack.by) do if b.byId[id] then N.rouse(b,b.byId[id],camp.x,camp.y,false) end end
    local names = session.world.people[attack.by[1]].name .. (#attack.by > 1 and " and " .. #attack.by-1 .. " more" or "")
    local said = attack.forced and names .. " broke through the wedged door and attacked you" or attack.warning == "none" and names .. " attacked you in your sleep"
      or names .. " attacked your camp. " .. (attack.bells and "The alarm bells woke you in time" or attack.warning == "late" and "The guard noticed them late" or "The guard saw them coming")
    message(said .. ". " .. X.tell(session.world,report,plan.kind))
  end)
  if done then only() end
  return done
end

-- The one person the player has chosen, if it is just one. An explicit choice goes before any advice.
local function sole()
  local one
  for _,a in ipairs(session.battle.actors) do
    if not a.foe and not a.p.owner and a.d.selected then if one then return end one = a.id end
  end
  return one
end
-- How far somebody has to walk to a place, by ways the party knows. nil: there is none.
local function stroll(a,x,y)
  local grid = session.scene:grid()
  if G.open(grid,a.d.x,a.d.y,x,y) then return ((a.d.x-x)^2+(a.d.y-y)^2)^0.5 end
  local points,arrives = G.path(grid,session.scene.known,a.d.x,a.d.y,x,y)
  if not arrives then return end
  local far,px,py = 0,a.d.x,a.d.y
  for _,q in ipairs(points) do far,px,py = far+((q[1]-px)^2+(q[2]-py)^2)^0.5,q[1],q[2] end
  return far
end
-- Those the player may mean when nobody in particular was chosen.
local function candidates()
  local list = {}
  for _,a in ipairs(session.battle.actors) do if not a.foe and not a.p.owner and a.d.selected then list[#list+1] = a.id end end
  return #list > 1 and list or W.party(session.world,true)
end
-- Who treats somebody, and how long that takes with the way there. except: leave them out.
local function medic(id,ids,except)
  local s,who,least = session
  local p = s.world.people[id]
  for _,by in ipairs(ids) do
    local a = by ~= except and s.battle.byId[by]
    local far = a and P.aid(s.world,by,id) and (by == id and 0 or stroll(a,p.x,p.y))
    if far then
      local time = P.careTime(s.world,by,id)+math.max(0,far-40)/79
      if not least or time < least-0.1 then who,least = by,time end
    end
  end
  return who,least
end
local function treat(a,id)
  local s,world = session,session.world
  local name = world.people[id].name
  local best,time = medic(id,candidates())
  if sole() or not best then
    s.battle:tend(a,id)
    local _,own = medic(id,{a.id})
    local other,quick = medic(id,W.party(world,true),a.id)
    if own and other and quick < own*0.7 then
      message(string.format("%s is treating %s, which takes about %.0f seconds. %s could do it in %.0f",a.p.name,name,own,world.people[other].name,quick))
    end
  else
    s.battle:tend(s.battle.byId[best],id)
    message(string.format("%s will treat %s. It takes about %.0f seconds, including the walk",world.people[best].name,name,time))
  end
end

-- drop: put something down instead. ask: with Ctrl, only read what is known about a way down.
local function act(drop,ask)
  local s = session
  if Theatre.time.speed == 0 then message("The game is paused. Press " .. Prefs.label("space") .. " to continue first") return end
  local a = current()
  if not a or s.battle.fallen then return end
  sync()
  if drop then message(W.drop(s.world,a.id)) return end
  local kind,id = W.near(s.world,a.d.x,a.d.y,a.id)
  if kind == "stairs" and not ask then
    local f = s.world.locations[s.world.active].features[id]
    if not f.shaft or f.sealed or #s.world.lifts < 2 then only() travel(id,a.id) return end
  end
  if not kind then message("There is nothing here to use")
  elseif L.options(s.world,kind,id,a.id) then
    local by
    local f = s.world.locations[s.world.active].features[id]
    local key = kind == "trap" and "disarm" or kind == "door" and f.locked and (f.barred and "force" or "pick")
    if key and not sole() then
      by = L.best(s.world,kind,id,key,candidates(),function(who) return s.battle.byId[who] and L.reachable(s.world,kind,id,who) end)
    end
    only("choice") s.choice:show(kind,id,by)
  elseif kind == "stairs" then message("This leads back the way you came, so there is no information about it")
  elseif kind == "person" then treat(a,id)
  elseif kind == "burden" then s.battle:lower(a)
  elseif kind == "lift" then
    local why = s.battle:lift(a,id)
    if why then message(why) end
  elseif kind == "body" then s.battle:search(a,id)
  elseif kind == "folk" then M.panelHost.talk(id)
  elseif kind == "node" then only("rest") s.rest:show(id)
  else
    local waiting = {}
    for _,who in ipairs(W.party(s.world)) do waiting[who] = s.world.people[who].offer end
    local ok,text,noise = pcall(W.use,s.world,kind,id,a.id)
    message(tostring(text))
    if ok then watch() s.battle:refresh(a.id) end
    if ok and kind == "torch" then s.battle:torch(s.world.locations[s.world.active].features[id]) end
    if ok and noise then
      local f = s.world.locations[s.world.active].features[id]
      s.battle:noise(f.x,f.y,noise,"noise",a)
    end
    for _,who in ipairs(W.party(s.world)) do
      if not waiting[who] and s.world.people[who].offer then message(tostring(text) .. ". " .. s.world.people[who].name .. " can level up (" .. Prefs.label("c") .. ")") end
    end
  end
end

-- Someone rearranges belongings. change() does it through the rules and returns what to say. Outside a fight
-- this is free. With enemies about it costs time, and nobody changes armour.
local function handle(id,change,armour)
  local s = session
  local a = s.battle.byId[id]
  if not a or s.battle.fallen then return false end
  sync()
  local fighting = s.battle:danger()
  if fighting and armour then message("You cannot change armour while enemies are close") return false end
  local function belongings()
    local marks = {}
    for item,t in pairs(s.world.items) do
      if t.holder then
        local list = marks[t.holder] or {}
        marks[t.holder],list[#list+1] = list,item .. (t.slot or "") .. (t.count or "")
      end
    end
    for who,list in pairs(marks) do table.sort(list) marks[who] = table.concat(list," ") end
    return marks
  end
  local before = belongings()
  local ok,text = pcall(change)
  message(tostring(text))
  local after = belongings()
  for who in pairs(s.world.people) do if before[who] ~= after[who] then s.battle:refresh(who) end end
  if ok and fighting then s.battle:busy(a,1.5) end
  return ok
end

local function swap(id,set)
  local a = session.battle.byId[id]
  if not a then return end
  if not set then a.p.pin = nil message(a.p.name .. " will switch between weapon sets automatically")
  elseif session.battle:swap(a,set) then message(a.p.name .. " will only use weapon set " .. set)
  else message("Weapon set " .. set .. " is empty") end
end

-- Trade and services change records in place, like the inventory. In a fight nobody trades.
local function deal(id,change)
  local s = session
  if s.battle:danger() then message("You cannot do that while enemies are close") return false end
  local done = handle(id,change)
  for _,member in ipairs(W.party(s.world)) do   -- treated casualties get up
    if s.world.people[member].state == "up" and not s.battle.byId[member] then s.battle:enter(member) end
    if s.battle.byId[member] then s.battle.byId[member].stats = P.stats(s.world,member) end
  end
  return done
end

M.panelHost = {deal=deal,rest=rest,
  wedge=function(by,id)
    local ok = deal(by,function() return Safety.wedge(session.world,by,id) end)
    if ok then watch() end
  end,
  talk=function(id)
    local p = session.world.people[id]
    if p.captive then only("choice") session.choice:show("folk",id)
    elseif p.rescued then only() message(p.name .. ": \"Break the cracked wall next to the king's hall. He never looks that way.\"")
    else only("market") session.market:show(id) end
  end,
  settle=function(by,with,deed,key)
    return deal(by,function() return J.act(session.world,by,with,deed,key) end)
  end,
  decide=function(kind,id,key,by)
    local s,a = session,by and session.battle.byId[by] or current()
    if kind == "stairs" then
      if key == "study" then M.panelHost.map(s.world.locations[s.world.active].features[id].to) return true end
      only()
      if key == "stay" then return true end
      if Theatre.time.speed == 0 then message("The game is paused. Press " .. Prefs.label("space") .. " to continue first") return false end
      if not a or s.battle.fallen then return false end
      sync()
      return travel(id,a.id,tonumber(key:match("^to_(%d+)$")))
    end
    if Theatre.time.speed == 0 then message("The game is paused. Press " .. Prefs.label("space") .. " to continue first") return false end
    if not a or s.battle.fallen then return false end
    sync()
    if a.phase then message(a.p.name .. " is busy right now") return false end
    if not L.within(s.world,kind,id,a.id,key) then message("That is out of reach") return false end
    local ok,out = pcall(L.act,s.world,kind,id,a.id,key)
    if not ok then message(tostring(out)) return false end
    if out.known then s.scene:recall() end
    s.battle:done(a,out)
    watch()
    if kind == "item" and s.battle.byId[a.id] then s.battle:refresh(a.id) end
    return true
  end,
  sole=sole,scene=function() return session.scene end,log=function() return session.log end,mouse=function() return Theatre.rawMousePosition() end,
  -- Somebody who is clearly better at this than by, can get there and is free: who, how good and how far away.
  better=function(kind,id,key,by)
    local s,far = session,{}
    local a = s.battle.byId[by]
    if not a then return end
    local others = {}
    for _,who in ipairs(W.party(s.world,true)) do
      local o = s.battle.byId[who]
      if who ~= by and o and not o.order and not o.phase and not o.p.job then others[#others+1] = who end
    end
    local own = L.fit(s.world,kind,id,key,by)
    local who,n = L.best(s.world,kind,id,key,others,function(other)
      far[other] = stroll(s.battle.byId[other],a.d.x,a.d.y)
      return far[other] ~= nil
    end)
    if who and (not own or n >= own+3) then return who,n,far[who] end
  end,
  -- That person goes there and does it on arrival.
  send=function(by,kind,id,key)
    local s,from = session,session.choice.actor and session.battle.byId[session.choice.actor] or current()
    local a = s.battle.byId[by]
    if not a or not from then return end
    if Theatre.time.speed == 0 then message("The game is paused. Press " .. Prefs.label("space") .. " to continue first") return end
    local thing = s.world.locations[s.world.active].features[id]
    only()
    if L.reachable(s.world,kind,id,by) then return M.panelHost.decide(kind,id,key,by) end
    -- Beside whoever stands there now, on the same side of the door.
    local dx,dy = from.d.x-thing.x,from.d.y-thing.y
    local x,y = from.d.x,from.d.y
    for _,turn in ipairs({0.7,-0.7,1.1,-1.1}) do
      local tx,ty = thing.x+dx*math.cos(turn)-dy*math.sin(turn),thing.y+dx*math.sin(turn)+dy*math.cos(turn)
      if G.fits(s.scene:grid(),tx,ty) and G.open(s.scene:grid(),from.d.x,from.d.y,tx,ty) then x,y = tx,ty break end
    end
    s.battle:move(a,x,y)
    s.errand = {by=by,kind=kind,id=id,key=key,x=x,y=y}
    a.errand = s.errand   -- a new order cancels this even if it ends at the same spot
    message(a.p.name .. " is on the way and will do it")
  end,
  look=function(id) only("look") session.look:show(id) end,
  book=function(page,role) only("journal") session.journal:show(page,role) end,
  map=function(id)
    session.scene:store()
    only("atlas") session.atlas:show(id)
  end,
  mark=function(place,x,y,kind)
    local ok,m = pcall(Y.mark,session.world,place,x,y,kind)
    if not ok then message(tostring(m)) return end
    return m
  end,
  unmark=function(place,m) Y.unmark(session.world,place,m) end,
  write=function(m,text) m.text = text:find("%S") and text or nil end,
  go=function(x,y) Theatre.lookAt(x,y) end,
  sync=function() sync() end,
  fetch=function(by,id)   -- someone who recovered at the camp
    if not deal(by,function() return E.fetch(session.world,by,id) end) then return false end
    only()
    return true
  end,
  working=function() for _,id in ipairs(W.party(session.world)) do if session.world.people[id].job then return true end end return false end,
  hire=function(by,id)
    if not deal(by,function() return E.hire(session.world,by,id) end) then return false end
    only()
    return true
  end,
  lodge=function(by,id)
    return rest({minutes=480,by=by,kind="inn"},function(world) E.lodge(world,by,id) end)
  end,
  gather=function(node,workers,count)
    local s = session
    sync()
    local ok,plan = pcall(X.assign,s.world,node,workers,count)
    if not ok then message(tostring(plan)) return false end
    for _,id in ipairs(workers) do
      local a = s.battle.byId[id]
      if a and a.p.job then a.order,a.going,a.working,a.repath,a.d.mm_blocked = nil,false,nil,0,nil end
    end
    only()
    message(string.format("Gathering %d %s. This takes about %d minutes of game time",plan.count,D.items[s.world.locations[s.world.active].features[node].def].title:lower(),plan.minutes))
    return true
  end,
  craft=function(by,what,target,count,wait)   -- make, mend, strip or cut. wait: let the time pass at once
    local s = session
    sync()
    if s.battle:danger(true) then message("You cannot work while enemies are close") return false end
    if wait then
      -- Apply the order to the trial world so a refused wait preserves the previous job.
      return rest({minutes=1440,by=by,kind="wait",untilDone=true,worker=by},function(world)
        Craft.begin(world,by,what,target,count)
      end)
    end
    local ok,pieces,minutes = pcall(Craft.begin,s.world,by,what,target,count)
    if not ok then message(tostring(pieces)) return false end
    local a = s.battle.byId[by]
    if a then a.order,a.going,a.working,a.repath,a.d.mm_blocked,a.post = nil,false,nil,0,nil,{a.d.x,a.d.y} end
    only()
    local p = s.world.people[by]
    message(string.format("%s is %s%s. This takes about %d minutes of game time",p.name,Craft.label(s.world,p.job),what == "make" and " x" .. pieces or "",minutes))
    return true
  end,
  sip=function(id,slot,auto)   -- use what is in one of the four places at hand, or let them use it by themselves
    local s = session
    local a = s.battle.byId[id]
    local item = a and not a.p.owner and P.kit(s.world,id).worn["quick" .. slot]
    if not item then return message("That quick slot is empty") end
    local def = s.world.items[item].def
    if not auto then
      local why = s.battle:sip(a,def)
      if why then message(why) end
      return
    end
    if not D.items[def].drink then return message("Bandages are always used automatically") end
    a.p.sips = a.p.sips or {}
    a.p.sips[def] = not a.p.sips[def] or nil
    message(a.p.name .. (a.p.sips[def] and " will drink " .. D.items[def].title:lower() .. " automatically " .. T.sips[def] or " will only drink " .. D.items[def].title:lower() .. " when you order it"))
    if not next(a.p.sips) then a.p.sips = nil end
  end,
  part=function(id,by,healer)   -- someone is sent away, or stays with the healer
    local s = session
    if s.battle:danger() then message("You cannot do that while enemies are close") return false end
    sync()
    local events,a = {},s.battle.byId[id]
    local ok,text
    if healer then ok,text = pcall(E.stay,s.world,by,healer,id,events) else ok,text = pcall(E.dismiss,s.world,id,events) end
    if ok then
      local p = s.world.people[id]
      local x,y = p.x,p.y
      s.battle:leave(id)
      p.x,p.y,p.targetx,p.targety = x,y,x,y
      s.battle:apply(events)
      W.sweep(s.world)
    end
    message(tostring(text))
    return ok
  end,
  world=function() return session.world end,battle=function() return session.battle end,
  current=current,act=handle,swap=swap,say=message,
  advance=function(id,choice)
    local s = session
    if s.battle:danger() then message("You cannot level up while enemies are close") return false end
    local trained = s.world.people[id].offer and s.world.people[id].offer.owed
    local ok,learned = pcall(Q.advance,s.world,id,choice)
    if not ok then message(tostring(learned)) return false end
    s.battle:refresh(id)
    Q.prepare(s.world,id,I.families(s.world,id))
    local p,got = s.world.people[id],{}
    for i,a in ipairs(learned) do got[i] = (Q.rankOf(p,a) > 1 and "improved " or "learned ") .. D.abilities[a].title end
    if not trained then table.insert(got,1,"is now " .. Q.title(p)) end
    message(p.name .. " " .. (#got > 1 and table.concat(got,", ",1,#got-1) .. " and " or "") .. (got[#got] or "levelled up"))
    return true
  end,
  dismiss=function(id,ability)
    local events = {}
    A.dismiss(session.world,id,ability,events)
    session.battle:apply(events)
  end,
  choose=function(id) for _,a in ipairs(session.battle.actors) do a.d.selected = a.id == id end end,
  everybody=function() for _,a in ipairs(session.battle.actors) do a.d.selected = not a.foe end end,
  show=function(name,page)
    if page and session.battle:danger(true) then return message("You cannot open this page while enemies are close") end
    only(name)
    session[name]:show(name == "panel" and "All" or nil,page)
  end,
  place=function(id,to) W.place(session.world,id,to) end,
  lead=function(id)   -- what a leader gives to the others changes for everybody
    local ok,text = pcall(W.appoint,session.world,id)
    if ok then for _,a in ipairs(session.battle.actors) do if not a.foe then a.stats = P.stats(session.world,a.id) end end end
    message(tostring(text))
  end}
-- A click on somebody in the bar or in the list of the company. An ability that is being aimed means them.
function M.panelHost.member(id,button)
  local s = session
  local p,a = s.world.people[id],s.battle.byId[id]
  if s.bar.aim then return s.bar:commit(button,id,p.x,p.y) end
  if button == 1 and love.keyboard.isDown("lalt","ralt") then M.panelHost.look(id)
  elseif button == 1 and love.keyboard.isDown("lshift","rshift") then if a then a.d.selected = not a.d.selected end
  elseif button == 1 then
    if sole() == id or not a and p.location == s.world.active then Theatre.lookAt(a and a.d.x or p.x,a and a.d.y or p.y) end   -- a second click goes there
    if a then M.panelHost.choose(id) end
  elseif button == 2 and a then   -- walk with them from now on
    local names = {}
    for _,o in ipairs(chosen()) do if not o.p.owner and s.battle:accompany(o,id) then names[#names+1] = o.p.name end end
    if #names > 0 then message(table.concat(names,", ") .. (#names > 1 and " follow " or " follows ") .. p.name) end
  end
end

-- The people a key means: those selected, or everybody. What to call them.
local function meant()
  local who = chosen()
  if #who == 0 then for _,o in ipairs(session.battle.actors) do if not o.foe then who[#who+1] = o end end end
  return who,#who == 1 and who[1].p.name or "Everyone" .. (#who < #W.party(session.world,true) and " selected" or "")
end
-- H. A treatment, a search or a cast can still be taking someone across the map, and the queue goes on after it.
local function hold()
  session.turn = nil   -- releasing a right drag must not send them marching again
  local b,who,name = session.battle,meant()
  local held = #who > 0
  for _,o in ipairs(who) do held = held and o.orders.hold and not o.going and not o.order and not o.queue[1] end
  for _,o in ipairs(who) do if held then b:free(o) else b:halt(o) end end
  message(name .. (held and " is no longer holding position" or " will hold position, even after you move them. Press " .. Prefs.label("h") .. " again to cancel"))
end
-- U. Nobody shoots or casts at an enemy without an order. Hold position is something else: it stops feet, not bows.
local function quiet()
  local who,name = meant()
  local on = false
  for _,o in ipairs(who) do on = on or not o.orders.quiet end
  for _,o in ipairs(who) do
    o.orders.quiet = on or nil
    if on and not o.order then
      if (o.phase == "windup" or o.phase == "cast") and (o.weapon.range or o.phase == "cast") then o.phase,o.target = nil,nil end
      o.found = nil
    end
    o.scan = 0
  end
  message(name .. (on and " will not shoot or cast attack spells without an order, and will only fight enemies who come close. Press " .. Prefs.label("u") .. " again to cancel" or " will shoot and cast on their own again"))
end
-- Sneaking and lanterns, for those chosen or everybody. A light that one of them still has is put out first.
local function sneak()
  local who,name = meant()
  local on = false
  for _,o in ipairs(who) do on = on or not o.p.owner and not o.orders.sneak end
  if on and session.battle:danger() then return message("You cannot sneak during a fight") end
  for _,o in ipairs(who) do o.orders.sneak = on and not o.p.owner or nil o.scan = 0 end
  session.battle:expose()
  message(name .. (on and " is sneaking. Press " .. Prefs.label(",") .. " again to stop" or " is no longer sneaking"))
end
local function lantern()
  local who,name = meant()
  local out = false
  for _,o in ipairs(who) do out = out or not o.p.owner and not o.orders.dark end
  for _,o in ipairs(who) do o.orders.dark = out and not o.p.owner or nil end
  watch()
  session.battle:expose()
  message(name .. (out and " put out their lantern. Press " .. Prefs.label(".") .. " to light it again" or " lit their lantern"))
end
-- L. Form up here, or leave the formation when all of them stand in it.
local function lineUp()
  local b,who,name = session.battle,meant()
  local formed = #who > 0
  for _,o in ipairs(who) do formed = formed and o.orders.line end
  if #who == 0 then return end
  if formed then b:disperse(who) return message(name .. " left the formation") end
  b:gather(who)
  message(name .. " joined the formation (" .. Ranks.known[session.world.formation.shape] .. "). Press " .. Prefs.label("l") .. " again to leave it")
end

M.panelHost.resize = resize
--- What the tour is about: the open window, or the map. Nothing while everybody is down.
function M.panelHost.showing()
  for _,name in ipairs(windows) do if session[name].open then return name,session[name] end end
  if not session.battle.fallen then return "map",session end
end
function M.panelHost.danger()   -- not in every frame
  local watched = session.watched
  local now = love.timer.getTime()
  if not watched or watched.battle ~= session.battle or now-watched.at > 0.5 or now < watched.at then watched = {battle=session.battle,at=now,close=session.battle:danger(true) and true or false} end
  session.watched = watched
  return watched.close
end
--- Open a window as its key would, and show its tour.
function M.panelHost.tour(id)
  local s,where,note = session,Tour.tours[id].where,session.untilTime
  if id ~= "settings" then
    only()
    if where.atlas then M.panelHost.map() elseif where.action then M.key(Prefs.data.keys[where.action]) end
    if where.page and s.rest.open then s.rest.page = where.page end
  end
  if not s.tour:begin(id) and s.untilTime == note then message("This tour cannot be shown right now") end
end
--- The rules of the world have changed. Those who are here notice at once.
function M.panelHost.renew() for _,a in ipairs(session.battle.actors) do session.battle:refresh(a.id) end end
M.panelHost.chosen,M.panelHost.hold,M.panelHost.quiet,M.panelHost.line = chosen,hold,quiet,lineUp
M.panelHost.sneak,M.panelHost.lantern = sneak,lantern
--- Those who stand in formation now.
function M.panelHost.formed()
  local who = {}
  for _,o in ipairs(session.battle.actors) do if not o.foe and o.orders.line then who[#who+1] = o end end
  return who
end
--- The shape, the spacing or somebody's place has changed. Those who stand in formation take their new places. Nobody
--- else is moved, only L does that.
function M.panelHost.reform(face)
  local who = M.panelHost.formed()
  if #who > 0 then session.battle:gather(who,face) end
end
if Workshop then
  M.panelHost.change = commit
  function M.panelHost.middle() return Theatre.cam.x+640/Theatre.cam.z,Theatre.cam.y+360/Theatre.cam.z end
  function M.panelHost.slot() return "Checkpoint " .. session.revision .. " in slot " .. tostring(session.slot) end
end

-- Nobody was left standing. After a moment a new company starts from the camp, in the same world.
function restart()
  local s = session
  s.fallen = nil
  sync()
  local nextWorld = W.copy(s.world)
  local place,went = W.places[nextWorld.active].title,0
  local ok,err = pcall(function()
    went = #W.patients(nextWorld)
    W.muster(nextWorld)
    build(nextWorld)
    s.world = nextWorld
  end)
  if not ok then
    restore()
    menuPage,pause = 1,0
    message("Could not start a new party. Your previous save is unchanged. " .. tostring(err))
    return false
  end
  if not M.save() then
    Theatre.time.speed = 0
    return false
  end
  local lead = W.lead(s.world)
  if went > 0 then
    message("Your party was wiped out in " .. place .. ". You continue with " .. lead.name .. (went == 2 and " and one other" or went > 2 and " and " .. went-1 .. " others" or "") .. ", who " .. (went > 1 and "were" or "was") .. " recovering at the healer")
    return true
  end
  message("Your party was wiped out in " .. place .. ". You start again at the frontier camp with " .. lead.name)
  return true
end
table.insert(Theatre.preUpdates,function(dt)
  if not session or not session.battle or not session.battle.fallen or not Theatre.live() then return end
  session.fallen = (session.fallen or 4)-dt
  if session.fallen <= 0 then restart() end
end)

-- Selecting with a box. A press on the map may become one (see press). The start stays put on the map, so the camera
-- can move meanwhile. Theatre keeps the release of a press we took, so the button is watched instead.
table.insert(Theatre.preUpdates,function()
  local s = session
  local box = s and s.drag
  if not box then return end
  if s.bar.aim or not Theatre.live() then s.drag = nil return end
  local x,y = Theatre.mouseMapPoint()
  if love.mouse.isDown(1) then   -- a click with a shaky hand is no box
    box.on = box.on or math.max(math.abs(x-box.x),math.abs(y-box.y))*Theatre.cam.z > 8
  else
    s.drag = nil
    if not box.on then
      if box.look then M.panelHost.look(box.look) end
      return
    end
    if not box.add then for _,a in ipairs(s.battle.actors) do a.d.selected = false end end
    for _,a in ipairs(s.battle:boxed(box.x,box.y,x,y)) do a.d.selected = true end
  end
end)

-- Moving people about in the picture of the Orders window, and the map in its own. While somebody writes, the keys that
-- move the camera do nothing.
table.insert(Theatre.preUpdates,function()
  local s = session
  if not s or not s.orders or not s.atlas then return end
  if s.orders.grab then s.orders:drag(Theatre.rawMousePosition()) end
  if s.atlas.grab then
    if love.mouse.isDown(2) then s.atlas:drag(Theatre.rawMousePosition()) else s.atlas.grab = nil end
  end
  s.still = typing() ~= nil and (s.still or {Theatre.cam.x,Theatre.cam.y}) or nil
  if s.still then Theatre.cam.x,Theatre.cam.y = s.still[1],s.still[2] end
end)

-- Somebody was sent to a lock or a trap. It ends when they are there, get another order or have to fight.
table.insert(Theatre.preUpdates,function()
  local s = session
  local e = s and s.errand
  if not e or not Theatre.live() or Theatre.time.speed == 0 then return end
  local a = s.battle.byId[e.by]
  if not a or a.errand ~= e or a.order or (a.post[1]-e.x)^2+(a.post[2]-e.y)^2 > 24^2 or s.battle.fallen then s.errand = nil return end
  if s.battle:danger() then
    a.errand,s.errand = nil,nil
    if a.going then
      a.going,a.post = false,{a.d.x,a.d.y}
      a.d.targetx,a.d.targety,a.d.mm_hold = a.d.x,a.d.y,true
    end
    message("Enemies are close, so " .. a.p.name .. " stopped")
    return
  end
  if a.going or a.phase then return end
  a.errand,s.errand = nil,nil
  M.panelHost.decide(e.kind,e.id,e.key,e.by)
end)

-- The end of such a turn.
table.insert(Theatre.preUpdates,function()
  local s = session
  local t = s and s.turn
  if not t then return end
  if s.bar.aim or not Theatre.live() then s.turn = nil return end
  local changed = turned()
  if love.mouse.isDown(2) then return end
  s.turn = nil
  if not changed then return end
  local who = {}
  for _,a in ipairs(t.who) do if s.battle.byId[a.id] == a then who[#who+1] = a end end
  if #who == 0 then return end
  if t.spacing then
    s.world.formation.spacing = t.spacing
    message(string.format("Formation spacing: %.0f%%",t.spacing*100))
  end
  local face = t.face or t.front
  if t.later then
    for _,a in ipairs(who) do local q = a.queue[#a.queue] if q and q.march then table.remove(a.queue) end end
    s.battle:formNext(who,t.x,t.y,face,t.back)
  else s.battle:form(who,t.x,t.y,face,t.back) end
end)

--- The live scene, for tests and inspection. Callers must not change it.
function M.scene() return session and session.scene end
function M.battle() return session and session.battle end
function M.panel() return session and session.panel end
function M.sheet() return session and session.sheet end
function M.bar() return session and session.bar end
function M.market() return session and session.market end
function M.rest() return session and session.rest end
function M.choice() return session and session.choice end
function M.journal() return session and session.journal end
function M.orders() return session and session.orders end
function M.workshop() return session and session.workshop end
function M.atlas() return session and session.atlas end
function M.look() return session and session.look end
function M.roster() return session and session.roster end
function M.options() return session and session.options end
function M.tour() return session and session.tour end
function M.log() return session and session.log end
--- Text from the keyboard.
function M.type(text) local w = typing() if w and w.typing then w:type(text) end end
--- Text for a page of the main menu, which sets M.write while somebody writes there.
function M.menuType(text)
  if session or not M.write then return false end
  M.write(text)
  return true
end
--- Whether a pressed key is for the mode before any other mod or a changed key of the game may have it.
function M.wants(key)
  if not session or not Theatre.live() then return false end
  return typing() ~= nil or session.tour.id ~= nil and Tour.keys[key] ~= nil or select(2,Prefs.meaning(key))
end

--- A detached copy of the current records for tests and inspection.
function M.snapshot()
  if not session then return nil end
  sync()
  return W.copy(session.world)
end

function M.key(key,repeated)
  local writing = typing()
  if writing then writing:key(key) return end
  if session and Theatre.live() and session.tour:key(key,repeated) then return end
  if not session or repeated or not Theatre.live() then return end
  key = Prefs.meaning(key)
  if not key then return end
  local s,a = session,current()
  local d = a and a.d
  if key == "f2" then M.leave()
  elseif key == "f5" then M.save()
  elseif key == "space" then
    if Theatre.timeControlsOn() then Theatre.togglePause()
    else Theatre.time.speed = Theatre.time.speed == 0 and 1 or 0 end
  elseif key == "e" then act(false,love.keyboard.isDown("lctrl","rctrl"))
  elseif key == "q" then act(true)
  elseif key == "i" then
    only("panel")
    if s.panel.open then s.panel:close() else s.panel:show() end
  elseif key == "c" then
    only("sheet")
    if s.sheet.open then s.sheet:close() else s.sheet:show() end
  elseif key == "f3" then
    only("roster")
    if s.roster.open then s.roster:close() else s.roster:show() end
  elseif key == "f1" then
    only("options")
    if s.options.open then s.options:close() else s.options:show() end
  elseif key == "j" then
    if s.journal.open then s.journal:close() else M.panelHost.book() end
  elseif key == "k" and a and not s.battle.fallen then
    only("rest")
    if s.rest.open and not s.rest.node then s.rest:close()
    elseif s.battle:danger(true) then message("You cannot open the Camp window while enemies are close")
    else s.rest:show() end
  elseif key == "escape" then
    local picking
    for _,name in ipairs(windows) do if s[name].open and s[name].popup then picking = s[name] end end
    if picking then picking.popup = nil elseif s.bar.aim then s.bar.aim = nil else only() end
  elseif not d then return
  elseif key == "x" then for _,who in ipairs(chosen()) do if not who.p.owner then swap(who.id,3-who.set) end end
  elseif not s.battle.fallen and not s.panel.open and not s.sheet.open and s.bar:key(key) then return   -- nobody uses what is not on the screen
  elseif s.battle.fallen and (key == "h" or key == "u" or key == "l" or key == "o" or key == "," or key == ".") then return
  elseif key == "h" then hold()
  elseif key == "u" then quiet()
  elseif key == "l" then lineUp()
  elseif key == "," then sneak()
  elseif key == "." then lantern()
  elseif key == "o" then
    only("orders")
    if s.orders.open then s.orders:close() else s.orders:show() end
  elseif key == "tab" then
    for _,who in ipairs(s.battle.actors) do who.d.selected = not who.foe end
  elseif key:match("^[1-4]$") and love.keyboard.isDown("lctrl","rctrl") then
    if not s.battle.fallen and not s.panel.open and not s.sheet.open then M.panelHost.sip(a.id,tonumber(key)) end
  elseif key:match("^[1-9]$") then
    local id = W.party(s.world)[tonumber(key)]
    if not id or not s.battle.byId[id] then return end
    for _,who in ipairs(s.battle.actors) do who.d.selected = who.id == id end
  elseif key == "home" then Theatre.lookAt(d.x,d.y)
  elseif s.workshop and key == "f6" then
    only("workshop")
    if s.workshop.open then s.workshop:close() else s.workshop:show() end
  elseif debugMode and key == "f8" then session.inspect = not session.inspect
  elseif debugMode and key == "f7" then
    session.scene:reveal()
    message("Debug map revealed")
  elseif debugMode and key == "f10" then
    session.scene:fire(d.x,d.y,Theatre.mouseMapPoint())
  elseif debugMode and key == "f9" then
    local mid = Theatre.w/2
    d.x,d.y = G.settle(session.scene:grid(),mid,mid)
    s.battle:move(a,d.x+200,d.y)
    watch()
    Theatre.cam.z = 1
    Theatre.lookAt(d.x,d.y)
    message("Debug walk (+200 px)")
  end
end

local function press(x,y,button)
  if not session then return false end
  if session.tour:press(x,y,button) then return true end
  if y < 50 then return true end
  local s,c = session,Theatre.cam
  if s.panel.typing and not s.panel:inside(x,y) then s.panel.typing = nil end   -- a click beside the window ends a search
  if y >= 658 then   -- the party list: choose someone, or mean them with an ability
    local id,list = s.roster:at(s.world,x,y)
    if list then
      only("roster")
      if s.roster.open then s.roster:close() else s.roster:show() end
    elseif id then M.panelHost.member(id,button) end
    return true
  end
  for _,name in ipairs(windows) do
    if s[name]:inside(x,y) then s[name]:press(x,y,button) return true end
  end
  local grown = not s.battle.fallen and not s.bar.aim and button == 1 and s.roster:level(s.world,x,y)
  if grown then   -- Level up above somebody's place opens their page
    M.panelHost.member(grown,1)
    only("sheet")
    s.sheet:show()
    return true
  end
  if not s.panel.open and not s.sheet.open and not s.battle.fallen and s.bar:press(x,y,button) then return true end
  if Prefs.data.show.log and x < 64 and y >= 54 and y < 74 then s.short = not s.short return true end   -- the head of the log
  local wx,wy = c.x+x/c.z,c.y+y/c.z
  if s.bar.aim then
    sync()
    s.bar:commit(button,pointed(wx,wy),Theatre.clamp(wx,30,Theatre.w-30),Theatre.clamp(wy,30,Theatre.h-30))
    return true
  end
  local function at(test) return under(wx,wy,test) end
  if button == 1 then
    local id = at(function(_,p,a) return a and p.side == "party" end)
    local add = love.keyboard.isDown("lshift","rshift")
    -- A click on somebody who takes no orders is a closer look at them and changes nobody's selection. So is Alt.
    -- In a melee the nearest to the pointer is meant. Bodies stay below everyone who stands.
    local alt = love.keyboard.isDown("lalt","ralt")
    local first = at(function(_,p) return p.state == "up" end)
    if first and s.world.people[first].side ~= "party" then id = nil end
    local other = (alt or not id) and at(function(_,p) return alt or p.side ~= "party" or p.state ~= "up" end)
    if other then s.drag = {x=wx,y=wy,add=add,look=other} return true end
    for _,a in ipairs(s.battle.actors) do
      if a.id == id then a.d.selected = not (add and a.d.selected)
      elseif not add then a.d.selected = false end
    end
    s.drag = {x=wx,y=wy,add=add}
  elseif button == 2 then
    local who = chosen()
    if #who == 0 then return true end
    local foe = at(function(_,p) return p.side == "foe" and p.state ~= "dead" end)
    local hurt = not foe and at(function(id,p) return p.side == "party" and P.needsCare(p) end)
    local body = not foe and not hurt and at(function(id,p)
      return p.state == "dead" and (p.notes or p.coins > 0 or #I.carried(s.world,id) > 0)
    end)
    body = body or not foe and not hurt and at(function(_,p) return p.side == "folk" end)   -- or someone to talk to
    local b,later = s.battle,love.keyboard.isDown("lshift","rshift")   -- Shift adds to what they are already doing
    local back = love.keyboard.isDown("lalt","ralt")   -- Alt backs away from the enemy with care
    local function order(a,kind,id) if later then b:enqueue(a,{kind=kind,id=id}) else b[kind](b,a,id) end end
    -- Poison, a broken bone or somebody who cannot walk needs one of those chosen, not all of them.
    local ill = not foe and not hurt and not body and at(function(id,p)
      if p.side ~= "party" or p.owner or p.state == "dead" then return false end
      local _,_,missing = P.aid(s.world,who[1].id,id)
      return p.state == "down" or P.aid(s.world,who[1].id,id) ~= nil or missing ~= nil
    end)
    if ill then
      local p,free,ids = s.world.people[ill],nil,{}
      local bearer = P.bearer(s.world,ill)
      for _,a in ipairs(who) do
        if not a.p.owner then
          ids[#ids+1] = a.id
          local far = (a.d.x-p.x)^2+(a.d.y-p.y)^2
          if a.id ~= ill and not a.p.carries and (not free or far < free.far) then free = {a=a,far=far} end
        end
      end
      if #ids == 0 then return true end
      local best = medic(ill,ids)
      local kind,_,missing = P.aid(s.world,ids[1],ill)
      if best or kind then order(b.byId[best or ids[1]],"tend",ill)
      elseif bearer then
        if b.byId[bearer] and b.byId[bearer].d.selected then b:lower(b.byId[bearer]) else message(s.world.people[bearer].name .. " carries " .. p.name) end
      elseif p.state == "down" then
        if not free then message("None of the selected people can carry someone right now") else
          local why
          if later then b:enqueue(free.a,{kind="lift",id=ill}) else why = b:lift(free.a,ill) end
          if why then message(why) end
        end
      else message(p.name .. (p.poison and " is poisoned" or " has a broken bone") .. ", and nobody nearby has " .. missing) end
      return true
    end
    if body then
      for _,a in ipairs(who) do if not a.p.owner then order(a,"search",body) break end end
      return true
    end
    local friend = at(function(_,p,a) return a and p.side == "party" end)
    wx,wy = Theatre.clamp(wx,30,Theatre.w-30),Theatre.clamp(wy,30,Theatre.h-30)
    local walkers = {}
    for _,a in ipairs(who) do
      if foe then order(a,"attack",foe)
      elseif hurt then if not a.p.owner then order(a,"tend",hurt) end
      elseif friend and a.p.owner == friend then b:follow(a)
      else walkers[#walkers+1] = a end
    end
    -- Only those who formed up (L) walk in formation. Everybody else goes to the point and stands beside the others.
    local ranks,free,taken = {},{},{}
    for _,a in ipairs(walkers) do if a.orders.line then ranks[#ranks+1] = a else free[#free+1] = a end end
    if #ranks > 1 then
      local front,slots
      if later then slots,front = b:formNext(ranks,wx,wy,nil,back) else slots,front = b:form(ranks,wx,wy,nil,back) end
      for _,q in pairs(slots) do taken[#taken+1] = {q[1],q[2]} end
      s.turn = {x=wx,y=wy,who=ranks,later=later,front=front,back=back}
    else free = walkers end
    local spots = b:spread(free,wx,wy,taken)
    for _,a in ipairs(free) do
      local gx,gy = spots[a.id][1],spots[a.id][2]
      if later then b:enqueue(a,{kind="move",x=gx,y=gy,back=back}) else b:move(a,gx,gy,back) end
    end
  end
  return true
end

-- The last things that happened, at the left edge under the top bar. A click on its head folds it away.
local function ticker(g)
  local s = session
  if not Prefs.data.show.log then return end
  for _,name in ipairs(windows) do if s[name].open and (s[name].left or 330) < 430 then return end end
  g.setColor(0.06,0.09,0.09,0.8) g.rectangle("fill",8,54,52,18,3)
  g.setColor(0.91,0.77,0.46) g.print(s.short and "Log  +" or "Log  -",14,56)
  if s.short then return end
  local y = 76
  for _,row in ipairs(R.rows(s.log,s.world,false,6,W.pace)) do
    if s.world.clock-row.at > 40*W.pace then break end
    local text = row.text
    if daFont:getWidth(text) > 390 then
      repeat text = text:sub(1,-2) until daFont:getWidth(text) <= 384
      text = text .. ".."
    end
    g.setColor(0.06,0.09,0.09,0.7) g.rectangle("fill",8,y-1,daFont:getWidth(text)+12,17)
    g.setColor(Journal.tones[row.kind] or Journal.tones.note) g.print(text,14,y)
    y = y+18
  end
end

-- The line of keys at the bottom, as the player has set them. What does not fit is in the settings.
local function help()
  local list = {"Right click  Move, attack or treat","Drag, 1-9  Select"}
  for _,row in ipairs({{"f1","Settings"},{"f2","Leave"},{"tab","Select all"},{"e","Use"},{"i","Inventory"},{"c","Character"},{"f3","Party"},{"j","Journal"},{"m","Map"},{"k","Camp"},
      {"x","Weapons"},{"h","Hold position"},{"l","Formation"},{"o","Orders"},{"space","Pause"},{"f5","Save"}}) do
    list[#list+1] = Prefs.label(row[1]) .. "  " .. row[2]
  end
  local text = list[1]
  for i=2,#list do
    local more = text .. "     " .. list[i]
    if daFont:getWidth(more) > 1250 then break end
    text = more
  end
  return text
end

-- Injuries, and how slow someone is with the reason for it. Nil when nothing is wrong.
local function ailing(world,id,actor)
  local p,list = world.people[id],{}
  for _,w in ipairs(p.wounds) do list[#list+1] = P.describe(w,p) end
  local pace = actor and actor.stats.pace or 1
  local band = actor and actor.stats.band
  if band and band[3] < 1 then list[#list+1] = "slowed by weight" end
  if actor and (pace < 0.85 or #list > 0 and pace < 1) then
    list[#list+1] = string.format("walks at %.0f%% speed",pace*100)
  end
  return #list > 0 and p.name .. ": " .. table.concat(list,", ") or nil
end

local function hud()
  if not session then return end
  local g,world,a = love.graphics,session.world,current()
  local d = a and a.d
  local rations,days = X.stores(world)
  session.tour:update()
  g.push("all")
  g.setFont(daFont)
  g.setColor(0.06,0.09,0.09,0.94)
  g.rectangle("fill",0,658,1280,62)
  g.setColor(0.91,0.77,0.46)
  g.rectangle("fill",0,658,1280,2)
  session.roster:bar(world)
  -- What is wrong with whom, selected or not. A column of its own at the left edge, above the messages.
  local line = 546
  local function complain(text)
    g.setColor(0.06,0.09,0.09,0.8) g.rectangle("fill",0,line-2,daFont:getWidth(text)+36,18)
    g.setColor(1,0.6,0.4) g.print(text,18,line)
    line = line-20
  end
  local party = W.party(world)
  for _,id in ipairs(party) do   -- the dying first, whoever has to make room for them
    local p = world.people[id]
    if line > 306 and p.state == "down" and not p.stable then complain(string.format("%s is dying, %.0f seconds left",p.name,p.dying or 0)) end
  end
  for _,id in ipairs(party) do
    local text = line > 406 and (world.people[id].state ~= "down" or world.people[id].stable) and ailing(world,id,session.battle.byId[id])
    if text then complain(text) end
  end
  for _,actor in ipairs(session.battle.actors) do   -- a commander who has joined the fight
    local p = actor.p
    if p.boss and actor.mind.state ~= "calm" and actor.mind.state ~= "sleep" and session.scene:shown(actor.d.x,actor.d.y) then
      local share = math.max(0,p.health/P.maxHealth(p))
      g.setColor(0.06,0.09,0.09,0.85) g.rectangle("fill",430,64,420,34,4)
      g.setColor(0.94,0.86,0.7) g.printf(p.name .. (p.boss.stand and "   Last stand" or p.boss.called and "   Reinforcements called" or ""),430,66,420,"center")
      g.setColor(0.22,0.16,0.15) g.rectangle("fill",440,86,400,7)
      g.setColor(0.8,0.25,0.18) g.rectangle("fill",440,86,400*share,7)
      g.setColor(0.94,0.86,0.7) for _,mark in ipairs({0.35,0.7}) do g.rectangle("fill",440+400*mark-1,84,2,11) end
    end
  end
  g.setColor(0.91,0.77,0.46)
  g.printf("Coins  " .. E.money(E.purse(world)),1030,662,232,"right")
  if days < 1 then g.setColor(1,0.6,0.4) end
  g.printf(string.format("Rations  %d (%.1f days)",rations,days),1030,678,232,"right")
  g.setColor(0.94,0.94,0.86)
  if not Theatre.timeControlsOn() and Theatre.time.speed == 0 then g.print("PAUSED",1180,28) end
  g.print(help(),18,694)
  if session.note and love.timer.getTime() < session.untilTime then
    local lines = U.split(session.note,1236)   -- a long one goes on in the next line
    local tall = 18*#lines
    local wide = 0
    for _,s in ipairs(lines) do wide = math.max(wide,daFont:getWidth(s)) end
    g.setColor(0.06,0.09,0.09,#lines > 1 and 0.95 or 0.8)
    g.rectangle("fill",0,586-tall,wide+36,tall+6)
    g.setColor(0.94,0.94,0.86)
    for i,s in ipairs(lines) do g.print(s,18,572+18*(i-#lines)) end
  end
  if debugMode then
    g.print("F6 Workshop  F7 Reveal  F8 Inspect  F9 Walk  F10 Bolt",780,576)
    if session.inspect and d then
      g.print(string.format("Pawn %.1f, %.1f   Goal %.1f, %.1f   Revision %d",d.x,d.y,d.targetx,d.targety,session.revision),780,558)
    end
  end
  if not session.panel.open and not session.sheet.open and not session.battle.fallen then session.bar:draw(Theatre.rawMousePosition()) end
  ticker(g)
  for _,name in ipairs(windows) do session[name]:draw() end
  session.tour:draw()
  g.pop()
end

table.insert(Theatre.hudPresses,press)
table.insert(Theatre.hudDraws,hud)
-- First in the list, so Theatre's speed control wraps this. The calendar then advances with the
-- simulation at every speed and stops with it.
table.insert(Theatre.installs,1,function()
  Theatre.wrap("runTime0",function(original,dt,...)
    if not session or player ~= session.owner or not Theatre.live() then return original(dt,...) end
    local s,before = session,{}
    s.world.clock = s.world.clock+dt*W.pace
    for i,d in ipairs(player.deployedTroops) do before[i] = {d,d.x,d.y} end
    original(dt,...)
    if session ~= s then return end
    for _,was in ipairs(before) do s.scene:confine(was[1],was[2],was[3]) end
    s.battle:step(dt)
    watch()
    s.scene:fly(dt,function(...) return s.battle:hit(...) end)
    observe(dt)
  end)
end)
table.insert(Theatre.installs,function()
  for _,name in ipairs({"spawnMNB2Wave","sizeControl","buttonEngine"}) do
    Theatre.wrap(name,function(original,...)
      if not session then return original(...) end
    end)
  end
  -- The host asks this for a point to walk toward. Give it the next corner of the route, and let its own
  -- fire avoidance judge that leg. The ordered goal is put back afterwards.
  local steer = hazards.steer
  hazards.steer = function(profile,d,...)
    if not session or profile ~= session.owner then return steer(profile,d,...) end
    local x,y = session.scene:steer(d)
    if x == false then return false end
    if not x then return steer(profile,d,...) end
    local gx,gy = d.targetx,d.targety
    d.targetx,d.targety = x,y
    local fx,fy = steer(profile,d,...)
    if d.targetx == x and d.targety == y then d.targetx,d.targety = gx,gy end
    if fx == nil then return x,y end
    return fx,fy
  end
  -- Host shooting has no flying bullets. It asks these three for a clear line.
  local function sight(name,ends)
    Theatre.wrap(name,function(original,...)
      if session and Theatre.live() and not session.scene:clearLine(ends(...)) then return false end
      return original(...)
    end)
  end
  sight("los",function(x1,x2,y1,y2) return x1,y1,x2,y2 end)
  for _,name in ipairs({"los2","los3"}) do
    sight(name,function(a,b) return a.x,a.y,b.x,b.y end)
  end
  -- Combat tutorial bubbles would also catch orders clicked on them.
  Theatre.wrap("checkCue",function(original,...)
    if not session or player ~= session.owner then return original(...) end
  end)
  -- Draw only the people the party can see, in their fighting poses. The host simulation keeps its own
  -- states, because its attack states would run host damage.
  Theatre.wrap("drawState0",function(original,...)
    if not session or player ~= session.owner or not Theatre.live() then return original(...) end
    local all,shown,kept = player.deployedTroops,{},{}
    for _,a in ipairs(session.battle.actors) do
      if not a.p.species and (not a.foe or session.scene:shown(a.d.x,a.d.y)) then   -- creatures: B:bodies
        shown[#shown+1],kept[a.d] = a.d,a.d.state
        a.d.state = session.battle:pose(a) or a.d.state
      end
    end
    player.deployedTroops = shown
    local ok,err = pcall(original,...)
    player.deployedTroops = all
    for d,state in pairs(kept) do d.state = state end
    if not ok then error(err,0) end
  end)
  -- Wardrobe draws the main weapon. The one in the other hand follows it, under the same body.
  local grips = require("includes/mods/fantasy_wardrobe/grips")
  local drawWeapon = Wardrobe.drawWeapon
  function Wardrobe.drawWeapon(d)
    local drawn = drawWeapon(d)
    if drawn and session and d.mm_off then session.battle:other(d,grips) end
    return drawn
  end
  -- The wheel scrolls the inventory while the mouse is over it.
  local mapWheel = Theatre.mapWheel
  function Theatre.mapWheel(dy)
    if session and Theatre.live() then
      if session.tour.id then return true end
      for _,name in ipairs(windows) do
        if session[name]:inside(Theatre.rawMousePosition()) then session[name]:wheel(dy) return true end
      end
    end
    return mapWheel and mapWheel(dy)
  end
  -- QuarterMaster offers a key to every mod and to the changed keys of the game before it arrives here. While an expedition
  -- runs, a key that is bound in its settings comes here first, and so does everything somebody writes.
  local input = QM.Input
  if input and input.handleKeyPressed then
    local handle = input.handleKeyPressed
    input.handleKeyPressed = function(key,...)
      if input.capturingAction == nil and M.wants(key) then return M.key(key) end
      return handle(key,...)
    end
  end
  -- Theatre's key for its map opens ours. Its own sheet would show everyone in the dark. QuarterMaster looks these up by
  -- name at each press, so keys that the player has changed work as well.
  local toggle = Theatre.toggleMap
  function Theatre.toggleMap(...)
    if not session or not Theatre.live() then return toggle and toggle(...) end
    if typing() then return end
    if session.atlas.open then session.atlas:close() else M.panelHost.map() end
  end
  for _,name in ipairs({"togglePause","speedUp","speedDown","toggleGCPause","toggleGrid","centerOnSquad","zoomIn","zoomOut"}) do
    local original = Theatre[name]
    if original then Theatre[name] = function(...) if not typing() then return original(...) end end end
  end
  local own = Theatre.isOwnSoldier
  function Theatre.isOwnSoldier(d) return not d.mm_foe and own(d) end
  Theatre.wrap("slowedDown",function(original,d,...)
    if session and Theatre.live() and d and session.scene:slow(d) then return true end
    return original(d,...)
  end)
  for _,name in ipairs({"pause_optionButton","menu_backButton","runTime1"}) do
    Theatre.wrap(name,function(original,...)
      if session then return M.leave() end
      return original(...)
    end)
  end
end)
return M
