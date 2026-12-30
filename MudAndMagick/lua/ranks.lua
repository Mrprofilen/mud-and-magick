-- Who stands where in a formation. Fighters in front, long weapons right behind them, archers and casters at the rear,
-- for the party and for guards alike. Or everybody where the player put them. Pure geometry on the walking grid. It
-- changes nothing: battle.lua and mind.lua give the orders.
local G = require("includes/mud_and_magick/grid")
local R = {}
local max,min,ceil,abs,pi = math.max,math.min,math.ceil,math.abs,math.pi
local side,depth = 44,40   -- between two people of a rank, and between two ranks
local long = 60            -- a weapon with this reach strikes past the rank in front
R.arm = 42                 -- the reach of an ordinary weapon
R.file = 2*depth+12        -- how far back someone still belongs to the ranks in front of them
R.least,R.most = 0.7,2.5   -- how close and how far apart the player can draw them
R.far = 320                -- how far from the middle someone may stand in the player's own formation

--- In the order the player sees them.
R.shapes = {{"line","Line","Side by side."},{"wall","Tight line","Side by side with little space between people."},{"wedge","Wedge","The leader is in front, and the others stand behind on both sides."},
  {"column","Column","One behind the other, for narrow passages."},{"circle","Circle","Everyone faces outward, with archers and casters in the middle."},
  {"skirmish","Spread","Far apart, so an area attack hits fewer people."},{"custom","Custom","Everyone keeps the position you saved."}}
R.known = {}
for _,s in ipairs(R.shapes) do R.known[s[1]] = s[2] end
--- What the player can choose for one person. auto is no choice at all.
R.wishes = {{"auto","Automatic"},{"lead","Leads formation"},{"front","Front"},{"middle","Middle"},{"back","Back"}}
R.wished = {lead=1,front=1,middle=2,back=3}

--- Whether someone fights hand to hand.
function R.front(p,kit)
  for set=1,2 do
    local def = kit.sets[set].mainDef
    if def and def.range and (p.pin or set) == set then return false end
  end
  local magic,arms = 0,0
  for _,class in ipairs(p.path) do if class == "mm:mage" or class == "mm:cleric" then magic = magic+1 else arms = arms+1 end end
  return kit.shield ~= nil or magic <= arms
end
--- The rank someone belongs to: 1 in front, 2 right behind with a long weapon, 3 at the rear. The player's choice counts first.
function R.rank(p,kit)
  local wish = p.orders and R.wished[p.orders.rank]
  if wish then return wish end
  if not R.front(p,kit) then return 3 end
  for set=1,2 do
    local def = kit.sets[set].mainDef
    if def and def.reach and def.reach >= long and (p.pin or set) == set and not kit.shield then return 2 end
  end
  return 1
end
--- How well someone does at the tip when nobody was chosen for it.
function R.worth(kit,health)
  local n = (kit.shield and 100 or 0)+health/2
  for _,piece in ipairs(kit.armour) do n = n+(piece.def.weighs == "heavy" and 30 or piece.def.weighs == "medium" and 15 or 0) end
  return n
end

-- Rows of n people. shift moves every row sideways by half a place, so that a rank looks through the gaps before it.
local function rows(list,n,wide,deep,from,shift,most)
  local row = 0
  while n > 0 do
    local here = min(n,most)
    for i=1,here do list[#list+1] = {(i-(here+1)/2)*wide+(shift and wide/2 or 0),from+row*deep} end
    n,row = n-here,row+1
  end
  return from+row*deep
end

-- Places as {to the right, to the rear}, for front, long weapons and rear. The middle of the front is at 0, 0. Spacing
-- stretches all but the step to the long weapons, which would not reach any more.
local function places(shape,front,long,back,spacing)
  local function s(v) return max(24,v*spacing) end
  local ahead,behind,rear = {},{},{}
  if shape == "column" then
    for i=1,front+long+back do
      local list = i <= front and ahead or i <= front+long and behind or rear
      list[#list+1] = {0,(i-1)*s(34)}
    end
  elseif shape == "wedge" then
    -- Long weapons fill the two arms when there are too few others for them. The rest stand inside.
    local arms,last = front,0
    if front < 3 and front+long >= 3 then arms = 3 end
    for i=1,arms do
      local k = ceil((i-1)/2)
      local list = i <= front and ahead or behind
      list[#list+1],last = {k*s(36)*(i%2 == 0 and -1 or 1),k*s(30)},k*s(30)
    end
    local n,row,deep = long-(arms-front),0,0
    while n > 0 do
      local here = min(n,row+1)
      deep = 23+row*s(30)
      for i=1,here do behind[#behind+1] = {(i-(here+1)/2)*s(36),deep} end
      n,row = n-here,row+1
    end
    rows(rear,back,s(side),s(depth),max(s(depth)+16,last+10,deep > 0 and deep+30 or 0),back%2 == 1 and last == 0,4)
  elseif shape == "circle" then
    local r = front > 1 and max(34,front*s(side)/(2*pi)) or 0
    for i=1,front do local t = 2*pi*(i-1)/front ahead[i] = {r*math.sin(t),r-r*math.cos(t),t} end
    local n = long+back
    local inner = n > 1 and min(max(0,r-24),n*24/(2*pi)+6) or 0
    for i=1,n do
      local t = 2*pi*(i-1)/n
      local list = i <= long and behind or rear
      list[#list+1] = {inner*math.sin(t),r-inner*math.cos(t),t}
    end
  else
    local wide = s(shape == "wall" and 28 or shape == "skirmish" and 88 or side)
    local deep = s(shape == "wall" and 34 or shape == "skirmish" and 66 or depth)
    local from,last = rows(ahead,front,wide,deep,0,false,6),(front-1)%6+1
    if long > 0 then
      local gaps = last%2 ~= min(long,6)%2   -- they look through the gaps, or stand right behind someone
      from = rows(behind,long,wide,deep,from-deep+(gaps and 19 or 23),false,6)
      last = (long-1)%6+1
    end
    rows(rear,back,wide,deep,from,last%2 == min(back,6)%2,6)
  end
  return ahead,behind,rear
end

--- Who takes which place, in the order they are given out. people: list of {id,x,y,rank}, for the player's company also
--- lead (chosen for the tip), worth and spot (a place of their own). Returns a list of {person,{right,rear,turn}}.
function R.plan(people,face,shape,spacing)
  local rx,ry = -math.cos(face),-math.sin(face)
  local list = {}
  spacing = spacing or 1
  if shape == "custom" then
    -- Their own places, moved so that the front is at 0. Whoever has none joins at the side or at the rear.
    local left,right,near,far,extra = nil,nil,nil,nil,{}
    for _,p in ipairs(people) do
      if p.spot then
        local r,b = p.spot[1]*spacing,p.spot[2]*spacing
        left,right,near,far = min(left or r,r),max(right or r,r),min(near or b,b),max(far or b,b)
        list[#list+1] = {p,{r,b}}
      else extra[#extra+1] = p end
    end
    if #list > 0 then
      local mid,behind = (left+right)/2,0
      for _,o in ipairs(list) do o[2][1],o[2][2] = o[2][1]-mid,o[2][2]-near end
      for _,p in ipairs(extra) do if p.rank == 3 then behind = behind+1 end end
      local spots,beside,row = {},(right-left)/2,0
      rows(spots,behind,side,depth,far-near+depth,false,6)
      for _,p in ipairs(extra) do
        if p.rank == 3 then list[#list+1] = {p,table.remove(spots,1)}
        else
          if row%2 == 0 then beside = beside+side end
          list[#list+1],row = {p,{row%2 == 0 and beside or -beside,0}},row+1
        end
      end
      table.sort(list,function(a,b)
        local m,n = a[2][2]*10+abs(a[2][1]),b[2][2]*10+abs(b[2][1])
        return m < n or m == n and a[1].id < b[1].id
      end)
      return list
    end
    shape = "line"
  end
  local ranks = {{},{},{}}
  for _,p in ipairs(people) do table.insert(ranks[p.rank],p) end
  while #ranks[1] == 0 and #people > 0 do ranks = {ranks[2],ranks[3],{}} end   -- somebody has to be in front
  for k,slots in ipairs({places(shape,#ranks[1],#ranks[2],#ranks[3],spacing)}) do
    -- People keep the side they are on, so that nobody has to cross the others. Only the tip is for one of them.
    local rank,order,who = ranks[k],{},{}
    table.sort(rank,function(a,b)
      local m,n = a.x*rx+a.y*ry,b.x*rx+b.y*ry
      return m < n or m == n and a.id < b.id
    end)
    for i,s in ipairs(slots) do order[i] = {s,i} end
    if k == 1 then
      local tip
      for i,p in ipairs(rank) do if p.lead and not (tip and rank[tip].lead) then tip = i end end
      if not tip and (shape == "wedge" or shape == "column") then
        for i,p in ipairs(rank) do if p.worth and (not tip or p.worth > rank[tip].worth) then tip = i end end
      end
      if tip then
        local at = 1
        for i,o in ipairs(order) do if o[1][2]*10+abs(o[1][1]) < order[at][1][2]*10+abs(order[at][1][1]) then at = i end end
        who[1] = {table.remove(rank,tip),table.remove(order,at)[1]}
      end
    end
    if shape ~= "column" then table.sort(order,function(a,b) return a[1][1] < b[1][1] or a[1][1] == b[1][1] and a[2] < b[2] end) end
    for i,o in ipairs(order) do who[#who+1] = {rank[i],o[1]} end
    -- The middle is filled first. It is the part that always fits.
    table.sort(who,function(a,b)
      local m,n = a[2][2]*10+abs(a[2][1]),b[2][2]*10+abs(b[2][1])
      return m < n or m == n and a[1].id < b[1].id
    end)
    for _,w in ipairs(who) do list[#list+1] = w end
  end
  return list
end

--- Places for these people around x, y. people and spacing: see R.plan. face: a host rotation, where 0 looks down.
--- trail: the way they come, as points. Whoever finds a wall in their place moves closer, or queues along it.
--- Returns id -> {x,y,turn}, turn being how far they look away from face. Nobody shares a place, and every place can be
--- reached in a straight line from the middle or lies on the trail.
function R.form(grid,people,x,y,face,shape,trail,spacing)
  local fx,fy = -math.sin(face),math.cos(face)
  local rx,ry = -fy,fx
  local taken,result = {},{}
  if not G.fits(grid,x,y) then x,y = G.settle(grid,x,y) end
  local function free(px,py,gap)
    if not G.fits(grid,px,py) then return false end
    for _,t in ipairs(taken) do if (t[1]-px)^2+(t[2]-py)^2 < gap*gap then return false end end
    return true
  end
  -- Points every few steps back along the way, for those who find no room beside the others.
  local queue,at = {},1
  do
    local px,py,carry = x,y,0
    for i=#(trail or {}),1,-1 do
      local qx,qy = trail[i][1],trail[i][2]
      local length = math.sqrt((qx-px)^2+(qy-py)^2)
      local s = 10-carry
      while s <= length do queue[#queue+1] = {px+(qx-px)*s/length,py+(qy-py)*s/length} s = s+10 end
      carry = (carry+length)%10
      px,py = qx,qy
    end
  end
  local function place(slot)
    for _,share in ipairs({1,0.75,0.5,0.25,0}) do
      local px,py = x+rx*slot[1]*share-fx*slot[2],y+ry*slot[1]*share-fy*slot[2]
      if free(px,py,22) and not G.trace(grid,x,y,px,py,true) then return px,py end
    end
    while queue[at] do
      local q = queue[at]
      if free(q[1],q[2],26) then return q[1],q[2] end
      at = at+1
    end
    for ring=1,8 do   -- a cramped corner without a way behind them
      for i=0,11 do
        local px,py = x+ring*24*math.cos(i*pi/6),y+ring*24*math.sin(i*pi/6)
        if free(px,py,22) and not G.trace(grid,x,y,px,py,true) then return px,py end
      end
    end
    return x,y
  end
  for _,w in ipairs(R.plan(people,face,shape,spacing)) do
    local px,py = place(w[2])
    taken[#taken+1] = {px,py}
    result[w[1].id] = {px,py,w[2][3]}
  end
  return result
end
return R
