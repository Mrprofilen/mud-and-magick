-- A small window for one decision: a way down, a lock, a trap, a prisoner, a sealed crate, a fountain or a grave. What is possible and how
-- likely it is comes from delve.lua each time it is drawn. Whoever is chosen does the work. With nobody or several chosen
-- it is the best of those who are close enough. Somebody better who could come over is named with their chance.
local L = require("includes/mud_and_magick/delve")
local W = require("includes/mud_and_magick/world")
local Prefs = require("includes/mud_and_magick/prefs")
local U = require("includes/mud_and_magick/window")
local C = U.class(744,58,1264,240)   -- a corner, so that the thing itself stays in view

--- host: world(), current(), sole(), decide(kind,id,key,by), better(kind,id,key,by), send(by,kind,id,key).
--- by: who does it unless the player chooses one person.
function C:show(kind,id,by) self.open,self.kind,self.id,self.by,self.asked,self.first = true,kind,id,by,{},1 end
local most = 12   -- rows at once

function C:paint(world,by)
  by = self.host.sole() or self.by and world.people[self.by] and world.people[self.by].state == "up" and self.by or by
  local person = world.people[by]
  local thing = self.kind == "folk" and world.people[self.id] or self.kind == "item" and world.items[self.id]
    or world.locations[world.active].features[self.id]
  local view = thing and L.options(world,self.kind,self.id,by)
  local actor = self.host.battle().byId[by]
  if not view or not actor or self.kind ~= "stairs" and not L.within(world,self.kind,self.id,by) or (actor.d.x-thing.x)^2+(actor.d.y-thing.y)^2 > (self.kind == "trap" and L.toss or W.reach+40)^2 then return self:close() end
  self.actor = by
  local x,y,wide = self.left+16,self.top+12,self.right-self.left-32
  self:text(view.title,x,y,U.gold)
  if self.kind ~= "stairs" then self:text(person.name,self.right-216,y,U.dim,200,"right") end
  y = math.max(y+(self.kind == "stairs" and 48 or 64),self:lines(view.text,x,y+24,wide,U.pale)+8)
  for _,line in ipairs(view.lines or {}) do
    self:text(line.text,x,y,line.tone and U[line.tone] or U.pale,wide)
    y = y+math.ceil(daFont:getWidth(line.text)*1.04/wide)*16+2
  end
  if view.lines then y = y+8 end
  local rows = view.rows
  if #rows > most+1 then
    rows = {}
    for i=self.first,math.min(#view.rows-1,self.first+most-1) do rows[#rows+1] = view.rows[i] end
    rows[#rows+1] = view.rows[#view.rows]
    local nx = self:button("Deeper floors",x,y,self.first > 1 and function() self.first = math.max(1,self.first-most) end or nil)
    self:button("Upper floors",nx,y,self.first+most < #view.rows and function() self.first = self.first+most end or nil)
    y = y+28
  end
  for _,row in ipairs(rows) do
    local key = row.key
    self:button(row.label,x,y,row.ok and function() self.host.decide(self.kind,self.id,key,by) end or nil)
    self:text(row.detail,x+190,y+2,row.ok and U.pale or U.dim,self.right-x-200)
    y = y+28
    -- Helpers walk beside the caller. At throwing distance they cannot reach the trap there.
    if L.skilled[key] and (self.kind ~= "trap" or L.reachable(world,self.kind,self.id,by)) then
      local now,asked = love.timer.getTime(),self.asked[key]
      if not asked or asked.by ~= by or now-asked.at > 0.5 then
        local who,chance,far = self.host.better(self.kind,self.id,key,by)
        asked = {by=by,at=now,who=who,chance=chance,far=far}
        self.asked[key] = asked
      end
      if asked.who and world.people[asked.who] then
        local who = asked.who
        self:button("Let " .. world.people[who].name .. " " .. row.label:sub(1,1):lower() .. row.label:sub(2),x+20,y,function() self.host.send(who,self.kind,self.id,key) end)
        self:text(Prefs.odds(asked.chance,asked.far < W.arm and "is here" or string.format("%.0f steps away",asked.far/30),"more skilled"),x+260,y+2,U.good,self.right-x-270)
        y = y+28
      end
    end
  end
  self.bottom = y+10   -- for the frame of the next time
end
return C
