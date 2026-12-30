-- Where people come from: races, backgrounds, traits, names and looks. Definitions only, part of content.lua.
-- Saves refer to these IDs, so never rename or reuse one. All numbers are provisional.
--
-- Races and traits share these words, and nature.lua adds them up.
-- Added: health, evasion, aim, bonus (damage), steady (keeps a spell going), fingers (locks and traps), lead (counts as
-- Charisma when leading), bargain (share of a price). Multiplied: sight (how far they see in the dark), load (what they
-- carry), weary (how fast they tire), regen (stamina), pool (mana), pace, learn (experience), train (proficiency),
-- both (trouble with two weapons), fee (what they ask), harness (how much armour slows them).
local O = {}

-- ages: grown up, in their prime, seasoned, and the oldest who still go out. gift: added to magical aptitude.
-- lift: added to the weakest attribute. broad: three classes are always open. firm: hard to stagger.
-- deep: notices more underground. veins: how fast they mine. common: how many of ten.
O.races = {
  ["mm:human"] = {title="Human",common=4,ages={17,25,46,66},attributes={CHA=1},lift=2,learn=1.1,train=1.15,broad=true,
    text="Humans learn faster, can always choose from three classes and get 2 more points in their lowest attribute."},
  ["mm:elf"] = {title="Elf",common=3,ages={80,160,420,640},attributes={PER=2,DEX=1,INT=1,STR=-1,CON=-2},gift=1,sight=1.25,weary=0.8,pool=1.15,load=0.95,
    text="Elves see well in the dark, get tired more slowly and are gifted at magic, but they have less health and strength."},
  ["mm:dwarf"] = {title="Dwarf",common=3,ages={35,60,150,230},attributes={CON=3,STR=1,DEX=-1,CHA=-1},sight=1.5,load=1.15,steady=12,firm=true,harness=0.5,venom=0.5,deep=4,veins=1.25,pace=0.96,
    text="Dwarves see well in the dark, carry more, mine faster and are hard to stagger. Poison affects them half as often and half as long. Armour hinders them only half as much, but they walk a little slower."},
}
O.raceOrder = {"mm:human","mm:elf","mm:dwarf"}
O.ages = {"young","in their prime","seasoned"}
-- What the years add. skill: on top of what the background taught.
O.stages = {{attributes={DEX=1,WIS=-1},skill=0},{attributes={},skill=0},{attributes={WIS=1,INT=1,CON=-1},skill=5}}

-- like: stands for people who are given one of the plain kits. skills: what the work has taught. trained: used to
-- fighting. leans: classes that come more easily. home: races in which it is more common.
O.backgrounds = {
  ["mm:farmer"]     = {title="Farmer",like="spear",kit={"mm:spear","mm:leather","mm:cloak",["mm:bandage"]=2,["mm:ration"]=1},attribute="CON",skills={gathering=12},leans={},home="mm:human"},
  ["mm:hunter"]     = {title="Hunter",like="archer",kit={"mm:bow","mm:dagger","mm:leather","mm:hood",["mm:arrow"]=20,["mm:bandage"]=2},attribute="PER",skills={gathering=10,traps=8,stealth=8},leans={["mm:ranger"]=4},home="mm:elf"},
  ["mm:soldier"]    = {title="Soldier",like="guard",kit={"mm:sword","mm:round_shield","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="STR",skills={medium=10},trained=true,leans={["mm:fighter"]=4},home="mm:human"},
  ["mm:blacksmith"] = {title="Blacksmith",like="crusher",kit={"mm:mace","mm:leather",["mm:bandage"]=2},attribute="STR",skills={crafting=18},leans={["mm:fighter"]=2},home="mm:dwarf",coins=10},
  ["mm:scholar"]    = {title="Scholar",like="staff",kit={"mm:staff","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="INT",skills={crafting=5,locks=6,traps=6},leans={["mm:mage"]=5},home="mm:elf",coins=12},
  ["mm:noble"]      = {title="Noble",like="guard",kit={"mm:sword","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="CHA",skills={trade=8},leans={},home="mm:human",coins=40},
  ["mm:thief"]      = {title="Thief",kit={"mm:dagger","mm:leather","mm:hood",off="mm:dagger",["mm:picks"]=3,["mm:bandage"]=1},attribute="DEX",skills={locks=15,traps=12,stealth=12},leans={["mm:ranger"]=2}},
  ["mm:acolyte"]    = {title="Acolyte",like="staff",kit={"mm:staff","mm:leather","mm:cloak",["mm:bandage"]=4},attribute="WIS",skills={medicine=12},leans={["mm:cleric"]=5}},
  ["mm:miner"]      = {title="Miner",like="crusher",kit={"mm:mace","mm:leather","mm:pick",["mm:bandage"]=2},attribute="CON",skills={gathering=14,traps=8},leans={["mm:fighter"]=1},home="mm:dwarf"},
  ["mm:merchant"]   = {title="Merchant",like="crusher",kit={"mm:mace","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="CHA",skills={trade=15},leans={},home="mm:human",coins=25},
  ["mm:herbalist"]  = {title="Herbalist",like="staff",kit={"mm:staff","mm:leather","mm:cloak",["mm:herb"]=2,["mm:bandage"]=3},attribute="WIS",skills={gathering=14,medicine=10},leans={["mm:cleric"]=2,["mm:mage"]=1},home="mm:elf"},
  ["mm:mercenary"]  = {title="Mercenary",like="crusher",kit={"mm:mace","mm:round_shield","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="CON",skills={medium=10,trade=5},trained=true,leans={["mm:fighter"]=3}},
  ["mm:peasant"]    = {title="Peasant",like="spear",kit={"mm:spear","mm:leather",["mm:bandage"]=2,["mm:ration"]=1},attribute="LCK",skills={gathering=8,crafting=6},leans={},home="mm:human"},
  ["mm:exile"]      = {title="Exile",like="guard",kit={"mm:sword","mm:leather","mm:hood",["mm:bandage"]=2},attribute="PER",skills={gathering=6,traps=6,stealth=5},leans={["mm:ranger"]=1},home="mm:elf"},
  ["mm:apprentice"] = {title="Apprentice",like="staff",kit={"mm:staff","mm:leather","mm:cloak",["mm:bandage"]=2},attribute="INT",skills={crafting=10},leans={["mm:mage"]=3}},
}
O.backgroundOrder = {"mm:acolyte","mm:apprentice","mm:blacksmith","mm:exile","mm:farmer","mm:herbalist","mm:hunter","mm:merchant",
  "mm:mercenary","mm:miner","mm:noble","mm:peasant","mm:scholar","mm:soldier","mm:thief"}

-- not_: what nobody has at the same time.
O.traits = {
  ["mm:eagle_eyed"]    = {title="Eagle-eyed",sight=1.15,aim=5,text="Sees further in the dark and has 5% more chance to hit with bows."},
  ["mm:quick_learner"] = {title="Quick learner",learn=1.1,train=1.2,text="Gains experience and skill faster."},
  ["mm:tough"]         = {title="Tough",health=8,not_={"mm:frail","mm:sickly"},text="8 more health."},
  ["mm:frail"]         = {title="Frail",health=-6,not_={"mm:tough"},text="6 less health."},
  ["mm:sickly"]        = {title="Sickly",regen=0.9,weary=1.2,not_={"mm:tough","mm:night_owl"},text="Needs sleep sooner and recovers stamina more slowly."},
  ["mm:strong_back"]   = {title="Strong back",load=1.2,text="Can carry 20% more."},
  ["mm:night_owl"]     = {title="Night owl",weary=0.8,not_={"mm:sickly"},text="Can stay awake longer before getting tired."},
  ["mm:nimble"]        = {title="Nimble",evasion=4,not_={"mm:clumsy","mm:reckless"},text="Harder to hit."},
  ["mm:clumsy"]        = {title="Clumsy",evasion=-3,fingers=-10,not_={"mm:nimble","mm:steady_hands"},text="Easier to hit and bad with locks and traps."},
  ["mm:steady_hands"]  = {title="Steady hands",fingers=10,not_={"mm:clumsy"},text="Good with locks and traps."},
  ["mm:lucky"]         = {title="Lucky",attributes={LCK=3},text="3 more Luck."},
  ["mm:leader"]        = {title="Natural leader",lead=4,text="As the leader, helps the others hit more often."},
  ["mm:greedy"]        = {title="Greedy",fee=1.25,bargain=0.03,text="Costs more to hire, but gets better prices."},
  ["mm:reckless"]      = {title="Reckless",bonus=1.5,evasion=-5,not_={"mm:nimble"},text="Hits harder, but is easier to hit."},
  ["mm:stubborn"]      = {title="Stubborn",steady=12,text="Less likely to be interrupted while casting."},
  ["mm:ambidextrous"]  = {title="Ambidextrous",both=0.5,text="Has only half the penalty for fighting with two weapons."},
}
O.traitOrder = {"mm:ambidextrous","mm:clumsy","mm:eagle_eyed","mm:frail","mm:greedy","mm:leader","mm:lucky","mm:night_owl","mm:nimble",
  "mm:quick_learner","mm:reckless","mm:sickly","mm:steady_hands","mm:strong_back","mm:stubborn","mm:tough"}

O.given = {
  ["mm:human"] = {
    woman={"Agnes","Anika","Beatrice","Cecily","Edith","Greta","Hilda","Joan","Mabel","Matilda","Rosamund","Sibyl","Winifred","Zahra"},
    man={"Aldous","Bertram","Conrad","Edmund","Godwin","Hugh","Jasper","Lambert","Osric","Piers","Roland","Tobias","Walter","Yusuf"}},
  ["mm:elf"] = {
    woman={"Aster","Brisa","Dara","Edda","Elowen","Isolde","Lark","Maren","Neris","Runa","Sorrel","Tamsin","Wren"},
    man={"Alder","Bran","Corin","Fenn","Garrick","Hale","Joss","Kestrel","Nyle","Orin","Perrin","Rowan","Vale"}},
  ["mm:dwarf"] = {
    woman={"Astrid","Bryna","Dagny","Frida","Gudrun","Helka","Ingrith","Katla","Signy","Thora","Ulla","Ylva"},
    man={"Baldrik","Brokk","Durgan","Eitri","Floki","Gorm","Hadrak","Ketil","Orik","Snorri","Thrain","Ulfgar"}},
}

-- Bodies made of Wardrobe's painted layers: hair, its colour, skin and tunic. Elves are Wardrobe's own looks. The mode
-- adds the others while it runs.
local skin = {fair="f6cfa6",tan="d9a374",brown="a8714a",dark="74492f",pale="e6dcd8"}
local hair = {gold="f0cf6e",silver="e4e8ee",black="3c3438",auburn="b0562c",brown="7a5232",grey="9a9892"}
local cloth = {green="6f8f52",blue="5b7da6",rust="a8603e",grey="8d8f8c",plum="80577f",sand="c0a878",ochre="b88a3e",teal="4f8a86"}
O.bodies,O.looks = {},{["mm:elf"]={woman={},man={}},["mm:human"]={woman={},man={}},["mm:dwarf"]={woman={},man={}}}
local function body(race,sex,style,colour,tone,tunic,beard)
  local list = O.looks[race][sex]
  local id = "mm_" .. race:sub(4) .. "_" .. sex .. string.format("%02d",#list+1)
  O.bodies[id] = {race=race,sex=sex,hair="hair_" .. style,colour=hair[colour],skin=skin[tone],cloth=cloth[tunic],beard=beard}
  list[#list+1] = id
end
local human,dwarf = "mm:human","mm:dwarf"
body(human,"woman","long","brown","fair","blue")     body(human,"man","short","brown","fair","rust")
body(human,"woman","ponytail","black","brown","teal") body(human,"man","short","black","dark","ochre")
body(human,"woman","braid","gold","fair","rust")     body(human,"man","wild","gold","fair","green")
body(human,"woman","twin","black","dark","ochre")    body(human,"man","topknot","black","tan","grey")
body(human,"woman","short","auburn","fair","green")  body(human,"man","short","grey","fair","plum")
body(human,"woman","long","grey","tan","grey")       body(human,"man","wild","auburn","pale","blue",true)
body(human,"woman","ponytail","gold","pale","plum")  body(human,"man","long","brown","tan","sand")
body(human,"woman","wild","brown","brown","sand")    body(human,"man","mohawk","black","brown","teal")
body(dwarf,"woman","twin","auburn","fair","ochre")   body(dwarf,"man","short","auburn","fair","rust",true)
body(dwarf,"woman","braid","gold","fair","teal")     body(dwarf,"man","wild","black","tan","grey",true)
body(dwarf,"woman","braid","black","brown","plum")   body(dwarf,"man","mohawk","auburn","fair","blue",true)
body(dwarf,"woman","twin","brown","tan","green")     body(dwarf,"man","braid","grey","fair","ochre",true)
body(dwarf,"woman","topknot","silver","fair","rust") body(dwarf,"man","short","gold","fair","green",true)
                                                     body(dwarf,"man","topknot","brown","brown","sand",true)
for i=1,24 do   -- any of them can be either
  local id = string.format("elf%02d",i)
  for _,sex in ipairs({"woman","man"}) do table.insert(O.looks["mm:elf"][sex],id) end
end
return O
