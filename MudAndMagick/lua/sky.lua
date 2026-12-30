-- Light and what it means for being noticed: the sun and the moon, lanterns, torches and fires, and people who sneak.
-- Pure rules. Both sides use the same ones. How far a person sees underground is in nature.lua.
local G = require("includes/mud_and_magick/grid")
local D = require("includes/mud_and_magick/content")
local K = require("includes/mud_and_magick/nature")
local S = {}
local max,min,floor = math.max,math.min,math.floor

-- ------------------------------------------------------------ the calendar
local dawn,day,dusk,night = 300,390,1170,1260   -- minutes after midnight: 5:00, 6:30, 19:30 and 21:00
local month = 28                                -- days from one full moon to the next. The first is on day 8.
--- How high the sun stands: 1 all day, 0 all night, in between at dusk and dawn.
function S.sun(clock)
  local t = clock%1440
  if t < dawn or t >= night then return 0 elseif t < day then return (t-dawn)/(day-dawn)
  elseif t < dusk then return 1 else return (night-t)/(night-dusk) end
end
--- How much of the moon can be seen, 0 to 1. A night belongs to the day on which it began.
function S.moon(clock) return 0.5+0.5*math.cos(2*math.pi*((floor((clock-720)/1440)-7)/month)) end
--- Light under the open sky, 0 to 1.
function S.light(clock) return max(S.sun(clock),0.1+0.22*S.moon(clock)) end
--- Whether the animals of the night are about.
function S.dark(clock) return S.sun(clock) <= 0 end
function S.word(clock)
  local t = clock%1440
  if t >= dawn and t < day then return "dawn" elseif t >= day and t < dusk then return "day" elseif t >= dusk and t < night then return "dusk" end
  local m = S.moon(clock)
  return "night, " .. (m > 0.85 and "full moon" or m < 0.15 and "no moon" or "some moonlight")
end
--- Minutes until the next sunrise or nightfall, at least an hour, in steps of five.
function S.untilHour(clock,at) local n = (at-clock)%1440 return math.ceil((n < 60 and n+1440 or n)/5)*5 end
S.morning,S.evening = 360,night

-- ------------------------------------------------------------ how far people see
S.open = 1100       -- pixels on a clear day
S.dim = 0.38        -- share of the ordinary distance that is left without a lantern, underground
--- By the light that someone carries, or without it.
function S.sight(p) return floor(K.sight(p)*(p.orders and p.orders.dark and S.dim or 1)+0.5) end
--- Under the open sky.
function S.afar(p,clock)
  local far = S.open*(1+(p.attributes.PER-10)*0.02)*S.light(clock)
  for _,id in ipairs(p.traits or {}) do far = far*(D.traits[id].sight or 1) end   -- keen eyes. What a race sees in the dark does not count here
  return max(far,p.orders and p.orders.dark and 0 or K.sight(p))
end

-- ------------------------------------------------------------ how easily somebody is noticed
--- Light that falls on a place: 0 to 1. lights: people and things that shine, as {x,y,radius}. Walls stop it.
function S.at(place,grid,clock,x,y,lights)
  local best = place.cells and 0 or S.light(clock)
  for _,l in ipairs(lights) do
    local d = ((l.x-x)^2+(l.y-y)^2)/l.radius^2
    if 1-d > best and not G.trace(grid,l.x,l.y,x,y) then best = 1-d end
  end
  return best
end
--- What of an onlooker's ordinary distance is left when they look at somebody in this light.
function S.glow(light) return 0.4+0.6*min(1,light*1.6) end
--- The same for the way somebody moves: 1 upright. skill: in sneaking. armour: how much it slows, which is how much it clatters.
function S.stealth(p,skill,weight) return max(0.3,min(0.95,0.7-skill*0.004-(p.attributes.DEX-10)*0.012+weight*0.8)) end
S.pace = 0.5        -- of those who sneak
S.hush = 0.35       -- how much of the sound of their steps is left
return S
