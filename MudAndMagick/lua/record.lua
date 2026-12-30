-- The log of a session: what the party was told and what it saw happen. Pure rules, nothing here is saved.
-- Each entry is {at, text, detail, kind, by, id}. kind: note, attack, spell, hurt, heal. eyes(id) says whether the party
-- sees that person now. What nobody saw leaves no entry, and an unseen hand has no name.
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local R = {}
local most = 400

function R.new() return {} end
local function put(log,e)
  log[#log+1] = e
  if #log > most then table.remove(log,1) end
  return e
end
--- Something the player was told.
function R.say(log,world,text)
  local last = log[#log]
  if last and last.kind == "note" and last.text == text then last.at = world.clock return end
  put(log,{at=world.clock,kind="note",text=text})
end

local sides = {flank="from the side",rear="from behind"}
local function percent(n) return string.format("%.0f%%",n) end
local function rolled(chance,roll,what) return string.format("%s %s, rolled %.1f",percent(chance),what,roll) end

--- Take down an event of battle.lua. The words for the event come from here, except where the player is told anyway.
function R.add(log,world,e,eyes)
  local people = world.people
  local p,by = people[e.id],people[e.by]
  local seen,known = p and eyes(e.id),by and eyes(e.by)
  if not seen then log.blow = nil return end
  local name = p.name
  local hand = by and (known and by.name or "Someone unseen")
  local function new(kind,text,detail) return put(log,{at=world.clock,kind=kind,text=text,detail=detail,by=known and e.by or nil,id=e.id}) end
  if e.type == "wide" then   -- a shot that never came close
    log.blow = nil
    local b = new("attack",hand .. " misses " .. name,e.weapon .. ". " .. rolled(e.chance,e.roll,"chance to hit") .. ".")
    b.result,b.damage = "miss",0
  elseif e.type == "attack" then
    local parts = {e.weapon}
    if e.reaction then parts[2] = e.reaction == "riposte" and "right after a parry" or "free attack on someone leaving the fight" end
    if sides[e.side] then parts[#parts+1] = sides[e.side] end
    if e.surprise then parts[#parts+1] = "by surprise" end
    if e.stray then parts[#parts+1] = "missed its real target" end
    local detail = table.concat(parts,", ") .. ". " .. (e.chance and rolled(e.chance,e.roll,"chance to hit") .. "." or "This attack needs no roll to hit.")
    if e.guard then detail = detail .. " " .. rolled(e.guard,e.guardRoll,e.result == "parry" and "chance to parry" or "chance to block") .. "." end
    local text = e.result == "miss" and hand .. " misses " .. name or e.result == "block" and name .. " blocks " .. hand
      or e.result == "parry" and name .. " parries " .. hand or hand .. " hits " .. name .. (e.friendly and " by accident" or "")
    log.blow = new("attack",text,detail)
    log.blow.result,log.blow.damage = e.result,0
  elseif e.type == "damage" then
    local b = log.blow
    local sum = ""
    if e.raw then
      sum = string.format(" %.1f damage",e.raw)
      if (e.stopped or 0) >= 0.05 then sum = sum .. string.format(", %.1f stopped by armour",e.stopped) end
      if math.abs(e.resist or 0) >= 0.005 then sum = sum .. string.format(", %s %s damage",percent(math.abs(e.resist)*100),(e.resist > 0 and "less " or "more ") .. e.kind) end
      if sum:find(",",1,true) or e.fire then sum = sum .. string.format(". Total %.1f%s",e.amount,e.fire and string.format(", including %.1f fire",e.fire) or "") end
      sum = sum .. "."
    end
    local how = string.format(" for %.0f, %s",e.amount,e.region)
    if b and b.id == e.id and b.at == world.clock and b.damage == 0 then
      b.damage,b.crit = e.amount,e.crit
      b.text = b.result == "block" and b.text .. string.format(", takes %.0f damage",e.amount) or b.text .. (e.amount < 0.5 and ", no effect" or how) .. (e.crit and ", critical" or "")
      b.detail = b.detail .. sum
    else new("hurt",name .. " is hurt" .. how .. (e.source and ". " .. e.source or ""),sum ~= "" and sum:sub(2) or nil) end
  elseif e.type == "wound" then
    local what = P.describe(e,p)
    local b = log.blow
    if b and b.id == e.id and b.at == world.clock then b.text = b.text .. ", " .. what else new("hurt",name .. ": " .. what) end
  elseif e.type == "poisoned" then new("hurt",name .. " is " .. P.venomWords[e.dose],(e.worse and "The poison got worse. " or "Poison weakens people and drains health. ") .. "An antidote cures it, and so does a cleric who knows Cure poison.")
  elseif e.type == "healed" then
    new("heal",(e.by == e.id and name .. " recovers" or hand .. " heals " .. name .. " for") .. string.format(" %.0f",e.amount),
      (e.from and D.abilities[e.from].title .. ". " or "") .. (e.full and e.full-e.amount >= 0.05 and string.format("Could heal %.1f, but only %.1f was missing.",e.full,e.amount) or ""))
  elseif e.type == "effect" then
    local from = e.from and D.abilities[e.from]
    new("spell",name .. ": " .. D.effects[e.effect].title:lower(),(from and from.title .. (by and e.by ~= e.id and " by " .. hand or "") or "")
      .. (e.lasts and string.format(", %.0f seconds.",e.lasts) or from and ", until it is ended." or ""))
  elseif e.type == "ended" then new("spell",D.effects[e.effect].title .. " on " .. name .. " has ended")
  elseif e.type == "cast" then
    local to = e.target and e.target ~= e.id and people[e.target] and eyes(e.target) and people[e.target].name
    new("spell",name .. " uses " .. D.abilities[e.ability].title .. (to and " on " .. to or ""),p.side == "party" and (e.auto and "Used automatically." or "You ordered it.") or nil)
  elseif e.type == "interrupted" then
    new("spell",(hand and hand .. " interrupts " or "") .. name .. "'s " .. D.abilities[e.ability].title .. (hand and "" or " was interrupted"),e.chance and rolled(e.chance,e.roll,"chance to keep casting") .. "." or nil)
  elseif e.type == "shaken" then
    new("spell",name .. " loses concentration on " .. D.abilities[e.ability].title,e.chance and rolled(e.chance,e.roll,"chance to keep concentration") .. "." or nil)
  elseif e.type == "strained" then new("spell",name .. " is too tired to keep " .. D.abilities[e.ability].title .. " active")
  elseif e.type == "shaft" then new("note","The shaft between the frontier camp and floor " .. e.floor .. " is open","It opened because the floor boss is dead.")
  elseif e.type == "silenced" then new("spell",name .. " was stopped from calling for help")
  elseif e.type == "broken" then new("hurt",name .. "'s " .. e.title:lower() .. " breaks") end
end

-- Everything one person did to another within a few moments is one line.
local function merged(b)
  if b.n == 1 then return b.text end
  local parts = {}
  if b.hits > 0 then parts[1] = string.format("%d %s for %.0f",b.hits,b.hits == 1 and "hit" or "hits",b.damage) end
  if b.stopped > 0 then parts[#parts+1] = b.stopped .. " blocked or parried" end
  if b.missed > 0 then parts[#parts+1] = b.missed .. " missed" end
  return b.who .. ": " .. table.concat(parts,", ")
end
--- The log for display, newest first, at most so many rows of {at, text, detail, kind}. detailed: every entry by itself.
--- Otherwise the blows between the same two people within ten seconds are one row. pace: minutes for each second.
function R.rows(log,world,detailed,count,pace)
  local rows = {}
  if detailed then
    for i=#log,math.max(1,#log-count+1),-1 do rows[#rows+1] = log[i] end
    return rows
  end
  local open = {}
  for i=#log,1,-1 do
    local e = log[i]
    local pair = e.kind == "attack" and tostring(e.by) .. " " .. e.id
    local b = pair and open[pair]
    if not (b and b.at-e.at <= 10*pace) then
      if #rows >= count then break end
      b = {at=e.at,kind=e.kind,text=e.text,n=0,hits=0,stopped=0,missed=0,damage=0}
      if pair then
        open[pair] = b
        b.who = (e.by and world.people[e.by] and world.people[e.by].name or "Someone unseen") .. " on " .. (world.people[e.id] and world.people[e.id].name or "someone")
      end
      rows[#rows+1] = b
    end
    b.n = b.n+1
    if e.kind == "attack" then
      b.damage = b.damage+(e.damage or 0)
      if e.result == "hit" then b.hits = b.hits+1 elseif e.result == "miss" then b.missed = b.missed+1 else b.stopped = b.stopped+1 end
    end
  end
  for _,b in ipairs(rows) do b.text = b.n and b.n > 1 and merged(b) or b.text end
  return rows
end
return R
