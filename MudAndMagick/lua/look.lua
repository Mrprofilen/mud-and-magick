-- A closer look at one person: a member of the company with everything that changes their numbers and where it comes
-- from, or an enemy with what can be seen from here and what the bestiary says. Nothing about anyone out of sight.
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local N = require("includes/mud_and_magick/mind")
local Q = require("includes/mud_and_magick/growth")
local K = require("includes/mud_and_magick/nature")
local Y = require("includes/mud_and_magick/lore")
local U = require("includes/mud_and_magick/window")
local L = U.class(862,58,1272,560)
local step,wide = 16,410-32

--- host: world(), battle(), scene(), current(), book(page,role).
function L:show(id) self.open,self.id,self.scroll,self.seen = true,id,0,nil end
function L:wheel(dy) self.scroll = math.max(0,self.scroll-dy*3) end

local function health(p)
  local share = p.health/P.maxHealth(p)
  return share >= 0.98 and "unhurt" or share >= 0.7 and "scratched" or share >= 0.4 and "wounded" or share >= 0.15 and "badly hurt" or "almost dead"
end
local function effects(world,p)
  local list = {}
  for i,e in ipairs(p.effects) do
    local by = world.people[e.by]
    list[i] = D.effects[e.id].title .. (by and by.side == "party" and " by " .. by.name .. (e.left and string.format(", %.0f seconds left",e.left) or "") or "")
  end
  return #list > 0 and table.concat(list,". ") or nil
end

--- Rows of text and tone about someone, for the window and for tests: "gold", "dim", "good", "bad" or nil.
function L.about(world,battle,id,by)
  local p,rows = world.people[id],{}
  local function row(text,tone) if text and text ~= "" then rows[#rows+1] = {text=text,tone=tone} end end
  local wounds = {}
  for i,w in ipairs(p.wounds) do wounds[i] = P.describe(w,p) end
  if p.poison then table.insert(wounds,1,P.venomWords[p.poison.dose]) end
  if p.state == "dead" then
    row("Died " .. Y.ago(world,math.floor(p.death.clock or world.clock)) .. ".","dim")
    row("Cause of death: " .. p.death.cause:lower() .. ".")
    if p.side == "party" and p.death.company then row("Was a member of your " .. (p.death.company == world.company and "current party." or "earlier party, number " .. p.death.company .. "."),"dim") end
    if p.notes then row("They were carrying notes. Search the body to take them.","good") end
    return rows
  end
  if p.side == "folk" then
    row(K.line(p),"dim")
    row(p.captive and "A prisoner." or p.trade and D.folk[p.trade].title .. "." or p.patient and "A member of your party, recovering here." or p.hire and "Can be hired." or "")
    return rows
  end
  local a = battle.byId[id]
  if p.side == "foe" then
    local role,known = D.roles[p.role],world.lore[p.role]
    row((role and role.title ~= p.name and role.title .. ", " or "") .. (p.state == "up" and N.word(a) or p.state),"dim")
    row(health(p):gsub("^%l",string.upper) .. (known and known.slain > 0 and string.format(". This type usually has about %.0f health.",known.health) or "."))
    row(#wounds > 0 and "Wounds: " .. table.concat(wounds,", ") .. "." or nil,"bad")
    row(effects(world,p),"gold")
    if a then
      row((p.species and "Attack: " or "Weapon: ") .. a.weapon.title:lower() .. (a.off and " and " .. a.off.title:lower() or "") .. (a.stats.kit.shield and " and a shield" or "") .. ".")
      local worn = {}
      for _,piece in ipairs(a.stats.kit.armour) do if piece.def.weighs or piece.def.slot == "head" then worn[#worn+1] = piece.def.title:lower() end end
      table.sort(worn)
      row(#worn > 0 and "Armour: " .. table.concat(worn,", ") .. "." or not p.species and "No armour." or nil)
      if a.phase == "cast" then row("About to use " .. D.abilities[a.casting.ability].title .. ".","bad") end
      if a.phase == "call" then row("Blowing a horn to call for help.","bad") end
      local mine = battle.byId[by]
      if mine and not mine.foe and mine.weapon then
        local n = battle:chance(mine,id)
        row(string.format("%s has about a %.0f%% chance to hit them with their %s.",mine.p.name,math.floor(n/5+0.5)*5,mine.weapon.title:lower()),"good")
      end
    end
    if known then
      for _,r in ipairs(Y.entry(world,p.role,function() return "" end)) do
        if r.known and (r.title == "Resists" or r.title == "Weak against" or r.title == "Uses" or r.title == "Habits") then row(r.title .. ": " .. r.text,"dim") end
      end
    end
    return rows
  end
  if p.owner then
    row("Summoned by " .. (world.people[p.owner] and world.people[p.owner].name or "magic") .. ".","dim")
    row(string.format("%.0f of %d health",p.health,P.maxHealth(p)))
    return rows
  end
  row(string.format("%s. Level %d %s",K.line(p),Q.total(p),Q.title(p)),"dim")
  row(string.format("%.0f of %d health, %.0f of %d stamina%s",p.health,P.maxHealth(p),p.stamina,P.maxStamina(p),P.maxMana(p) > 0 and string.format(", %.0f of %d mana",p.mana,P.maxMana(p)) or ""))
  row("Current bonuses and penalties","gold")
  for _,i in ipairs(P.influences(world,id)) do
    row(i.title .. (i.text ~= "" and ": " .. i.text or ""))
    local good,bad = {},{}
    for _,c in ipairs(i.changes) do
      local list = c.better > 0 and good or bad
      list[#list+1] = c.label .. " " .. (c.delta > 0 and "+" or "") .. string.format(c.style,c.delta)
    end
    row(#good > 0 and "   " .. table.concat(good,", ") or nil,"good")
    row(#bad > 0 and "   " .. table.concat(bad,", ") or nil,"bad")
  end
  return rows
end

function L:paint(world,by)
  local p = world.people[self.id]
  local a = p and self.host.battle().byId[self.id]
  local x,y = a and a.d.x or p and p.x,a and a.d.y or p and p.y
  if not p or p.location ~= world.active or p.side ~= "party" and not self.host.scene():shown(x,y) then return self:close() end
  self:text(p.name,self.left+16,self.top+12,U.gold)
  self:button("Close",self.right-68,self.top+9,function() self:close() end)
  if p.side == "foe" and world.lore[p.role] then self:button("Bestiary",self.right-154,self.top+9,function() self.host.book("Bestiary",p.role) end) end
  local now = love.timer.getTime()   -- taking everything away once is a lot of arithmetic for each frame
  if not self.seen or self.seen.id ~= self.id or self.seen.by ~= by or now-self.seen.at > 0.3 then
    self.seen = {id=self.id,by=by,at=now,rows=L.about(world,self.host.battle(),self.id,by)}
  end
  local lines,height = {},0
  for _,r in ipairs(self.seen.rows) do
    local n = math.max(1,math.ceil(daFont:getWidth(r.text)*1.06/wide))
    lines[#lines+1] = {r=r,n=n}
    height = height+n*step+3
  end
  local room = self.bottom-self.top-54
  if height <= room then self.scroll = 0 end
  local top = self.top+40
  y = top
  for i,line in ipairs(lines) do
    if i > self.scroll then
      if y+line.n*step > top+room then self:text("Scroll for more",self.left+16,self.bottom-18,U.dim) break end
      self:text(line.r.text,self.left+16,y,line.r.tone and U[line.r.tone] or U.pale,wide)
      y = y+line.n*step+3
    end
  end
  self.scroll = math.min(self.scroll,math.max(0,#lines-4))
end
return L
