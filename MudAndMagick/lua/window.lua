-- What the windows share: a frame, text, buttons that remember where they are, clicks, the choice of a person, a line to
-- write in and explanations beside the pointer.
local W = require("includes/mud_and_magick/world")
local U = {}
U.__index = U
U.gold,U.pale,U.dim,U.good,U.bad = {0.91,0.77,0.46},{0.94,0.94,0.86},{0.55,0.57,0.55},{0.55,0.85,0.5},{0.95,0.5,0.4}

--- A class of window with its place on the screen. The class adds paint(world,id,person).
function U.class(left,top,right,bottom)
  local C = setmetatable({left=left,top=top,right=right,bottom=bottom},U)
  C.__index = C
  function C.new(host) return setmetatable({host=host,hits={}},C) end
  return C
end
function U:close() self.open,self.hits,self.typing,self.popup,self.catch = false,{},nil,nil,nil end
function U:inside(x,y) return self.open and x >= self.left and x <= self.right and y >= self.top and y <= self.bottom end
function U:wheel() end
function U:press(x,y,button)
  if button ~= 1 then return end
  if self.write then self.typing = nil end   -- a click anywhere ends writing
  for _,h in ipairs(self.hits) do
    if x >= h.x and x <= h.x+h.w and y >= h.y and y <= h.y+h.h then return h.fn() end
  end
end
--- Middle of the first control with this label, for tests that click like a player.
function U:find(label)
  for _,h in ipairs(self.hits) do if h.label == label then return h.x+h.w/2,h.y+h.h/2 end end
end

function U:text(s,x,y,colour,width,align)
  local g = love.graphics
  g.setColor(colour or U.pale)
  if width then g.printf(s,x,y,width,align or "left") else g.print(s,x,y) end
end
--- A button. Returns where the next one starts. Without fn it is shown but cannot be used. name: what tests find it by,
--- where several say the same.
function U:button(label,x,y,fn,active,name)
  local g = love.graphics
  local w = daFont:getWidth(label)+16
  g.setColor(active and 0.42 or 0.17,active and 0.34 or 0.21,active and 0.16 or 0.21)
  g.rectangle("fill",x,y,w,20,3)
  self:text(label,x+8,y+2,not fn and U.dim or active and U.gold or U.pale)
  if fn then self:area(name or label,x,y,w,20,fn)
  elseif self.idle then self.idle[#self.idle+1] = {x=x,y=y,w=w,h=20,label=name or label} end   -- the tour points at these too
  return x+w+6
end
function U:area(label,x,y,w,h,fn) self.hits[#self.hits+1] = {x=x,y=y,w=w,h=h,fn=fn,label=label} end
--- One button for each value of a list. set(value) is called with the choice.
function U:choice(list,now,x,y,set)
  for _,v in ipairs(list) do x = self:button(v[2],x,y,function() set(v[1]) end,now == v[1]) end
  return x
end

--- Text without what does not fit in this width. A letter of several bytes goes as a whole.
function U.cut(s,room)
  while #s > 0 and daFont:getWidth(s) > room do s = s:gsub("[%z\1-\127\194-\244][\128-\191]*$","") end
  return s
end

--- Text in lines no wider than room, broken between words.
function U.split(s,room)
  local lines = {}
  for word in s:gmatch("%S+%s*") do
    local last = lines[#lines]
    if last and daFont:getWidth(last .. word:match("%S+")) <= room then lines[#lines] = last .. word else lines[#lines+1] = word end
  end
  return lines
end
--- Text on as many lines as it takes. Returns where the next line goes.
function U:lines(text,x,y,room,colour)
  for _,line in ipairs(U.split(text,room)) do self:text(line,x,y,colour) y = y+16 end
  return y
end
--- "Name: text" on as many lines as it takes, the name in gold. Returns where the next line goes.
function U:entry(title,text,x,y,room,colour)
  title = title .. ": "
  self:text(title,x,y,U.gold)
  local from = daFont:getWidth(title)
  local first = U.split(text,room-from)[1] or ""
  if daFont:getWidth(first) > room-from then first = "" end   -- not even one word fits beside the name
  self:text(first,x+from,y,colour)
  for _,line in ipairs(U.split(text:sub(#first+1),room)) do y = y+16 self:text(line,x,y,colour) end
  return y+16
end

-- ------------------------------------------------------------ choosing a person
--- The numbers of the party bar and of the keys. Recruits and older saves may share a name.
function U.numbers(world)
  local n = {}
  for i,id in ipairs(W.party(world)) do n[id] = i end
  return n
end
function U.called(world,id,numbers)
  local n = (numbers or U.numbers(world))[id]
  return (n and n .. " " or "") .. world.people[id].name
end
--- One button for each person while they fit into room. A larger company gets one button that opens a list of everybody.
--- prefix: text in front of each name. caption: what that one button says. note(id): a few more words in the list.
function U:people(list,now,x,y,room,fn,prefix,caption,note)
  local world,numbers,labels,wide = self.host.world(),U.numbers(self.host.world()),{},0
  for i,id in ipairs(list) do
    labels[i] = (prefix or "") .. U.called(world,id,numbers)
    wide = wide+daFont:getWidth(labels[i])+22
  end
  if wide-6 <= room then
    for i,id in ipairs(list) do x = self:button(labels[i],x,y,function() fn(id) end,id == now) end
    return x
  end
  caption = caption or now and U.called(world,now,numbers) or "Select"
  local at
  for i,id in ipairs(list) do if id == now then at = i end end
  if at then x = self:button("<",x,y,function() fn(list[(at-2)%#list+1]) end) end
  x = self:button(caption .. "...",x,y,function() self.popup = {title=caption,list=list,fn=fn,now=now,note=note,prefix=prefix} end,now ~= nil)
  if at then x = self:button(">",x,y,function() fn(list[at%#list+1]) end) end
  return x
end
-- That list lies over the window. Nothing below it can be clicked, and a click beside it closes it.
local cell,line = 176,28
function U:pick()
  local p,world,g = self.popup,self.host.world(),love.graphics
  local numbers,list = U.numbers(world),{}
  for _,id in ipairs(p.list) do if numbers[id] then list[#list+1] = id end end
  local columns = math.max(1,math.min(#list > 12 and 5 or 3,math.floor((self.right-self.left-40)/cell)))
  local w,h = columns*cell+16,math.ceil(#list/columns)*line+44
  local x,y = math.floor((self.left+self.right-w)/2),math.max(self.top+6,math.floor((self.top+self.bottom-h)/2))
  self.hits = {}
  g.setColor(0.07,0.1,0.11,0.99) g.rectangle("fill",x,y,w,h,4)
  g.setColor(U.gold) g.rectangle("line",x,y,w,h,4)
  self:text(p.title,x+12,y+9,U.gold)
  for i,id in ipairs(list) do
    local bx,by = x+10+(i-1)%columns*cell,y+34+math.floor((i-1)/columns)*line
    local label,more = U.called(world,id,numbers),p.note and p.note(id) or ""
    if id == p.now then g.setColor(0.42,0.34,0.16) else g.setColor(0.17,0.21,0.21) end
    g.rectangle("fill",bx,by,cell-6,line-6,3)
    self:text(U.cut(label,cell-20-(more ~= "" and daFont:getWidth(more)+8 or 0)),bx+7,by+4,id == p.now and U.gold or U.pale)
    if more ~= "" then self:text(more,bx+7,by+4,U.dim,cell-20,"right") end
    self:area((p.prefix or "") .. label,bx,by,cell-6,line-6,function() self.popup = nil p.fn(id) end)
  end
  self:area("close the list",self.left,self.top,self.right-self.left,self.bottom-self.top,function() self.popup = nil end)
end

-- ------------------------------------------------------------ writing and explaining
--- A line to write in. The window has write(text), which gets every change. See typing() in mode.lua.
function U:field(label,value,empty,x,y,w)
  local g = love.graphics
  g.setColor(0.03,0.045,0.05) g.rectangle("fill",x,y,w,20,3)
  if self.typing then g.setColor(U.gold) else g.setColor(0.3,0.35,0.35) end
  g.rectangle("line",x,y,w,20,3)
  local s = self.typing and self.typing .. "_" or value ~= "" and value or empty
  while daFont:getWidth(s) > w-14 do s = s:gsub("^[%z\1-\127\194-\244][\128-\191]*","") end   -- the end is where one writes
  self:text(s,x+7,y+2,(self.typing or value ~= "") and U.pale or U.dim)
  self:area(label,x,y,w,20,function() self.typing = value end)
end
function U:type(text)
  if text:find("%c") or #self.typing+#text > 40 then return end
  self.typing = self.typing .. text
  self.write(self,self.typing)
end
function U:key(key)
  if key == "return" or key == "kpenter" or key == "escape" then self.typing = nil
  elseif key == "backspace" then
    self.typing = self.typing:gsub("[%z\1-\127\194-\244][\128-\191]*$","")
    self.write(self,self.typing)
  end
end
--- What a number or a word means, while the pointer is over it.
function U:tip(x,y,w,h,text) if text then self.tips[#self.tips+1] = {x=x,y=y,w=w,h=h,text=text} end end
function U:explain()
  if self.popup or not self.host.mouse then return end
  local mx,my = self.host.mouse()
  for _,t in ipairs(self.tips) do
    if mx >= t.x and mx < t.x+t.w and my >= t.y and my < t.y+t.h then
      local g,room = love.graphics,300
      local lines = 0
      for part in (t.text .. "\n"):gmatch("(.-)\n") do lines = lines+math.max(1,math.ceil(daFont:getWidth(part)*1.08/room)) end
      local h = lines*16+12
      local x,y = math.max(8,math.min(1272-room-20,mx+14)),my+18
      if y+h > 652 then y = my-h-8 end
      g.setColor(0.03,0.045,0.05,0.98) g.rectangle("fill",x,y,room+20,h,4)
      g.setColor(0.5,0.45,0.3) g.rectangle("line",x,y,room+20,h,4)
      return self:text(t.text,x+10,y+6,U.pale,room)
    end
  end
end

function U:draw()
  if not self.open then return end
  local actor = self.host.current()
  if not actor then return self:close() end
  local g = love.graphics
  self.hits,self.tips,self.idle = {},{},{}
  g.setFont(daFont)
  g.setColor(0.05,0.075,0.08,0.96) g.rectangle("fill",self.left,self.top,self.right-self.left,self.bottom-self.top,4)
  g.setColor(U.gold) g.setLineWidth(1) g.rectangle("line",self.left,self.top,self.right-self.left,self.bottom-self.top,4)
  self:paint(self.host.world(),actor.id,actor.p)
  if self.popup then self:pick() end
  self:explain()
end
return U
