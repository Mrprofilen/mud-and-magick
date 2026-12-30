-- What a company can know about a place before it lies down there, and what makes the place safer. Pure rules.
-- It tells only what they have seen: notes about enemies and the part of the map they have drawn.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local P = require("includes/mud_and_magick/people")
local W = require("includes/mud_and_magick/world")
local X = require("includes/mud_and_magick/camp")
local Y = require("includes/mud_and_magick/lore")
local Sky = require("includes/mud_and_magick/sky")
local Wild = require("includes/mud_and_magick/wild")
local S = {far=1600,around=20}   -- pixels for known enemies, cells for the ways to the camp
local function apart(ax,ay,bx,by) return math.sqrt((ax-bx)^2+(ay-by)^2) end
local names = {"north","north-east","east","south-east","south","south-west","west","north-west"}
--- The direction from one point to another, as a word.
function S.toward(x,y,tx,ty) return names[math.floor(math.atan2(tx-x,y-ty)/(math.pi/4)+0.5)%8+1] end
local function near(d) return d < 420 and "close by" or d < 900 and "nearby" or "far away" end

--- How many of a thing the company has with it.
function S.count(world,def)
  local n = 0
  for _,id in ipairs(W.party(world)) do n = n+(P.kit(world,id).count[def] or 0) end
  return n
end
local function spend(world,def)
  for _,id in ipairs(W.party(world)) do if P.spend(world,id,def) then return id end end
end
S.spend = spend

-- The enemies they know of, closest first.
local function known(world,x,y)
  local list,notes = {},world.notes[world.active]
  for id,r in pairs(notes and notes.who or {}) do
    local p = world.people[id]
    local d = apart(r.x,r.y,x,y)
    if r.side == "foe" and not r.dead and d <= S.far and not (p and D.roles[p.role] and D.roles[p.role].prey) then
      list[#list+1] = {id=id,name=r.name,far=d,at=r.at,text=r.name .. " " .. near(d) .. " to the " .. S.toward(x,y,r.x,r.y) .. " (seen " .. Y.ago(world,r.at) .. ")"}
    end
  end
  table.sort(list,function(a,b) return a.far < b.far or a.far == b.far and a.id < b.id end)
  return list
end

-- The ways that lead here within some distance: open ones, corners nobody has looked at, stairs and closed doors.
local function ways(world,x,y)
  local place,rows = W.where(world,world.active),Y.drawn(world,world.active) or {}
  local grid,list = W.grid(place),{}
  local n,start = grid.n,G.at(grid,G.settle(grid,x,y))
  local function drawn(c)
    local row = rows[math.floor((c-1)/n)+1]
    return row ~= nil and row:byte((c-1)%n+1) == 49
  end
  local far,queue,at,edge,doors = {[start]=0},{start},1,{},{}
  while queue[at] do
    local c = queue[at] at = at+1
    for _,o in ipairs({c-n,c+1,c+n,c-1}) do
      if not far[o] and o > 0 and o <= n*n then
        if not drawn(o) then edge[c] = "unexplored"
        elseif grid.solid[o] then
          local f = grid.owner[o] and place.features[grid.owner[o]]
          if f and f.kind == "door" and not doors[grid.owner[o]] then
            doors[grid.owner[o]] = true
            list[#list+1] = {kind="door",id=grid.owner[o],x=f.x,y=f.y,wedged=f.wedged,locked=f.locked and true or nil}
          end
        elseif not grid.deep[o] then
          far[o],queue[#queue+1] = far[c]+1,o
          if far[o] == S.around then edge[o] = "open" far[o] = S.around end
        end
      end
    end
    while queue[at] and far[queue[at]] >= S.around do at = at+1 end   -- far enough
  end
  local cells = {}
  for c in pairs(edge) do cells[#cells+1] = c end
  table.sort(cells)
  for _,first in ipairs(cells) do   -- neighbours are one way
    local kind = edge[first]
    if kind then
      local group,i = {first},1
      edge[first] = nil
      while group[i] do
        local c = group[i] i = i+1
        for dy=-1,1 do for dx=-1,1 do local o = c+dy*n+dx if edge[o] == kind then edge[o],group[#group+1] = nil,o end end end
      end
      if #group > 1 or kind == "open" then
        local cx,cy = G.centre(grid,group[math.ceil(#group/2)])
        list[#list+1] = {kind=kind,x=cx,y=cy}
      end
    end
  end
  for name,f in pairs(place.features) do
    local c = f.kind == "stairs" and not f.sealed and G.at(grid,f.x,f.y)
    if c and far[c] then list[#list+1] = {kind="stairs",id=name,x=f.x,y=f.y} end
  end
  for _,r in ipairs(list) do r.toward,r.far = S.toward(x,y,r.x,r.y),apart(x,y,r.x,r.y) end
  table.sort(list,function(a,b) if a.kind ~= b.kind then return a.kind < b.kind end if a.x ~= b.x then return a.x < b.x end return a.y < b.y end)
  return list
end

local words = {open="an open passage to the ",unexplored="an unexplored area to the ",stairs="stairs to the ",door="a closed door to the "}
--- What they know about camping at (x, y): haven, foes, ways, and lines of text as {text, good or bad or nil}.
function S.survey(world,x,y)
  local place = W.where(world,world.active)
  local view = {haven=Wild.haven(world,x,y),foes={},ways={},lines={}}
  local function line(text,tone) view.lines[#view.lines+1] = {text,tone} end
  if view.haven then
    line("You are inside the frontier camp. Nothing will attack you here","good")
    return view
  end
  view.foes = known(world,x,y)
  if #view.foes == 0 then line("You have not seen any enemies near here")
  else
    local text = {}
    for i=1,math.min(2,#view.foes) do text[i] = view.foes[i].text end
    line(table.concat(text,". ") .. (#view.foes > 2 and ". " .. #view.foes-2 .. " more nearby" or ""),"bad")
  end
  if not place.cells then
    line(Sky.dark(world.clock) and "You are in the open at night. Wolves hunt until morning, but they stay away from the frontier camp"
      or "You are in the open. Wolves sleep during the day and hunt at night, but they stay away from the frontier camp",Sky.dark(world.clock) and "bad" or nil)
    return view
  end
  view.ways = ways(world,x,y)
  local text,free,count = {},0,{}
  for _,r in ipairs(view.ways) do
    local s = (r.wedged and "a wedged door to the " or words[r.kind]) .. r.toward
    if not count[s] then text[#text+1] = s end   -- several on one side are told once
    count[s] = (count[s] or 0)+1
    if not (r.kind == "door" and (r.wedged or r.locked)) then free = free+1 end
  end
  for i,s in ipairs(text) do if count[s] > 1 then text[i] = s .. " (" .. count[s] .. ")" end end
  line("Ways in: " .. (#text > 0 and table.concat(text,", ") or "none that you know of"))
  if free == 0 and #view.ways > 0 then line("Every way in is blocked","good")
  elseif #view.ways == 1 then line("There is only one way out. Enemies who come in will block it","bad") end
  return view
end

--- Drive a wedge under a closed door near the camp. Beasts cannot open doors, and everybody else has to break it open.
function S.wedge(world,by,id)
  local f,p = world.locations[world.active].features[id],world.people[by]
  if not f or f.kind ~= "door" or f.open or f.locked or f.broken then error("Only a closed door can be wedged",0) end
  if f.wedged then error("This door is already wedged",0) end
  if apart(f.x,f.y,p.x,p.y) > X.together*2.7 then error("The door is too far away",0) end
  if not spend(world,"mm:wedge") then error("You have no wedges",0) end
  f.wedged = true
  world.clock = world.clock+1
  return "The door is wedged. Enemies have to break it down to get in"
end
return S
