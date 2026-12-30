-- Standing orders for everyone selected, and the formation of the whole company. What it shows is the record itself.
-- A value is marked only when all of them share it. The picture on the right shows who stands where, seen from above with
-- the front at the top. Dragging someone in it makes the player's own formation.
local D = require("includes/mud_and_magick/content")
local W = require("includes/mud_and_magick/world")
local Ranks = require("includes/mud_and_magick/ranks")
local U = require("includes/mud_and_magick/window")
local Prefs = require("includes/mud_and_magick/prefs")
local O = U.class(20,58,1074,556)
local gold,pale,dim = U.gold,U.pale,U.dim
local split = 764                                       -- the buttons end here and the picture begins
local frame = {x=784,y=92,w=276,h=300}
local tint = {{0.91,0.77,0.46},{0.55,0.85,0.5},{0.5,0.72,0.95}}   -- front, second, rear
O.spacings = {{0.8,"Close"},{1,"Normal"},{1.5,"Wide"},{2,"Very wide"}}

--- host: world(), battle(), current(), chosen(), hold(), quiet(), line(), formed(), reform(face), choose(id), say(text).
function O:show() self.open,self.group = true,nil end
function O:close() self.open,self.hits,self.grab,self.group = false,{},nil,nil end

-- One value that everybody shares, or nil.
local function shared(list,key,usual)
  local value
  for i,a in ipairs(list) do
    local v = a.orders[key]
    if v == nil then v = usual end
    if i == 1 then value = v elseif value ~= v then return nil end
  end
  return value
end

function O:row(title,y) self:text(title,self.left+14,y+2,dim) return self.left+132 end
-- Buttons that go on in the next line when they run out of room. Returns the y below them.
function O:wrap(list,now,x,y,set)
  local at = x
  for _,v in ipairs(list) do
    if at+daFont:getWidth(v[2])+16 > split-10 then at,y = x,y+24 end
    at = self:button(v[2],at,y,function() set(v[1]) end,now == v[1])
  end
  return y+28
end

--- Whom the formation is about: those who stand in it, else those selected together, else the whole company here.
function O:company()
  local host,list = self.host,{}
  local function own(all) local l = {} for _,a in ipairs(all) do if not a.p.owner and host.battle().byId[a.id] == a then l[#l+1] = a end end return l end
  list = own(host.formed())
  if #list > 0 then return list,true end
  list = own(host.chosen())
  if #list > 1 then self.group = list return list end
  list = own(self.group or {})   -- clicking on one of them must not change who is shown
  if #list > 1 then return list end
  local all = {}
  for _,a in ipairs(host.battle().actors) do if not a.foe then all[#all+1] = a end end
  return own(all)
end
-- One leader at most. Nobody else keeps the title.
function O:place(list,v)
  local world = self.host.world()
  if v == "lead" and #list > 1 then return self.host.say("Only one person can lead the formation. Select just one") end
  if v == "lead" then for _,p in pairs(world.people) do if p.orders and p.orders.rank == "lead" then p.orders.rank = nil end end end
  for _,a in ipairs(list) do a.orders.rank = v ~= "auto" and v or nil end
  self.host.reform()
end
function O:keep(list)
  local why = self.host.battle():keep(list)
  if why then return self.host.say(why) end
  local formed = #self.host.formed() > 0
  if formed then self.host.reform() end
  self.host.say("Custom formation saved" .. (formed and "" or ". Press " .. Prefs.label("l") .. " to form up"))
end

function O:paint(world)
  local list = {}
  for _,a in ipairs(self.host.chosen()) do if not a.p.owner then list[#list+1] = a end end
  if #list == 0 then list = {self.host.current()} end
  local names = {}
  for i,a in ipairs(list) do names[i] = a.p.name end
  local title = #names > 5 and #names .. " people" or table.concat(names,", ")
  local x,y = self.left+14,self.top+10
  self:text("Orders for " .. title,x,y,gold)
  self:button("Close",self.right-70,y-2,function() self:close() end)
  y = y+30
  local function set(key,usual) return function(v) for _,a in ipairs(list) do a.orders[key] = v ~= usual and v or nil a.scan = 0 end end end
  local stances = {}
  for i,id in ipairs(D.stanceOrder) do stances[i] = {id,D.stances[id].title} end
  local now = shared(list,"stance","balanced")
  y = self:wrap(stances,now,self:row("Behaviour",y),y,set("stance","balanced"))
  self:text(now and D.stances[now].text or "The selected people have different settings.",self.left+132,y-4,pale)
  y = y+22
  y = self:wrap(D.targets,shared(list,"target","near"),self:row("Attack first",y),y,set("target","near"))
  y = self:wrap({{0,"Never"},{0.25,"Below 25% health"},{0.5,"Below 50% health"}},shared(list,"retreat",0),self:row("Fall back",y),y,set("retreat",0))
  self:tip(self.left+14,y-28,split-self.left-14,24,"Badly hurt people leave the fight on their own. This does not work for anyone who is holding position.")
  -- One person to protect or to follow.
  local people = {}
  local only = #list == 1 and list[1].id
  for _,id in ipairs(W.party(world,true)) do if id ~= only then people[#people+1] = id end end
  local key = now == "protect" and "with" or "follow"
  local other,at = shared(list,key,0),self:row(key == "with" and "Protect" or "Follow",y)
  local function go(v)
    for _,a in ipairs(list) do
      if v == 0 then a.orders[key] = nil
      elseif v == a.id then self.host.say(a.p.name .. (key == "with" and " cannot protect themself" or " cannot follow themself"))
      elseif key == "with" then a.orders.with,a.orders.follow = v,nil
      else self.host.battle():accompany(a,v) end
      a.scan = 0
    end
  end
  at = self:button("Nobody",at,y,function() go(0) end,other == 0)
  self:people(people,other ~= 0 and other or nil,at,y,split-10-at,go)
  y = y+28
  y = self:wrap(Ranks.wishes,shared(list,"rank","auto"),self:row("Position",y),y,function(v) self:place(list,v) end)
  local at = self:row("On / off",y)
  at = self:button(Prefs.label("h") .. "  Hold position",at,y,self.host.hold,shared(list,"hold",false))
  at = self:button(Prefs.label("u") .. "  Cease fire",at,y,self.host.quiet,shared(list,"quiet",false))
  at = self:button(Prefs.label("l") .. "  In formation",at,y,self.host.line,shared(list,"line",false))
  at = self:button(Prefs.label(",") .. "  Sneak",at,y,self.host.sneak,shared(list,"sneak",false))
  self:button(Prefs.label(".") .. "  Lantern out",at,y,self.host.lantern,shared(list,"dark",false))
  y = y+36

  local group,formed = self:company()
  local formation = world.formation
  self:text("Party formation",x,y,gold)
  self:text(formed and #group .. " in formation" or "Nobody is in formation. Press " .. Prefs.label("l") .. " to form up.",self.left+220,y,formed and U.good or dim)
  y = y+26
  local spots = false
  for _,a in ipairs(group) do spots = spots or a.orders.spot ~= nil end
  y = self:wrap(Ranks.shapes,formation.shape,self:row("Shape",y),y,function(v)
    if v == "custom" and not spots then return self:keep(group) end   -- the first time there is nothing to go back to
    formation.shape = v
    self.host.reform()
  end)
  for _,s in ipairs(Ranks.shapes) do if s[1] == formation.shape then self:text(s[3],self.left+132,y-4,pale) end end
  y = y+22
  at = self:row("Custom",y)
  at = self:button("Save current positions",at,y,function() self:keep(group) end)
  if formation.shape == "custom" then self:button("Rotate 45 degrees",at,y,function() self:turn(group) end) end
  y = y+28
  local spacing = formation.spacing
  local known = false
  for _,s in ipairs(O.spacings) do known = known or s[1] == spacing end
  at = self:row("Spacing",y)
  local edge = self:choice(O.spacings,spacing,at,y,function(v) formation.spacing = v self.host.reform() end)
  self:text(known and "or hold Ctrl and drag with the right button" or string.format("now %.0f%%",spacing*100),edge+4,y+2,known and dim or gold)
  y = y+28
  local strict = {}
  for i,s in ipairs(D.strict) do strict[i] = {s[1],s[2]} end
  self:wrap(strict,formation.strict,self:row("In a fight",y),y,function(v) formation.strict = v end)
  self:picture(group)
end

--- Turn the front of the player's own formation by an eighth, without moving anybody.
function O:turn(group)
  local battle = self.host.battle()
  local face = battle:front(group) or group[1].d.rotation
  local at,own = {},{}
  for _,a in ipairs(group) do   -- the saved places, not where terrain or a fight has put them
    if a.orders.spot then
      local r,b = a.orders.spot[1],a.orders.spot[2]
      own[#own+1],at[a.id] = a,{-r*math.cos(face)+b*math.sin(face),-r*math.sin(face)-b*math.cos(face)}
    end
  end
  if #own == 0 then return end
  face = (face+math.pi/4+math.pi)%(2*math.pi)-math.pi
  battle:regard(own,at,face)
  self.host.reform(face)
end

-- ------------------------------------------------------------ the picture
function O:picture(group)
  local g,f = love.graphics,frame
  g.setColor(0.09,0.12,0.12) g.rectangle("fill",f.x,f.y,f.w,f.h,4)
  g.setColor(0.3,0.33,0.31) g.setLineWidth(1) g.rectangle("line",f.x,f.y,f.w,f.h,4)
  local cx = f.x+f.w/2
  g.setColor(gold) g.polygon("fill",cx-7,f.y+15,cx+7,f.y+15,cx,f.y+5)
  self:text("front",cx+12,f.y+3,dim)
  if #group == 0 then return end
  local grab = self.grab
  local view = grab and grab.view
  if not view then
    view = {slots=self.host.battle():sketch(group)}
    local left,right,top,bottom = 1e9,-1e9,1e9,-1e9
    for _,o in ipairs(view.slots) do
      left,right,top,bottom = math.min(left,o[2][1]),math.max(right,o[2][1]),math.min(top,o[2][2]),math.max(bottom,o[2][2])
    end
    view.scale = math.min(1.5,(f.w-70)/math.max(1,right-left),(f.h-90)/math.max(1,bottom-top))
    view.x,view.y = cx-(left+right)/2*view.scale,f.y+f.h/2+4-(top+bottom)/2*view.scale
    self.view = view
  end
  local party = {}
  for i,id in ipairs(W.party(self.host.world())) do party[id] = i end
  for _,o in ipairs(view.slots) do
    local p,x,y = o[1],view.x+o[2][1]*view.scale,view.y+o[2][2]*view.scale
    if grab and grab.id == p.id and grab.on then x,y = grab.x,grab.y end
    local c = tint[p.rank]
    g.setColor(c[1]*0.35,c[2]*0.35,c[3]*0.35) g.circle("fill",x,y,11)
    g.setColor(c) g.setLineWidth(p.a.d.selected and 3 or 1.5) g.circle("line",x,y,11)
    self:text(tostring(party[p.id] or "?"),x-11,y-7,p.a.d.selected and gold or pale,22,"center")
    if #view.slots <= 5 or p.a.d.selected then self:text(p.a.p.name,x-45,y+11,p.lead and gold or dim,90,"center") end
    self:area("place " .. p.a.p.name,x-12,y-12,24,24,function() self.grab = {id=p.id,view=view,x=x,y=y} end)
  end
  local y = f.y+f.h+8
  local at = f.x
  for i,word in ipairs({"front","second","rear"}) do
    g.setColor(tint[i]) g.circle("fill",at+5,y+8,4)
    self:text(word,at+13,y,dim)
    at = at+daFont:getWidth(word)+28
  end
  self:text("Drag someone to a new place, or onto someone else to swap them. Click someone to select them.",f.x,y+20,dim,f.w)
end
--- Once a frame while the button is down on someone in the picture. x, y: the pointer.
function O:drag(x,y)
  local grab,f = self.grab,frame
  if not self.open or not self.host.battle().byId[grab.id] then self.grab = nil return end
  if grab.from then grab.on = grab.on or math.abs(x-grab.from[1])+math.abs(y-grab.from[2]) > 6 else grab.from = {x,y} end
  if grab.on then
    grab.x = math.max(f.x+12,math.min(f.x+f.w-12,x))
    grab.y = math.max(f.y+12,math.min(f.y+f.h-12,y))
  end
  if love.mouse.isDown(1) then return end
  self.grab = nil
  if not grab.on then return self.host.choose(grab.id) end
  self:drop(grab)
end
-- Everybody keeps the place in the picture, except the one who was moved. Onto someone else means the two swap.
function O:drop(grab)
  local view,formation = grab.view,self.host.world().formation
  local r,b = (grab.x-view.x)/view.scale,(grab.y-view.y)/view.scale
  local mine,other
  for _,o in ipairs(view.slots) do
    if o[1].id == grab.id then mine = o
    elseif math.abs(o[2][1]-r)+math.abs(o[2][2]-b) < 24 then other = o end
  end
  if other then mine[2],other[2] = other[2],mine[2] else mine[2] = {r,b} end
  for _,p in pairs(self.host.world().people) do if p.orders then p.orders.spot = nil end end
  for _,o in ipairs(view.slots) do o[1].a.orders.spot = {o[2][1],o[2][2]} end
  formation.shape = "custom"
  self.host.reform()
end
return O
