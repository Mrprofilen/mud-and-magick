-- Definitions only. Saves refer to these IDs, so never rename or reuse one.
-- Distances are map pixels and times are simulated seconds. All numbers are provisional.
local D = {}
for name,list in pairs(require("includes/mud_and_magick/origins")) do D[name] = list end

-- type: slash, pierce or blunt. pen: protection ignored. min: closest comfortable distance.
-- hands: 2 leaves no room for anything else. light: easier as a second weapon. weight: kilograms.
-- windup: from commitment to contact or release. recover: before the next action.
local function weapon(title,art,t)
  t.title,t.slot,t.art,t.family = title,"weapon",art,t.family or art
  return t
end
local function armour(title,wear,slot,t)
  t.title,t.wear,t.slot = title,wear,slot
  return t
end
D.items = {
  ["mm:warden_signet"] = {title="Warden's signet",unique=true,weight=0,value=120,
    text="A valuable ring. You can sell it."},
  ["mm:staff"]  = weapon("Quarterstaff","staff",{weight=2,value=3,hands=2,type="blunt",low=5,high=9,reach=48,windup=0.35,recover=0.75,cost=6,pen=1,accuracy=6,crit=4,parry=14,gain={spell=0.15}}),
  ["mm:sword"]  = weapon("Arming sword","one_hand",{family="sword",weight=1.5,value=20,type="slash",low=7,high=12,reach=42,windup=0.30,recover=0.80,cost=7,pen=2,accuracy=5,crit=6,parry=12}),
  ["mm:spear"]  = weapon("Spear","spear",{weight=2,value=8,hands=2,type="pierce",low=7,high=11,reach=66,min=26,windup=0.40,recover=0.90,cost=8,pen=4,accuracy=4,crit=6,parry=8}),
  ["mm:mace"]   = weapon("Mace","mace",{weight=2,value=14,type="blunt",low=8,high=13,reach=40,windup=0.50,recover=1.00,cost=10,pen=6,accuracy=0,crit=4,parry=4}),
  ["mm:dagger"] = weapon("Dagger","dagger",{weight=0.5,value=6,light=true,type="pierce",low=4,high=7,reach=32,windup=0.18,recover=0.50,cost=4,pen=1,accuracy=10,crit=12,parry=4,finesse=true}),
  ["mm:bow"]    = weapon("Shortbow","bow",{weight=1,value=25,hands=2,type="pierce",low=8,high=14,range=460,speed=620,ammo="mm:arrow",windup=0.90,recover=1.10,cost=5,pen=3,accuracy=4,crit=7,parry=0,finesse=true}),
  ["mm:greatsword"] = weapon("Greatsword","two_hand",{family="sword",weight=3.5,value=60,hands=2,type="slash",low=11,high=18,reach=52,windup=0.50,recover=1.10,cost=11,pen=4,accuracy=3,crit=6,parry=10}),
  ["mm:horn_bow"] = weapon("Horn bow","bow",{weight=1.2,value=90,hands=2,type="pierce",low=10,high=17,range=500,speed=680,ammo="mm:arrow",windup=0.95,recover=1.10,cost=6,pen=5,accuracy=6,crit=8,parry=0,finesse=true}),
  ["mm:wand"]   = weapon("Rowan wand","wand",{family="staff",weight=0.4,value=70,light=true,type="blunt",low=2,high=5,reach=30,windup=0.22,recover=0.60,cost=3,pen=0,accuracy=4,crit=3,parry=2,gain={thrift=-0.15}}),
  ["mm:cleaver"] = weapon("Grimjaw's cleaver","two_hand",{unique=true,family="sword",weight=4,value=220,hands=2,type="slash",low=12,high=19,reach=54,windup=0.55,recover=1.10,cost=12,pen=6,accuracy=4,crit=9,parry=10}),
  -- flat: protection. resist: share removed after it. pace: walking speed. dodge: added to evasion. weighs: which
  -- proficiency it needs. Medium and heavy armour hinder spells.
  ["mm:leather"] = armour("Leather jerkin","leather","chest",{weighs="light",weight=5,value=15,cover={torso=true,arms=true},flat=2,resist={slash=0.05,pierce=0,blunt=0.05},pace=1,dodge=0}),
  ["mm:mail"]    = armour("Mail hauberk","mail","chest",{weighs="medium",weight=12,value=75,cover={torso=true,arms=true},flat=5,resist={slash=0.20,pierce=0.10,blunt=0},pace=0.94,dodge=-4}),
  ["mm:plate"]   = armour("Plate armour","plate","chest",{weighs="heavy",weight=20,value=300,cover={torso=true,arms=true,legs=true},flat=9,resist={slash=0.25,pierce=0.15,blunt=0},pace=0.88,dodge=-9}),
  ["mm:helm"]    = armour("Winged helm","helm","head",{weight=2,value=30,cover={head=true},flat=6,resist={slash=0.15,pierce=0.10,blunt=0},pace=1,dodge=-1}),
  ["mm:hood"]    = armour("Ranger's hood","green_hood","head",{weight=0.3,value=4,cover={head=true},flat=1,resist={slash=0,pierce=0,blunt=0},pace=1,dodge=0}),
  ["mm:round_shield"] = armour("Round shield","round_shield","shield",{weight=4,value=12,block=24,pace=1,dodge=0}),
  ["mm:kite_shield"] = armour("Kite shield","kite_shield","shield",{weight=6,value=45,block=31,pace=0.98,dodge=-1}),
  ["mm:cloak"]   = armour("Crimson cloak","red_cloak","cloak",{weight=1,value=8,pace=1,dodge=0}),
  -- gain: added to what the wearer can do. See P.stats.
  ["mm:crown"]   = armour("Grimjaw's crown","circlet","head",{unique=true,weight=1,value=180,cover={head=true},flat=5,resist={slash=0.10,pierce=0.10,blunt=0.05},pace=1,dodge=2,gain={melee=4,shooting=4}}),
  ["mm:hare_ring"] = armour("Ring of the hare",nil,"ring",{weight=0,value=90,pace=1,dodge=5}),
  ["mm:amber"]   = armour("Amber charm",nil,"amulet",{weight=0.1,value=110,pace=1,dodge=0,gain={ward=1}}),
  ["mm:marsh_boots"] = armour("Marsh boots",nil,"feet",{weight=1,value=40,cover={legs=true},flat=2,resist={slash=0.05,pierce=0,blunt=0},pace=1.05,dodge=1}),
  -- text: what it is for, shown in the inventory and at a trader. Craft.about adds numbers and recipes. Things to wear
  -- need none, there the comparison tells.
  -- open: what is inside, for those who break it open instead of bringing it back.
  ["mm:crate"]   = {title="Marta's crate",weight=11,value=22,open={["mm:ration"]=6,["mm:bandage"]=4,["mm:arrow"]=20},
    text="Part of the shipment that was stolen from Marta. She pays for every crate you bring back unopened."},
  ["mm:carter_ring"] = {title="Dunstan's ring",unique=true,weight=0,value=10,
    text="This belonged to Dunstan, the missing carter. Ysolde at the frontier camp should have it."},
  ["mm:picks"]   = {title="Lockpicks",stack=true,weight=0.05,value=4,
    text="Used to pick locks without a key. They also give 15% more chance to disarm traps. A lockpick can break when someone fails to open a lock."},
  ["mm:cell_key"]    = {title="Cell key",key=true,weight=0.1,value=0,text="Opens the cell in the goblin warrens."},
  ["mm:foreman_key"] = {title="Foreman's key",key=true,weight=0.1,value=0,text="Opens the vault in the abandoned mine."},
  ["mm:king_key"]    = {title="Grimjaw's key",key=true,weight=0.1,value=0,text="Opens the locked doors in the king's stronghold."},
  ["mm:old_key"]     = {title="Rusty key",key=true,weight=0.1,value=0,text="Opens a locked vault in Hollowdeep. It breaks the first time it is used."},   -- breaks in the first lock it opens
  ["mm:horn"]    = {title="Signal horn",weight=0.5,value=18,text="Enemies use it to call for help. You can only sell it."},
  ["mm:wolf_pelt"] = {title="Wolf pelt",weight=2,value=9,text="You can sell it or take it apart for leather scraps."},
  ["mm:rat_tail"]  = {title="Rat tail",weight=0.1,value=1},
  ["mm:arrow"]   = {title="Arrows",stack=true,use="ammo",weight=0.05,value=0.2,text="Bows need them. Each shot uses one."},
  ["mm:bandage"] = {title="Bandages",stack=true,use="quick",short="Band.",weight=0.1,value=1,
    text="Stops bleeding and saves people who are down. Without a bandage, treating someone takes twice as long and may not stop heavy bleeding."},
  ["mm:ration"]  = {title="Rations",stack=true,weight=0.5,value=2,text="One ration feeds one person for a day. People eat automatically."},   -- one person, one day
  ["mm:splint"]  = {title="Splints",stack=true,weight=0.4,value=3,
    text="Put on broken bones automatically after a fight and when you camp. A broken bone only heals over time if it has a splint."},
  -- drink: what it does to whoever swallows it. health and mana: the least and the most it gives back.
  ["mm:antidote"] = {title="Antidote",stack=true,use="quick",short="Antid.",weight=0.2,value=8,drink={cure=true},text="Cures poison. After a fight, people use antidotes automatically."},
  ["mm:healing_potion"] = {title="Healing potion",stack=true,use="quick",short="Heal",weight=0.3,value=12,drink={health={16,24}}},
  ["mm:mana_potion"] = {title="Mana potion",stack=true,use="quick",short="Mana",weight=0.3,value=14,drink={mana={24,36}}},
  ["mm:wedge"]   = {title="Wedges",stack=true,weight=0.2,value=1,
    text="You can wedge a door shut when you camp. Animals cannot get in, and other enemies have to break the door down, which wakes everyone."},
  ["mm:alarm"]   = {title="Alarm bells",stack=true,weight=0.4,value=7,
    text="You can put them up around your camp. They wake everyone when enemies come, and are used up when they do."},
  ["mm:herb"]    = {title="Healing herbs",stack=true,weight=0.1,value=4},
  ["mm:ore"]     = {title="Iron ore",stack=true,weight=1.5,value=6},
  ["mm:pick"]    = {title="Miner's pick",weight=2.5,value=12,text="Lets the person who carries it mine ore three times as fast."},
  ["mm:strong_potion"] = {title="Strong healing potion",stack=true,use="quick",short="Strong",weight=0.3,value=40,drink={health={40,56}}},
  -- Materials. rare: a failed attempt does not use it up.
  ["mm:cloth"]   = {title="Cloth",stack=true,weight=0.1,value=1},
  ["mm:wood"]    = {title="Wood",stack=true,weight=0.5,value=1},
  ["mm:iron"]    = {title="Scrap iron",stack=true,weight=0.4,value=2},
  ["mm:scraps"]  = {title="Leather scraps",stack=true,weight=0.2,value=1},
  ["mm:sinew"]   = {title="Sinew",stack=true,weight=0.05,value=1},
  ["mm:bone"]    = {title="Bone dust",stack=true,weight=0.1,value=2},
  ["mm:heart"]   = {title="Wolf heart",stack=true,rare=true,weight=0.4,value=24},
}
-- What anybody can make by hand. needs: materials for one attempt. count: pieces it gives. minutes: for one ordinary
-- person. skill: what helps and what is learned. hard: chance to spoil it for somebody ordinary without training.
-- fire: a brew. See craft.lua.
D.recipes = {
  ["mm:bandage"]  = {makes="mm:bandage",count=2,needs={{"mm:cloth",1}},minutes=6,skill="medicine",hard=0},
  ["mm:splint"]   = {makes="mm:splint",count=1,needs={{"mm:wood",1},{"mm:cloth",1}},minutes=10,skill="crafting",hard=5},
  ["mm:arrow"]    = {makes="mm:arrow",count=12,needs={{"mm:wood",1},{"mm:iron",1},{"mm:sinew",1}},minutes=20,skill="crafting",hard=12},
  ["mm:wedge"]    = {makes="mm:wedge",count=2,needs={{"mm:wood",1}},minutes=5,skill="crafting",hard=0},
  ["mm:alarm"]    = {makes="mm:alarm",count=1,needs={{"mm:iron",2},{"mm:sinew",1}},minutes=15,skill="crafting",hard=8},
  ["mm:antidote"] = {makes="mm:antidote",count=1,needs={{"mm:herb",1},{"mm:rat_tail",1}},minutes=25,skill="medicine",hard=20,fire=true},
  ["mm:healing_potion"] = {makes="mm:healing_potion",count=1,needs={{"mm:herb",3}},minutes=30,skill="medicine",hard=24,fire=true},
  ["mm:mana_potion"]    = {makes="mm:mana_potion",count=1,needs={{"mm:herb",3},{"mm:bone",1}},minutes=35,skill="medicine",hard=30,fire=true},
  ["mm:strong_potion"]  = {makes="mm:strong_potion",count=1,needs={{"mm:herb",2},{"mm:heart",1}},minutes=45,skill="medicine",hard=40,fire=true},
}
D.recipeOrder = {"mm:bandage","mm:splint","mm:arrow","mm:wedge","mm:alarm","mm:antidote","mm:healing_potion","mm:mana_potion","mm:strong_potion"}
D.instead = {["mm:iron"]="mm:ore"}   -- what also does
-- What a thing is made of: the most that taking it apart gives. The first also mends it.
D.parts = {
  ["mm:staff"]={{"mm:wood",2}},["mm:sword"]={{"mm:iron",2}},["mm:spear"]={{"mm:wood",1},{"mm:iron",1}},["mm:mace"]={{"mm:iron",2},{"mm:wood",1}},
  ["mm:dagger"]={{"mm:iron",1}},["mm:bow"]={{"mm:wood",1},{"mm:sinew",1}},["mm:greatsword"]={{"mm:iron",4}},["mm:horn_bow"]={{"mm:wood",1},{"mm:sinew",2}},
  ["mm:wand"]={{"mm:wood",1}},["mm:leather"]={{"mm:scraps",4}},["mm:mail"]={{"mm:iron",6}},["mm:plate"]={{"mm:iron",10},{"mm:scraps",2}},
  ["mm:helm"]={{"mm:iron",2}},["mm:hood"]={{"mm:cloth",1}},["mm:cloak"]={{"mm:cloth",3}},["mm:round_shield"]={{"mm:wood",3},{"mm:iron",1}},
  ["mm:kite_shield"]={{"mm:wood",4},{"mm:iron",2}},["mm:marsh_boots"]={{"mm:scraps",2}},["mm:cleaver"]={{"mm:iron",4}},["mm:crown"]={{"mm:iron",1}},
  ["mm:wolf_pelt"]={{"mm:scraps",3}},
}
-- What the body of a creature gives: item, count, chance out of a hundred. fresh: rare, has to be cut out within so many
-- minutes. Pelts and tails are among the things they carry.
D.yields = {
  ["mm:wolf"] = {{"mm:sinew",2,100},{"mm:heart",1,35,fresh=240}},
  ["mm:rat"]  = {{"mm:sinew",1,60}},
  ["mm:deer"] = {{"mm:ration",3,100},{"mm:sinew",2,100},{"mm:scraps",2,100}},
  ["mm:skeleton"] = {{"mm:bone",1,100}},
}
-- How a weapon is held, where its picture has another name.
D.grips = {mace="one_hand",dagger="one_hand"}
-- What an empty hand does. Not an item.
D.fists = {title="Fists",family="unarmed",type="blunt",low=1,high=4,reach=28,windup=0.25,recover=0.70,cost=4,pen=0,accuracy=4,crit=2,parry=0}

-- What a creature without equipment fights with. Not an item either.
D.naturals = {
  ["mm:spirit_blade"] = {title="Spirit blade",art="one_hand",type="arcane",low=6,high=10,reach=42,windup=0.35,recover=0.85,cost=0,pen=2,accuracy=8,crit=4,parry=10},
  ["mm:wolf_bite"] = {title="Bite",art="none",type="pierce",low=4,high=8,reach=34,windup=0.28,recover=0.85,cost=4,pen=2,accuracy=6,crit=8,parry=0},
  ["mm:deer_kick"] = {title="Kick",art="none",type="blunt",low=1,high=4,reach=26,windup=0.3,recover=0.9,cost=4,pen=0,accuracy=0,crit=2,parry=0},
  ["mm:rat_bite"]  = {title="Bite",art="none",type="pierce",low=2,high=5,reach=26,windup=0.22,recover=0.65,cost=3,pen=0,accuracy=4,crit=5,parry=0},
}

-- Creatures that are not built like people. rig: how they are drawn. sight and hearing: against a person's.
-- resist: share of a kind of damage that does nothing. Below zero it hurts more. bloodless: never bleeds.
-- beast: goes on four legs.
-- hide: protection everywhere. health is added to what Constitution gives. Attributes are rolled around these.
D.species = {
  ["mm:wolf"] = {title="Wolf",beast=true,rig="wolf",natural="mm:wolf_bite",health=-10,pace=1.45,hide=1,evasion=4,sight=0.9,hearing=1.6,
    attributes={STR=11,DEX=13,CON=8,INT=3,WIS=11,CHA=5,LCK=10,PER=13}},
  ["mm:rat"]  = {title="Giant rat",beast=true,rig="rat",natural="mm:rat_bite",health=-14,pace=1.25,hide=0,evasion=6,sight=0.6,hearing=1.4,
    attributes={STR=6,DEX=13,CON=6,INT=2,WIS=9,CHA=3,LCK=10,PER=11}},
  ["mm:deer"] = {title="Deer",beast=true,rig="deer",natural="mm:deer_kick",health=-12,pace=1.75,hide=0,evasion=8,sight=1.1,hearing=1.7,
    attributes={STR=9,DEX=14,CON=8,INT=2,WIS=12,CHA=6,LCK=10,PER=14}},
  ["mm:skeleton"] = {title="Skeleton",rig="skeleton",health=-8,pace=0.85,hide=0,evasion=0,sight=0.7,hearing=0.6,bloodless=true,
    resist={pierce=0.6,slash=0.35,blunt=-0.25,frost=0.5,radiant=-0.4},
    attributes={STR=11,DEX=9,CON=9,INT=4,WIS=8,CHA=3,LCK=8,PER=9}},
}

-- Starting equipment. Number keys are single items, named keys are counts.
D.kits = {
  staff   = {"mm:staff","mm:leather","mm:cloak",["mm:bandage"]=2},
  guard   = {"mm:sword","mm:round_shield","mm:leather","mm:cloak",["mm:bandage"]=2},
  spear   = {"mm:spear","mm:leather","mm:cloak",["mm:bandage"]=2},
  crusher = {"mm:mace","mm:round_shield","mm:leather","mm:cloak",["mm:bandage"]=2},
  archer  = {"mm:bow","mm:dagger","mm:leather","mm:hood",["mm:arrow"]=20,["mm:bandage"]=2},
  brigand = {"mm:mace","mm:leather"},
  lookout = {"mm:dagger","mm:hood","mm:horn"},
  cutthroat = {"mm:dagger","mm:leather","mm:hood",off="mm:dagger"},
  brute   = {"mm:mace","mm:leather","mm:helm"},
  healer  = {"mm:staff","mm:cloak",["mm:bandage"]=2},
  hexer   = {"mm:staff","mm:hood"},
  captain = {"mm:sword","mm:round_shield","mm:mail","mm:helm","mm:horn",["mm:bandage"]=2},
  wolf    = {"mm:wolf_pelt"},
  rat     = {"mm:rat_tail"},
  deer    = {},
  raider  = {"mm:sword","mm:round_shield","mm:mail"},
  reaver  = {"mm:spear","mm:mail","mm:helm"},
  poacher = {"mm:bow","mm:dagger","mm:hood",["mm:arrow"]=12},
  gscout   = {"mm:dagger","mm:hood",["mm:antidote"]=1},   -- whoever handles venom carries the cure
  gwarrior = {"mm:sword","mm:round_shield"},
  gspear   = {"mm:spear","mm:leather"},
  garcher  = {"mm:bow","mm:dagger",["mm:arrow"]=14},
  gshaman  = {"mm:staff","mm:hood",["mm:bandage"]=1},
  gbrute   = {"mm:mace","mm:leather","mm:helm"},
  gcaptain = {"mm:sword","mm:kite_shield","mm:mail","mm:helm","mm:horn",["mm:bandage"]=2},
  king     = {"mm:cleaver","mm:mail","mm:crown","mm:horn","mm:king_key"},
  skeleton = {"mm:sword"},
  bonearcher = {"mm:bow",["mm:arrow"]=10},
  foreman  = {"mm:mace","mm:helm","mm:pick"},
  carter   = {"mm:carter_ring"},
}
D.founders = {"staff","guard","spear","crusher"}
-- How much longer a spell takes in armour that hinders it.
D.hinder = {medium=0.2,heavy=0.45}

-- What an inhabitant does for a living. side: who heeds whose calls. nerve: how much it takes before they run.
-- wits: 0 instinct, 1 a pack, 2 a person who plans, loots and opens doors. tactic: how they fight. See mind.lua.
-- adept: casts at one enemy past the friend right in front, as adventurers do. For stronger ones only, nobody has it yet.
-- path: class levels. knows: abilities they use by themselves. attributes: added to what they rolled.
-- bounty: experience on top of the ordinary share. boss: a commander with the phases in mind.lua. health: added.
-- venom: chance that a blow or an arrow that draws blood also poisons.
-- nocturnal: in the open country asleep by day. prey: runs from everybody, teaches nothing and is no danger.
-- looks: one of these bodies from D.kin. proud: never leaves the hall.
D.roles = {
  brigand   = {title="Brigand",side="outlaws",nerve=50,wits=2,tactic="melee",attributes={STR=-1,DEX=-1,CON=-4}},
  poacher   = {title="Poacher",side="outlaws",nerve=42,wits=2,tactic="archer",attributes={DEX=-2,CON=-4}},
  raider    = {title="Raider",side="outlaws",nerve=62,wits=2,tactic="guard",attributes={CON=-4,DEX=-1},path={"mm:fighter"},knows={"mm:shield_wall"}},
  reaver    = {title="Reaver",side="outlaws",nerve=66,wits=2,tactic="melee",attributes={CON=-4,DEX=-1},path={"mm:fighter"},knows={"mm:power_strike"}},
  lookout   = {title="Lookout",side="outlaws",nerve=30,wits=2,tactic="runner",attributes={PER=3,CON=-5,STR=-2}},
  cutthroat = {title="Cutthroat",side="outlaws",nerve=46,wits=2,tactic="skirmish",attributes={DEX=1,CON=-5}},
  brute     = {title="Brute",side="outlaws",nerve=70,wits=2,tactic="melee",path={"mm:fighter"},knows={"mm:power_strike"},attributes={STR=3,CON=1,DEX=-3,INT=-3}},
  healer    = {title="Mender",side="outlaws",nerve=40,wits=2,tactic="support",path={"mm:cleric"},knows={"mm:heal","mm:sacred_flame"},attributes={WIS=3,CON=-4}},
  hexer     = {title="Hexer",side="outlaws",nerve=44,wits=2,tactic="support",path={"mm:mage"},knows={"mm:spark","mm:frost_cone"},attributes={INT=3,CON=-4}},
  captain   = {title="Captain",side="outlaws",nerve=90,wits=2,tactic="captain",boss=true,path={"mm:fighter","mm:fighter","mm:fighter"},
    knows={"mm:power_strike","mm:ground_slam","mm:rally"},attributes={STR=1,CON=4,CHA=4},bounty=80},
  wolf      = {title="Wolf",side="wolves",species="mm:wolf",nerve=48,wits=1,tactic="pack",nocturnal=true},
  rat       = {title="Giant rat",side="vermin",species="mm:rat",nerve=30,wits=0,tactic="melee"},
  deer      = {title="Deer",side="game",species="mm:deer",nerve=0,wits=0,tactic="prey",prey=true},
  -- Blackroot Cavern.
  gscout    = {title="Goblin scout",side="goblins",looks="goblin",nerve=30,wits=2,venom=30,tactic="runner",attributes={PER=3,CON=-5,STR=-3,DEX=1}},
  gwarrior  = {title="Goblin warrior",side="goblins",looks="goblin",nerve=46,wits=2,tactic="melee",attributes={CON=-4,STR=-1}},
  gspear    = {title="Goblin spearman",side="goblins",looks="goblin",nerve=48,wits=2,tactic="guard",attributes={CON=-4}},
  garcher   = {title="Goblin archer",side="goblins",looks="goblin",nerve=38,wits=2,venom=15,tactic="archer",attributes={CON=-5,STR=-1}},
  gshaman   = {title="Goblin shaman",side="goblins",looks="goblin",nerve=44,wits=2,tactic="support",path={"mm:cleric","mm:mage"},
    knows={"mm:heal","mm:spark","mm:frost_cone"},attributes={WIS=3,INT=2,CON=-4}},
  gbrute    = {title="Goblin brute",side="goblins",looks="goblin",nerve=70,wits=2,tactic="melee",path={"mm:fighter","mm:fighter"},
    knows={"mm:power_strike"},attributes={STR=4,CON=1,DEX=-3,INT=-3}},
  gcaptain  = {title="Goblin captain",side="goblins",looks="goblin",nerve=90,wits=2,tactic="captain",boss=true,path={"mm:fighter","mm:fighter","mm:fighter"},
    knows={"mm:power_strike","mm:ground_slam","mm:rally"},attributes={STR=1,CON=4,CHA=4},bounty=80},
  king      = {title="King Grimjaw",side="goblins",looks="king",nerve=170,wits=2,tactic="captain",boss=true,proud=true,health=16,
    path={"mm:fighter","mm:fighter","mm:fighter","mm:fighter","mm:fighter"},
    knows={"mm:power_strike","mm:ground_slam","mm:rally","mm:cleave"},attributes={STR=4,CON=5,CHA=4},bounty=250},
  skeleton  = {title="Skeleton",side="undead",species="mm:skeleton",nerve=170,wits=0,tactic="melee",bounty=8},
  bonearcher = {title="Skeleton archer",side="undead",species="mm:skeleton",nerve=170,wits=0,tactic="melee",attributes={PER=1},bounty=8},
  foreman   = {title="Bone foreman",side="undead",species="mm:skeleton",nerve=170,wits=0,tactic="melee",path={"mm:fighter","mm:fighter"},
    knows={"mm:power_strike"},attributes={STR=4,CON=7},bounty=40},
  -- Hollowdeep: the masters of its floors. Their level and gear come from the depth.
  gwarden   = {title="Goblin warlord",side="goblins",looks="goblin",nerve=170,wits=2,tactic="captain",boss=true,proud=true,health=24,
    path={"mm:fighter"},knows={"mm:power_strike"},attributes={STR=3,CON=5,CHA=4},bounty=200},
  owarden   = {title="Outlaw lord",side="outlaws",nerve=170,wits=2,tactic="captain",boss=true,proud=true,health=24,
    path={"mm:fighter"},knows={"mm:power_strike"},attributes={STR=2,CON=4,CHA=4},bounty=200},
  uwarden   = {title="Bone lord",side="undead",species="mm:skeleton",nerve=170,wits=2,tactic="captain",boss=true,proud=true,health=30,
    path={"mm:fighter"},knows={"mm:power_strike"},attributes={STR=5,CON=9},bounty=200},
}
-- How an adventurer fights without orders. engage: how close an enemy must come. chase: how far from their place they go
-- after one. waits: does not open a fight from afar. keep: the distance they try to keep from fighters. bow: they prefer to shoot. strike: step back after a blow.
D.stances = {
  balanced   = {title="Balanced",engage=200,chase=260,text="Attacks enemies that come close, then returns to the party."},
  aggressive = {title="Aggressive",engage=360,chase=620,text="Attacks from further away and chases enemies a long way."},
  defensive  = {title="Defensive",engage=95,chase=110,waits=true,text="Waits for enemies to come close and does not chase them. Uses bows and spells once the fight has started."},
  protect    = {title="Protect",engage=170,chase=190,text="Stays close to one person and attacks enemies who threaten them. Choose who to protect below."},
  ranged     = {title="Ranged",engage=200,chase=260,keep=100,bow=true,text="Prefers to shoot, and backs away from melee fighters."},
  skirmish   = {title="Skirmish",engage=260,chase=360,keep=70,strike=true,text="Steps back after each hit."},
  passive    = {title="Passive",engage=0,chase=0,passive=true,text="Only attacks when you order it. Still heals and treats others."},
}
D.stanceOrder = {"balanced","aggressive","defensive","protect","ranged","skirmish","passive"}
-- Whom they go for among those they may attack.
D.targets = {{"near","Closest"},{"weak","Weakest"},{"shooters","Archers and casters"},{"leader","Leader's target"}}
-- How far someone in formation leaves their place to strike.
D.strict = {{1,"Stay in place",0},{2,"Stay close",85},{3,"Loose",150}}

-- Bodies that Wardrobe has no look for. The mode adds them while it runs. Colours of skin and clothing.
D.kin = {
  goblin = {{"7f9a4a","6a4a34"},{"8fa455","4f4a3c"},{"6e8c4c","7a3b2c"},{"93a060","3f4c46"},{"7a8f3f","5c5340"}},
  king   = {{"5f7f35","7c1f24"}},
}

-- Who lives where. Each group is rolled once, when the party first arrives. any: one of these line-ups.
-- stance: camp stays, sleep has to be woken, patrol walks between two places. at: a feature they keep.
-- far: cells from the stairs, at least. carry: what the first of them has in the pocket.
D.encounters = {
  ["mm:mine_1"] = {
    {id="vermin",any={{"rat","rat"},{"rat","rat","rat"}},stance="camp",far=16},
    {id="watch",any={{"lookout"}},stance="patrol",far=20},
    {id="camp",any={{"brigand","poacher"},{"brigand","cutthroat"}},stance="camp",far=30},
  },
  ["mm:mine_2"] = {
    {id="pack",any={{"wolf","wolf"},{"wolf"}},stance="sleep",far=18},
    {id="guard",any={{"raider","poacher"},{"reaver","poacher"},{"brute","healer"},{"brigand","hexer"}},stance="patrol",far=24},
    {id="reserve",any={{"brigand","healer"},{"brigand","hexer"},{"raider"}},stance="camp",far=24},
    {id="captain",any={{"captain"}},stance="camp",at="chest"},
  },
  ["mm:blackroot_1"] = {
    {id="vermin",any={{"rat","rat"},{"rat","rat","rat"}},stance="camp",far=14},
    {id="den",any={{"wolf"},{"wolf","wolf"}},stance="sleep",far=20},
    {id="scouts",any={{"gscout","gwarrior"},{"gscout","garcher"}},stance="patrol",far=24},
    {id="post",any={{"gwarrior","gspear"},{"gwarrior","gscout"}},stance="camp",at="down"},
  },
  ["mm:blackroot_2"] = {
    {id="patrol",any={{"gwarrior","gscout"},{"gspear","garcher"}},stance="patrol",far=22},
    {id="jailers",any={{"gwarrior","gspear"},{"gbrute"}},stance="camp",at="jail",carry={"mm:cell_key"}},
    {id="hearth",any={{"gwarrior","garcher","gscout"},{"gspear","gshaman"}},stance="camp",far=24},
    {id="store",any={{"gwarrior","garcher"},{"gspear","gspear"}},stance="camp",at="store_post"},
    {id="sleepers",any={{"gwarrior"},{"garcher"}},stance="sleep",far=20},
  },
  ["mm:blackroot_3"] = {
    {id="crew",any={{"skeleton","skeleton"},{"skeleton","skeleton","skeleton"}},stance="sleep",far=16},
    {id="shift",any={{"skeleton","bonearcher"},{"skeleton","skeleton","bonearcher"}},stance="patrol",far=22},
    {id="foreman",any={{"foreman","skeleton"},{"foreman","bonearcher"}},stance="camp",at="vault_post"},
    {id="vermin",any={{"rat","rat","rat"},{"rat","rat"}},stance="camp",far=22},
    {id="buried",any={{"skeleton","skeleton"}},stance="sleep",far=26},
  },
  ["mm:blackroot_4"] = {
    {id="gate",any={{"gspear","garcher","garcher"},{"gspear","gspear","garcher"}},stance="camp",far=20},
    {id="patrol",any={{"gwarrior","gspear","gshaman"},{"gwarrior","gwarrior","garcher"}},stance="patrol",far=22},
    {id="reserve",any={{"gbrute","gwarrior"},{"gwarrior","gwarrior","garcher"},{"gbrute","garcher"}},stance="camp",at="barracks_post"},
    {id="captain",any={{"gcaptain","gspear"},{"gcaptain","gshaman"}},stance="camp",at="down"},
  },
  ["mm:blackroot_5"] = {
    {id="guard",any={{"gspear","gspear","garcher"},{"gbrute","garcher"}},stance="camp",far=20},
    {id="watch",any={{"gwarrior","garcher"},{"gwarrior","gwarrior"}},stance="patrol",far=20},
    {id="king",any={{"king","gshaman","gspear"},{"king","gshaman","gwarrior"}},stance="camp",at="throne"},
  },
}
-- What luck adds to a chest: item, count and weight.
D.finds = {{"mm:bandage",3,20},{"mm:arrow",10,20},{"mm:picks",2,16},{"mm:ration",2,14},{"mm:splint",1,10},{"mm:herb",3,10},{"mm:horn",1,3},{"mm:hood",1,3},{"mm:amber",1,2},{"mm:hare_ring",1,2},{"mm:antidote",1,8},{"mm:healing_potion",1,6},{"mm:mana_potion",1,3}}
-- Someone who is held on a level until the party frees them. at: a feature beside them. home: where they settle in
-- the camp, from its middle.
D.captives = {
  ["mm:blackroot_2"] = {deed="mm:carter",name="Dunstan",title="Carter",look="elf16",sex="man",background="mm:merchant",kit="carter",at="cot",home={x=-212,y=-150}},
}

-- hard: against the skill of whoever looks, picks or disarms. damage goes through armour. break_: chance of a
-- fracture. noise: how far it is heard. radius: everyone inside is hit.
-- parts: what a disarmed one gives.
D.traps = {
  ["mm:dart"]  = {title="Dart trap",hard=12,low=7,high=13,type="pierce",pen=3,bleed=50,venom=50,parts={{"mm:iron",2},{"mm:sinew",1}}},
  ["mm:rocks"] = {title="Loose roof",hard=6,low=9,high=17,type="blunt",pen=4,radius=58,break_=35,noise=520,parts={{"mm:wood",2}}},
  ["mm:bells"] = {title="Bell trap",hard=0,noise=900,parts={{"mm:alarm",1}}},
  ["mm:flame"] = {title="Fire vent",hard=16,low=9,high=15,type="fire",pen=6,radius=46,parts={{"mm:iron",3}}},
}

-- Work that someone in the camp pays for. public: anyone can bring the proof, and it outlives a company. The others
-- are agreements with one company. days: until it counts as late. xp: shared once. pay: what each outcome is worth.
D.deeds = {
  ["mm:carter"] = {title="The missing carter",issuer="healer",xp=60,pay={home=60,ring=15,word=0},
    text="My brother Dunstan was driving the supply cart when goblins from Blackroot took him. Please bring him home."},
  ["mm:shipment"] = {title="The stolen shipment",issuer="supplier",days=8,xp=20,pay={crate=25,late=15,all=30},
    text="Three of my crates were on that cart when the goblins took it into Blackroot. I will pay for every crate you bring back unopened."},
  ["mm:grimjaw"] = {title="The king under Blackroot",issuer="innkeeper",public=true,xp=150,pay={crown=220,word=110},
    text="There is a bounty on Grimjaw, the goblin who calls himself king under Blackroot. Bring me his crown and you get all of it. If you keep the crown, I can only pay half."},
}
D.deedOrder = {"mm:carter","mm:shipment","mm:grimjaw"}
-- Places to gather from. minutes: work for one piece by one person. tool: without it the work takes slow times
-- as long. mind: the attribute that helps. regrow: minutes until one more piece is there. Nothing: finite.
D.nodes = {
  ["mm:herb"] = {title="Herb patch",verb="Gather herbs",minutes=15,mind="WIS",regrow=360},
  ["mm:ore"]  = {title="Iron vein",verb="Mine iron ore",minutes=20,mind="STR",veins=true,tool="mm:pick",slow=3},
  ["mm:wood"] = {title="Fallen branches",verb="Gather wood",minutes=8,mind="STR",regrow=240},
}

-- The people who keep a starter settlement going. x, y: from its middle. goods: what they try to have in stock.
-- raw: materials, in stock as well. buys: share of the value they pay, for each kind of item. any: everything else. cash: what they start with
-- and return to.
D.folk = {
  supplier = {name="Marta",title="Supplier",look="mm_human_woman05",background="mm:merchant",kit={"mm:cloak"},x=-112,y=-166,cash=160,
    goods={["mm:wedge"]=6,["mm:alarm"]=2,["mm:ration"]=30,["mm:bandage"]=16,["mm:splint"]=4,["mm:arrow"]=60,["mm:picks"]=5,["mm:pick"]=1,["mm:hood"]=1,["mm:cloak"]=1,["mm:bow"]=1},
    raw={["mm:cloth"]=12},buys={any=0.4}},
  smith = {name="Harl",title="Smith",look="mm_dwarf_man04",background="mm:blacksmith",kit={"mm:leather"},x=208,y=-262,cash=240,
    goods={["mm:sword"]=1,["mm:spear"]=1,["mm:mace"]=1,["mm:dagger"]=1,["mm:round_shield"]=1,["mm:leather"]=1,["mm:helm"]=1,["mm:mail"]=1,["mm:pick"]=1},
    buys={gear=0.5,["mm:ore"]=0.75,["mm:iron"]=0.5,["mm:pick"]=0.5}},
  healer = {name="Ysolde",title="Healer",look="elf18",sex="woman",background="mm:herbalist",kit={"mm:cloak"},x=-272,y=-230,cash=120,
    goods={["mm:bandage"]=12,["mm:splint"]=6,["mm:antidote"]=5,["mm:healing_potion"]=4,["mm:mana_potion"]=3},buys={["mm:herb"]=0.75,["mm:heart"]=0.75,["mm:strong_potion"]=0.5,["mm:bandage"]=0.5,["mm:splint"]=0.5,["mm:antidote"]=0.5,["mm:healing_potion"]=0.5,["mm:mana_potion"]=0.5}},
  innkeeper = {name="Tobin",title="Innkeeper",look="mm_human_man05",background="mm:merchant",kit={},x=48,y=-262,cash=60,goods={["mm:ration"]=12},buys={}},
}
D.folkOrder = {"supplier","healer","innkeeper","smith"}
-- Buildings and the ground they stand on, from the middle of the settlement. Tents are solid.
D.camp = {
  tents={supplier={x=-112,y=-224},healer={x=-272,y=-288},innkeeper={x=48,y=-320},smith={x=208,y=-320}},
  fire={x=48,y=-172},
  herbs={{-640,352,6},{288,448,5},{-480,-608,7}},
  wood={{-352,-448,6},{560,-96,6}},
}

D.surnames = {"Ashgrip","Blackmaw","Crowe","Harrow","Ironhand","Redtooth","Skarn","Vane"}

-- ------------------------------------------------------------ progression and magic
D.skills = {{"sword","Swords"},{"mace","Maces"},{"spear","Spears"},{"staff","Staves"},{"dagger","Daggers"},{"bow","Bows"},
  {"unarmed","Unarmed"},{"shield","Shields"},{"light","Light armour"},{"medium","Medium armour"},{"heavy","Heavy armour"},{"arcane","Arcane magic"},{"divine","Divine magic"},
  {"medicine","Medicine"},{"locks","Locks"},{"traps","Traps"},{"stealth","Sneaking"},{"gathering","Gathering"},{"crafting","Crafting"},{"trade","Trade"}}
D.aptitudes = {[0]="none","dormant","weak","average","gifted","exceptional","prodigy"}

-- health, stamina and mana: growth for each level in the class. grants: always learned at that class level.
-- picks: class levels with a choice from the pool. Each ability also has its own minimum level.
D.classes = {
  ["mm:fighter"] = {title="Fighter",health=4,stamina=3,mana=0,prime={STR=2,CON=1},kits={sword=4,mace=4,spear=4,shield=2},
    text="A tough melee fighter for the front line.",
    grants={[1]={"mm:power_strike","mm:weapon_drill"}},picks={2,3,5,7},mastery={melee=0.03,ranged=0.01}},
  ["mm:ranger"] = {title="Ranger",health=3,stamina=3,mana=0,prime={DEX=2,PER=1},kits={bow=6,dagger=2},
    text="An archer who does a lot of damage from a distance.",
    grants={[1]={"mm:aimed_shot","mm:keen_eye"}},picks={2,3,5,7},mastery={ranged=0.03,melee=0.01}},
  ["mm:mage"] = {title="Mage",health=2,stamina=1,mana=8,prime={INT=2,APT=3},kits={staff=3},gifted=true,
    text="Casts attack and support spells. Only people with enough magical aptitude can become mages.",
    grants={[1]={"mm:spark"}},picks={1,2,3,4,5,7},mastery={arcane=0.02}},
  ["mm:cleric"] = {title="Cleric",health=3,stamina=2,mana=7,prime={WIS=2,CHA=1,APT=1},kits={staff=2,mace=2},
    text="Heals and protects others with divine magic.",
    grants={[1]={"mm:heal"}},picks={1,2,3,4,5,7},mastery={divine=0.02,melee=0.01}},
}
D.classOrder = {"mm:fighter","mm:ranger","mm:mage","mm:cleric"}
-- mastery: share added to damage and healing by every level taken after the first five, whatever class those were.
D.veteran,D.peak = 5,20   -- from which level on, and the last level whose content exists. The rest waits for phase 13.
for _,def in pairs(D.classes) do   -- from class level 8 on there is something to choose every time
  local picks = {}
  for _,n in ipairs(def.picks) do picks[n] = true end
  for n=8,D.peak do picks[n] = true end
  def.picks = picks
end

-- One instance of each effect per person. bonus: damage in the weapon's own way. burn: fire on top. group: only the strongest of a group counts, by rank.
D.effects = {
  ["mm:blessed"]     = {title="Blessed",accuracy=8,colour={1,0.9,0.5}},
  ["mm:warded"]      = {title="Warded",ward=2,group="ward",rank=1,colour={0.7,0.85,1}},
  ["mm:mage_armour"] = {title="Mage armour",ward=4,group="ward",rank=2,colour={0.6,0.6,1}},
  ["mm:hasted"]      = {title="Hasted",quick=1.25,pace=1.15,colour={0.6,1,0.6}},
  ["mm:flaming"]     = {title="Flaming weapon",burn=3,colour={1,0.55,0.25}},
  ["mm:marked"]      = {title="Marked",exposed=1.2,colour={1,0.35,0.35},harmful=true},
  ["mm:chilled"]     = {title="Chilled",quick=0.8,pace=0.6,colour={0.55,0.85,1},harmful=true},
  ["mm:rallied"]     = {title="Rallied",accuracy=8,quick=1.1,colour={1,0.7,0.3}},
  ["mm:enraged"]     = {title="Last stand",bonus=3,quick=1.2,exposed=1.15,colour={1,0.25,0.15}},
  ["mm:staggered"]   = {title="Staggered",shakes=true,quick=0.65,pace=0.5,colour={0.8,0.75,0.6},harmful=true},
  ["mm:sanctuary"]   = {title="Sanctuary",exposed=0.3,calm=true,colour={1,0.95,0.75}},   -- calm: they do not fight meanwhile
  ["mm:shield_wall"] = {title="Shield wall",block=15,pace=0.7,colour={0.85,0.8,0.6}},
}

-- target: self, ally, enemy, party, circle, cone or point. range and radius in pixels.
-- steady: what interrupts it. stable: nothing but falling. standard: a check. sensitive: a harder check.
-- focus: concentration held until dismissed. role: how smart casting judges it. needs: equipment in use.
-- line: length is the range, width is on both sides. place: the caster goes there.
-- better: what each further rank adds, by the same names, up to D.rankMost. effect.: to what it puts on people. more: in words.
-- strike, shot: a stronger attack with the weapon in hand. bolt: a flying spell. blast: damage to everyone inside.
local function spell(title,low,high,kind,t)
  t = t or {}
  t.title,t.low,t.high,t.type,t.spell,t.crit,t.accuracy,t.pen,t.parry,t.cost = title,low,high,kind,true,t.crit or 0,t.accuracy or 0,t.pen or 0,0,0
  return t
end
D.abilities = {
  -- Fighter
  ["mm:power_strike"] = {title="Power strike",class="mm:fighter",level=1,target="enemy",needs="melee",role="strike",
    strike={force=1.5,pen=4},cast=0.5,recover=1.0,stamina=12,cooldown=8,steady="standard",
    better={strike={force=0.15,pen=1}},more="15% more damage and 1 more penetration",
    text="A heavy attack that deals 50% more damage and ignores 4 more protection."},
  ["mm:weapon_drill"] = {title="Weapon drill",class="mm:fighter",level=1,passive={melee=4},text="4% more chance to hit in melee.",
    better={passive={melee=2}},more="2% more chance to hit in melee"},
  ["mm:cleave"] = {title="Cleave",class="mm:fighter",level=2,target="cone",angle=70,needs="melee",role="sweep",
    strike={force=0.8,sweep=true},cast=0.55,recover=1.1,stamina=14,cooldown=10,steady="standard",
    better={strike={force=0.12},cooldown=-1},more="12% more damage, ready 1 second sooner",
    text="Swings at enemies in front of you for 80% damage. With friendly fire set to Everything, your accuracy against friends is 25 points lower."},
  ["mm:second_wind"] = {title="Second wind",class="mm:fighter",level=2,target="self",role="selfheal",
    heal={share=0.25},rest=20,cast=0,recover=0.4,cooldown=90,steady="stable",
    better={heal={share=0.05},rest=5,cooldown=-8},more="5% more health, 5 more stamina, ready 8 seconds sooner",text="Restores 25% of your health and 20 stamina."},
  ["mm:shield_wall"] = {title="Shield wall",class="mm:fighter",level=2,target="self",needs="shield",role="stance",likes="shield",
    effect="mm:shield_wall",focus=0,sustained=true,cast=0.3,recover=0.2,steady="stable",
    better={effect={block=4}},more="4% more chance to block",text="Gives you 15% more chance to block with your shield, but you walk 30% slower. Use it again to stop."},
  ["mm:toughness"] = {title="Toughness",class="mm:fighter",level=2,passive={health=12},text="12 more health.",
    better={passive={health=8}},more="8 more health"},
  ["mm:shield_bash"] = {title="Shield bash",class="mm:fighter",level=2,target="enemy",range=36,needs="shield",role="bash",likes="shield",
    strike={force=1,shield=true},inflict="mm:staggered",lasts=2,cast=0.35,recover=0.7,stamina=12,cooldown=12,steady="stable",
    better={strike={force=0.25},lasts=0.4},more="25% more damage, staggers 0.4 seconds longer",
    text="Hits an enemy with your shield. It deals little damage, but it staggers them and interrupts what they were doing."},
  -- Ranger
  ["mm:aimed_shot"] = {title="Aimed shot",class="mm:ranger",level=1,target="enemy",range=460,needs="ranged",role="shot",
    shot={force=1.5,accuracy=20},cast=1.5,recover=1.0,stamina=8,cooldown=8,steady="standard",
    better={shot={force=0.15,accuracy=5}},more="15% more damage, 5% more chance to hit",
    text="A slow, careful shot with 50% more damage and 20% more chance to hit."},
  ["mm:keen_eye"] = {title="Keen eye",class="mm:ranger",level=1,passive={aim=4},text="4% more chance to hit with bows.",
    better={passive={aim=2}},more="2% more chance to hit with bows"},
  ["mm:volley"] = {title="Volley",class="mm:ranger",level=2,target="circle",range=400,radius=60,needs="ranged",role="area",likes="bow",
    volley=4,cast=1.4,recover=1.2,stamina=14,cooldown=12,steady="standard",
    better={volley=1,cooldown=-1},more="one more arrow, ready 1 second sooner",
    text="Shoots four arrows into an area. They can also hit your own party, unless friendly fire is off."},
  ["mm:hunters_mark"] = {title="Hunter's mark",class="mm:ranger",level=2,target="enemy",range=460,role="mark",
    effect="mm:marked",focus=2,sustained=true,cast=0.4,recover=0.3,steady="stable",cooldown=3,
    better={effect={exposed=0.05}},more="5% more damage to the marked enemy",text="Marks an enemy, who then takes 20% more damage from everyone."},
  ["mm:quick_hands"] = {title="Quick hands",class="mm:ranger",level=2,passive={handling=0.5},text="You swap weapons and hand over items in half the time.",
    better={passive={handling=-0.1,evasion=2}},more="another 10% less time, 2 more evasion"},
  ["mm:fleet_foot"] = {title="Fleet foot",class="mm:ranger",level=2,passive={pace=1.08,evasion=4},text="You walk 8% faster and have 4 more evasion.",
    better={passive={pace=0.02,evasion=2}},more="2% faster, 2 more evasion"},
  -- Commanders. No class teaches these to adventurers yet.
  ["mm:ground_slam"] = {title="Ground slam",level=1,target="circle",range=50,radius=74,needs="melee",role="crush",
    strike={force=1.6,pen=3},inflict="mm:staggered",lasts=2.5,cast=1.5,recover=1.2,stamina=14,cooldown=9,steady="stable",tint={1,0.45,0.2},
    text="A slow, heavy attack that damages and staggers everyone near the target."},
  ["mm:rally"] = {title="Rally",level=1,target="party",radius=260,role="rally",
    effect="mm:rallied",lasts=14,cast=0.8,recover=0.4,cooldown=28,steady="standard",tint={1,0.7,0.3},text="For 14 seconds, nearby allies have 8% more chance to hit and act 10% faster."},
  -- Mage
  ["mm:spark"] = {title="Spark",class="mm:mage",level=1,school="arcane",target="enemy",range=360,role="cantrip",
    bolt=spell("Spark",5,9,"arcane",{range=360,speed=560,accuracy=12,crit=5,pen=1}),tint={0.6,0.75,1},cast=0.6,recover=0.9,mana=0,steady="stable",
    better={bolt={low=1,high=1}},more="1 more damage",
    text="A small bolt of magic that costs no mana."},
  ["mm:mage_armour"] = {title="Mage armour",class="mm:mage",level=1,school="arcane",target="ally",range=220,role="protect",
    effect="mm:mage_armour",focus=2,sustained=true,cast=1.0,recover=0.5,mana=8,steady="standard",
    better={effect={ward=1}},more="1 more protection everywhere",text="Gives one person 4 more protection on every part of the body."},
  ["mm:frost_cone"] = {title="Cone of frost",class="mm:mage",level=1,school="arcane",target="cone",range=200,angle=60,role="area",
    blast=spell("Cone of frost",5,10,"frost"),inflict="mm:chilled",lasts=5,tint={0.55,0.85,1},cast=0.9,recover=0.8,mana=9,cooldown=5,steady="standard",
    better={blast={low=2,high=3},lasts=1},more="2 to 3 more damage, slows 1 second longer",
    text="Damages and slows enemies in a cone in front of you. With friendly fire set to Everything, it can also hurt and slow your own party."},
  ["mm:flame_weapon"] = {title="Flaming weapon",class="mm:mage",level=1,school="arcane",target="ally",range=220,role="empower",
    effect="mm:flaming",focus=2,sustained=true,cast=1.0,recover=0.5,mana=8,steady="standard",
    better={effect={burn=1}},more="1 more fire damage with each hit",text="Sets one person's weapon on fire. Each hit deals 3 more fire damage."},
  ["mm:fireball"] = {title="Fireball",class="mm:mage",level=2,school="arcane",target="circle",range=380,radius=75,core=0.5,rim=0.5,role="area",
    blast=spell("Fireball",10,18,"fire",{pen=2}),flies=480,tint={1,0.55,0.2},cast=1.5,recover=1.0,mana=16,cooldown=6,steady="sensitive",
    better={blast={low=2,high=4,pen=1}},more="2 to 4 more damage, 1 more penetration",
    text="A fireball that explodes where you aim or at the first wall it hits. It deals full damage inside the inner circle and only half at the edge. If friendly fire is set to Everything, it also burns your own party."},
  ["mm:guardian"] = {title="Spirit guardian",class="mm:mage",level=2,school="arcane",target="point",range=160,role="summon",
    summon="mm:guardian",focus=4,sustained=true,cast=2.2,recover=0.8,mana=18,steady="sensitive",
    better={spirit=1},more="a tougher spirit that hits harder",text="Summons a spirit that fights for you until you end the spell or lose concentration."},
  ["mm:haste"] = {title="Haste",class="mm:mage",level=3,school="arcane",target="ally",range=220,role="empower",
    effect="mm:hasted",focus=3,sustained=true,cast=1.0,recover=0.5,mana=12,steady="standard",
    better={effect={quick=0.05}},more="another 5% faster",text="One person attacks and casts 25% faster and walks 15% faster."},
  ["mm:lightning"] = {title="Lightning bolt",class="mm:mage",level=3,school="arcane",target="line",range=320,width=16,halts=true,role="area",
    blast=spell("Lightning bolt",9,17,"lightning",{pen=5}),tint={0.75,0.85,1},cast=1.1,recover=0.9,mana=14,cooldown=6,steady="standard",
    better={blast={low=2,high=3,pen=1}},more="2 to 3 more damage, 1 more penetration",
    text="Hits all enemies in a straight line up to the first wall, ignores 5 protection and interrupts anyone who is casting. If friendly fire is set to Everything, it also hits your own party."},
  ["mm:blink"] = {title="Blink",class="mm:mage",level=3,school="arcane",target="place",range=200,role="escape",
    blink=true,cast=0.25,recover=0.3,mana=10,cooldown=14,steady="stable",tint={0.6,0.75,1},
    better={range=30,cooldown=-2},more="longer range, ready 2 seconds sooner",
    text="Teleports you a short distance to a free spot that you can see."},
  -- Cleric
  ["mm:heal"] = {title="Heal",class="mm:cleric",level=1,school="divine",target="ally",range=240,role="heal",
    heal={low=11,high=17},cast=1.2,recover=0.8,mana=7,steady="standard",
    better={heal={low=3,high=3}},more="3 more health",text="Restores one person's health. It does not heal broken bones."},
  ["mm:sacred_flame"] = {title="Sacred flame",class="mm:cleric",level=1,school="divine",target="enemy",range=300,role="cantrip",
    bolt=spell("Sacred flame",5,8,"radiant",{range=300,speed=640,accuracy=12,crit=5,pen=3}),tint={1,0.9,0.5},cast=0.7,recover=0.9,mana=0,steady="stable",
    better={bolt={low=1,high=1}},more="1 more damage",
    text="A small bolt of holy fire that costs no mana."},
  ["mm:bless"] = {title="Bless",class="mm:cleric",level=1,school="divine",target="party",radius=200,role="bless",
    effect="mm:blessed",focus=3,sustained=true,cast=1.2,recover=0.6,mana=10,steady="standard",
    better={effect={accuracy=3},radius=20},more="3% more chance to hit, larger area",text="Everyone near you gets 8% more chance to hit."},
  ["mm:ward"] = {title="Ward",class="mm:cleric",level=1,school="divine",target="ally",range=220,role="protect",
    effect="mm:warded",focus=2,sustained=true,cast=0.9,recover=0.5,mana=6,steady="standard",
    better={effect={ward=1}},more="1 more protection everywhere",text="Gives one person 2 more protection on every part of the body. It does not add up with Mage armour."},
  ["mm:close_wounds"] = {title="Close wounds",class="mm:cleric",level=1,school="divine",target="ally",range=180,role="stop",fallen=true,
    close=true,cast=1.4,recover=0.8,mana=8,steady="stable",
    better={cast=-0.25,range=40,mana=-1},more="faster to cast, 1 less mana, longer range",text="Stops one person's bleeding from a distance. If they are down, this also keeps them from dying."},
  ["mm:cure_poison"] = {title="Cure poison",class="mm:cleric",level=1,school="divine",target="ally",range=180,role="cure",fallen=true,
    cure=true,cast=1.2,recover=0.8,mana=6,steady="standard",
    better={cast=-0.2,range=40,mana=-1},more="faster to cast, 1 less mana, longer range",text="Cures one person's poison. It also works on people who are down."},
  ["mm:mend_bone"] = {title="Mend bone",class="mm:cleric",level=3,school="divine",target="ally",range=60,role="ritual",
    mend=true,cast=8,recover=1.0,mana=20,steady="sensitive",
    better={cast=-1.5,mana=-3},more="1.5 seconds faster to cast, 3 less mana",text="A slow spell that heals one broken bone or concussion."},
  ["mm:sanctuary"] = {title="Sanctuary",class="mm:cleric",level=3,school="divine",target="ally",range=220,role="shelter",
    effect="mm:sanctuary",lasts=8,cast=0.6,recover=0.6,mana=12,cooldown=20,steady="standard",tint={1,0.95,0.75},
    better={lasts=1.5,cooldown=-2},more="1.5 seconds longer, ready 2 seconds sooner",
    text="For 8 seconds, one person takes 70% less damage but cannot attack."},
}
D.abilityOrder = {"mm:power_strike","mm:weapon_drill","mm:cleave","mm:second_wind","mm:shield_wall","mm:toughness","mm:shield_bash",
  "mm:ground_slam","mm:rally","mm:aimed_shot","mm:keen_eye","mm:volley","mm:hunters_mark","mm:quick_hands","mm:fleet_foot",
  "mm:spark","mm:mage_armour","mm:frost_cone","mm:flame_weapon","mm:fireball","mm:guardian","mm:haste","mm:lightning","mm:blink",
  "mm:heal","mm:sacred_flame","mm:bless","mm:ward","mm:close_wounds","mm:mend_bone","mm:cure_poison","mm:sanctuary"}

-- Creatures a spell can call. They exist as long as the caster concentrates.
D.summons = {
  ["mm:guardian"] = {name="Guardian",look="elf14",natural="mm:spirit_blade",ward=3,
    attributes={STR=12,DEX=12,CON=8,INT=6,WIS=10,CHA=6,LCK=10,PER=12}},
}

D.attributes = {"STR","DEX","CON","INT","WIS","CHA","LCK","PER"}
D.attributeNames = {STR="Strength",DEX="Dexterity",CON="Constitution",INT="Intelligence",WIS="Wisdom",CHA="Charisma",LCK="Luck",PER="Perception"}
-- A bolt trains the school it belongs to, as a weapon trains its family.
for _,def in pairs(D.abilities) do if def.bolt then def.bolt.family = def.school end end

-- ------------------------------------------------------------ ranks
D.rankMost,D.rankWords = 4,{"","II","III","IV"}
local function raised(base,more,times)
  local t = {}
  for key,value in pairs(base) do t[key] = value end
  for key,value in pairs(more) do
    if type(value) == "table" then t[key] = raised(t[key],value,times) else t[key] = (t[key] or 0)+value*times end
  end
  return t
end
local ranked = {}
--- An ability at a rank. Rank 1 is the definition above. Nobody changes what this returns.
function D.ability(id,rank)
  local def = D.abilities[id]
  if not def or not rank or rank <= 1 or not def.better then return def end
  local key = id .. rank
  if not ranked[key] then
    local better = {}
    for name,value in pairs(def.better) do if name ~= "effect" then better[name] = value end end
    local t = raised(def,better,rank-1)
    t.title = def.title .. " " .. D.rankWords[rank]
    if t.bolt then t.bolt.title = def.bolt.title end
    ranked[key] = t
  end
  return ranked[key]
end
--- What an ability of a rank puts on people.
function D.effect(id,rank,from)
  local def,better = D.effects[id],rank and rank > 1 and D.abilities[from] and D.abilities[from].better
  if not better or not better.effect then return def end
  local key = "effect " .. id .. rank
  ranked[key] = ranked[key] or raised(def,better.effect,rank-1)
  return ranked[key]
end

-- ------------------------------------------------------------ workmanship
-- How well something was made. Ordinary things say nothing. power: damage, protection and what it adds, against ordinary. hit: to
-- hit, or to block. value: price. wear: how fast it wears. Named single things have no grade.
D.grades = {
  crude      = {title="Crude",rank=-1,power=0.88,hit=-3,value=0.5,wear=1.5},
  fine       = {title="Fine",rank=1,power=1.12,hit=2,value=2.5,wear=0.8},
  superior   = {title="Superior",rank=2,power=1.25,hit=4,value=6,wear=0.65},
  masterwork = {title="Masterwork",rank=3,power=1.4,hit=6,value=14,wear=0.5},
}
-- How often each grade turns up, in a thousand. The rest is ordinary.
D.makes = {
  common={crude=150,fine=60},                      -- what ordinary enemies carry
  good={fine=300,superior=100,masterwork=10},      -- those who lead them, and the king's own
  treasure={fine=250,superior=70,masterwork=10},   -- hidden or locked away
  shop={fine=120,superior=15},                     -- what the smith gets in now and then
}
D.gradeOrder = {"crude","fine","superior","masterwork"}
function D.gradable(def) return not def.unique and (def.slot == "weapon" or def.slot == "shield" or def.cover ~= nil) end
local made = {}
--- The definition of an item as it was made: its name, value and handling. Its strength is in I.quality.
function D.made(id,grade)
  local def = D.items[id]
  local g = grade and D.grades[grade]
  if not def or not g then return def end
  local key = grade .. id
  if not made[key] then
    local t = {}
    for name,value in pairs(def) do t[name] = value end
    t.title,t.value,t.grade,t.plain = g.title .. " " .. def.title:lower(),def.value*g.value,grade,def.title
    if t.slot == "weapon" then t.accuracy = t.accuracy+g.hit
    elseif t.block then t.block = t.block+g.hit end
    if t.gain then t.gain = {} for name,value in pairs(def.gain) do t.gain[name] = value*g.power end end
    made[key] = t
  end
  return made[key]
end
D.bash = {title="Shield",type="blunt",low=4,high=8,reach=36,windup=0.35,recover=0.7,cost=0,pen=2,accuracy=6,crit=2,parry=0,family="shield"}
return D
