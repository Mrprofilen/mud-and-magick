-- One adventurer: classes, experience, proficiencies and what they sustain. Beside it a page with abilities or the choice
-- at a new level, one with wounds and armour, one with every number of combat and one with their history.
-- The preview comes from the rules that will apply it.
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local Q = require("includes/mud_and_magick/growth")
local A = require("includes/mud_and_magick/magic")
local K = require("includes/mud_and_magick/nature")
local I = require("includes/mud_and_magick/gear")
local U = require("includes/mud_and_magick/window")
local H = U.class(330,58,1272,650)
local left,top,right,bottom = H.left,H.top,H.right,H.bottom
local split = 760
local gold,pale,dim,good,bad = U.gold,U.pale,U.dim,U.good,U.bad
local names = D.attributeNames
local means = {STR="You hit harder, carry more and are better at breaking down doors.",DEX="You hit more often, dodge and parry better, walk faster and are better with locks and traps.",
  CON="More health and stamina, faster stamina recovery, and more time to be saved when you are down.",INT="Stronger arcane spells and faster skill training. It also helps with locks, traps and crafting. Your maximum mana depends on Intelligence or Wisdom, whichever is higher.",
  WIS="Stronger divine spells, more concentration and faster first aid, and your spells are interrupted less often. Your maximum mana depends on Intelligence or Wisdom, whichever is higher.",CHA="Better prices at traders. If this person is the leader, everyone else hits more often. A leader with less than 10 Charisma makes them hit less often.",
  LCK="More critical hits, better loot and a better chance of extra items when crafting.",PER="You see further, are better with bows and notice more traps."}
-- What the numbers mean, by their label. Numbers without a line here explain themselves.
H.means = {Stamina="Attacking and blocking use stamina. Without it, attacks hit less often and deal less damage.",
  Mana="Mana does not come back on its own. Eight hours of sleep restore all of it. Mana potions and fountains with clear water also restore some.",
  ["Mana per spell"]="Being tired makes spells cost more mana. Holding a wand makes them cost less.",
  Concentration="Spells that stay active and summoned creatures use concentration until you end them. This is how much you can use at the same time.",
  ["Spell strength"]="How strong spells are. 100% is normal damage and healing.",["Time to cast"]="How long casting takes. 100% is normal. Medium and heavy armour and tiredness make it slower.",
  Damage="Average damage per hit, before armour. Critical hits deal 60% more.",
  ["Chance to hit"]="Your chance to hit before the enemy's evasion is subtracted. Attacking from the side adds 10%, from behind 20%. Point at an enemy on the map to see your real chance.",
  Penetration="How much of the target's protection each hit ignores.",Block="Chance to block a melee attack or an arrow with your shield. It does not work from behind.",
  Parry="Chance to parry a melee attack from the front with your weapon.",Evasion="This is subtracted from the enemy's chance to hit you.",
  ["Walking pace"]="Armour, heavy loads, wounds and exhaustion slow people down.",
  ["Load, kg"]="If you carry more than 65% of your maximum, you walk slower and recover stamina more slowly."}
local pages = {"Abilities","Condition","Numbers","History"}

--- host: world(), current(), choose(id), advance(id,choice), dismiss(id,ability), part(id), look(id), mouse().
function H:show(page) self.open,self.page,self.wish,self.preview,self.sure = true,page or "Abilities",nil,nil,nil end

-- ------------------------------------------------------------ the right side: injuries and protection
local parts = {{"Head","head","head"},{"Torso","torso","torso"},{"Arms","left arm","arms"},{"Legs","left leg","legs"}}
local function trouble(w)   -- the same numbers as in P.stats
  local half = w.splint and 0.5 or 1
  if w.kind == "bleeding" then return string.format("Loses health for another %.0f seconds unless someone treats it.",w.left or 0) end
  if w.kind == "concussion" then return "Accuracy -15, evasion -10. Heals over time, twice as fast while asleep." end
  local part = P.part[w.region]
  return (part == "legs" and string.format("Walks %.0f%% slower, evasion -%.0f.",40*half,8*half)
    or part == "arms" and string.format("Accuracy -%.0f, melee attacks and shots %.0f%% weaker.",10*half,25*half) or string.format("Stamina recovers %.0f%% more slowly.",50*half))
    .. (w.splint and " Heals over time." or " It needs a splint to heal.")
end
function H:condition(world,id,p,x,y)
  local s = P.stats(world,id)
  local wide = right-x-14
  self:text("Health",x,y,dim) self:text(string.format("%.0f of %d",math.ceil(p.health),s.maxHealth),x+80,y,p.health < s.maxHealth*0.4 and bad or pale)
  self:tip(x,y,190,18,"Outside of fights, health slowly recovers up to half, unless this person is bleeding, poisoned or starving. To get more back, use sleep, potions or healing spells.")
  self:text("Stamina",x+200,y,dim) self:text(string.format("%.0f of %d",p.stamina,s.maxStamina),x+290,y)
  self:tip(x+200,y,190,18,H.means.Stamina)
  y = y+20
  local share = s.kit.load/I.capacity(p)*100
  self:text("Load",x,y,dim) self:text(string.format("%.1f kg, %.0f%%",s.kit.load,share),x+80,y,s.band[3] < 1 and bad or pale)
  self:text(s.band[2] .. (s.band[3] < 1 and string.format(", %.0f%% slower",(1-s.band[3])*100) or ""),x+200,y,s.band[3] < 1 and bad or dim)
  self:tip(x,y,wide,18,H.means["Load, kg"])
  y = y+20
  local weary,hungry = P.fatigue(p),P.hunger(world,p)
  self:text("Sleep",x,y,dim) self:text(P.sleepiness(p),x+80,y,weary > 0 and bad or pale)
  self:tip(x,y,wide,18,"Most people get tired after 16 hours awake and exhausted after 24. Both lower accuracy, stamina recovery and concentration, and spells take longer and cost more mana. Exhausted people also walk slower. Eight hours of sleep is usually enough.")
  y = y+20
  self:text("Food",x,y,dim) self:text(hungry > 0 and P.hungerWords[hungry] or "not hungry",x+80,y,hungry > 0 and bad or pale)
  self:tip(x,y,wide,18,"Everyone automatically eats one ration a day. Hungry people recover stamina more slowly. After a full day without food, they also deal less damage.")
  y = y+30
  self:text("Wounds",x,y,gold)
  y = y+20
  if #p.wounds == 0 and not p.poison then self:text("None",x,y,dim) y = y+20 end
  if p.poison then
    local n = p.poison.dose
    self:text((P.venomWords[n]:gsub("^%l",string.upper)),x,y,bad)
    self:text(string.format("Accuracy -%d, stamina recovers %d%% more slowly, walks %d%% slower and loses health for another %.0f seconds. %sAn antidote cures it.",4*n,15*n,5*n,p.poison.left,n < P.venomMost(p) and "It can get worse. " or ""),x+10,y+16,pale,wide-10)
    y = y+52
  end
  for i,w in ipairs(p.wounds) do
    if i > 6 then self:text("and " .. #p.wounds-6 .. " more",x,y,dim) y = y+20 break end
    self:text((P.describe(w,p) .. (w.kind == "bleeding" and ", " .. w.region or "")):gsub("^%l",string.upper),x,y,bad)
    self:text(trouble(w),x+10,y+16,pale,wide-10)
    y = y+36
  end
  y = y+10
  self:text("Protection",x,y,gold) self:text("Armour",x+85,y,dim,55,"right")
  for i,kind in ipairs({"Slash","Pierce","Blunt"}) do self:text(kind,x+140+(i-1)*70,y,dim,60,"right") end
  self:tip(x,y,wide,18,"Armour is subtracted from the damage of each hit. The attacker's penetration ignores some of it. The percentages then reduce the damage that is left.")
  y = y+20
  for _,row in ipairs(parts) do
    self:text(row[1],x,y,dim)
    local worn = {}
    for _,piece in ipairs(s.kit.armour) do if piece.def.cover and piece.def.cover[row[3]] then worn[#worn+1] = piece.def.title end end
    for i,kind in ipairs({"slash","pierce","blunt"}) do
      local flat,resist = P.protection(s,row[2],kind)
      if i == 1 then self:text(string.format("%.1f",flat),x+85,y,flat > 0 and pale or dim,55,"right") end
      self:text(string.format("%.0f%%",resist*100),x+140+(i-1)*70,y,resist > 0 and pale or dim,60,"right")
    end
    self:tip(x,y,wide,18,#worn > 0 and "Covered by " .. table.concat(worn,", "):lower() .. "." or "Nothing covers this part.")
    y = y+18
  end
end

-- ------------------------------------------------------------ every number that combat uses, with both weapon sets
function H:numbers(world,id,p,x,y)
  local now = love.timer.getTime()
  if not self.seen or self.seen.id ~= id or now-self.seen.at > 0.3 then
    self.seen = {id=id,at=now,(P.summary(world,id,1)),(P.summary(world,id,2))}
  end
  local one,two,more = self.seen[1],{},{}
  for _,r in ipairs(self.seen[2]) do two[r.label] = r end
  self:text("Set 1",x+210,y,p.set == 1 and gold or dim,80,"right") self:text("Set 2",x+310,y,p.set == 2 and gold or dim,80,"right")
  y = y+20
  local known = {}
  local function line(label,a,b)
    if y > bottom-26 then return end
    self:text(label,x,y,dim)
    self:text(a and string.format(a.style,a.value) or "none",x+210,y,p.set == 1 and pale or dim,80,"right")
    self:text(b and string.format(b.style,b.value) or "none",x+310,y,p.set == 2 and pale or dim,80,"right")
    self:tip(x,y,right-x-14,16,H.means[label])
    y = y+16
  end
  for _,r in ipairs(one) do known[r.label] = true line(r.label,r,two[r.label]) end
  for _,r in ipairs(self.seen[2]) do if not known[r.label] then line(r.label,nil,r) end end
end

-- ------------------------------------------------------------ what they have lived through here
function H:history(world,id,p,x,y)
  local past = p.past
  if not past then return self:text("No history yet",x,y,dim) end
  local function row(title,text,note) self:text(title,x,y,dim) self:text(text,x+190,y) self:tip(x,y,right-x-14,18,note) y = y+21 end
  local function day(clock) return "day " .. math.floor(clock/1440)+1 end
  row("In the party since",past.since and day(past.since) or "unknown")
  row("Enemies killed",past.slain,"A kill counts for the person who landed the last hit. Kills by a summoned creature count for its caster.")
  if past.boss then row("Last boss killed",past.boss) end
  row("People treated",past.treated)
  row("Times down",past.falls == 0 and "never" or past.falls == 1 and "once" or past.falls .. " times")
  row("Deepest floor",past.deep and W.places[past.deep].title or "none yet")
  y = y+12
  self:text("Levels",x,y,gold)
  y = y+21
  if #p.path == 0 then self:text("None yet",x,y,dim) end
  local when = {}
  for _,l in ipairs(past.levels) do when[l.level] = l.at end
  for i=math.max(1,#p.path-16),#p.path do
    self:text("Level " .. i,x,y,dim) self:text(D.classes[p.path[i]].title,x+80,y) self:text(when[i] and day(when[i]) or "",x+190,y,dim)
    y = y+18
  end
end

function H:paint(world,id,p)
  local g,font = love.graphics,daFont
  if self.who ~= id then self.who,self.wish,self.preview,self.sure = id,nil,nil,nil end
  local function text(...) return self:text(...) end
  local function button(...) return self:button(...) end
  -- Text on as many lines as it takes. Returns where the next thing goes.
  local function lines(s,x,y,colour,wide) return self:lines(s,x,y,wide,colour) end
  g.line(split-12,top+8,split-12,bottom-8)

  -- ---------------------------------------------------------- who they are
  local x,y = left+12,top+8
  self:people(W.party(world,true),id,x,y,split-x-20,function(member) self.host.choose(member) end)
  x,y = left+14,top+36
  text(p.name .. ", " .. K.line(p),x,y)
  if world.leader == id then text("Leader",x+270,y,dim,130,"right") end
  y = y+18
  text(string.format("Level %d   %s",Q.total(p),Q.title(p)),x,y,gold)
  local base,next = Q.needed(Q.total(p)),Q.needed(Q.total(p)+1)
  text(string.format("Experience %.0f of %d",p.xp,next),x,y+20)
  g.setColor(0.2,0.2,0.2) g.rectangle("fill",x+170,y+26,220,5)
  g.setColor(gold) g.rectangle("fill",x+170,y+26,220*math.max(0,math.min(1,(p.xp-base)/(next-base))),5)
  y = y+48
  for i,name in ipairs(D.attributes) do
    local ax,ay = x+(i-1)%2*200,y+math.floor((i-1)/2)*18
    text(names[name],ax,ay,dim) text(p.attributes[name],ax+110,ay,pale,30,"right")
    self:tip(ax,ay,150,18,names[name] .. ". " .. means[name] .. " 10 is average.")
  end
  y = y+78
  text("Magical aptitude",x,y,dim) text(D.aptitudes[p.aptitude],x+126,y)
  y = y+18
  local used,most = A.focus(world,id)
  text("Mana",x,y,dim) text(string.format("%.0f of %d",p.mana,P.maxMana(p)),x+126,y)
  self:tip(x,y,190,18,H.means.Mana)
  text("Concentration",x+200,y,dim) text(used .. " of " .. most,x+310,y)
  self:tip(x+200,y,190,18,H.means.Concentration)
  y = y+24
  for _,row in ipairs(K.about(p)) do y = self:entry(row.title,row.text,x,y,390,pale)+1 end
  y = y+7
  text("Skills",x,y,gold)
  y = y+18
  local n = 0
  for _,s in ipairs(D.skills) do
    local value = Q.skill(p,s[1])
    if value >= 0.5 then
      local ax,ay = x+n%2*200,y+math.floor(n/2)*17
      text(s[2],ax,ay,dim) text(string.format("%.0f %s",value,Q.rank(value)),ax+math.max(96,font:getWidth(s[2])+6),ay)
      n = n+1
    end
  end
  y = y+math.ceil(n/2)*17+8
  local sustained = A.sustained(world,id)
  text("Active spells",x,y,gold)
  y = y+18
  if #sustained == 0 then text("None",x,y,dim) y = y+17 end
  for _,row in ipairs(sustained) do
    local s,wide = string.format("%s on %s, uses %d",row.title,row.on,row.focus),font:getWidth("End")+16   -- the button says one word, the line says which
    local room = split-24-wide-10-x
    text(U.cut(s,room),x,y)
    self:tip(x,y,room,18,font:getWidth(s) > room and s or nil)
    button("End",split-24-wide,y-2,function() self.host.dismiss(id,row.ability) end,nil,"End " .. row.title)
    y = y+22
  end
  y = y+8
  if y+36 <= bottom-32 then   -- with everything else full there is still the button below, which tells more
    text("Effects on " .. p.name,x,y,gold)
    local parts = {}
    for i,e in ipairs(p.effects) do parts[i] = D.effects[e.id].title .. (e.left and string.format(" %.0f s",e.left) or "") end
    text(#parts > 0 and U.cut(table.concat(parts,", "),390) or "None",x,y+18,#parts > 0 and pale or dim)
  end
  button("Bonuses and penalties",x+240,bottom-30,function() self.host.look(id) end)
  if world.market and world.active == "mm:town" and #W.party(world,true) > 1 then   -- sending someone away takes two clicks
    self:tip(x,bottom-30,230,20,p.name .. " keeps their items, but their money stays with the party. They wait at the frontier camp, where you can hire them again.")
    button(self.sure and "Yes, send " .. p.name .. " away" or "Send " .. p.name .. " away",x,bottom-30,function()
      if self.sure then self.sure = nil self.host.part(id) else self.sure = true end
    end,self.sure)
  end

  -- ---------------------------------------------------------- abilities, or the choice at a new level
  local offer = p.offer
  x = split
  for _,page in ipairs(pages) do
    x = button(page == "Abilities" and offer and (offer.owed and "Training" or "Level " .. offer.level) or page,x,top+8,function() self.page = page end,self.page == page)
  end
  x,y = split,top+38
  if self.page == "Condition" then return self:condition(world,id,p,x,y) end
  if self.page == "Numbers" then return self:numbers(world,id,p,x,y) end
  if self.page == "History" then return self:history(world,id,p,x,y) end
  if not offer then
    local callings = {}
    for i,c in ipairs(p.callings) do callings[i] = D.classes[c].title end
    text("Available classes: " .. (#callings > 0 and table.concat(callings,", ") or "none"),x,y,gold)
    y = y+26
    local any,count,needs = false,0,0
    for a in pairs(p.known) do count,needs = count+1,needs+22+16*#U.split(D.abilities[a].text,right-x-24) end
    local brief = y+needs > bottom-36   -- many abilities show their names only, and the text under the pointer
    local step = math.max(20,math.min(38,math.floor((bottom-40-y)/math.max(1,count))))
    for _,a in ipairs(D.abilityOrder) do
      if p.known[a] and y < bottom-40 then
        any = true
        if not brief then step = 22+16*#U.split(D.abilities[a].text,right-x-24) end
        text(Q.ability(p,a).title .. (D.abilities[a].passive and "  (passive)" or ""),x,y)
        local more = Q.rankOf(p,a) > 1 and "Each extra rank: " .. D.abilities[a].more .. "." or nil
        self:tip(x,y,right-x-20,step-4,brief and D.abilities[a].text .. (more and " " .. more or "") or more)
        if not brief then lines(D.abilities[a].text,x+10,y+16,dim,right-x-24) end
        y = y+step
      end
    end
    if not any then text(p.name .. " needs experience from fights and discoveries to reach level 1",x,y,dim) end
    return
  end
  text(offer.owed and p.name .. " missed an ability at an earlier level. Choose it now" or p.name .. " can take level " .. offer.level,x,y,gold)
  self.wish = self.wish or {}
  local choice = self.wish
  local function set(key,value) return function() choice[key] = value self.preview = nil end end
  y = y+24
  local bx = x
  for _,c in ipairs(D.classOrder) do
    if offer.classes[c] then
      bx = button(D.classes[c].title .. " " .. Q.levels(p,c)+(offer.owed and 0 or 1),bx,y,function() choice.class,choice.pick,self.preview = c,nil,nil end,choice.class == c)
    end
  end
  y = y+28
  if not choice.class then return text("Choose a class for this level. You can pick a different one next time.",x,y,dim) end
  local def = D.classes[choice.class]
  y = lines(def.text,x,y,dim,right-x-14)+4
  for _,a in ipairs(not offer.owed and def.grants[Q.levels(p,choice.class)+1] or {}) do
    y = lines("Learns " .. D.abilities[a].title .. ". " .. D.abilities[a].text,x,y,pale,right-x-14)+2
  end
  local choices = offer.classes[choice.class]
  if #choices > 0 then
    y = y+4
    text("Choose one",x,y,gold)
    y = y+20
    for _,a in ipairs(choices) do
      local rank = p.known[a] and Q.rankOf(p,a)+1
      local what = rank and "Upgrade: " .. D.abilities[a].more .. "." or D.abilities[a].text
      button(D.ability(a,rank or 1).title,x,y,set("pick",a),choice.pick == a)
      y = math.max(y+24,lines(what,x+136,y+2,choice.pick == a and pale or dim,right-x-146)+4)
    end
  end
  if not offer.owed and offer.level%4 == 0 then
    text("Improve one attribute",x,y+2,gold)
    y = y+22
    bx = x
    for _,name in ipairs(D.attributes) do
      if bx+font:getWidth(names[name])+16 > right-12 then bx,y = x,y+24 end
      bx = button(names[name],bx,y,set("attribute",name),choice.attribute == name,name)
    end
    y = y+26
  end
  if not self.preview then
    local rows,learned = P.foresee(world,id,choice)
    self.preview = {rows=rows,note=learned}
  end
  y = y+6
  if not self.preview.rows then text(self.preview.note,x,y,dim)
  else
    text("Changes",x,y,gold)
    y = y+18
    for _,r in ipairs(self.preview.rows) do
      if r.better ~= 0 and y < bottom-52 then
        text(r.label,x,y)
        text((r.before and string.format(r.style,r.before) or "none") .. "  to  " .. (r.after and string.format(r.style,r.after) or "none"),x+170,y,r.better > 0 and good or bad)
        y = y+17
      end
    end
    button(offer.owed and "Learn it" or "Take level " .. offer.level,x,bottom-30,function()
      if self.host.advance(id,choice) then self.wish,self.preview = nil,nil end
    end)
  end
end
return H
