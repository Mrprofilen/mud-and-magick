-- Small moving pictures for the guided tour. They show what an order or a formation means with people made of circles.
-- Everything is worked out from the time alone, so a picture can neither know nor change anything in the world.
-- The places in the formations are the real ones from ranks.lua.
local Ranks = require("includes/mud_and_magick/ranks")
local F = {width=360,height=112}
local ours,theirs,faint,mark = {0.91,0.77,0.46},{0.95,0.45,0.35},{0.55,0.57,0.55},{0.4,0.8,1}
local pi,sin,cos,min,max,floor = math.pi,math.sin,math.cos,math.min,math.max,math.floor

-- From a to b while t goes from t0 to t1, slowly at both ends.
local function go(t,t0,t1,a,b)
  local k = max(0,min(1,(t-t0)/(t1-t0)))
  return a+(b-a)*k*k*(3-2*k)
end
local function person(g,x,y,colour,chosen,ring)
  g.setColor(colour[1]*0.35,colour[2]*0.35,colour[3]*0.35) g.circle("fill",x,y,8)
  g.setColor(colour) g.setLineWidth(1.5) g.circle("line",x,y,8)
  if chosen then g.setColor(ours) g.circle("line",x,y,12) end
  if ring then g.setColor(theirs) g.circle("line",x,y,8+ring) end
end
local function pointer(g,x,y,down)
  g.setColor(1,1,1,0.95) g.polygon("fill",x,y,x,y+13,x+9,y+9)
  if down then g.setColor(mark) g.setLineWidth(1.5) g.circle("line",x,y,7) end
end
local function word(g,s,x,y,colour) g.setColor(colour or faint) g.print(s,x,y) end

-- Six people: three fighters, a spear, two archers. id -> {to the right, to the rear}.
local places = {}
function F.places(shape,spacing)
  local key = shape .. spacing
  if places[key] then return places[key] end
  local people,at = {},{}
  for i,rank in ipairs({1,1,1,2,3,3}) do people[i] = {id=tostring(i),x=i*10,y=0,rank=rank,worth=i == 2 and 9 or 1} end
  for _,o in ipairs(Ranks.plan(people,pi,shape,spacing)) do at[tonumber(o[1].id)] = {o[2][1],o[2][2]} end
  places[key] = at
  return at
end
local tint = {ours,ours,ours,{0.55,0.85,0.5},{0.5,0.72,0.95},{0.5,0.72,0.95}}
local function middle(at)
  local low,high = 1e9,-1e9
  for _,p in ipairs(at) do low,high = min(low,p[2]),max(high,p[2]) end
  return (low+high)/2
end

local draw = {}
-- A box around three, then a right click.
draw[1] = {"select",6.5,function(g,t)
  local on = t > 1.7
  for i=1,3 do
    local x,y = 46+i*26,i == 2 and 40 or 66
    person(g,go(t,3+i*0.1,5.2+i*0.1,x,x+190),y,ours,on)
  end
  if t < 1.7 then
    local x,y = go(t,0.3,1.5,44,150),go(t,0.3,1.5,18,92)
    g.setColor(ours[1],ours[2],ours[3],0.15) g.rectangle("fill",44,18,x-44,y-18)
    g.setColor(ours) g.setLineWidth(1) g.rectangle("line",44,18,x-44,y-18)
    pointer(g,x,y)
  else
    pointer(g,go(t,1.9,2.7,150,288),go(t,1.9,2.7,92,53),t > 2.8 and t < 3.2)
    if t > 2.8 and t < 5.4 then g.setColor(mark) g.circle("line",288,53,10) end
  end
end}
-- One after the other.
draw[2] = {"queue",7,function(g,t)
  local points = {{40,80},{140,30},{230,84},{320,36}}
  g.setLineWidth(1.2)
  for i=2,4 do
    g.setColor(mark[1],mark[2],mark[3],0.5) g.line(points[i-1][1],points[i-1][2],points[i][1],points[i][2])
    g.setColor(mark) g.circle("line",points[i][1],points[i][2],9)
    g.print(i-1,points[i][1]+12,points[i][2]-8)
  end
  local leg = min(3,floor(t/2)+1)
  local a,b = points[leg],points[leg+1]
  person(g,go(t,(leg-1)*2+0.3,leg*2-0.1,a[1],b[1]),go(t,(leg-1)*2+0.3,leg*2-0.1,a[2],b[2]),ours,true)
end}
-- The same enemy walks past. One goes out to meet them, the other lets them come.
draw[3] = {"stance",6,function(g,t)
  word(g,"Aggressive",8,8) word(g,"Defensive",8,64)
  g.setColor(0.3,0.33,0.31) g.line(8,56,352,56)
  local foe = go(t,0.5,2.2,340,235)
  person(g,foe,34,theirs,false,t > 2.3 and t < 4.5 and (t*2)%1*5)
  person(g,go(t,1,2.3,110,214),34,ours,false)
  local far = go(t,0.5,4,340,131)
  person(g,far,90,theirs,false,t > 4 and t < 5.6 and (t*2)%1*5)
  person(g,110,90,ours,false)
end}
-- An enemy who turns back is followed, or not.
draw[4] = {"hold",6,function(g,t)
  word(g,"free",8,8) word(g,"holds position",8,64)
  g.setColor(0.3,0.33,0.31) g.line(8,56,352,56)
  for i=0,1 do
    local y = 34+i*56
    local foe = t < 2.4 and go(t,0.3,1.4,320,141) or go(t,2.4,4.6,141,320)
    person(g,foe,y,theirs,false,t > 1.4 and t < 2.4 and (t*2)%1*5)
    person(g,i == 0 and t > 2.5 and go(t,2.5,4.9,120,292) or 120,y,ours,i == 1)
  end
end}
draw[5] = {"follow",8,function(g,t)
  local function at(s) local a = s/8*2*pi return 180+130*sin(a),56+30*sin(2*a) end
  local x,y = at(t)
  g.setColor(mark[1],mark[2],mark[3],0.4) g.setLineWidth(1)
  local bx,by = at(t-0.45)
  g.line(x,y,bx,by)
  person(g,x,y,ours,true) person(g,bx,by,{0.5,0.72,0.95})
end}
-- Every shape for two seconds.
local shapes = {}
for _,s in ipairs(Ranks.shapes) do if s[1] ~= "custom" then shapes[#shapes+1] = s end end
draw[6] = {"shapes",#shapes*2,function(g,t)
  local n = floor(t/2)%#shapes+1
  local now,was = shapes[n],shapes[(n-2)%#shapes+1]
  local a,b = F.places(was[1],1),F.places(now[1],1)
  local ma,mb,k = middle(a),middle(b),go(t%2,0,0.8,0,1)
  local scale = 0.55
  for i=1,6 do
    local x = (a[i][1]+(b[i][1]-a[i][1])*k)*scale
    local y = ((a[i][2]-ma)+((b[i][2]-mb)-(a[i][2]-ma))*k)*scale
    person(g,230+x,56+y,tint[i])
  end
  word(g,now[2],8,8,ours)
  word(g,"front",300,8)
  g.setColor(ours) g.polygon("fill",286,18,296,18,291,9)
end}
-- The right button stays down and the front follows the mouse.
draw[7] = {"turn",6,function(g,t)
  local at = F.places("line",1)
  local face = go(t,1,3,0,pi/2)+go(t,3.4,5,0,-pi/2)
  local mid = middle(at)
  for i=1,6 do
    local r,b = at[i][1]*0.5,(at[i][2]-mid)*0.5
    person(g,170+r*cos(face)-b*sin(face),58+r*sin(face)+b*cos(face),tint[i])
  end
  local x,y = 170+50*sin(face),58-50*cos(face)
  g.setColor(0.6,0.85,0.55) g.setLineWidth(2) g.line(170,58,x,y)
  pointer(g,x,y,true)
end}
draw[8] = {"spacing",5,function(g,t)
  local wide = 0.8+0.6*(1-cos(t/5*2*pi))
  local near,far = F.places("line",0.8),F.places("line",2)
  local k = (wide-0.8)/1.2
  for i=1,6 do
    local r,b = near[i][1]+(far[i][1]-near[i][1])*k,near[i][2]+(far[i][2]-near[i][2])*k
    person(g,180+r*0.6,30+b*0.5,tint[i])
  end
  word(g,string.format("%.0f%%",wide*100),8,8,ours)
end}
-- One is dragged onto another. They change places.
draw[9] = {"swap",5,function(g,t)
  local spots = {{110,34},{180,34},{250,34},{145,80},{215,80}}
  local x,y = go(t,0.8,2.4,110,215),go(t,0.8,2.4,34,80)
  for i=2,4 do person(g,spots[i][1],spots[i][2],i == 4 and tint[5] or ours) end
  person(g,go(t,2.6,3.2,215,110),go(t,2.6,3.2,80,34),tint[5])
  person(g,x,y,ours,true)
  if t < 2.8 then pointer(g,x+3,y+3,t > 0.6 and t < 2.5) end
end}

F.names = {}
for _,d in ipairs(draw) do F.names[d[1]] = d end
--- One picture with its upper left corner at x, y. now: any clock in seconds.
function F.draw(name,x,y,now)
  local g,d = love.graphics,F.names[name]
  g.push("all")
  g.setColor(0.09,0.12,0.12) g.rectangle("fill",x,y,F.width,F.height,4)
  g.translate(x,y)
  d[3](g,now%d[2])
  g.pop()
end
return F
