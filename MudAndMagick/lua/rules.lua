-- The rules that belong to one world. They are saved with it and never touch another one. What a player likes to see or
-- press is something else, see prefs.lua. No host objects or drawing.
local R = {}
-- people: only matters for those who are met for the first time from now on. Nobody who exists changes.
R.list = {
  {id="friendly",title="Friendly fire",values={{false,"Off"},{true,"Arrows only"},{"all","Everything"}},text="With Arrows only, arrows can hit friends who are in the way. With Everything, spells and sweeping attacks can too. Enemies follow the same rule."},
  {id="durability",title="Equipment wear",values={{"off","Off"},{"normal","Slow"},{"harsh","Fast"}},text="How fast weapons, shields and armour wear out. If this is off, damaged gear works like new."},
  {id="arrows",title="Arrows",values={{"counted","Counted"},{"endless","Unlimited"}},text="If this is unlimited, your party never runs out of ordinary arrows. Enemies still can."},
  {id="wandering",title="Wandering monsters",values={{true,"On"},{false,"Off"}},text="If this is on, monsters can come down the stairs and attack while you rest underground. The ones already there always can."},
  {id="quality",title="Average attributes",values={{"low","Low"},{"normal","Normal"},{"high","High"}},people=true,text="How good the attributes of new people are. Low lowers each one by 2, and High raises each one by 2."},
  {id="spread",title="Variety of people",values={{"narrow","Small"},{"normal","Normal"},{"wide","Large"}},people=true,text="How much new people differ from that average. With Large, you meet more very strong and very weak people."},
}
R.usual = {friendly=true,durability="normal",arrows="counted",wandering=true,quality="normal",spread="normal"}
R.presets = {
  {"default","Default",R.usual},
  {"gentle","Gentle",{friendly=false,durability="off",arrows="endless",wandering=false,quality="high",spread="normal"}},
  {"harsh","Harsh",{friendly="all",durability="harsh",arrows="counted",wandering=true,quality="low",spread="wide"}},
}
local allowed = {}
for _,def in ipairs(R.list) do
  allowed[def.id] = {}
  for _,v in ipairs(def.values) do allowed[def.id][v[1]] = v[2] end
end

--- Whether friends are safe from this. arrow: something shot from a bow. Everything else is a spell or a swing.
--- friendly: true means arrows only. It was the word for everything before 9.5.8, so old worlds need no change.
function R.spares(rules,arrow) return rules.friendly == false or not arrow and rules.friendly ~= "all" end

--- Whether every rule has one of its values, and there is nothing else.
function R.valid(rules)
  if type(rules) ~= "table" then return false end
  for id,list in pairs(allowed) do if rules[id] == nil or not list[rules[id]] then return false end end
  for id in pairs(rules) do if not allowed[id] then return false end end
  return true
end
--- A set of its own. Whatever is missing has its usual value.
function R.copy(rules)
  local t = {}
  for id,v in pairs(R.usual) do if rules and rules[id] ~= nil then t[id] = rules[id] else t[id] = v end end
  return t
end
function R.same(a,b)
  for id in pairs(R.usual) do if a[id] ~= b[id] then return false end end
  return true
end
--- What a set of rules is called. Worked out from the rules, so the name can never say anything else.
function R.name(rules)
  for _,p in ipairs(R.presets) do if R.same(rules,p[3]) then return p[1],p[2] end end
  return "custom","Custom"
end

-- Three dice average 10.5. The dice themselves are always the same, so these rules change nothing else that is rolled.
local wide = {narrow=0.5,normal=1,wide=1.5}
local more = {low=-2,normal=0,high=2}
function R.attribute(rolled,rules)
  if not rules then return rolled end
  local k,add = wide[rules.spread] or 1,more[rules.quality] or 0
  return math.max(3,math.min(20,math.floor(10.5+(rolled-10.5)*k+0.5)+add))
end

--- A number for what somebody wrote as a seed: the number itself, or one that always belongs to these words.
function R.seed(text)
  text = (text or ""):match("^%s*(.-)%s*$")
  if text == "" then return nil end
  local n = text:match("^%d+$") and tonumber(text)
  if n and n >= 1 and n <= 2^31-1 then return n end
  n = 7
  for i=1,#text do n = (n*31+text:byte(i))%(2^31-1) end
  return n+1 <= 2^31-1 and n+1 or 1
end
return R
