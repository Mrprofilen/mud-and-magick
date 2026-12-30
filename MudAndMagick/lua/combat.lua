-- One resolution path for every weapon and every victim, intended or not.
-- Order of events: attack, damage, wounds, falling or death, and last the equipment that broke.
-- Pure Lua. The live side decides when a blow lands and whom it touches.
local P = require("includes/mud_and_magick/people")
local I = require("includes/mud_and_magick/gear")
local Q = require("includes/mud_and_magick/growth")
local D = require("includes/mud_and_magick/content")
local C = {}
local max,min = math.max,math.min
C.guard = 15   -- how much more often somebody blocks or parries who backs away with care, provisional

--- Weapon set for this distance, and its main weapon. Archers draw a blade when pressed and need more room
--- to go back to the bow. pin is the player's own choice. It holds while that set can be used at all.
function C.choose(kit,distance,current,pin)
  local ranged,melee,empty
  for _,set in ipairs(current == 2 and {2,1} or {1,2}) do   -- of two alike, stay with the one in hand
    local def = kit.sets[set].mainDef
    if not def then empty = empty or set
    elseif def.range then
      if (kit.count[def.ammo] or 0) > 0 then ranged = ranged or set end
    else melee = melee or set end
  end
  local set
  if pin and (pin == ranged or pin == melee or kit.sets[pin].mainDef and not kit.sets[pin].mainDef.range) then set = pin
  elseif not ranged then set = melee or empty or current
  else
    local near = current == ranged and 40 or current and 95 or 65
    set = distance >= near and ranged or melee or empty or ranged
  end
  local def = I.arms(kit,set)
  return set,def
end

--- Where a blow comes from, seen by the victim. A host rotation r faces (-sin r, cos r).
function C.side(facing,x,y,fromx,fromy)
  local dx,dy = fromx-x,fromy-y
  local length = math.sqrt(dx*dx+dy*dy)
  if length < 1e-6 then return "front" end
  local dot = (-math.sin(facing)*dx+math.cos(facing)*dy)/length
  return dot >= 0.5 and "front" or dot >= -0.5 and "flank" or "rear"
end

--- Pay for an attack. Exhaustion weakens it but never forbids it.
function C.commit(world,id,weapon)
  local p = world.people[id]
  local weak = p.stamina < weapon.cost
  p.stamina = max(0,p.stamina-weapon.cost)
  return weak
end

--- Percent chance to be on target. how: weapon, side, distance, moving, weak, accuracy (added).
function C.accuracy(world,by,id,how)
  local victim = world.people[id]
  if victim.state == "down" then return 95 end
  local a,v = P.stats(world,by),P.stats(world,id)
  local n = P.handling(world.people[by],a,how.weapon)-v.evasion+(how.accuracy or 0)
  if how.side == "flank" then n = n+10 elseif how.side == "rear" then n = n+20 end
  if how.weapon.range then n = n-max(0,(how.distance or 0)-180)*0.07-(how.moving and 8 or 0) end
  if how.weapon.min and (how.distance or 99) < how.weapon.min then n = n-20 end
  if how.weak then n = n-10 end
  if how.pair then n = n-P.clumsy(world.people[by],how.pair,how.hand) end
  return max(5,min(95,n))
end

--- Protection after penetration, then resistance.
function C.reduce(raw,flat,pen,resist) return max(0,raw-max(0,flat-pen))*(1-resist) end

--- The same for a blow that also burns. fire: the part of raw that is fire. Armour stops the whole blow, and each
--- part then meets its own resistance. Returns the damage and how much of it is fire.
function C.mixed(raw,fire,flat,pen,resist,fireproof)
  local through = max(0,raw-max(0,flat-pen))
  local share = raw > 0 and fire/raw or 0
  local burnt = through*share*(1-fireproof)
  return through*(1-share)*(1-resist)+burnt,burnt
end

local function location(world)
  local n = P.dice(world,1000)
  if n <= 100 then return "head" elseif n <= 500 then return "torso" end
  return P.regions[3+math.floor((n-501)/125)]
end

--- Resolve one blow or spell against whoever it reached. how.sure: accuracy was settled when it was loosed, with
--- how.chance and how.roll if there was anything to roll.
--- how.guarded: whoever is struck backs away behind their guard. how.reaction: "riposte" or "opportunity", a blow out of turn.
--- how.open: it fills an area, so nobody can block it. how.force: multiplies damage. how.pen: adds penetration.
function C.resolve(world,by,id,how,events)
  local victim,weapon = world.people[id],how.weapon
  local a,v = P.stats(world,by),P.stats(world,id)
  local attack = {type="attack",id=id,by=by,weapon=weapon.title,ranged=weapon.range ~= nil,hand=how.hand,
    side=how.side,chance=how.chance,roll=how.roll,stray=how.stray or nil,friendly=world.people[by].side == victim.side or nil,reaction=how.reaction,result="hit"}
  events[#events+1] = attack
  -- Things wear where they are used. What breaks is reported after the blow itself.
  local broken = {}
  local function finish()
    for _,e in ipairs(broken) do events[#events+1] = e end
    return attack
  end
  -- Only a standing enemy teaches anything.
  local earnest = not attack.friendly and victim.state == "up"
  local on = how.sure
  if not on then
    attack.chance = C.accuracy(world,by,id,how)
    on,attack.roll = P.test(world,attack.chance)
  end
  if not on then
    attack.result = "miss"
    if earnest then Q.practice(world,by,weapon.family,0.2) end
    return attack
  end
  if how.surprise then attack.surprise = true end
  local crit = P.chance(world,weapon.crit+a.crit+(how.side == "rear" and 10 or 0))
  local raw,fire = weapon.low+P.dice(world,weapon.high-weapon.low+1)-1,0
  if weapon.spell then raw = raw*(how.power or 1)*(crit and 1.6 or 1)
  else
    raw = raw*(weapon.finesse and a.deft or a.strong)*(how.weak and 0.6 or 1)*(crit and 1.6 or 1)*I.quality(world,how.item and world.items[how.item])
    local burn = weapon.family ~= "shield" and a.burn or 0   -- it is the weapon that is on fire
    raw,fire = raw*(how.force or 1)*(weapon.range and a.draw or a.force)+a.bonus+burn,burn
  end
  raw,fire = raw*v.exposed,fire*v.exposed
  if earnest then Q.practice(world,by,weapon.family,0.6) end
  I.strain(world,how.item,weapon.range and 0.15 or 0.2+raw*0.01,broken)
  -- Only someone standing and aware can defend. A shield covers the front and sides, a blade the front.
  local tired,more = victim.stamina < 4,how.guarded and C.guard or 0
  local function guards(chance)   -- noted only when it helped
    local ok,roll = P.test(world,chance)
    if ok then attack.guard,attack.guardRoll = max(0,min(100,chance)),roll end
    return ok
  end
  if victim.state == "up" and not tired and how.side ~= "rear" and not how.open then
    if v.kit.shield and v.kit.block > 0 and not how.unready and guards(v.kit.block+v.parry+more) then
      victim.stamina = max(0,victim.stamina-3-raw*0.4)
      attack.result = "block"
      if earnest then Q.practice(world,id,"shield",0.8) Q.credit(world,id,raw*0.4) end
      I.strain(world,v.kit.shieldItem,0.5+raw*0.06,broken)
      if weapon.range then return finish() end
      raw,fire = raw*0.3,fire*0.3
    elseif not weapon.range and how.side == "front" and how.guard and how.guard.parry > 0
        and guards(how.guard.parry+v.parry+more) then
      victim.stamina = max(0,victim.stamina-4)
      attack.result = "parry"
      if earnest then Q.practice(world,id,how.guard.family,0.4) Q.credit(world,id,raw*0.4) end
      I.strain(world,how.guardItem,0.4+raw*0.02,broken)
      return finish()
    end
  end
  local region = location(world)
  local flat,resist = P.protection(v,region,weapon.type)
  local _,fireproof = P.protection(v,region,"fire")
  local amount,burnt = C.mixed(raw,fire,flat,weapon.pen+(how.pen or 0)+(crit and 3 or 0),resist,fireproof)
  -- A shield block already credited this blow. Armour can also protect a front liner without a block.
  if earnest and attack.result == "hit" and raw > amount then Q.credit(world,id,(raw-amount)*0.4) end
  events[#events+1] = {type="damage",id=id,by=by,amount=amount,raw=raw,region=region,crit=crit or nil,fire=burnt > 0 and burnt or nil,
    kind=weapon.type,resist=resist,stopped=min(raw,max(0,flat-weapon.pen-(how.pen or 0)-(crit and 3 or 0)))}
  for _,piece in ipairs(v.kit.armour) do
    if earnest and piece.def.weighs then Q.practice(world,id,piece.def.weighs,0.4) end
    if piece.def.cover and piece.def.cover[P.part[region]] then I.strain(world,piece.item,0.4+raw*0.05,broken) end
  end
  if amount <= 0 then return finish() end
  if earnest then Q.credit(world,by,min(amount,victim.health)) end
  local share = amount/v.maxHealth
  local heavy = share >= 0.2 or amount >= victim.health or crit
  local cuts = weapon.type == "slash" or weapon.type == "pierce"
  if heavy and (cuts or weapon.type == "blunt") and not victim.owner and P.chance(world,30+share*100+(crit and 30 or 0)-(flat > 0 and 10 or 0)-(victim.attributes.CON-10)*2) then
    local severity = share >= 0.55 and 3 or (share >= 0.3 or crit) and 2 or 1
    local kind = cuts and "bleeding" or region == "head" and "concussion" or "fracture"
    P.wound(world,id,kind,region,severity,by,events)
  end
  local role = D.roles[world.people[by].role]
  if cuts and role and role.venom and P.venomous(victim) then P.envenom(world,id,role.venom,by,events) end
  P.harm(world,id,amount,weapon.title,by,events)
  return finish()
end
return C
