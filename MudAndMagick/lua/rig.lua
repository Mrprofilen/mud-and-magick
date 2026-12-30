-- Bodies that are not human. Built from outlined ovals and drawn each frame, so a new four-legged creature needs
-- only measurements and colours. The body faces +y before it is turned, like the host's soldiers.
local R = {}
local sin,cos,max,min,pi = math.sin,math.cos,math.max,math.min,math.pi

-- Lengths in map pixels. long: chest to hips. wide: chest. leg: how far a paw reaches out.
R.rigs = {
  wolf = {long=21,wide=8,hip=6.2,head=5.6,snout=5.5,ear=3.2,leg=7,paw=2.3,tail=15,bush=3.4,stride=26,
    coat={0.42,0.42,0.45},back={0.29,0.29,0.33},belly={0.62,0.61,0.60},skin={0.18,0.16,0.17}},
  rat = {long=13,wide=5.6,hip=6.4,head=4.0,snout=4.2,ear=2.4,leg=5,paw=1.5,tail=20,bush=1.0,stride=15,round=true,
    coat={0.40,0.31,0.25},back={0.31,0.23,0.19},belly={0.55,0.45,0.38},skin={0.72,0.50,0.48}},
  deer = {long=26,wide=7,hip=6.6,head=4.4,snout=5,ear=3.8,leg=10,paw=1.6,tail=6,bush=2.3,stride=34,horns=true,
    coat={0.52,0.35,0.20},back={0.41,0.27,0.15},belly={0.80,0.71,0.58},skin={0.16,0.12,0.10}},
}

-- Bones that walk: skull, ribs, arms and legs from above, with a weapon in hand. Resting or beaten they are a heap.
local function skeleton(x,y,rotation,pose,walked,shade,held)
  local g = love.graphics
  local parts = {}
  local function bone(x1,y1,x2,y2,w) parts[#parts+1] = {x1,y1,x2,y2,w or 1.6} end
  local heap = pose == "sleep" or pose == "down" or pose == "dead"
  local sx,sy,hand = 0,1.5
  if heap then
    for i=0,6 do local a = i*0.95+0.4 bone(-7*cos(a)+2*sin(i*3),-7*sin(a),7*cos(a+0.5),6*sin(a+0.5)+2*cos(i*2)) end
    sx,sy = 5,7
  else
    local step = sin((walked or 0)/24*2*pi)
    local reach = pose == "lunge" and 7 or pose == "crouch" and -3 or 2
    bone(-3.5,-3,-4,-3+6*step) bone(3.5,-3,4,-3-6*step)            -- legs
    bone(-4,-3+6*step,-4,2+6*step,2.2) bone(4,-3-6*step,4,2-6*step,2.2)
    bone(-10,-1,10,-1,2.4)                                         -- shoulders
    for i=0,3 do bone(-6+i*0.6,-3-i*2.2,6-i*0.6,-3-i*2.2,1.3) end  -- ribs
    bone(0,0,0,-11,2)
    bone(10,-1,11,5) bone(11,5,7,9+reach)                          -- arms
    bone(-10,-1,-11,4) bone(-11,4,-5,7+reach*0.4)
    hand = {7,9+reach}
  end
  shade = (shade or 1)*(pose == "dead" and 0.6 or pose == "down" and 0.8 or 1)
  g.push("all")
  g.translate(x,y)
  g.rotate(rotation)
  if not heap then g.setColor(0,0,0,0.22) g.ellipse("fill",0,-1,13,11) end
  local image = hand and held and _G["top_mm_" .. held]
  if image then
    g.setColor(0.75*shade,0.7*shade,0.66*shade)
    g.draw(image,hand[1],hand[2],0,0.5,0.5,image:getWidth()/2,image:getHeight()/2)
  end
  for pass=1,2 do
    for _,p in ipairs(parts) do
      if pass == 1 then g.setColor(0.10,0.09,0.08) g.setLineWidth(p[5]+1.8) else g.setColor(0.84*shade,0.80*shade,0.68*shade) g.setLineWidth(p[5]) end
      g.line(p[1],p[2],p[3],p[4])
    end
  end
  g.setColor(0.10,0.09,0.08) g.circle("fill",sx,sy,6.6)
  g.setColor(0.88*shade,0.84*shade,0.73*shade) g.circle("fill",sx,sy,5.4)
  if pose == "dead" or pose == "down" or pose == "sleep" then g.setColor(0.12,0.10,0.09) else g.setColor(0.45,0.85,1) end
  g.circle("fill",sx-2,sy+3,1.3) g.circle("fill",sx+2,sy+3,1.3)
  g.pop()
end

--- pose: "stand", "lunge", "crouch", "sleep", "down" or "dead". walked: distance covered so far, which moves the legs.
function R.draw(kind,x,y,rotation,pose,walked,shade,held)
  if kind == "skeleton" then return skeleton(x,y,rotation,pose,walked,shade,held) end
  local r,g = R.rigs[kind],love.graphics
  local parts = {}
  local function oval(px,py,rx,ry,angle,colour) parts[#parts+1] = {px,py,rx,ry,angle or 0,colour} end
  local lying = pose == "dead" or pose == "down"
  local curled = pose == "sleep"
  local reach = pose == "lunge" and 5 or pose == "crouch" and -3 or 0
  local phase = (walked or 0)/r.stride*2*pi
  local half = r.long/2
  local sway = (lying or curled) and 0 or sin(phase)*0.8

  -- Tail, from the tip so that the root lies on top.
  for i=6,1,-1 do
    local t = i/6
    local bend = curled and 2.4 or lying and 0.5 or 0.25*sin(phase*0.5+i*0.5)
    local tx,ty = r.tail*t*sin(bend*t),-half-2-r.tail*t*cos(bend*t)
    local thick = r.bush*(r.bush > 2 and (0.55+0.6*sin(pi*min(1,t*0.8+0.15))) or 1.15-0.6*t)
    oval(tx,ty,thick,r.tail/9+thick*0.4,-bend*t,r.bush > 2 and (i > 4 and r.belly or r.back) or r.skin)
  end
  -- Legs. Diagonal pairs move together. A body on its side has all four on the same side.
  for i,leg in ipairs({{-1,1,0},{1,1,pi},{-1,-1,pi},{1,-1,0}}) do
    local side,front,offset = leg[1],leg[2],leg[3]
    local base = front > 0 and half-2 or -half+2
    local px,py,angle
    if lying then px,py,angle = r.leg*(0.95+0.25*(i%2)),base+(side > 0 and 3 or -2),pi/2
    elseif curled then px,py,angle = side*r.wide*0.5,base*0.5,0
    else
      px,py = side*(front > 0 and r.wide or r.hip)*0.82,base+3.2*sin(phase+offset)+(front > 0 and reach*0.7+2 or -2)
      angle = 0
    end
    if lying then oval(px*0.6,py,r.leg*0.55,r.paw*0.95,0,r.coat)
    else oval(px,py-1,r.paw*0.95,r.leg*0.55,angle,r.coat) end
    oval(px+(lying and r.leg*0.35 or 0),py+(lying and 0 or r.leg*0.42),r.paw,r.paw*1.1,0,r.bush > 2 and r.back or r.skin)
  end
  -- Trunk: hips, waist, chest and neck.
  oval(-sway*0.6,-half+2,r.hip,r.hip*1.15,0,r.coat)
  oval(0,0,(r.wide+r.hip)/2*(r.round and 1.1 or 0.86),half*0.95,0,r.coat)
  oval(sway*0.4,half-4,r.wide,r.wide*1.1,0,r.coat)
  oval(sway*0.2,-1,r.wide*0.42,half*1.05,0,lying and r.belly or r.back)
  -- Head.
  local hx,hy,turn = sway*0.7,half+r.head*0.75+reach,0
  if curled then hx,hy,turn = r.wide*0.9,half-2,-2.2
  elseif lying then hx,hy,turn = 2.2,half+r.head*0.6,-0.5 end
  local function on(dx,dy) return hx+dx*cos(turn)-dy*sin(turn),hy+dx*sin(turn)+dy*cos(turn) end
  oval(hx*0.6,(half+hy)/2-1,r.head*0.85,r.head*0.95,turn,r.coat)
  for side=-1,1,2 do
    local ex,ey = on(side*r.head*0.72,-r.head*0.45)
    if r.round then oval(ex,ey,r.ear,r.ear,0,r.skin) else oval(ex,ey,r.ear*0.55,r.ear,turn+side*0.35,r.back) end
  end
  oval(hx,hy,r.head,r.head*0.98,turn,r.coat)
  local sx,sy = on(0,r.head*0.75)
  oval(sx,sy,r.head*0.5,r.snout*0.72,turn,r.belly)
  local nx,ny = on(0,r.head*0.75+r.snout*0.6)
  local eyes = {}
  for side=-1,1,2 do eyes[#eyes+1] = {on(side*r.head*0.42,r.head*0.28)} end

  shade = (shade or 1)*(pose == "dead" and 0.62 or pose == "down" and 0.85 or 1)
  g.push("all")
  g.translate(x,y)
  g.rotate(rotation)
  if not lying then g.setColor(0,0,0,0.22) g.ellipse("fill",0,0,r.wide+4,half+7) end
  for pass=1,2 do
    for _,p in ipairs(parts) do
      g.push()
      g.translate(p[1],p[2])
      g.rotate(p[5])
      if pass == 1 then g.setColor(0.07,0.06,0.07) g.ellipse("fill",0,0,p[3]+1.2,p[4]+1.2)
      else g.setColor(p[6][1]*shade,p[6][2]*shade,p[6][3]*shade) g.ellipse("fill",0,0,p[3],p[4]) end
      g.pop()
    end
  end
  if r.horns then
    for side=-1,1,2 do
      local ax,ay = on(side*1.6,-0.5)
      local bx,by = on(side*6.5,-5)
      local cx,cy = on(side*7.5,1.5)
      for pass=1,2 do
        if pass == 1 then g.setColor(0.10,0.08,0.06) g.setLineWidth(3) else g.setColor(0.78,0.68,0.50) g.setLineWidth(1.5) end
        g.line(ax,ay,bx,by) g.line((ax+bx)/2,(ay+by)/2,cx,cy)
      end
    end
  end
  g.setColor(0.08,0.06,0.07) g.circle("fill",nx,ny,1.3)
  for _,e in ipairs(eyes) do
    if pose == "dead" or curled then g.setColor(0.1,0.08,0.08) else g.setColor(0.95,0.75,0.25) end
    g.circle("fill",e[1],e[2],0.9)
  end
  if pose == "lunge" then   -- teeth
    g.setColor(0.95,0.93,0.86)
    for side=-1,1,2 do local tx,ty = on(side*1.6,r.head*0.75+r.snout*0.55) g.circle("fill",tx,ty,0.9) end
  end
  g.pop()
end
return R
