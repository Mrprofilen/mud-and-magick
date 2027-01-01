-- The main menu, drawn through QuarterMaster's QM.UI in place of the game's own page.
local ID = "mud_and_magick"
local VERSION = "0.10.1 alpha"   -- testers report it. tools/release.py compares it with qm.toml and mod.json
local U = QM.UI
local UI = require("includes/trenchUI")
local Chrome = require("includes/menuChrome")
local Intro = require("includes/menuIntro")
local Main = require("includes/mainMenu")
local dispatch = require("includes/menuDispatch")
local g = love.graphics
local white,grey,black = {249,248,242},{205,205,194},{7,8,8}
local wine,ember,gold = {100,21,21},{200,58,54},UI.brass
local CX,CY,R = 930,336,226   -- the summoning circle

-- ------------------------------------------------------------ what is saved
local saved,drawnAt,problem
local function read(n)
  local W = require("includes/mud_and_magick/world")
  local ok,record = pcall(require("includes/mud_and_magick/checkpoint").read,n)
  if not ok then return {broken=true,title="World cannot be opened",text=tostring(record),label="TRY TO OPEN",people={}} end
  if not record then
    return {title="A new expedition",text="Start alone in a frontier camp, hire a party and fight through the five floors of Blackroot Cavern, or see how deep you can get in the endless Hollowdeep.",
      label="BEGIN EXPEDITION",people={}}
  end
  local world,people = record.world,{}
  for _,id in ipairs(W.party(world)) do
    local p = world.people[id]
    people[#people+1] = {name=p.name,line=p.state == "down" and "down" or require("includes/mud_and_magick/nature").line(p)}
  end
  if #W.party(world,true) == 0 and #W.patients(world) > 0 then
    return {name=world.name,place=W.places[world.active].title,title="Your party has fallen",text="You continue with the people who stayed at the frontier camp.",time=W.time(world),
      label="CONTINUE WITH THEM",people={}}
  end
  if #W.party(world,true) == 0 then
    return {name=world.name,place=W.places[world.active].title,title="Your party has fallen",text="The world stays as it is, and you continue with a new party.",time=W.time(world),
      label="START A NEW PARTY",people={}}
  end
  return {name=world.name,place=W.places[world.active].title,title=W.places[world.active].title,time=W.time(world),label="CONTINUE EXPEDITION",people=people}
end
local function refresh()
  local ok,result = pcall(function() return read(MudMagick.world()) end)
  saved = ok and result or {title="Your world",text="Something went wrong while reading your save.",label="TRY TO OPEN",people={}}
  if not ok then print("[Mud and Magick] " .. tostring(result)) end
end

-- ------------------------------------------------------------ buttons, for the mouse and the keyboard
local doomed,removed   -- the world that may be deleted, and what became of the last one
local view,worlds,first,draft,writing = "main",{},1,nil,nil   -- the page, its list and where that begins, a new world, and where one writes
local focus,mouseX,mouseY,lastHot
-- The guided tour of a page: how far it is, whether the page offers it for the first time, and where everything was drawn.
local Tour,touring,offered,places = nil,nil,nil,{}
-- unasked: the page only starts afresh. Otherwise the player has chosen something, and the offer of the tour is answered.
local function show(name,unasked)
  if offered and places.TOUR and not unasked then Tour.note("menu" .. view) end
  view,writing,MudMagick.write,problem,focus,touring,offered = name,nil,nil,nil,nil,nil,nil
end
-- needs: leave the step out where the page has none of these buttons.
local function steps()
  local list = {}
  for _,step in ipairs(Tour.menu[view] or {}) do
    local there = not step.needs
    for _,name in ipairs(step.needs or {}) do there = there or places[name] ~= nil end
    if there then list[#list+1] = step end
  end
  return list
end
local function guide()
  Main.selectSound()
  Tour.note("menu" .. view)
  writing,MudMagick.write,focus,touring = nil,nil,nil,1
end
local function go(by)
  touring,focus = touring+by,nil
  if touring > #steps() then touring = nil elseif touring < 1 then touring = 1 end
end
-- For finding a button by its words. Several with the same words count together.
local function place(name,x,y,w,h) places[name] = places[name] or {} table.insert(places[name],{x,y,x+w,y+h}) end
-- fn opens an expedition and returns whether that worked.
local function start(fn)
  if Intro.blocked() then return end
  Main.selectSound()
  problem = nil
  if fn() then drawnAt = nil show("main")   -- read the save again on return, however short the visit
  else problem = ProfileStore.notice or "The world could not be opened." end
end
local function launch() start(MudMagick.open) end
local function browse()
  removed = nil
  Main.selectSound()
  worlds = {}
  for i,n in ipairs(require("includes/mud_and_magick/checkpoint").list()) do
    local ok,row = pcall(read,n)
    worlds[i] = ok and row or {broken=true,text=tostring(row)}
    worlds[i].n = n
  end
  first = 1
  show("worlds")
end
local play = {x=38,y=500,w=430,h=62,run=launch}
local more = {x=480,y=500,w=150,h=62,title="WORLDS",run=browse,low=8}
local mods = {x=912,y=17,w=159,h=50,id="menu_mods",title="MODS",icon="box"}
local options = {x=1083,y=17,w=159,h=50,id="menu_options",title="OPTIONS",icon="gear"}
local wiki = {x=755,y=616,w=150,h=48,id="menu_wiki",title="MNB WIKI"}
local discord = {x=915,y=616,w=178,h=48,id="menu_discord",title="MNB DISCORD"}
local quit = {x=1103,y=616,w=139,h=48,id="pause_yes",title="QUIT",red=true}
local store = {x=1103,y=616,w=139,h=48,id="menu_buy",title="GET FULL GAME"}
local lead = {x=642,y=500,w=120,h=62,title="TOUR",low=8,run=function() guide() end}
local order = {play,more,mods,options,wiki,discord,quit,lead}

local function hot(b)
  if touring and not b.tour then return false end   -- nothing below the tour can be pressed
  local on = U.hit(b.x,b.y,b.w,b.h,b.run and {run=b.run} or {id=b.id})
  if focus then return order[focus] == b end
  return on
end

-- Where somebody writes the name or the seed of a new world.
local function write(id)
  writing,focus = id,nil
  MudMagick.write = function(text) if not text:find("%c") and #draft[writing]+#text <= 24 then draft[writing] = draft[writing] .. text end end
end
local function key(name,_,repeated)
  if Intro.blocked() then return false end
  if touring then   -- every key stays with the tour
    local by = require("includes/mud_and_magick/tour").keys[name]
    if by == 0 then touring = nil elseif by and not repeated then go(by) end
    return true
  end
  if writing then   -- every key belongs to the text
    if name == "backspace" then draft[writing] = draft[writing]:gsub("[%z\1-\127\194-\244][\128-\191]*$","")
    elseif name == "tab" then write(writing == "name" and "seed" or "name")
    elseif name == "return" or name == "kpenter" or name == "escape" then writing,MudMagick.write = nil,nil end
    return true
  end
  if name == "escape" and view ~= "main" then
    if view == "new" or view == "delete" then browse() else show("main") end
    focus = nil
    return true
  end
  local confirm = name == "return" or name == "kpenter" or name == "space"
  local back = name == "left" or name == "up" or name == "tab" and love.keyboard.isDown("lshift","rshift")
  if confirm then
    if focus and not repeated then
      local b = order[focus]
      if b.run then b.run() else Main.activate(b.id) end
    end
    return true
  elseif back or name == "right" or name == "down" or name == "tab" then
    focus = focus and (focus-1+(back and -1 or 1))%#order+1 or 1
    mouseX,mouseY = love.mouse.getPosition()
    return true
  end
  return false
end

-- ------------------------------------------------------------ drawing
local sigils,embers = {},{}
do   -- a generator of its own, so the game's random numbers stay as they are
  local random = love.math.newRandomGenerator(7)
  local grid = {{-.6,-1},{.6,-1},{-.6,0},{.6,0},{-.6,1},{.6,1},{0,-.5},{0,.5}}
  for i=1,28 do
    local left,line = {unpack(grid)},{}
    for _=1,4 do
      local p = table.remove(left,random:random(#left))
      line[#line+1],line[#line+2] = p[1]*10,p[2]*10
    end
    sigils[i] = line
  end
  for i=1,46 do embers[i] = {x=random:random()*620+620,at=random:random(),speed=.035+random:random()*.06,sway=random:random()*6.3,size=.8+random:random()*1.5} end
end

local function circle(now)
  for i=9,1,-1 do UI.color(ember,7) g.circle("fill",CX,CY,R*(.25+i*.13)) end
  local glow = .8+.2*math.sin(now*.9)
  g.push()
  g.translate(CX,CY)
  g.rotate(now*.035)
  for _,ring in ipairs({{1,3},{.955,1.2},{.79,1.8}}) do
    UI.color(gold,85*glow)
    g.setLineWidth(ring[2])
    g.circle("line",0,0,R*ring[1],96)
  end
  g.setLineWidth(1.4)
  for i,line in ipairs(sigils) do
    g.push()
    g.rotate((i-.5)*2*math.pi/28)
    g.translate(0,-R*.873)
    UI.color(gold,(70+60*math.max(0,math.sin(now*.8-i*.45)))*glow)
    g.line(line)
    g.pop()
  end
  g.rotate(-now*.07)
  local star = {}
  for i=0,6 do
    local a = i*3*2*math.pi/7-math.pi/2
    star[#star+1],star[#star+2] = math.cos(a)*R*.79,math.sin(a)*R*.79
  end
  g.setLineWidth(1.8)
  UI.color(ember,120*glow)
  g.polygon("line",star)
  g.pop()
end

local function backdrop(now)
  UI.rect(0,0,1280,720,{15,16,15})
  UI.fade(0,590,1280,-420,{74,50,28},70)       -- a low light over the mud
  circle(now)
  for _,e in ipairs(embers) do
    local t = (e.at+now*e.speed)%1
    UI.color({255,150+60*(1-t),80},210*math.sin(t*math.pi))
    g.circle("fill",e.x+14*math.sin(now*.7+e.sway),590-t*480,e.size)
  end
  UI.fade(0,0,760,720,black,215,true)
end

local function icon(kind,x,y,c)
  g.push("all")
  g.translate(x,y)
  UI.color(c)
  g.setLineWidth(2)
  if kind == "box" then
    g.polygon("line",0,-12,11,-6,11,6,0,12,-11,6,-11,-6)
    g.line(-11,-6,0,0,11,-6)
    g.line(0,0,0,12)
  else
    g.circle("line",0,0,9)
    g.circle("line",0,0,3)
    for _=1,8 do g.rotate(math.pi/4) g.rectangle("fill",-2,-13,4,5) end
  end
  g.pop()
end

local function button(b)
  if b.title ~= "" then place(b.title,b.x,b.y,b.w,b.h) end
  local on = hot(b)
  UI.rect(b.x,b.y,b.w,b.h,on and wine or b.red and {52,25,24} or {32,34,32},240)
  UI.fade(b.x,b.y,b.w,b.h,white,on and 30 or 12)
  UI.frame(b.x,b.y,b.w,b.h,on and gold or b.red and {139,60,49} or {79,79,69})
  if b.icon then
    local left = b.x+math.floor((b.w-UI.font(21):getWidth(b.title)-39)/2)
    icon(b.icon,left+13,b.y+25,on and white or gold)
    UI.text(b.title,left+39,b.y+12,b.w,UI.font(21),white)
  else
    U.text(b.title,b.x+8,b.y+12+(b.low or 0),b.w-16,20,on and white or UI.cream,"center")
  end
  return on and b
end

local function playButton()
  local on = hot(play)
  local x,y,w,h = play.x,play.y,play.w,play.h
  place("play",x,y,w,h)
  UI.rect(x-2,y+3,w+4,h+2,black,170)
  UI.rect(x,y,w,h,on and {150,36,32} or wine)
  UI.fade(x,y,w,h,white,on and 44 or 18)
  UI.frame(x,y,w,h,on and gold or {184,77,55})
  UI.rect(x,y+h-4,w,4,on and gold or ember)
  UI.text(saved.label,x+22,y+12,w-70,UI.font(30),white)
  UI.color(on and white or gold)
  g.setLineWidth(3)
  local ax = x+w-34+(on and 4 or 0)
  g.line(ax,y+22,ax+9,y+31,ax,y+40)
  g.setLineWidth(1)
  return on and play
end

-- ------------------------------------------------------------ the list of worlds, and a new one
-- The buttons of these pages are made anew for each frame and get the keyboard in the order they are drawn in.
local over
local function press(b)
  if not touring or b.tour then order[#order+1] = b end
  b.low = b.low or b.h < 40 and -6 or 0
  over = button(b) or over
end
local function pick(list,now,x,y,set)
  for _,v in ipairs(list) do
    local w = UI.font(20):getWidth(v[2])+26
    press({x=x,y=y,w=w,h=32,title=v[2],run=function() Main.selectSound() set(v[1]) end})
    if v[1] == now then UI.rect(x,y+29,w,3,gold) end
    x = x+w+6
  end
  return x
end
local many = 5
local function crew(w) return #w.people == 0 and "nobody left" or #w.people == 1 and w.people[1].name or w.people[1].name .. " and " .. #w.people-1 .. " more" end
local function listed()
  UI.text("YOUR WORLDS",38,104,600,UI.font(34),white)
  UI.text("Each has its own people, map, rules and saves.",38,148,700,UI.font(16,true),UI.muted)
  local here = MudMagick.world()
  if #worlds == 0 then UI.text("You have no worlds yet. Click New world to create one.",38,200,600,UI.font(20),grey) end
  for i=first,math.min(#worlds,first+many-1) do
    local w,y = worlds[i],180+(i-first)*76
    UI.rect(38,y,860,68,{24,26,24},235)
    UI.text(w.broken and "World " .. w.n .. " cannot be read" or w.name,54,y+8,420,UI.font(22),w.broken and UI.rust or white)
    if w.n == here then UI.text("last played",480,y+12,140,UI.font(15,true),gold) end
    UI.text(w.broken and (w.text:match("^.-%.") or w.text):sub(1,90) or w.place .. ", " .. w.time .. ", " .. crew(w),
      54,y+39,575,UI.font(15,true),UI.muted)
    local n = w.n
    press({x=756,y=y+10,w=130,h=48,title=w.broken and "TRY TO OPEN" or "PLAY",run=function() start(function() return MudMagick.open(n) end) end})
  end
  local function turn(by) first,focus = math.max(1,first+by),nil end
  if first > 1 then press({x=910,y=180,w=110,h=48,title="UP",run=function() turn(-many) end}) end
  if first+many <= #worlds then press({x=910,y=490,w=110,h=48,title="DOWN",run=function() turn(many) end}) end
  press({x=1040,y=180,w=200,h=56,title="NEW WORLD",run=function() Main.selectSound() draft = {name="",seed="",usual=MudMagick.unnamed(),rules=require("includes/mud_and_magick/rules").copy()} show("new") end})
  press({x=1040,y=250,w=200,h=48,title="BACK",run=function() Main.selectSound() show("main") end})
  for i=first,math.min(#worlds,first+many-1) do   -- last for the keyboard
    local w = worlds[i]
    press({x=638,y=190+(i-first)*76,w=106,h=48,title="DELETE",red=true,run=function() Main.selectSound() doomed = w show("delete") end})
  end
  if #worlds > 0 then press({x=1040,y=310,w=200,h=48,title="TOUR",run=guide}) end
  if removed then UI.text(removed,38,562,1200,UI.font(15,true),gold) end
end
-- One more question before a world goes. Keeping it comes first, and nothing here lies where the button before it was.
local function leaving()
  local w = doomed
  local name = w.broken and "World " .. w.n or w.name
  UI.text("DELETE THIS WORLD?",38,104,800,UI.font(34),white)
  UI.rect(38,180,860,68,{24,26,24},235)
  UI.text(name,54,188,800,UI.font(22),w.broken and UI.rust or white)
  UI.text(w.broken and "This world cannot be read." or w.place .. ", " .. w.time .. ", " .. crew(w),54,219,820,UI.font(15,true),UI.muted)
  UI.text("This deletes its people, map and progress. Your other worlds are not affected.",38,272,860,UI.font(16,true),UI.cream)
  UI.text("A backup is kept in the save folder. To get the world back, you have to rename the backup files yourself.",38,296,860,UI.font(16,true),UI.muted)
  press({x=38,y=350,w=220,h=56,title="KEEP IT",run=function() browse() end})
  press({x=278,y=350,w=220,h=56,title="DELETE",red=true,run=function()
    if Intro.blocked() then return end
    local ok,said = MudMagick.erase(w.n)
    browse()
    refresh()   -- the front page may show another world now
    if ok then removed = name .. " was deleted. A backup is in the save folder: " .. table.concat(said," and ") .. "."
    else removed = name .. " was not deleted. " .. tostring(said) .. "." end
  end})
end
local function created()
  local Rules = require("includes/mud_and_magick/rules")
  UI.text("A NEW WORLD",38,100,600,UI.font(34),white)
  local function field(id,title,empty,x,w)
    UI.text(title,x,152,w,UI.font(16,true),UI.muted)
    local b = {x=x,y=174,w=w,h=36,title="",run=function() write(id) end}
    press(b)
    place(id,x,174,w,36)
    if writing == id then UI.frame(x,174,w,36,gold) end
    local s = writing == id and draft[id] .. "_" or draft[id]
    UI.text(s ~= "" and s or empty,x+10,181,w-20,UI.font(18),s ~= "" and white or UI.muted)
  end
  field("name","Name (optional)",draft.usual,38,380)
  field("seed","Seed (optional, a number or text)","random",440,380)
  local name = Rules.name(draft.rules)
  local mine = require("includes/mud_and_magick/prefs").data.rules
  local list = {}
  for i,p in ipairs(Rules.presets) do list[i] = {p[1],p[2]} end
  if mine then list[#list+1] = {"mine","My rules"} if name == "custom" and Rules.same(mine,draft.rules) then name = "mine" end end
  UI.text("Rules",38,232,180,UI.font(18),gold)
  local x = pick(list,name,230,226,function(id)
    if id == "mine" then draft.rules = Rules.copy(mine) return end
    for _,p in ipairs(Rules.presets) do if p[1] == id then draft.rules = Rules.copy(p[3]) end end
  end)
  place("rules",230,226,x-236,35)
  if name == "custom" then UI.text("Custom",x+10,232,120,UI.font(18),gold) end
  for i,def in ipairs(Rules.list) do
    local y = 272+(i-1)*50
    UI.text(def.title,38,y+6,190,UI.font(18),white)
    x = pick(def.values,draft.rules[def.id],230,y,function(v) draft.rules[def.id] = v end)
    UI.text(def.text,500,y+8,740,UI.font(14,true),UI.muted)
  end
  press({x=870,y=163,w=230,h=52,title="CREATE AND START",run=function()
    start(function() return MudMagick.begin({name=draft.name:find("%S") and draft.name or nil,seed=Rules.seed(draft.seed),rules=draft.rules}) end)
  end})
  press({x=1112,y=163,w=128,h=52,title="BACK",run=function() browse() end})
  press({x=1112,y=100,w=128,h=48,title="TOUR",run=guide})
end

-- One card of the tour over the page, in the game's own letters.
local function card()
  local step,font = steps()[touring],UI.font(18)
  local at,missing = nil,false
  for _,name in ipairs(step.at or {}) do
    for _,r in ipairs(places[name] or {}) do
      at = at and {math.min(at[1],r[1]),math.min(at[2],r[2]),math.max(at[3],r[3]),math.max(at[4],r[4])} or r
    end
  end
  missing,at = step.at and not at,at or step.box
  if at then
    at = {at[1]-6,at[2]-6,at[3]+6,at[4]+6}
    UI.rect(0,0,1280,at[2],black,150) UI.rect(0,at[4],1280,720-at[4],black,150)
    UI.rect(0,at[2],at[1],at[4]-at[2],black,150) UI.rect(at[3],at[2],1280-at[3],at[4]-at[2],black,150)
    UI.frame(at[1],at[2],at[3]-at[1],at[4]-at[2],gold)
  else UI.rect(0,0,1280,720,black,150) end
  local w = 460
  local lines,notes = Tour.lines(Tour.words(step[2]),font,w-40),missing and Tour.lines(step.none or "You cannot see this right now.",font,w-40) or {}
  local h = 128+(#lines+#notes)*24
  local x,y = Tour.spot(at,w,h,20,92,1260,712)
  UI.rect(x,y,w,h,{23,25,23}) UI.frame(x,y,w,h,gold)
  UI.text(step[1],x+20,y+12,w-120,UI.font(24),gold)
  UI.text(touring .. " of " .. #steps(),x+w-90,y+17,70,UI.font(15,true),UI.muted,"right")
  local ty = y+50
  for _,s in ipairs(lines) do UI.text(s,x+20,ty,w-20,font,white) ty = ty+24 end
  for _,s in ipairs(notes) do UI.text(s,x+20,ty,w-20,font,UI.muted) ty = ty+24 end
  local by = y+h-58
  if touring > 1 then press({x=x+20,y=by,w=100,h=40,title="PREVIOUS",low=-2,tour=true,run=function() go(-1) end}) end
  press({x=x+130,y=by,w=110,h=40,title=touring < #steps() and "NEXT" or "DONE",low=-2,tour=true,run=function() go(1) end})
  if touring < #steps() then press({x=x+w-150,y=by,w=130,h=40,title="END TOUR",low=-2,tour=true,run=function() touring = nil end}) end
end

local function page()
  local now = love.timer.getTime()
  if not drawnAt or view == "main" and now-drawnAt > .5 then   -- a slow frame must not discard a world being edited
    refresh()
    show("main",true)
    focus = nil
  end
  drawnAt = now
  local mx,my = love.mouse.getPosition()
  if mx ~= mouseX or my ~= mouseY then focus = nil end
  mouseX,mouseY = mx,my
  local last = player.bloop == 1 and lazarus == 1 and store or quit
  if view == "main" and not touring then order = {play,more,mods,options,wiki,discord,last,lead} else order = {} end
  places = {}
  Tour = Tour or require("includes/mud_and_magick/tour")
  local tours = require("includes/mud_and_magick/prefs").load().tours
  local id = "menu" .. view
  if offered == nil then offered = tours.offer and not Tour.seen(id) end
  if touring then offered = false end

  backdrop(now)
  if mm_emblem and view == "main" then
    local w,h = mm_emblem:getDimensions()
    g.setColor(1,1,1,1)
    g.draw(mm_emblem,CX-w/2,CY-h/2+8+4*math.sin(now*.6))
  end
  UI.rect(0,0,1280,84,black,236)
  Chrome.brand()
  over = nil
  if view == "worlds" then listed() elseif view == "new" then created() elseif view == "delete" then leaving() else
  over = button(mods)
  over = button(options) or over

  UI.star(48,130,10,gold)
  UI.text(saved.name and saved.name:upper() or saved.time and "YOUR EXPEDITION" or "BLACKROOT CAVERN",66,119,560,UI.font(18),gold)
  U.text(saved.title:upper(),38,142,560,50,white)
  local y = 210
  if saved.time then
    UI.text(saved.time,39,y,400,UI.font(20),gold)
    y = y+38
  end
  if saved.text then y = U.paragraph(saved.text,39,y,430,18,grey)+10 end
  for i,p in ipairs(saved.people) do
    if i > 6 and #saved.people > 7 then
      UI.text("and " .. #saved.people-6 .. " more",39,y,430,UI.font(15,true),UI.muted)
      break
    end
    UI.text(p.name,39,y,140,UI.font(18),white)
    UI.text(p.line,186,y+2,330,UI.font(14,true),UI.muted)
    UI.line(39,y+27,468,y+27,{58,56,46})
    y = y+34
  end
  over = playButton() or over
  over = button(more) or over
  over = button(lead) or over
  end
  if offered and places.TOUR then   -- only on the first visit to this page
    local b = places.TOUR[1]
    UI.frame(b[1]-3,b[2]-3,b[3]-b[1]+6,b[4]-b[2]+6,gold)
    UI.text("New here?",b[1],view == "worlds" and b[4]+8 or b[2]-26,200,UI.font(16,true),gold)
  end

  UI.rect(0,590,1280,130,black,222)
  UI.rect(0,588,1280,2,wine)
  UI.fade(0,590,444,130,wine,91,true)
  if problem then
    UI.text("THE WORLD COULD NOT BE OPENED",38,607,690,UI.font(23),UI.rust)
    UI.text(problem,38,642,690,UI.font(16,true),white)
  else
    UI.text("INTO THE DARK",38,607,690,UI.font(23),gold)
    UI.text("Hire a company, fight your way down and try to make it back alive.",38,642,690,UI.font(16,true),white)
    UI.text("Mud and Magick " .. VERSION .. ", built on Mud and Blood " .. dispatch.version,38,666,690,UI.font(14,true),UI.muted)
  end
  if view == "main" then for _,b in ipairs({wiki,discord,last}) do over = button(b) or over end end
  if touring then over = nil card() end
  local at = over and over.x*1000+over.y   -- the same place is the same button, also when it has been made anew
  if at ~= lastHot then
    lastHot = at
    if over then Main.hoverSound() end
  end
end

-- The game's content warning, shown once to a new player, over this page instead of the game's.
local function firstVisit()
  U.behind(page)
  U.cover(.8)
  UI.panel(270,134,740,452,{23,25,23})
  UI.rect(271,135,738,4,wine)
  UI.star(640,190,18,gold)
  UI.text(warningTxt:upper(),298,221,684,UI.font(34),white,"center")
  UI.line(332,283,948,283,UI.edge)
  UI.text(brutalityTips,323,310,634,UI.font(18,true),UI.cream,"center")
  U.button("UNDERSTOOD",520,490,240,48,{id="menu_acknowledge",state="danger"})
end

U.replace(ID,"main",page,{key=key})
U.replace(ID,"first_visit",firstVisit)

-- The game would still find its hidden cards under the mouse and play their sound. QuarterMaster lists this page's buttons.
local buttonsOf = Main.buttons
function Main.buttons(...)
  local screen = U.screen()
  if (screen == "main" or screen == "first_visit") and U.drawn_by(screen) == ID then
    if screen == "main" then player.brutalityWarn = 1 end   -- as the game does
    return
  end
  drawnAt = nil   -- another menu page is up: read the save again when this one returns
  return buttonsOf(...)
end
