-- The settings, in the expedition: keys, what is shown and how large, when the game slows down by itself, and the rules
-- of this world. The first three belong to the player and hold in every world. See prefs.lua and rules.lua.
local W = require("includes/mud_and_magick/world")
local Prefs = require("includes/mud_and_magick/prefs")
local Rules = require("includes/mud_and_magick/rules")
local U = require("includes/mud_and_magick/window")
local Tour = require("includes/mud_and_magick/tour")
local O = U.class(330,58,1272,652)
local gold,pale,dim = U.gold,U.pale,U.dim
local pages = {{"Keys","Keys"},{"Display","Display"},{"Alerts","Alerts and saving"},{"World","This world"},{"Tours","Tours"}}

--- host: world(), battle(), current(), say(text), resize() after another text size, renew() after another rule,
--- tour(id) opens a window and shows it.
function O:show() self.open,self.page,self.said = true,self.page or "Keys",nil end
-- Everything counts at once. Only a file that cannot be written needs a word.
local function keep(self) if not Prefs.save() then self.host.say("The settings could not be saved. Your changes will be lost when you close the game") end end

function O:paint(world)
  self:text("Settings",self.left+14,self.top+12,gold)
  self:choice(pages,self.page,self.left+110,self.top+9,function(page) self.page,self.said,self.catch,self.typing = page,nil,nil,nil end)
  self:button("Close",self.right-70,self.top+9,function() self:close() end)
  self[self.page:lower()](self,world,self.left+14,self.top+48)
end

function O:keys(_,x,y)
  local columns = {{"People","Game"},{"Windows"},{"Abilities"}}
  for c,groups in ipairs(columns) do
    local cx,cy = x+(c-1)*308,y
    for _,group in ipairs(groups) do
      self:text(group,cx,cy,gold)
      cy = cy+24
      for _,a in ipairs(Prefs.actions) do
        if a[4] == group then
          local key,waits = Prefs.data.keys[a[1]],self.catch == a[1]
          self:text(a[3],cx,cy+2,waits and gold or pale)
          self:button(waits and "Press a key" or Prefs.word(key),cx+170,cy,function() self.catch,self.said = a[1],nil end,waits)
          cy = cy+24
        end
      end
      cy = cy+14
    end
  end
  local by = self.bottom-116
  local shared = {}
  for _,a in ipairs(Prefs.actions) do
    local owner = Prefs.owner(Prefs.data.keys[a[1]])
    if owner then shared[#shared+1] = Prefs.word(Prefs.data.keys[a[1]]) .. " is also used by " .. owner end
  end
  if self.said or shared[1] then self:text(U.cut(self.said or shared[1] .. ". While you play Mud and Magick, it only does what is set here",self.right-x-14),x,by,self.said and gold or U.bad) end
  self:text("Click a key, then press the new one, or press Escape to cancel. If the new key is already in use, the two actions swap keys.",x,by+24,dim)
  self:text("The keys for map, zoom, grid and game speed come from the Theatre mod. Change them in the main menu under Options, Controls.",x,by+42,dim)
  self:text("If you walk away from an enemy, it gets a free hit on you. Hold Alt and right-click to back away slowly without getting hit for it.",x,by+60,dim)
  self:button("Reset all keys",x,self.bottom-34,function() Prefs.usualKeys() self.said = "All keys have been reset" keep(self) end)
end
--- A key for the action that waits for one, or the end of writing. See typing() in mode.lua.
function O:key(key)
  if not self.catch then return U.key(self,key) end
  if key == "escape" then self.catch = nil return end
  local ok,said = Prefs.bind(self.catch,key)
  self.said = said
  if ok then self.catch = nil keep(self) end
end

-- A line with a title, its choices and what it means.
function O:line(title,list,now,x,y,set,note)
  self:text(title,x,y+2,pale)
  self:choice(list,now,x+290,y,set)
  if note then self:text(note,x+290,y+24,dim,self.right-x-310) end
end
local onOff = {{true,"Show"},{false,"Hide"}}
function O:display(_,x,y)
  self:line("Text size",Prefs.sizes,Prefs.data.text,x,y,function(v) Prefs.data.text = v self.host.resize() keep(self) end,
    "Changes all text in the game, including on the map.")
  y = y+58
  self:text("On the map",x,y,gold)
  y = y+26
  for _,s in ipairs(Prefs.shows) do
    self:line(s[2],onOff,Prefs.data.show[s[1]],x,y,function(v) Prefs.data.show[s[1]] = v keep(self) end)
    y = y+27
  end
  y = y+10
  self:line("Chances for locks, traps and searching",Prefs.chances,Prefs.data.chance,x,y,function(v) Prefs.data.chance = v keep(self) end,
    "How the chance of success is shown. The chance to hit in a fight is always a number.")
  y = y+50
  self:text("Dying people, strong enemy attacks that are about to land and the area you are aiming at are always shown.",x,y+10,dim,self.right-x-20)
end

function O:alerts(_,x,y)
  self:text("Slow down or pause automatically",x,y,gold)
  y = y+28
  for _,a in ipairs(Prefs.alerts) do
    self:line(a[2],Prefs.reactions,Prefs.data.alert[a[1]],x,y,function(v) Prefs.data.alert[a[1]] = v keep(self) end)
    y = y+30
  end
  self:text("Back to normal speed only does something when the game is sped up. The same alert will not repeat within ten seconds.",x,y+2,dim)
  y = y+50
  self:text("Saving",x,y,gold)
  self:line("Save automatically",Prefs.intervals,Prefs.data.autosave,x,y+28,function(v) Prefs.data.autosave = v keep(self) end,
    "Paused time does not count, and the game never saves in the middle of a fight. It also saves whenever you travel.")
end

-- Every tour once more. Those of windows that need somebody or something say where to find them.
function O:tours(_,x,y)
  local tours = Prefs.data.tours
  self:line("Offer tours in new windows",{{true,"Yes"},{false,"No"}},tours.offer,x,y,function(v) tours.offer = v keep(self) end,
    "You can also start a tour at any time with the Tour button above a window.")
  y = y+58
  local half = math.ceil(#Tour.order/2)
  for i,id in ipairs(Tour.order) do
    local def = Tour.tours[id]
    local cx,cy = x+math.floor((i-1)/half)*450,y+(i-1)%half*29
    local open = not def.where.hint
    self:button(def.title,cx,cy,open and function() self.host.tour(id) end or nil,false,"tour " .. id)
    self:text(U.cut(open and (Tour.seen(id) and "" or "new") or def.where.hint,430-218),cx+218,cy+2,open and gold or dim)
  end
  self:text("The main menu has its own tours. Click TOUR there to start one.",x,self.bottom-60,dim)
  self:button("Offer all tours again",x,self.bottom-34,function() tours.seen,tours.offer = {},true keep(self) end)
end

O.write = function(self,text) local w = self.host.world() if text:find("%S") then w.name = text end end
function O:world(world,x,y)
  self:text("Name",x,y+2,dim)
  self:field("Name",world.name,"",x+120,y,300)
  self:text("Seed",x+450,y+2,dim) self:text(string.format("%.0f",world.seed),x+500,y+2)
  y = y+36
  local name = Rules.name(world.rules)
  local list = {}
  for i,p in ipairs(Rules.presets) do list[i] = {p[1],p[2]} end
  if Prefs.data.rules then list[#list+1] = {"mine","My rules"} end
  local function set(rules) world.rules = Rules.copy(rules) self.host.renew() end
  self:text("Rules",x,y+2,dim)
  if Prefs.data.rules and Rules.same(Prefs.data.rules,world.rules) and name == "custom" then name = "mine" end
  local after = self:choice(list,name,x+120,y,function(id)
    if id == "mine" then return set(Prefs.data.rules) end
    for _,p in ipairs(Rules.presets) do if p[1] == id then set(p[3]) end end
  end)
  if name == "custom" then self:button("Save as my rules",after+12,y,function() Prefs.data.rules = Rules.copy(world.rules) keep(self) end) end
  y = y+40
  for _,def in ipairs(Rules.list) do
    self:line(def.title .. (world.rules[def.id] ~= Rules.usual[def.id] and "  *" or ""),def.values,world.rules[def.id],x,y,
      function(v) world.rules[def.id] = v self.host.renew() end,def.text)
    y = y+56
  end
  self:text("* Changed from the default. The last two rules only affect new people who appear from now on.",x,self.bottom-60,dim)
end
return O
