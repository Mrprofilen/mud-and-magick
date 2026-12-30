-- Blackroot Cavern: five floors with a fixed order of themes and a layout of their own in every world.
-- A floor has nine sectors with one room each. A random tree joins them, so there is always a way from the way in
-- to the way on. Rooms with a purpose are dead ends of that tree. No key ever lies behind its own lock.
-- Pure Lua. random(n) gives 1..n. The result is stored, so later changes here leave visited floors alone.
local T = require("includes/mud_and_magick/treasure")
local V = {}
local cell,n = 32,64
local edges = {0,21,42,63}   -- sector borders. Corridors turn here and rooms stay clear of them.
local abs,min,max,floor = math.abs,math.min,math.max,math.floor

local function shuffle(random,list)
  for i=#list,2,-1 do
    local j = random(i)
    list[i],list[j] = list[j],list[i]
  end
  return list
end
local function neighbours(room)
  local col,row = (room-1)%3,floor((room-1)/3)
  local out = {}
  if col > 0 then out[#out+1] = room-1 end
  if col < 2 then out[#out+1] = room+1 end
  if row > 0 then out[#out+1] = room-3 end
  if row < 2 then out[#out+1] = room+3 end
  return out
end
local function distances(links,start)
  local d,queue = {[start]=0},{start}
  for _,room in ipairs(queue) do
    for other=1,9 do if links[room][other] and not d[other] then d[other],queue[#queue+1] = d[room]+1,other end end
  end
  return d,queue[#queue]
end

-- A tree with enough dead ends for plan.dead, or nil. Returns links, the first room, the last one, the special
-- rooms in the order of the plan, and an unlinked neighbour of the last room but one for a second approach.
local function connect(random,plan)
  local links,stack,seen = {},{random(9)},{}
  for i=1,9 do links[i] = {} end
  seen[stack[1]] = true
  while #stack > 0 do
    local at = random(#stack)   -- growing from anywhere gives many short branches
    local room,moved = stack[at],false
    for _,other in ipairs(shuffle(random,neighbours(room))) do
      if not seen[other] then
        seen[other],links[room][other],links[other][room],moved = true,true,true,true
        stack[#stack+1] = other
        break
      end
    end
    if not moved then table.remove(stack,at) end
  end
  local _,first = distances(links,5)
  local far,last = distances(links,first)
  local ends = {}
  for room=1,9 do
    local count = 0
    for _ in pairs(links[room]) do count = count+1 end
    if count == 1 and room ~= first and room ~= last then ends[#ends+1] = room end
  end
  if #ends < #plan.dead or far[last] < 3 then return end
  shuffle(random,ends)
  local special,closed = {},{[last]=plan.gate and true or nil}
  for i=1,#plan.dead do special[i] = ends[i] closed[ends[i]] = true end
  local before = next(links[last])
  local side
  if plan.side then
    local list = {}
    for _,other in ipairs(neighbours(before)) do if not links[before][other] and not closed[other] then list[#list+1] = other end end
    if #list == 0 then return end
    side = list[random(#list)]
  end
  local spare = {}
  for room=1,9 do
    for _,other in ipairs(neighbours(room)) do
      if other > room and not closed[room] and not closed[other] and not links[room][other]
          and not (side and (room == before and other == side or other == before and room == side)) then spare[#spare+1] = {room,other} end
    end
  end
  shuffle(random,spare)
  for i=1,min(plan.loops or 0,#spare) do local pair = table.remove(spare) links[pair[1]][pair[2]],links[pair[2]][pair[1]] = true,true end
  local short = plan.shortcut and table.remove(spare)
  return links,first,last,special,before,side,short
end

--- plan: shape ("cave" or "hall"), up, down (features), loops, torches (percent of rooms), traps and props (lists),
--- dead: special rooms {id, close = "door", "lock", "bar" or "wall", lock, chest, treasure, cot}
--- gate: how the last room is closed. side: a cracked wall into the room before it. shortcut: another one elsewhere.
--- key: lies in an ordinary room. lost: supplies that somebody left. throne: the room before the last has one.
--- sites: places with a decision, {what, chance}, of this depth. plain: none of them, and cracked walls in plain sight.
--- hoard: what the chest beside the throne holds. lift: a second pair of stairs in the last room.
function V.floor(random,plan)
  local links,first,last,special,before,side,short
  repeat links,first,last,special,before,side,short = connect(random,plan) until links
  local open,rooms,features,items = {},{},{},{}
  local function carve(c1,r1,c2,r2)
    for row=min(r1,r2),max(r1,r2) do for col=min(c1,c2),max(c1,c2) do open[row*n+col] = true end end
  end
  for i=1,9 do
    local sc,sr = edges[(i-1)%3+1],edges[floor((i-1)/3)+1]
    local grand = plan.throne and i == before
    local w,h = grand and 13 or 8+random(6),grand and 11 or 7+random(6)
    if w > 13 then w = 13 end
    local c,r = sc+3+random(21-5-w)-1,sr+3+random(21-5-h)-1
    local room = {c=c,r=r,w=w,h=h,x=(c+w/2)*cell,y=(r+h/2)*cell,mc=c+floor(w/2),mr=r+floor(h/2)}
    rooms[i] = room
    if plan.shape == "cave" then   -- an uneven hollow around an open middle
      for row=0,h-1 do for col=0,w-1 do
        local d = ((col+0.5-w/2)/(w/2))^2+((row+0.5-h/2)/(h/2))^2
        if d < 0.92+random(30)/100 then open[(r+row)*n+c+col] = true end
      end end
    else
      carve(c,r,c+w-1,r+h-1)
      if w >= 11 and h >= 9 then   -- pillars
        for _,p in ipairs({{2,2},{w-3,2},{2,h-3},{w-3,h-3}}) do open[(r+p[2])*n+c+p[1]] = nil end
      end
    end
  end
  -- Two cells wide, straight out of each room and turning on the sector border. Returns the rectangles just
  -- outside room a and room b, where a door, a cracked wall or a trap fits.
  local function corridor(a,b)
    local A,B = rooms[a],rooms[b]
    if abs(a-b) == 1 then
      local right = b > a
      local turn = edges[(max(a,b)-1)%3+1]
      local ra,rb = A.r+random(A.h-1)-1,B.r+random(B.h-1)-1
      local ca,cb = right and A.c+A.w or A.c-1,right and B.c-1 or B.c+B.w
      carve(A.mc,ra,turn,ra+1) carve(B.mc,rb,turn,rb+1)
      carve(turn-1,min(ra,rb),turn,max(ra,rb)+1)
      return {x=(ca+0.5)*cell,y=(ra+1)*cell,w=cell,h=cell*2},{x=(cb+0.5)*cell,y=(rb+1)*cell,w=cell,h=cell*2}
    end
    local down = b > a
    local turn = edges[floor((max(a,b)-1)/3)+1]
    local ca,cb = A.c+random(A.w-1)-1,B.c+random(B.w-1)-1
    local ra,rb = down and A.r+A.h or A.r-1,down and B.r-1 or B.r+B.h
    carve(ca,A.mr,ca+1,turn) carve(cb,B.mr,cb+1,turn)
    carve(min(ca,cb),turn-1,max(ca,cb)+1,turn)
    return {x=(ca+1)*cell,y=(ra+0.5)*cell,w=cell*2,h=cell},{x=(cb+1)*cell,y=(rb+0.5)*cell,w=cell*2,h=cell}
  end
  local function close(spot,how,lock)
    if how == "wall" then spot.kind,spot.cleared = "rubble",false
      if not plan.plain then spot.seen = false end   -- somebody has to notice it
    else
      spot.kind,spot.open = "door",false
      if how == "lock" then spot.locked,spot.lock = true,{key=lock.key,hard=lock.hard,once=lock.once} end
      if how == "bar" then spot.bar = true end
    end
    return spot
  end
  local closed,mouths = {},{}
  for i,def in ipairs(plan.dead) do
    local room = special[i]
    closed[room] = true
    features[def.id .. (def.close == "wall" and "_wall" or "_door")] = close(corridor(room,(next(links[room]))),def.close,def.lock)
  end
  if plan.gate then
    closed[last] = true
    features.gate = close(corridor(last,before),plan.gate.close,plan.gate.lock)
  end
  for a=1,9 do
    for b=a+1,9 do
      if links[a][b] and not closed[a] and not closed[b] then
        local one,two = corridor(a,b)
        mouths[#mouths+1] = one
        mouths[#mouths+1] = two
      end
    end
  end
  if side then features.side_wall = close(corridor(before,side),"wall") end
  if short then features.short_wall = close(corridor(short[1],short[2]),"wall") end

  local function free(x,y,room)   -- clear of walls and of everything already there
    if not open[floor(y/cell)*n+floor(x/cell)] then return false end
    for _,f in pairs(features) do if (f.x-x)^2+(f.y-y)^2 < 46^2 then return false end end
    return true
  end
  local function put(id,room,feature,dx,dy)
    feature.x,feature.y = room.x+(dx or (random(3)-2)*cell/2),room.y+(dy or (random(3)-2)*cell/2)
    features[id] = feature
    return feature
  end
  -- Against a wall of the room, so that furniture never stands in the way.
  local function along(room)
    for _=1,40 do
      local wall,x,y = random(4)
      if wall < 3 then x,y = (room.c+random(room.w)-0.5)*cell,(wall == 1 and room.r+0.5 or room.r+room.h-0.5)*cell
      else x,y = (wall == 3 and room.c+0.5 or room.c+room.w-0.5)*cell,(room.r+random(room.h)-0.5)*cell end
      if free(x,y) then return x,y end
    end
  end
  local function prop(def,room,id)
    local x,y = along(room)
    if not x then return end
    local key = id
    if not key then key = 1 while features["prop" .. key] do key = key+1 end key = "prop" .. key end
    features[key] = {kind="prop",def=def,x=x,y=y}
    return features[key]
  end
  put("up",rooms[first],plan.up)
  put(plan.leave or "down",rooms[last],plan.down)
  if plan.lift then   -- as far from the stairs as the room allows
    local room,at = rooms[last],features.down
    local wide = room.w >= room.h
    local reach = (wide and room.w or room.h)/2*cell-1.5*cell
    local side = (wide and at.x-room.x or at.y-room.y) > 0 and -1 or 1
    put("lift",room,plan.lift,wide and side*reach or 0,not wide and side*reach or 0)
  end
  if plan.throne then
    local room = rooms[before]
    features.throne = {kind="prop",def="throne",x=room.x,y=(room.r+1.5)*cell}
    features.carpet = {kind="prop",def="carpet",x=room.x,y=room.y+cell}
    if plan.hoard then features.hoard = {kind="chest",opened=false,coins=plan.hoard.coins,holds=plan.hoard.holds,x=room.x+2*cell,y=(room.r+1.5)*cell} end
  end
  for i,def in ipairs(plan.dead) do
    local room = rooms[special[i]]
    if def.chest then put(def.id,room,{kind="chest",opened=false,coins=def.chest,holds=def.holds}) end
    if def.cot then
      put("cot",room,{kind="prop",def="cot"})
    end
    for k,item in ipairs(def.treasure and def.treasure(random) or {}) do
      local angle = k*2.1
      items[#items+1] = {def=item[1],count=item[2],x=room.x+44*math.cos(angle),y=room.y+40*math.sin(angle)}
    end
    for _,name in ipairs(def.props or {}) do prop(name,room) end
    if def.post then   -- where guards stand: outside, in the room that leads here
      local outside = next(links[special[i]])
      prop(def.furniture or "table",rooms[outside],def.post)
      features[def.post] = features[def.post] or {kind="prop",def=def.furniture or "table",x=rooms[outside].x,y=rooms[outside].y+cell}
    end
  end
  local ordinary = {}
  for i=1,9 do if not closed[i] and i ~= first and i ~= last and not (plan.throne and i == before) then ordinary[#ordinary+1] = i end end
  local function somewhere() return rooms[ordinary[random(#ordinary)]] end
  if plan.key then
    local room = somewhere()
    local mark = prop("bones",room) or {x=room.x,y=room.y}
    items[#items+1] = {def=plan.key,x=mark.x,y=mark.y}
  end
  if plan.lost then
    local room = somewhere()
    local mark = prop("pack",room) or {x=room.x,y=room.y}
    for k,item in ipairs(plan.lost) do items[#items+1] = {def=item[1],count=item[2],x=mark.x,y=mark.y} end
  end
  for i=1,9 do
    if i == first or random(100) <= plan.torches or plan.throne and i == before then
      local room = rooms[i]
      for _=1,20 do
        local x,y = (room.c+random(room.w)-0.5)*cell,(room.r+0.4)*cell
        if open[room.r*n+floor(x/cell)] then features["torch" .. i] = {kind="torch",x=x,y=y,radius=300} break end
      end
    end
  end
  shuffle(random,mouths)
  local set = 0
  for _,spot in ipairs(mouths) do
    local def = plan.traps[set+1]
    local clear = def ~= nil and (spot.x-features.up.x)^2+(spot.y-features.up.y)^2 > 260^2
    for _,f in pairs(features) do if f.kind == "trap" and (f.x-spot.x)^2+(f.y-spot.y)^2 < 200^2 then clear = false end end
    if clear then
      set = set+1
      features["trap" .. set] = {kind="trap",def=def,x=spot.x,y=spot.y,w=spot.w,h=spot.h,armed=true,seen=false}
    end
  end
  for _,room in ipairs(ordinary) do
    for _=1,plan.crowded or 2 do prop(plan.props[random(#plan.props)],rooms[room]) end
  end
  for _,s in ipairs(not plan.plain and plan.sites or {}) do   -- last, so that nothing above depends on them
    if random(100) <= s[2] then
      local best,room
      for _=1,60 do
        room = somewhere()
        local x,y = (room.c+random(room.w)-0.5)*cell,(room.r+random(room.h)-0.5)*cell
        local roomy = free(x,y)
        for dx=-1,1 do for dy=-1,1 do roomy = roomy and open[(floor(y/cell)+dy)*n+floor(x/cell)+dx] end end
        for _,f in pairs(features) do if (f.x-x)^2+(f.y-y)^2 < 90^2 then roomy = false end end
        if roomy then best = {x,y} break end
      end
      if best then
        local f = T.site(random,s[1],plan.depth)
        f.x,f.y = best[1],best[2]
        features[s[1]] = f
      end
    end
  end
  local cells = {}
  for row=0,n-1 do
    local text = {}
    for col=0,n-1 do text[col+1] = open[row*n+col] and "." or "#" end
    cells[row+1] = table.concat(text)
  end
  return features,items,{cells=cells}
end

-- ------------------------------------------------------------ the five floors
local function id(k) return "mm:blackroot_" .. k end
local function pick(random,list) return list[random(#list)] end
local function up(k) return {kind="stairs",to=id(k-1),arrive="down",minutes=10,label="Climb to floor " .. k-1} end
local function down(k) return {kind="stairs",to=id(k+1),arrive="up",minutes=10,label="Descend to floor " .. k+1} end

local plans = {
  function(random) return {shape="cave",torches=35,loops=1,traps={"mm:bells"},props={"stalagmites","mushrooms","bones"},crowded=2,
    up={kind="stairs",to="mm:town",arrive="cavern",minutes=30,label="Leave the cavern"},down=down(1),
    lost={{"mm:ration",4},{"mm:bandage",3},{"mm:picks",2}},
    dead={{id="cache",close="wall",chest=14+random(12),treasure=function() return {{pick(random,{"mm:helm","mm:round_shield","mm:marsh_boots"})},pick(random,{{"mm:arrow",15},{"mm:ration",3},{"mm:bandage",4},{"mm:picks",3}})} end}}} end,
  function(random) return {shape="cave",torches=65,loops=1,sites={{"fountain",100}},depth=2,traps={"mm:bells","mm:dart"},props={"bed","barrel","crates","bones","rack"},crowded=3,
    up=up(2),down=down(2),
    dead={
      {id="store",close="door",chest=16+random(18),holds=T.goods(random,2,random(2)-1,1),post="store_post",furniture="crates",props={"crates","barrel"},treasure=function() return {{"mm:crate"},{"mm:crate"},{"mm:crate"}} end},
      {id="cell",close="lock",lock={key="mm:cell_key",hard=15},post="jail",cot=true},
    }} end,
  function(random) return {shape="hall",torches=20,loops=1,sites={{"grave",100}},depth=3,traps={"mm:rocks","mm:dart","mm:rocks"},props={"rails","cart","beam","bones","bones"},crowded=3,
    up=up(3),down=down(3),key="mm:foreman_key",shortcut=true,
    dead={
      {id="vault",close="lock",lock={key="mm:foreman_key",hard=30},chest=45+random(30),holds=T.goods(random,3,1,1),post="vault_post",furniture="cart",
        treasure=function() return {{pick(random,{"mm:greatsword","mm:horn_bow","mm:wand"})},{pick(random,{"mm:kite_shield","mm:mail"})},{"mm:ore",3}} end},
      {id="chamber",close="wall",chest=10+random(12),holds=T.goods(random,3,0,1),props={"bones","bones"},treasure=function() return {{pick(random,{"mm:hare_ring","mm:amber"})}} end},
    }} end,
  function(random) return {shape="hall",torches=75,loops=2,sites={{"fountain",40},{"grave",25}},depth=4,traps={"mm:dart","mm:flame"},props={"rack","table","barrel","banner","crates"},crowded=3,
    up=up(4),down=down(4),gate={close="door"},
    dead={
      {id="barracks",close="door",chest=30+random(20),holds={T.piece(random,4,pick(random,{"mm:plate","mm:plate","mm:greatsword"})),T.goods(random,4,0,1)[1]},post="barracks_post",furniture="rack",props={"bed","bed","bed"},treasure=function() return {{pick(random,{"mm:mail","mm:helm","mm:kite_shield"})},{"mm:arrow",20}} end},
      {id="refuge",close="bar",cot=true,props={"bed","bed","barrel"},treasure=function() return {{"mm:ration",4},{"mm:splint",2}} end},
    }} end,
  function(random) return {shape="hall",torches=85,loops=1,traps={"mm:flame"},props={"banner","rack","table","banner"},crowded=3,
    up=up(5),leave="out",down={kind="stairs",to="mm:town",arrive="postern",minutes=40,label="Climb out into the valley"},
    throne=true,side=true,gate={close="lock",lock={key="mm:king_key",hard=35}},
    dead={
      {id="treasury",close="lock",lock={key="mm:king_key",hard=45},chest=200+random(80),holds=T.goods(random,6,1,2),props={"barrel","crates"},
        treasure=function() return {{"mm:plate"},{pick(random,{"mm:hare_ring","mm:amber"})},{pick(random,{"mm:horn_bow","mm:wand","mm:greatsword"})}} end},
    }} end,
}
local titles = {"entrance caves","goblin warrens","abandoned mine","fortified depths","king's stronghold"}
local themes = {"cave","warren","mine","keep","hall"}
V.places = {}
for k=1,5 do
  V.places[id(k)] = {title="Blackroot Cavern " .. k .. ", " .. titles[k],size=2048,theme=themes[k],stream=10+k,lesson=0.55,site="Blackroot Cavern",ore=k == 3,
    layout=function(random) return V.floor(random,plans[k](random)) end}
end
V.places[id(5)].garrison = id(4)   -- who answers the king's horn

--- The way in and the way out, in the land around the camp. Nobody enters by the postern until it was opened from inside.
function V.entrances(place)
  local mid,list = place.size/2,{}
  list.cavern = {kind="stairs",x=mid-430,y=mid+84,to=id(1),arrive="up",minutes=30,label="Enter Blackroot Cavern"}
  list.postern = {kind="stairs",x=min(place.size-120,mid+1440),y=mid+620,to=id(5),arrive="out",minutes=40,label="Go in through the king's back door",sealed=true}
  return list
end
return V
