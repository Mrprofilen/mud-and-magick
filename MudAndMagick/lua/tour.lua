-- The guided tour: for every window a few cards that point at its real controls. A window offers its tour the first
-- time it opens, and the button above it starts it again. While a tour runs no click reaches anything below it, and at its
-- end the window is as it was. It never gives an order, changes a record or the speed of time. The texts are the same
-- for everybody, so they cannot give away what the company does not know. Which tours were offered is in prefs.lua.
local U = require("includes/mud_and_magick/window")
local Prefs = require("includes/mud_and_magick/prefs")
local Figures = require("includes/mud_and_magick/figures")
local T = U.class(0,0,0,0)
local gold,pale,dim = U.gold,U.pale,U.dim

-- ------------------------------------------------------------ what a step points at
local function around(list)
  local r
  for _,h in ipairs(list) do
    if not r then r = {h.x,h.y,h.x+h.w,h.y+h.h}
    else r = {math.min(r[1],h.x),math.min(r[2],h.y),math.max(r[3],h.x+h.w),math.max(r[4],h.y+h.h)} end
  end
  return r
end
-- Whether a control has this name. A star stands for anything, at the beginning or at the end.
local function named(label,name)
  if type(label) ~= "string" then return false end
  if name:sub(-1) == "*" then return label:sub(1,#name-1) == name:sub(1,-2) end
  if name:sub(1,1) == "*" then return label:sub(1-#name) == name:sub(2) end
  return label == name
end
-- All controls of a window with one of these names, also those that cannot be used at the moment.
local function controls(w,names)
  local list = {}
  for _,from in ipairs({w.hits or {},w.idle or {}}) do
    for _,h in ipairs(from) do
      for _,name in ipairs(names) do if named(h.label,name) then list[#list+1] = h break end end
    end
  end
  return list
end
-- The whole row in which one control stands.
local function row(name) return function(w)
  local one = controls(w,{name})[1]
  if not one then return end
  local list = {}
  for _,from in ipairs({w.hits,w.idle}) do for _,h in ipairs(from) do if h.y == one.y then list[#list+1] = h end end end
  return around(list)
end end
local function whole(w) return {w.left,w.top,w.right,w.bottom} end

-- ------------------------------------------------------------ the tours
-- Each step: its title and text, then
--   at      names of the controls it points at, or a function that returns {left, top, right, bottom}
--   box     where to point when there is no such control
--   none    what to add when the control is not there now. Without it a missing control gets the usual words
--   example draws what the control will look like when it is not there now. Without a time it only returns the place
--   page    the page of the window it belongs to
--   needs   leave the step out where the window has no control of this name
--   figure  a moving example, see figures.lua
-- {h} in a text is the key the player has for what is usually on H.
T.tours = {}
T.order = {}
-- where: how the settings open it. action: by its key. Without either it says where to find it.
local function tour(id,title,where,steps) T.order[#T.order+1] = id T.tours[id] = {title=title,where=where,steps=steps} end

tour("map","The map and the bars",{map=true},{
  {"Selecting people","Click one of your people to select them, or drag a box around several. The keys 1 to 9 select one person and {tab} selects everyone. Hold Shift and click to add someone to the selection.",figure="select"},
  {"Giving orders","Right-click to give an order to the people you selected. Right-click the ground to walk there, an enemy to attack, or a wounded friend to treat them. Hold Shift to add the order to the ones they already have.",figure="queue"},
  {"Getting out of a fight","If someone walks away from an enemy, the enemy gets a free hit on them. To avoid that, hold Alt and right-click the ground. They back away slowly and keep facing the enemy."},
  {"Your party","The bars show health in red, stamina in green and mana in blue. Click someone to select them, and click again to move the camera to them. Right-click someone to make the selected people follow them. For a list of everyone's wounds, hunger and tiredness, press {f3}.",
    at=function(s) return around(s.roster:spots(s.world)) end},
  {"Doors, chests and people","Press {e} to open a door, search a chest or talk to someone nearby. A label on the map shows what the key will do. Press {q} to drop something you carry."},
  {"Abilities","These are the abilities of the selected person. Click one or press its key to use it. Right-click an ability to let them use it automatically. It then shows an A. Spells and sweeping attacks cannot hurt your own party, unless you set friendly fire to Everything in the rules of this world.",
    at=function(s) return s.bar:area() end,example=function(s,now) return s.bar.example(now) end,
    none="This person has no abilities yet, so these two buttons are only an example. Everyone learns their first ability at level 1."},
  {"Quick slots","These four slots hold bandages, antidotes and potions. Click one or press Ctrl and its number to use it. Bandages are used automatically. Right-click a potion or an antidote if you want that for it too.",box={1074,598,1274,640}},
  {"Time","Press {space} to pause. You can still give orders to move and attack while the game is paused. The faster speeds help on long walks.",box={1040,21,1271,48}},
  {"Quick orders","{h} makes people stay where they are. {u} stops them from shooting and casting unless you order it. {,} makes them sneak, and {.} puts out their lanterns. Press the same key again to undo it. If nobody is selected, the key counts for everyone."},
  {"Money and food","The whole party shares one purse. Rations shows how many days your food will last. Everyone eats one ration a day automatically.",box={1112,660,1266,694}},
  {"Keys and settings","The most useful keys are listed here. Press {f1} to open Settings, where you can change them, adjust the text size and see any tour again.",box={12,692,1268,712}},
})
tour("inventory","Inventory",{action="inventory"},{
  {"Your items","This list shows everything your party carries and who has it. Items with a gold name are equipped. Rows with a green background are things on the ground or on a body nearby that you can take.",box={336,116,808,562}},
  {"Finding something","The buttons at the top show only one type of item. Loot shows what you can pick up here. In the second row you can group identical items, hide equipped ones or show only one person's items. You can also type part of a name into Search.",
    at={"All","Weapons","Armour","Supplies","Keys","Loot","Marked","Group items","Hide equipped","Only one","Search"}},
  {"Supplies","Take coins and supplies picks up all money, arrows and supplies nearby. Share out supplies divides them evenly between everyone close by, and only archers get arrows.",at={"Take coins and supplies","Share out supplies"}},
  {"Equipment","Click a name to see what that person has equipped and how much they carry. If someone carries too much, they get slower.",box={818,62,1266,234}},
  {"Weapon sets","Everyone can carry two sets of weapons, for example a bow and a sword. Press {x} to switch between them. With Automatic, they switch on their own during a fight.",at={"Use set 1","Use set 2","Automatic"}},
  {"Using an item","Click an item in the list to see if it is better than what this person uses now. Buttons to equip, drop or give it away appear below. Lock an item so it cannot be sold or dropped. Mark it as Junk to sell it with one click at a trader.",box={818,263,1266,646}},
})
tour("character","Character",{action="sheet"},{
  {"Attributes and skills","This side shows the person's level, experience, attributes and skills. Point at a number to read what it does.",box={336,90,744,612}},
  {"Bonuses and penalties","Click this button to see everything that makes this person stronger or weaker right now. Spells that stay active are listed below it. They use up concentration until you click End.",at={"Bonuses and penalties","End *"}},
  {"Sending someone away","This removes someone from the party. They keep their equipment, but their money stays with you. They wait at the frontier camp, and you can hire them again for a fee. You will be asked to confirm.",at={"Send *","Yes, *"},needs="Send *"},
  {"Abilities and levels","This page shows what the person can do. When they can level up, you pick a class and an ability here, and you see what will change before you confirm.",page="Abilities",at={"Abilities","Level *","Training"}},
  {"Condition","This page shows wounds and how to treat them. It also shows how well armour protects each part of the body, and whether the person is tired or hungry.",page="Condition",at={"Condition"}},
  {"Numbers and history","Numbers shows damage, accuracy and other combat values for both weapon sets. History shows how many enemies they have killed, how many people they have treated and when they gained each level.",page="Numbers",at={"Numbers","History"}},
})
tour("party","Party",{action="party"},{
  {"Everyone at a glance","This list shows everyone's health, stamina, mana, weapon and condition. People who need help are red. Click someone to select them, or right-click them to make the selected people follow them.",
    at=function(w) return around(controls(w,{"row *"})) end},
  {"Order and leader","Move the selected person up or down in the list. The first nine can be selected with the keys 1 to 9. Make leader puts them in charge, and a leader with high Charisma helps everyone else hit more often. If the leader dies, someone else takes over.",at={"Up","Down","Move to top","Make leader"}},
})
tour("orders","Orders and formation",{action="orders"},{
  {"How orders work","These orders stay active until you change them. They apply to everyone you have selected on the map. A gold button shows the current setting. If the selected people have different settings, none of the buttons is gold.",box={26,64,758,84}},
  {"Behaviour","Choose what people do when they see an enemy. Balanced works for most people. The line below the buttons explains the selected behaviour.",at={"Balanced","Aggressive","Defensive","Protect","Ranged","Skirmish","Passive"},figure="stance"},
  {"Attack first","Choose which enemy they attack first. Closest is a good choice for most people. Archers and casters is meant for people who can shoot or cast over the front line.",at=row("Closest")},
  {"Falling back","Choose how badly hurt someone has to be before they leave the fight on their own.",at=row("Below 25% health")},
  {"Following someone","Click a name, and the selected people follow that person everywhere. If their behaviour is Protect, they guard that person instead. Click Nobody to stop it.",at=row("Nobody"),figure="follow"},
  {"Orders with a key","These are the same orders you can give with the keys on the buttons. Someone who holds position stays put and does not chase enemies. With Cease fire they do not shoot or cast unless you order it.",at=row("*Hold position"),figure="hold"},
  {"Formations","Pick a shape, then press {l} to line up the selected people. Press {l} again to end the formation. Fighters stand in front, people with long weapons behind them, and archers and casters at the back.",at={"Line","Tight line","Wedge","Column","Circle","Spread","Custom"},figure="shapes"},
  {"Which way they face","You choose this on the map. Right-click where the formation should go, keep the button held and drag in the direction it should face.",figure="turn"},
  {"Changing places","Drag someone in this picture to a new place, or drop them on someone else to swap the two. To decide whether someone stands in front or behind, you can also use the buttons on the left.",box={784,92,1060,392},figure="swap"},
  {"Spacing","Choose how far apart people stand. If they stand far apart, a fire spell hits fewer of them. Below, you choose how far they may leave their place to attack.",at=row("Very wide"),figure="spacing"},
})
tour("journal","Journal",{action="journal"},{
  {"Tasks","This page lists your tasks, how deep you have been and the parties you have lost.",page="Tasks",at={"Tasks"}},
  {"Bestiary","Every type of enemy you have seen gets a page here. You learn more about them when you watch them, fight them and kill them.",page="Bestiary",at={"Bestiary"}},
  {"Log","This page lists everything that has happened since you opened this world. Click Detailed to see how the damage of each attack was worked out.",page="Log",at={"Log","Short","Detailed"}},
  {"Memorial","This page lists everyone who died, how it happened and what they achieved.",page="Memorial",at={"Memorial"}},
})
tour("atlas","Map",{atlas=true},{
  {"Places","This list shows every place you know. Click one to see its map, even if you are somewhere else.",box={156,68,320,640}},
  {"The map","The map shows what you have explored. Scroll to zoom, and drag with the right button to move it. Click a spot to move the camera there. That only works on the map of the place you are in, and your people stay where they are.",box={326,92,862,628}},
  {"What is shown","Click these buttons to hide or show things on the map. An arrow pointing up marks stairs that lead up, and one pointing down marks stairs that lead down. A filled circle is an enemy you can see now. A ring shows where you last saw one.",at={"Exits and doors","Enemies and traps","Loot and resources","Dead bodies","My marks"}},
  {"Your own marks","Click one of these, then click the map to put a mark there. If you click a mark on the map, you can add a note to it or remove it.",box={874,240,1124,410}},
})
tour("camp","Camp and rest",{action="camp"},{
  {"What you can do here","On the page Rest your party can sleep. On the other pages you can make and repair things, take items apart and harvest carcasses. Those pages have a tour of their own.",at={"Rest","Make","Repair","Take apart","Harvest"}},
  {"How long","Choose how long to rest. The longer people sleep, the more health and mana they get back and the less tired they are. Mana does not come back while they are awake.",at={"1 h","4 h","8 h","Until nightfall","Until morning"}},
  {"Keeping watch","Someone on watch notices enemies earlier, which gives the others time to wake up. In return, that person gets less sleep.",at={"Take turns","Select who","No watch","Everyone stays awake","Sleep","Stay awake"}},
  {"What the rest does","The table compares everyone now and after the rest, if nobody disturbs you. It also shows whether you have enough food.",box={336,150,1174,310}},
  {"How safe it is here","The lines below the table tell you how enemies could get in and whether you know of any nearby. A wedged door keeps animals out, and others have to break it down, which wakes everyone. Alarm bells wake everyone when enemies come.",at={"Alarm bells*","Wedge the door*"},
    none="The buttons for this appear if you have wedges or alarm bells. You can buy both from Marta at the frontier camp."},
  {"Starting the rest","Click here to rest. The time passes right away unless enemies attack. If they do, you can click Resume rest afterwards to finish it.",at={"Rest until*","Stay awake until*","Resume rest*","Wait until*"}},
})
tour("craft","Making and repairing",{action="camp",page="Make"},{
  {"Making things","This list shows what you can make and what you need for it. The number in brackets is how much you have nearby. Red means you don't have enough.",page="Make",box={336,96,1174,300}},
  {"Starting the work","The person with the most skill is already selected, but you can pick someone else above. Click Start to keep playing while they work, or click the second button to skip ahead until it is done. If you send them somewhere, the work stops.",page="Make",at={"Start","Start and wait until it is done"}},
  {"Repairs","You can repair damaged gear with the material it is made of, such as wood, cloth, leather scraps or scrap iron. This only works up to a point. A smith can repair it completely.",page="Repair",at={"Repair"}},
  {"Taking apart","You can take spare items apart to get materials. The item is destroyed. Equipped, locked and favourite items are not listed, so you cannot lose them by accident.",page="Take apart",at={"Take apart","All junk"}},
  {"Harvesting","Some carcasses have a rare part, such as a wolf heart. You only get one try to cut it out, and after a few hours it is spoiled.",page="Harvest",at={"Harvest"}},
})
tour("settings","Settings",{action="settings"},{
  {"Keys","Click a key, then press the new one. If another action already uses that key, the two actions swap keys. Click Reset all keys to go back to the default keys.",page="Keys",box={336,98,1266,652}},
  {"Display","Change the text size and choose what is shown on the map. You can also choose whether chances are shown in words, as exact numbers or not at all.",page="Display",box={336,98,1266,410}},
  {"Alerts and saving","Choose when the game slows down or pauses automatically, and how often it saves.",page="Alerts",box={336,98,1266,340}},
  {"This world","Change the name and the rules of this world. You can do this at any time, and your other worlds are not affected. With friendly fire on Arrows only, an arrow can hit a friend who is in the way, but spells and sweeping attacks cannot.",page="World",box={336,98,1266,590}},
  {"Tours","Click a tour to see it again. You can also turn off the question that appears when you open a window for the first time.",page="Tours",at={"Tours"}},
})
-- The rest only open where there is something to do. The settings say where. The bed at the inn and somebody who stayed
-- at the healer have none, because those pages say it all.
tour("look","A closer look",{hint="Hold Alt and click someone"},{
  {"A closer look","This window shows what you know about someone, and what makes them stronger or weaker right now. You learn more about an enemy when you watch it and fight it.",at=whole},
})
tour("choice","Doors, prisoners and crates",{hint="Use a locked door or a crate"},{
  {"What you can do","Each button is something the person named at the top can try, and beside it you see how likely it is to work. You cannot use the grey ones right now, and the text says why. If someone else is better at it, a button to send them appears. Press Escape to leave without doing anything.",at=whole},
})
tour("trap","Traps",{hint="Use a trap you have found"},{
  {"Getting past a trap","If you disarm it, you can keep its parts, but a bad failure sets it off. You can throw a stone to set it off from a distance, ideally when an enemy stands on it. Smashing it is loud and can hurt you. You can also just walk around it.",at=whole},
})
tour("site","Fountains and graves",{hint="Use a fountain or a grave"},{
  {"Look before you choose","Some of these choices cannot be undone. Try to find out more first. Everyone in the party can try each way of doing that once.",at=whole},
})
tour("stairs","Ways down",{hint="Use stairs that lead down"},{
  {"Before you go down","This window shows where the stairs lead and what you know about that floor. If you have been there or found a map, you can look at it here before you go.",at=whole},
})
tour("gathering","Gathering",{hint="Use herbs, wood or ore"},{
  {"Gathering","Click names to choose who helps. More people finish sooner. Then choose how much to take and click Start. They work while you keep playing, and they stop if they are attacked.",at=whole},
})
tour("trade","Buying and selling",{hint="Talk to a trader"},{
  {"Services","These buttons show what this person offers. An exclamation mark on Work means they have a task for you.",at={"Buy","Sell","Repair","Treat","Bed","Work","Work !"}},
  {"Buying","Click an item to see if it is better than what the selected person uses now. The button to buy it shows the price. The person in your party who gets the best prices does the bargaining automatically.",page="Buy",needs="Buy",box={336,96,776,540}},
  {"Selling","This list shows what the trader would buy from you. Items with a gold name are equipped, and locked items cannot be sold. Hold Ctrl and click to select several items, or hold Shift and click to select everything in between. If you marked items as junk, a button to sell them all appears at the bottom.",page="Sell",needs="Sell",box={336,96,776,540}},
})
tour("repair","Repairs at the smith",{hint="Talk to the smith"},{
  {"Repairs","Badly damaged weapons and armour are weaker. The smith makes them as good as new. Click an item to see the price, or click Repair all.",box={336,96,776,540}},
})
tour("healer","The healer",{hint="Talk to the healer"},{
  {"Treatment","Pay to heal someone's health, wounds, poison and broken bones right away.",at={"Treat *"},none="Nobody needs treatment right now."},
  {"Staying here","Someone who is hurt can stay here for free and recover over time while the others go on. They keep their items. You can pick them up here at any time, even if they are not fully healed yet.",at={"Stay here","Take *"},none="The button appears next to people who are hurt."},
})
tour("work","Tasks",{hint="Talk to someone with a task"},{
  {"Tasks","This page shows what they need, what they pay and how far you have got. Accept the task here, and come back when it is done to get your reward.",at=whole},
})
tour("hire","Hiring",{hint="Talk to someone you can hire"},{
  {"Before you hire","Check their attributes, skills, traits and equipment. Green numbers are well above average and red ones well below. You only pay the price once, and there are no wages.",at=whole},
})
-- The main menu draws these itself, see menu.lua. Its buttons are found by their words.
-- needs: leave the step out where the page has none of these buttons.
T.menu = {
  main={
    {"Start playing","Click here to continue your last world from where you saved. If you don't have a world yet, this creates one and starts the game.",at={"play"}},
    {"Worlds","Click Worlds to see all your worlds, create a new one or delete one.",at={"WORLDS"}},
    {"Mods and options","Click Mods to turn mods on or off, or Options to change the settings of the base game. Mud and Magick has its own settings for keys, text size and alerts. Press {f1} while you play to open them.",at={"MODS","OPTIONS"}},
  },
  worlds={
    {"Your worlds","Click Play to open a world. The main menu always continues the world you played last.",at={"PLAY","TRY TO OPEN"},needs={"PLAY","TRY TO OPEN"}},
    {"Deleting a world","Click Delete to remove a world. You will be asked to confirm, and a backup is kept in the save folder.",at={"DELETE"},needs={"DELETE"}},
    {"More worlds","You have more worlds than fit on this page. Click Up or Down to scroll through them.",at={"UP","DOWN"},needs={"UP","DOWN"}},
  },
  new={
    {"Name and seed","You can leave both empty. The seed decides what the map looks like and who you meet. If you use the same seed and the same rules again, you get the same world.",at={"name","seed"}},
    {"Rules","Pick a set of rules at the top, or change each rule separately. You can still change them while you play, in Settings on the page This world.",box={38,226,1240,574}},
    {"Start playing","Click Create and start to create the world and start playing. Click Back to go back to your worlds.",at={"CREATE AND START","BACK"}},
  },
}

--- Which tour belongs to a window as it is now. nil: none.
function T.which(name,w)
  if name == "map" then return "map" elseif name == "panel" then return "inventory" elseif name == "sheet" then return "character"
  elseif name == "roster" then return "party" elseif name == "options" then return "settings"
  elseif name == "orders" or name == "journal" or name == "atlas" or name == "look" then return name
  elseif name == "rest" then return w.node and "gathering" or w.page == "Rest" and "camp" or "craft"
  elseif name == "choice" then return (w.kind == "stairs" or w.kind == "trap" or w.kind == "site") and w.kind or "choice"
  elseif name == "market" then
    local with = w.host.world().people[w.with]
    if with and with.patient then return nil end
    return ({Hire="hire",Buy="trade",Sell="trade",Repair="repair",Treat="healer",Work="work"})[w.page]
  end
end

-- ------------------------------------------------------------ shared with the main menu
--- The text of a step with the player's own keys.
function T.words(text) return (text:gsub("{(.-)}",function(key) return Prefs.label(key) end)) end
--- Lines that fit into this width.
function T.lines(text,font,width)
  local list,now = {},nil
  for word in text:gmatch("%S+") do
    local more = now and now .. " " .. word or word
    if now and font:getWidth(more) > width then list[#list+1],now = now,word else now = more end
  end
  list[#list+1] = now
  return list
end
--- Where a card of this size goes, inside l, t, r, b and beside what it points at. Without room it hides as little as possible.
function T.spot(at,w,h,l,t,r,b)
  if not at then return math.floor((l+r-w)/2),math.floor((t+b-h)/2) end
  local mx,my = math.max(l,math.min(r-w,(at[1]+at[3]-w)/2)),math.max(t,math.min(b-h,(at[2]+at[4]-h)/2))
  local best,least
  for _,p in ipairs({{mx,at[4]+12},{mx,at[2]-h-12},{at[3]+12,my},{at[1]-w-12,my},{r-w,b-h},{l,b-h},{r-w,t},{l,t}}) do
    if p[1] >= l and p[1]+w <= r and p[2] >= t and p[2]+h <= b then
      local over = math.max(0,math.min(at[3],p[1]+w)-math.max(at[1],p[1]))*math.max(0,math.min(at[4],p[2]+h)-math.max(at[2],p[2]))
      if not least or over < least then best,least = p,over end
    end
  end
  best = best or {r-w,b-h}
  return math.floor(best[1]),math.floor(best[2])
end
function T.seen(id) return Prefs.data.tours.seen[id] == true end
--- Notes that a tour was offered or taken. In its own file, so it holds in every world.
function T.note(id)
  if T.seen(id) then return end
  Prefs.data.tours.seen[id] = true
  Prefs.save()
end

-- ------------------------------------------------------------ in the expedition
--- host: showing() the name and object of the open window, or "map" and the session. danger(), say(text), mouse().
function T.new(host) return setmetatable({host=host,hits={},idle={}},T) end

local transient = {host=true,hits=true,tips=true,idle=true,preview=true,seen=true}
-- Everything a window has chosen and turned to, so that it can be put back.
local function remember(w) local kept = {} for k,v in pairs(w) do if not transient[k] then kept[k] = v end end return kept end
local function putBack(w,kept)
  local open,bottom = w.open,w.bottom
  for k in pairs(w) do if not transient[k] and kept[k] == nil then w[k] = nil end end
  for k,v in pairs(kept) do w[k] = v end
  w.open,w.bottom = open,bottom
end

--- Starts the tour of the open window. Returns false if that is another one.
function T:begin(id)
  local name,w = self.host.showing()
  if not name or T.which(name,w) ~= id then return false end
  if self.id then self:finish() end
  self.offer = nil
  if name ~= "map" then
    w.popup,w.catch,w.grab = nil,nil,nil
    -- The atlas commits a draft on Enter. Suspend editing without writing to the world.
    if name ~= "atlas" then w.typing = nil end
    self.kept = remember(w)
    w.typing = nil
  end
  self.id,self.w,self.i,self.steps = id,w,0,{}
  for _,step in ipairs(T.tours[id].steps) do
    if not step.needs or #controls(w,{step.needs}) > 0 then self.steps[#self.steps+1] = step end
  end
  T.note(id)
  self:go(1)
  return true
end
function T:go(i)
  if i > #self.steps then return self:finish() end
  self.i = math.max(1,i)
  local page,w = self.steps[self.i].page,self.w
  if page and w.page ~= page then w.page,w.scroll,w.chosen,w.worker,w.item = page,0,nil,nil,nil end
end
function T:finish()
  if self.kept and self.w.open then putBack(self.w,self.kept) end
  self.id,self.w,self.steps,self.i,self.kept,self.hits = nil,nil,nil,nil,nil,{}
end

--- Once a frame before the windows are drawn: ends a tour whose window is gone, and offers a new one.
function T:update()
  local name,w = self.host.showing()
  local id = name and T.which(name,w)
  if self.id and (id ~= self.id or w ~= self.w) then
    if w == self.w and id then self.kept = nil end   -- the same window was turned to something else on purpose
    self:finish()
  end
  if not Prefs.data.tours.offer then self.offer = nil end
  if self.last ~= id then
    self.last,self.offer = id,nil
    if id and Prefs.data.tours.offer and not T.seen(id) then
      self.offer = id
      if id ~= "map" then T.note(id) end   -- the map waits for an answer
    end
  end
end

-- What the step points at, and whether it is missing.
function T:target()
  local step,w = self.steps[self.i],self.w
  local at
  if type(step.at) == "function" then at = step.at(w) elseif step.at then at = around(controls(w,step.at)) end
  local missing = step.at ~= nil and at == nil
  if missing and step.example then at = step.example(w) end
  return at or step.box,missing
end

-- The offer above a window, or the button that starts its tour again.
function T:strip(w)
  local x,y = w and w.left or 8,26
  if self.offer then
    local wide = 24
    for _,s in ipairs({"First time here?","Show me around","No, thanks","Turn off tours"}) do wide = wide+daFont:getWidth(s)+20 end
    x = math.min(x,1030-wide)
    local g = love.graphics
    g.setColor(0.05,0.075,0.08,0.96) g.rectangle("fill",x,y-2,wide,24,4)
    g.setColor(gold) g.setLineWidth(1) g.rectangle("line",x,y-2,wide,24,4)
    self:text("First time here?",x+10,y+2,gold)
    x = x+daFont:getWidth("First time here?")+22
    local id = self.offer
    x = self:button("Show me around",x,y,function() self:begin(id) end,true)
    x = self:button("No, thanks",x,y,function() T.note(id) self.offer = nil end)
    self:button("Turn off tours",x,y,function()
      self.offer,Prefs.data.tours.offer = nil,false
      Prefs.save()
      self.host.say("Tours are off now. You can still start one with the Tour button above a window or in Settings")
    end)
  elseif w then
    local id = self.last
    self:button("Tour",math.min(x,960),y,function() self:begin(id) end)
  end
end

function T:draw()
  self.hits,self.idle = {},{}
  local name,w = self.host.showing()
  if not name or not self.last then return end
  love.graphics.setFont(daFont)
  if not self.id then return self:strip(name ~= "map" and w or nil) end
  local g,font,step = love.graphics,daFont,self.steps[self.i]
  local at,missing = self:target()
  -- All but the target steps back. Who stops time first can take their time.
  g.setColor(0,0,0,0.5)
  if at then
    at = {math.max(2,at[1]-5),math.max(2,at[2]-4),math.min(1278,at[3]+5),math.min(718,at[4]+4)}
    g.rectangle("fill",0,0,1280,at[2]) g.rectangle("fill",0,at[4],1280,720-at[4])
    g.rectangle("fill",0,at[2],at[1],at[4]-at[2]) g.rectangle("fill",at[3],at[2],1280-at[3],at[4]-at[2])
    g.setColor(gold[1],gold[2],gold[3],0.75+0.25*math.sin(love.timer.getTime()*4)) g.setLineWidth(2)
    g.rectangle("line",at[1],at[2],at[3]-at[1],at[4]-at[2],4)
  else g.rectangle("fill",0,0,1280,720) end
  local high,width = math.max(16,font:getHeight()+1),Figures.width+24
  local lines = T.lines(T.words(step[2]),font,width-24)
  local notes = {}
  if missing then notes = T.lines(T.words(step.none or "You cannot see this right now."),font,width-24) end
  if missing and step.example then step.example(self.w,love.timer.getTime()) end
  g.setFont(font)
  local danger,running = self.host.danger(),Theatre.time.speed > 0
  local h = 40+(#lines+#notes)*high+(#notes > 0 and 4 or 0)+(step.figure and Figures.height+10 or 0)+(running and high+4 or 0)+66
  local x,y = T.spot(at,width,h,8,54,1272,652)
  g.setColor(0.05,0.075,0.08,1) g.rectangle("fill",x,y,width,h,5)
  g.setColor(gold) g.setLineWidth(1.5) g.rectangle("line",x,y,width,h,5)
  self.card = {x,y,x+width,y+h}
  self:text(step[1],x+12,y+10,gold)
  self:text(self.i .. " of " .. #self.steps,x+width-92,y+10,dim,80,"right")
  local ty = y+34
  for _,s in ipairs(lines) do self:text(s,x+12,ty) ty = ty+high end
  if #notes > 0 then ty = ty+4 for _,s in ipairs(notes) do self:text(s,x+12,ty,dim) ty = ty+high end end
  if step.figure then
    Figures.draw(step.figure,x+12,ty+6,love.timer.getTime())
    g.setFont(font)
    ty = ty+Figures.height+10
  end
  if running then self:text(danger and T.words("Enemies are close! Press {space} to pause.") or T.words("The game is still running. Press {space} to pause."),x+12,ty+4,danger and U.bad or dim) end
  local by = y+h-50
  local bx = self:button("Back",x+12,by,self.i > 1 and function() self:go(self.i-1) end or nil)
  self:button(self.i < #self.steps and "Next" or "Done",bx,by,function() self:go(self.i+1) end,true)
  if self.i < #self.steps then self:button("End the tour",x+width-12-font:getWidth("End the tour")-16,by,function() self:finish() end) end
  local pause,hints = Prefs.data.keys.pause,{}   -- a key that pauses the game does not lead through the tour
  if pause ~= "return" then hints[1] = self.i < #self.steps and "Enter: next" or "Enter: done" end
  if self.i > 1 and pause ~= "backspace" then hints[#hints+1] = "Backspace: back" end
  hints[#hints+1] = "Escape: end tour"
  self:text(table.concat(hints,"     "),x+12,y+h-24,dim)
end

--- A click. Returns true when it went to the tour, which while one runs is always so.
function T:press(x,y,button)
  if button == 1 then
    for _,h in ipairs(self.hits) do
      if x >= h.x and x <= h.x+h.w and y >= h.y and y <= h.y+h.h then h.fn() return true end
    end
  end
  return self.id ~= nil
end
T.keys = {["return"]=1,kpenter=1,backspace=-1,escape=0}
--- A key while a tour runs. All others mean what they always mean.
function T:key(key,repeated)
  if key == Prefs.data.keys.pause then return false end
  local by = self.id and T.keys[key]
  if not by then return false end
  if by == 0 then self:finish() elseif not repeated then self:go(self.i+by) end
  return true
end
return T
