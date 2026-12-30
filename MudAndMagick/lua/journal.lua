-- What the company has written: its tasks, the bestiary, the log of this session, and everybody who was lost. Read only.
local D = require("includes/mud_and_magick/content")
local W = require("includes/mud_and_magick/world")
local J = require("includes/mud_and_magick/deeds")
local T = require("includes/mud_and_magick/town")
local U = require("includes/mud_and_magick/window")
local Y = require("includes/mud_and_magick/lore")
local R = require("includes/mud_and_magick/record")
local H = require("includes/mud_and_magick/hollow")
local K = require("includes/mud_and_magick/nature")
local O = U.class(240,58,1040,610)

--- host: world(), current(), log(), map().
function O:show(page,role)
  self.open,self.page,self.scroll = true,page or self.page or "Tasks",0
  self.role = role or self.role
end
function O:wheel(dy) self.scroll = math.max(0,(self.scroll or 0)-dy*3) end

local function day(clock) return "day " .. math.floor(clock/1440)+1 end
local pages = {{"Tasks","Tasks"},{"Bestiary","Bestiary"},{"Log","Log"},{"Memorial","Memorial"}}
function O:paint(world)
  self:text("Journal of party " .. world.company,self.left+16,self.top+12,U.gold)
  local x = self:choice(pages,self.page,self.left+230,self.top+9,function(page) self.page,self.scroll = page,0 end)
  self:button("Map",x,self.top+9,function() self.host.map() end)
  self:text(W.time(world),self.right-216,self.top+12,U.pale,200,"right")
  self[self.page:lower()](self,world)
end

-- Colours of the log. Every line also says in words what it is.
local tones = {note=U.pale,attack={0.95,0.8,0.68},spell={0.72,0.8,1},hurt={1,0.62,0.45},heal={0.6,0.9,0.6}}
O.tones = tones
function O:log(world)
  local x,y = self.left+16,self.top+44
  self:choice({{false,"Short"},{true,"Detailed"}},self.detailed or false,x,y,function(v) self.detailed,self.scroll = v,0 end)
  self:text("The newest entries come first. The log is cleared when you leave this world.",x+190,y+2,U.dim)
  local list = R.rows(self.host.log(),world,self.detailed,400,W.pace)
  if #list == 0 then return self:text("Nothing has happened yet",x,y+34,U.dim) end
  self.scroll = math.min(self.scroll,math.max(0,#list-8))
  y = y+30
  for i=self.scroll+1,#list do
    local e = list[i]
    local n = math.ceil(daFont:getWidth(e.text)*1.04/(self.right-x-110))
    local deep = self.detailed and e.detail and math.ceil(daFont:getWidth(e.detail)*1.04/(self.right-x-110)) or 0
    if y+(n+deep)*16 > self.bottom-24 then self:text("Scroll for older entries",x,self.bottom-20,U.dim) break end
    local minutes = math.floor(e.at)
    self:text(string.format("%02d:%02d",math.floor(minutes/60)%24,minutes%60),x,y,U.dim)
    self:text(e.text,x+50,y,tones[e.kind] or tones.note,self.right-x-100)
    if deep > 0 then self:text(e.detail,x+62,y+n*16,U.dim,self.right-x-110) end
    y = y+(n+deep)*16+3
  end
end

function O:bestiary(world)
  local x,y = self.left+16,self.top+44
  local list = Y.met(world)
  if #list == 0 then
    return self:text("You have not seen any enemies yet. Every type of enemy you see gets a page here, and you learn more about it when you fight it. If your whole party dies, the next one can get these pages back from the body of its leader.",x,y,U.dim,500)
  end
  if not self.role or not world.lore[self.role] then self.role = list[1].role end
  local lines,family = {},nil
  for _,row in ipairs(list) do
    if row.family ~= family then family = row.family lines[#lines+1] = {family=family} end
    lines[#lines+1] = row
  end
  local fit = math.floor((self.bottom-y-26)/23)
  self.scroll = math.min(self.scroll or 0,math.max(0,#lines-fit))
  for i=self.scroll+1,math.min(#lines,self.scroll+fit) do
    local row = lines[i]
    if not row.role then self:text(row.family,x,y+2,U.gold)
    else self:button(row.title,x+8,y,function() self.role = row.role end,row.role == self.role) end
    y = y+23
  end
  if #lines > fit then self:text("Scroll for more",x,self.bottom-22,U.dim) end
  x,y = self.left+260,self.top+44
  self:text(D.roles[self.role].title,x,y,U.gold)
  y = y+26
  for _,r in ipairs(Y.entry(world,self.role,function(id) return W.places[id].title end)) do
    self:text(r.title,x,y,U.dim)
    self:text(r.text,x+110,y,r.known and U.pale or U.dim,self.right-x-130)
    y = y+math.ceil(daFont:getWidth(r.text)*1.04/(self.right-x-130))*16+6
  end
  self:text("You learn more when you watch them fight, kill them and hit them with different types of damage.",x,self.bottom-30,U.dim)
end

-- Everybody who died in one of the companies, and what they did. It names the place, never where on the map it was.
local function rows(world)
  local list = {}
  for _,g in ipairs(Y.lost(world)) do
    list[#list+1] = {company=g}
    for _,id in ipairs(g.people) do list[#list+1] = {id=id} end
  end
  return list
end
local function plural(n,one,many) return n == 1 and "once" or n == 0 and "never" or n .. " " .. (many or "times") end
function O:memorial(world)
  local x,y,list = self.left+16,self.top+44,rows(world)
  if #list == 0 then return self:text("Nobody has died yet",x,y,U.dim) end
  local total,first = 0,nil
  for _,r in ipairs(list) do if r.id then total,first = total+1,first or r.id end end
  self:text(total == 1 and "1 person has died so far" or total .. " people have died so far",x,y,U.pale)
  y = y+26
  if not self.dead or not world.people[self.dead] then self.dead = first end
  local fit = math.floor((self.bottom-y-26)/23)
  self.scroll = math.min(self.scroll or 0,math.max(0,#list-fit))
  for i=self.scroll+1,math.min(#list,self.scroll+fit) do
    local r = list[i]
    if r.company then
      local f = r.company.falls[#r.company.falls]
      self:text(U.cut("Party " .. r.company.company .. (f and ", led by " .. f.leader .. ", died on " .. day(f.clock) or r.company.company == world.company and ", your party" or ""),370),x,y+2,U.gold)
    else
      local p = world.people[r.id]
      self:button(U.cut(p.name,150),x+10,y,function() self.dead = r.id end,r.id == self.dead)
      self:text(day(p.death.clock or world.clock),x+180,y+2,U.dim)
    end
    y = y+23
  end
  if #list > fit then self:text("Scroll for more",x,self.bottom-22,U.dim) end
  local p = self.dead and world.people[self.dead]
  if not p then return end
  x,y = self.left+420,self.top+44
  self:text(p.name,x,y,U.gold)
  y = y+20
  if p.race and p.age and D.backgrounds[p.background] then self:text(K.line(p),x,y,U.dim,self.right-x-16) y = y+20 end
  y = y+8
  local function row(title,text)
    self:text(title,x,y,U.dim)
    self:text(text,x+170,y,U.pale,self.right-x-186)
    y = y+math.max(1,math.ceil(daFont:getWidth(tostring(text))*1.04/(self.right-x-186)))*16+5
  end
  local at = p.death.location or p.location
  row("Killed by",p.death.cause)
  row("Where",W.places[at] and W.places[at].title or "unknown")
  row("When",p.death.clock and "day " .. math.floor(p.death.clock/1440)+1 .. string.format(", %02d:%02d",math.floor(p.death.clock/60)%24,p.death.clock%60) or "unknown")
  local levels,names = {},{}
  for _,c in ipairs(p.path or {}) do if not levels[c] then names[#names+1] = c end levels[c] = (levels[c] or 0)+1 end
  for i,c in ipairs(names) do names[i] = D.classes[c].title:lower() .. " " .. levels[c] end
  row("Level",#(p.path or {}) == 0 and "none" or #p.path .. ", " .. table.concat(names,", "))
  y = y+8
  self:text("What they did",x,y,U.gold)
  y = y+22
  local past = p.past
  if not past then return self:text("There is no record",x,y,U.dim) end
  if past.since and p.death.clock then
    local days = math.floor((p.death.clock-past.since)/1440)
    row("Time in the party",days < 1 and "less than a day" or days == 1 and "one day" or days .. " days")
  end
  row("Enemies killed",past.slain)
  if past.boss then row("Last boss killed",past.boss) end
  row("People treated",plural(past.treated))
  row("Times down",plural(past.falls))
  row("Deepest floor",past.deep and W.places[past.deep].title or "none")
end

function O:tasks(world)
  local x,y,wide = self.left+16,self.top+46,370
  self:text("Tasks",x,y,U.gold)
  y = y+22
  for _,id in ipairs(D.deedOrder) do
    local def,r = D.deeds[id],J.record(world,id)
    local who = D.folk[def.issuer]
    if r.state == "open" and not (world.market and world.market[def.issuer]) then who = nil end
    if r.state == "open" and who then
      self:text(who.name .. ", " .. who.title:lower(),x,y,U.pale)
      self:text("has a task for you. Talk to them at the frontier camp.",x,y+18,U.dim,wide)
      y = y+48
    elseif r.state ~= "open" then
      self:text(def.title,x,y,r.state == "done" and U.good or U.pale)
      self:text("for " .. (who and who.name or "the frontier camp"),x+230,y,U.dim)
      y = self:lines(J.status(world,id) .. (r.paid > 0 and " You were paid " .. T.money(r.paid) .. "." or ""),x,y+18,wide,r.state == "done" and U.dim or U.pale)
      if r.state == "taken" then y = self:lines(J.terms(world,id),x,y+2,wide,U.dim) end
      y = y+16
    end
  end
  x,y = self.left+420,self.top+46
  self:text("Blackroot Cavern",x,y,U.gold)
  y = y+22
  local king = J.king(world)
  for k=1,5 do
    local id = "mm:blackroot_" .. k
    local place = world.locations[id]
    local note = not place and "unknown" or world.active == id and "you are here" or world.known[id] and "partly explored" or "visited by an earlier party"
    if k == 5 and king and king.state == "dead" then note = "Grimjaw is dead" end
    self:text(k .. "  " .. (place and W.places[id].title:match(", (.+)") or "?"),x,y,place and U.pale or U.dim)
    self:text(note,x+190,y,U.dim)
    y = y+19
  end
  self:text(world.escaped and "Party " .. world.escaped.company .. " opened the back exit on " .. day(world.escaped.clock) or "Nobody has found a second exit yet",x,y+4,world.escaped and U.good or U.dim,360)
  y = y+44
  self:text("Hollowdeep",x,y,U.gold)
  local deepest,shafts = 0,world.lifts
  for _,list in ipairs({world.locations,world.folded}) do for id in pairs(list) do deepest = math.max(deepest,H.depth(id) or 0) end end
  self:text(deepest == 0 and "Nobody has been down there yet" or "Explored down to floor " .. deepest,x,y+20,U.dim,360)
  y = self:lines(#shafts == 0 and "The old shaft is locked. Kill the floor boss on floor " .. H.every .. " to open it" or #shafts == 1 and "The old shaft goes to floor " .. shafts[1] or "The old shaft goes to " .. #shafts .. " floors, the deepest is floor " .. shafts[#shafts],x,y+37,360,#shafts > 0 and U.good or U.dim)+9
  self:text("Earlier parties",x,y,U.gold)
  y = y+22
  if #world.fallen == 0 then return self:text("Yours is the first party",x,y,U.dim) end
  for i=#world.fallen,math.max(1,#world.fallen-3),-1 do
    local f = world.fallen[i]
    self:text(string.format("Party %d, led by %s, %s",f.company,f.leader,day(f.clock)),x,y,U.pale,360)
    self:text("Died in " .. W.places[f.place].title .. (#f.names > 0 and ". " .. table.concat(f.names,", ") or ""),x,y+17,U.dim,360)
    y = y+54
  end
end
return O
