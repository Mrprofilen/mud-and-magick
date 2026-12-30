-- A mine level: nine sectors with one room each, joined by a random tree and one loop.
-- The chest room is a dead end behind a door. A cracked wall hides a second way into it.
-- Pure Lua. random(n) gives 1..n. The result is stored, so later changes here leave visited levels alone.
local R = {}
local cell,n = 32,64
local edges = {0,21,42,63}   -- sector borders. Corridors turn here and rooms stay clear of them.

local function shuffle(random,list)
  for i=#list,2,-1 do
    local j = random(i)
    list[i],list[j] = list[j],list[i]
  end
  return list
end

local function neighbours(room)
  local col,row = (room-1)%3,math.floor((room-1)/3)
  local out = {}
  if col > 0 then out[#out+1] = room-1 end
  if col < 2 then out[#out+1] = room+1 end
  if row > 0 then out[#out+1] = room-3 end
  if row < 2 then out[#out+1] = room+3 end
  return out
end

-- links[a][b] marks a corridor. Returns nil when the tree has no spare dead end for the chest.
local function connect(random)
  local links,stack,seen = {},{random(9)},{}
  for i=1,9 do links[i] = {} end
  seen[stack[1]] = true
  while #stack > 0 do
    local room,moved = stack[#stack],false
    for _,other in ipairs(shuffle(random,neighbours(room))) do
      if not seen[other] then
        seen[other],links[room][other],links[other][room],moved = true,true,true,true
        stack[#stack+1] = other
        break
      end
    end
    -- Backing up early now and then makes branches instead of one long snake.
    if not moved or random(3) == 1 and #stack > 1 then
      if moved then table.insert(stack,random(#stack),table.remove(stack)) else table.remove(stack) end
    end
  end
  local function distances(start)
    local d,queue = {[start]=0},{start}
    for _,room in ipairs(queue) do
      for other in pairs(links[room]) do
        if not d[other] then d[other] = d[room]+1 queue[#queue+1] = other end
      end
    end
    return d,queue[#queue]
  end
  local function degree(room)
    local count = 0
    for _ in pairs(links[room]) do count = count+1 end
    return count
  end
  local _,first = distances(5)
  local _,last = distances(first)
  local ends = {}
  for room=1,9 do if degree(room) == 1 and room ~= first and room ~= last then ends[#ends+1] = room end end
  if #ends == 0 then return nil end
  local chest = ends[random(#ends)]
  local hidden,loops = {},{}
  for _,other in ipairs(neighbours(chest)) do if not links[chest][other] then hidden[#hidden+1] = other end end
  for room=1,9 do
    for _,other in ipairs(neighbours(room)) do
      if other > room and room ~= chest and other ~= chest and not links[room][other] then loops[#loops+1] = {room,other} end
    end
  end
  if #hidden == 0 then return nil end
  if #loops > 0 then
    local pair = loops[random(#loops)]
    links[pair[1]][pair[2]],links[pair[2]][pair[1]] = true,true
  end
  return links,first,last,chest,hidden[random(#hidden)]
end

function R.mine(random,options)
  local links,first,last,chest,hidden
  repeat links,first,last,chest,hidden = connect(random) until links
  local open,rooms = {},{}
  local function carve(c1,r1,c2,r2)
    for row=math.min(r1,r2),math.max(r1,r2) do
      for col=math.min(c1,c2),math.max(c1,c2) do open[row*n+col] = true end
    end
  end
  for i=1,9 do
    local sc,sr = edges[(i-1)%3+1],edges[math.floor((i-1)/3)+1]
    local w,h = 8+random(6),7+random(6)
    local c,r = sc+3+random(21-5-w)-1,sr+3+random(21-5-h)-1
    rooms[i] = {c=c,r=r,w=w,h=h,x=(c+w/2)*cell,y=(r+h/2)*cell}
    carve(c,r,c+w-1,r+h-1)
  end
  -- Two cells wide, straight out of each room and turning on the sector border.
  -- Returns the rectangle just outside room a, where a door or cracked wall closes the corridor.
  local function corridor(a,b)
    local A,B = rooms[a],rooms[b]
    if math.abs(a-b) == 1 then
      local right = b > a
      local turn = edges[(math.max(a,b)-1)%3+1]
      local ra,rb = A.r+random(A.h-1)-1,B.r+random(B.h-1)-1
      local ca,cb = right and A.c+A.w or A.c-1,right and B.c-1 or B.c+B.w
      carve(ca,ra,turn,ra+1) carve(cb,rb,turn,rb+1)
      carve(turn-1,math.min(ra,rb),turn,math.max(ra,rb)+1)
      return {x=(ca+0.5)*cell,y=(ra+1)*cell,w=cell,h=cell*2}
    end
    local down = b > a
    local turn = edges[math.floor((math.max(a,b)-1)/3)+1]
    local ca,cb = A.c+random(A.w-1)-1,B.c+random(B.w-1)-1
    local ra,rb = down and A.r+A.h or A.r-1,down and B.r-1 or B.r+B.h
    carve(ca,ra,ca+1,turn) carve(cb,rb,cb+1,turn)
    carve(math.min(ca,cb),turn-1,math.max(ca,cb)+1,turn)
    return {x=(ca+1)*cell,y=(ra+0.5)*cell,w=cell*2,h=cell}
  end
  local features = {}
  local parent = next(links[chest])
  for a=1,9 do
    for b=a+1,9 do
      if links[a][b] and a ~= chest and b ~= chest then corridor(a,b) end
    end
  end
  local door = corridor(chest,parent)
  door.kind,door.open = "door",false
  local wall = corridor(chest,hidden)
  wall.kind,wall.cleared = "rubble",false
  features.door,features.rubble = door,wall
  local function spot(room,spread)
    return room.x+(random(2*spread+1)-spread-1)*cell/2,room.y+(random(2*spread+1)-spread-1)*cell/2
  end
  local function put(id,room,feature)
    feature.x,feature.y = spot(room,1)
    features[id] = feature
  end
  put("up",rooms[first],options.up)
  if options.down then put("down",rooms[last],options.down) end
  put("chest",rooms[chest],{kind="chest",opened=false,coins=options.coins})
  for i=1,9 do
    if i == first or i ~= chest and random(2) == 1 then
      features["torch" .. i] = {kind="torch",x=(rooms[i].c+random(rooms[i].w)-0.5)*cell,y=(rooms[i].r+0.4)*cell,radius=300}
    end
  end
  local items = {}
  if options.item then
    local free = {}
    for i=1,9 do if i ~= first and i ~= last and i ~= chest then free[#free+1] = i end end
    local x,y = spot(rooms[free[random(#free)]],2)
    items[1] = {def=options.item,x=x,y=y}
  end
  local cells = {}
  for row=0,n-1 do
    local text = {}
    for col=0,n-1 do text[col+1] = open[row*n+col] and "." or "#" end
    cells[row+1] = table.concat(text)
  end
  return features,items,{cells=cells}
end
return R
