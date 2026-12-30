-- The company as a list: the bar at the bottom of the screen, and the window with everybody in it (F3). The bar shows up to
-- eight people in full. A larger company gets a small place for each, so nobody is ever missing. Both take clicks for
-- choosing people, for sending others along with them and for an ability that is being aimed.
local W = require("includes/mud_and_magick/world")
local P = require("includes/mud_and_magick/people")
local D = require("includes/mud_and_magick/content")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local M = require("includes/mud_and_magick/craft")
local U = require("includes/mud_and_magick/window")
local Prefs = require("includes/mud_and_magick/prefs")
local R = U.class(330,58,1272,652)
local gold,pale,dim,good,bad = U.gold,U.pale,U.dim,U.good,U.bad
local listTop,step,rows = 110,19,25
local x0,room = 18,1000   -- the bar: where the first place begins, and how wide all of them are together

--- host: world(), battle(), current(), member(id,button) for a click on somebody, place(id,to), lead(id), look(id),
--- show(window) opens another one, mouse(), everybody().
function R:show() self.open,self.scroll,self.who = true,0,nil end
function R:wheel(dy) if not self.popup then self.scroll = math.max(0,(self.scroll or 0)-dy*3) end end

-- ------------------------------------------------------------ the bar
--- Where each person is in the bar: id, x, y, w, h. The second result tells whether these are the small places.
function R:spots(world)
  local party,list = W.party(world),{}
  if #party <= 8 and not self.short then
    local n = math.max(4,#party)
    local wide = math.floor(math.min(232,room/n))
    for i,id in ipairs(party) do list[i] = {id=id,x=x0+(i-1)*wide,y=660,w=wide,h=32} end
    return list,false
  end
  local columns = math.max(8,math.ceil(#party/2))
  local wide = math.floor(room/columns)
  for i,id in ipairs(party) do list[i] = {id=id,x=x0+(i-1)%columns*wide,y=661+math.floor((i-1)/columns)*16,w=wide-3,h=15} end
  return list,true
end
-- Where it says above somebody's place that a level is waiting. nil without one, and in the small places, which have a mark.
local function call(world,s)
  if world.people[s.id].offer then return s.x,641,math.min(s.w-8,daFont:getWidth(Prefs.label("c") .. "  Level up")+16),17 end
end
--- Whom a click on Level up is about.
function R:level(world,x,y)
  local spots,short = self:spots(world)
  for _,s in ipairs(short and {} or spots) do
    local left,top,w,h = call(world,s)
    if left and x >= left and x < left+w and y >= top and y < top+h then return s.id end
  end
end
--- Whom a point on the bar means. The second result: the button for the window.
function R:at(world,x,y)
  if x >= 1028 and x < 1110 and y >= 661 and y < 683 then return nil,true end
  for _,s in ipairs((self:spots(world))) do if x >= s.x and x < s.x+s.w and y >= s.y and y < s.y+s.h then return s.id end end
end

-- What somebody is doing or suffering from, the most urgent thing only.
local function note(world,actor,id)
  local p = world.people[id]
  if p.state == "down" then local on = P.bearer(world,id) return on and "carried by " .. world.people[on].name or p.stable and "stable" or "DYING" end
  if p.carries and world.people[p.carries] then return "carries " .. world.people[p.carries].name end
  if p.poison then return P.venomWords[p.poison.dose]:upper() end
  local ammo = actor and actor.weapon.ammo and not I.endless(world,id,actor.weapon.ammo) and P.kit(world,id).count[actor.weapon.ammo]
  local text = actor and actor.weapon.title .. (actor.off and " + " .. actor.off.title or "") .. (ammo and " " .. ammo or "") or ""
  local weary,hungry = P.fatigue(p),P.hunger(world,p)
  if p.job then return M.label(world,p.job) end
  if not actor then return text end
  if actor.orders.quiet then return "cease fire" elseif actor.falling then return "falling back" elseif actor.orders.hold then return text .. ", holding"
  elseif actor.orders.follow and world.people[actor.orders.follow] then return "follows " .. world.people[actor.orders.follow].name
  elseif hungry > 0 then return P.hungerWords[hungry]:upper() elseif weary > 0 then return P.wearyWords[weary]:upper() end
  return text
end

function R:bar(world)
  local g,battle = love.graphics,self.host.battle()
  local spots,short = self:spots(world)
  for i,s in ipairs(spots) do
    local id,x = s.id,s.x
    local p,actor = world.people[id],battle.byId[id]
    local chosen,struck,dying = actor and actor.d.selected,battle:attacked(id),p.state == "down" and not p.stable
    local full = P.maxHealth(p)
    if short then
      g.setColor(0.13,0.15,0.15) g.rectangle("fill",x,s.y,s.w,s.h,2)
      if dying then g.setColor(0.75,0.1,0.08) g.rectangle("fill",x,s.y,s.w,s.h,2)
      else g.setColor(0.45,0.17,0.14) g.rectangle("fill",x,s.y,s.w*math.max(0,math.min(1,p.health/full)),s.h,2) end
      if p.offer then g.setColor(gold) g.rectangle("fill",x+s.w-6,s.y+2,4,4) end
      if struck or chosen then
        g.setLineWidth(1.5)
        if struck then g.setColor(1,0.3,0.2) else g.setColor(gold) end
        g.rectangle("line",x,s.y,s.w,s.h,2)
      end
      g.setColor(chosen and gold or pale)
      g.print(U.cut(i .. " " .. (struck and not dying and "! " or "") .. (dying and "DYING " or p.state == "down" and "down " or "") .. p.name,s.w-6),x+4,s.y)
    else
      local width = s.w-22
      if struck then g.setColor(1,0.3,0.2) g.setLineWidth(1.5) g.rectangle("line",x-5,s.y+1,s.w-8,s.h,3) end
      local colour = dying and {1,0.4,0.3} or chosen and gold or {0.7,0.7,0.66}
      g.setColor(colour)
      local level = Q.total(p) > 0 and "  L" .. Q.total(p) or ""
      local start = string.format("%d  %s%s   %d/%d   %s",i,p.name,level,math.ceil(p.health),full,struck and not dying and "! " or "")
      local rest = note(world,actor,id)   -- whole words only
      while rest ~= "" and daFont:getWidth(start .. rest) > s.w-8 do rest = rest:match("^(.*%S)%s+%S+$") or "" end
      g.print(U.cut(start .. rest,s.w-8),x,662)
      local tx,ty,tw,th = call(world,s)
      if tx then
        g.setColor(gold) g.rectangle("fill",tx,ty,tw,th,3)
        g.setColor(0.08,0.08,0.06) g.print(U.cut(Prefs.label("c") .. "  Level up",tw-10),tx+8,ty+1)
      end
      g.setColor(0.2,0.2,0.2) g.rectangle("fill",x,680,width,3) g.rectangle("fill",x,685,width,2)
      g.setColor(0.75,0.25,0.2) g.rectangle("fill",x,680,width*p.health/full,3)
      g.setColor(0.45,0.65,0.35) g.rectangle("fill",x,685,width*p.stamina/P.maxStamina(p),2)
      local mana = P.maxMana(p)
      if mana > 0 then
        g.setColor(0.2,0.2,0.2) g.rectangle("fill",x,689,width,2)
        g.setColor(0.4,0.55,1) g.rectangle("fill",x,689,width*math.min(1,p.mana/mana),2)
      end
    end
  end
  if self.open then g.setColor(0.42,0.34,0.16) else g.setColor(0.17,0.21,0.21) end
  g.rectangle("fill",1028,662,82,20,3)
  g.setColor(self.open and gold or pale) g.print(Prefs.label("f3") .. "  Party",1036,664)
end

-- ------------------------------------------------------------ the window
-- Injuries, spells and needs in one line. Red for those who need help now.
local function state(world,battle,id)
  local p,list = world.people[id],{}
  if p.state == "down" then list[1] = p.stable and "down, stable" or string.format("DYING, %.0f s left",p.dying or 0)
  elseif battle:attacked(id) then list[1] = "under attack" end
  if p.job then list[#list+1] = M.label(world,p.job) end
  if p.offer then list[#list+1] = "can level up" end
  for _,w in ipairs(p.wounds) do list[#list+1] = P.describe(w,p) end
  local weary,hungry = P.fatigue(p),P.hunger(world,p)
  if hungry > 0 then list[#list+1] = P.hungerWords[hungry] end
  if weary > 0 then list[#list+1] = P.wearyWords[weary] end
  if p.poison then table.insert(list,1,P.venomWords[p.poison.dose]) end
  if p.carries and world.people[p.carries] then table.insert(list,1,"carries " .. world.people[p.carries].name) end
  for _,e in ipairs(p.effects) do list[#list+1] = D.effects[e.id].title:lower() end
  return #list > 0 and table.concat(list,", ") or "healthy",(p.state == "down" and not p.stable or P.bleeding(p) > 0 or p.health < P.maxHealth(p)*0.3) and bad or #list > 0 and pale or dim
end

function R:paint(world,id)
  local g,battle,party = love.graphics,self.host.battle(),W.party(world)
  local x,y = self.left+14,self.top+10
  if not self.who or not U.numbers(world)[self.who] then self.who = id end
  self:text(string.format("Your party, %d %s",#party,#party == 1 and "person" or "people"),x,y,gold)
  self:button("Close",self.right-70,y-2,function() self:close() end)
  local beds = {}
  for i,who in ipairs(W.patients(world)) do beds[i] = world.people[who].name end
  self:text(U.cut("Click to select, Shift+click to add. Right-click someone to follow them." .. (#beds > 0 and "   At the healer: " .. table.concat(beds,", ") or ""),self.right-self.left-460),x+180,y,dim)
  y = y+26
  for _,c in ipairs({{0,"Name"},{170,"Class"},{310,"Health"},{425,"Stamina"},{495,"Mana"},{555,"In hand"},{690,"Condition"}}) do self:text(c[2],x+c[1],y-4,dim) end
  self.scroll = math.max(0,math.min(self.scroll,#party-rows))
  for n=1,math.min(rows,#party) do
    local i = n+self.scroll
    local who = party[i]
    local p,actor = world.people[who],battle.byId[who]
    y = listTop+(n-1)*step
    if actor and actor.d.selected then g.setColor(0.3,0.26,0.14) g.rectangle("fill",x-6,y-1,self.right-self.left-16,step-1,2) end
    if who == self.who then g.setColor(gold) g.setLineWidth(1) g.rectangle("line",x-6,y-1,self.right-self.left-16,step-1,2) end
    self:text(U.cut(i .. "  " .. p.name .. (world.leader == who and ", leader" or ""),162),x,y+1,world.leader == who and gold or pale)
    self:text(U.cut(Q.title(p),134),x+170,y+1)
    local full = P.maxHealth(p)
    g.setColor(0.2,0.2,0.2) g.rectangle("fill",x+310,y+13,95,3)
    g.setColor(0.75,0.25,0.2) g.rectangle("fill",x+310,y+13,95*math.max(0,math.min(1,p.health/full)),3)
    self:text(string.format("%d of %d",math.ceil(p.health),full),x+310,y-2)
    self:text(string.format("%d of %d",p.stamina,P.maxStamina(p)),x+425,y+1)
    self:text(P.maxMana(p) > 0 and string.format("%d of %d",p.mana,P.maxMana(p)) or "",x+495,y+1)
    self:text(U.cut(actor and actor.weapon.title or "",128),x+555,y+1)
    local text,tone = state(world,battle,who)
    self:text(U.cut(text,230),x+690,y+1,tone)
    if daFont:getWidth(text) > 230 then self:tip(x+690,y,230,step,text) end
    self:area("row " .. who,x-6,y-1,self.right-self.left-16,step-1,function() self.who = who self.host.member(who,1) end)
  end
  if #party > rows then self:text(string.format("%d to %d, scroll for more",self.scroll+1,self.scroll+rows),self.right-250,self.top+10,dim) end
  -- What can be done with the one in the frame.
  local who = self.who
  local p,at = world.people[who],U.numbers(world)[who]
  x,y = self.left+14,self.bottom-52
  self:text(U.cut(p.name,100),x,y+2,gold)
  local bx = x+108
  bx = self:button("Up",bx,y,at > 1 and function() self.host.place(who,at-1) end or nil)
  bx = self:button("Down",bx,y,at < #party and function() self.host.place(who,at+1) end or nil)
  bx = self:button("Move to top",bx,y,at > 1 and function() self.host.place(who,1) end or nil)
  if world.leader ~= who then bx = self:button("Make leader",bx,y,p.state == "up" and not p.guest and function() self.host.lead(who) end or nil) end
  self:tip(x+108,y,bx-x-114,20,"This order sets the numbers on the party bar and the keys 1 to 9. If the leader dies, the first person in the list who can stand becomes the leader. A leader with high Charisma helps everyone else on the map hit more often, and one with low Charisma makes them hit less often.")
  if battle.byId[who] then
    bx = self:button("Character",bx+12,y,function() self.host.choose(who) self.host.show("sheet") end)
    bx = self:button("Inventory",bx,y,function() self.host.choose(who) self.host.show("panel") end)
  end
  self:button("Closer look",bx,y,function() self.host.look(who) end)
  y = self.bottom-27
  self:text("Party bar",x,y+2,dim)
  bx = self:button("Names only",x+108,y,function() self.short = not self.short or nil end,self.short or #party > 8)
  self:button("Select everyone",bx+12,y,function() self.host.everybody() end)
end
--- A right click on somebody in the list is the same as on the bar.
function R:press(x,y,button)
  if button ~= 2 then return U.press(self,x,y,button) end
  if self.popup then return end
  local world = self.host.world()
  for i,who in ipairs(W.party(world)) do
    local top = listTop+(i-1-(self.scroll or 0))*step
    if i > (self.scroll or 0) and i <= (self.scroll or 0)+rows and y >= top-1 and y < top+step-1 then return self.host.member(who,2) end
  end
end
return R
