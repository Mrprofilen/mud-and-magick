-- Theatre: Lua's garbage collector, paced by us while live.
--
-- On a 64k map (~250 MB live, mostly the game's tree tables) LuaJIT's own pacing piled its work into one
-- 200-650 ms burst every ~22 s (inside the game's Button.new, which is never JIT-compiled). Driven from
-- here in small steps at the start of each frame, no step took over 5 ms (user tests). Each frame: about
-- one basic step per KB allocated since the last frame (at least GC_MIN_STEPS), within GC_BUDGET seconds;
-- unfinished steps carry over. Past GC_URGENT x the size after the last cycle the budget is lifted until
-- it catches up. Outside Theatre the game's own pacing runs.

local T = Theatre
local log = T.log

T.GC_MIN_STEPS, T.GC_BUDGET, T.GC_URGENT = 32, 0.004, 1.5
T.gc = { on = false, testPause = false }   -- testPause: paused for a test (theatre_diag)

local function release()
  local g = T.gc
  if g.on then
    g.on = false
    if not g.testPause then collectgarbage("restart") end
  end
end

function T.gcPace()
  local g = T.gc
  if not T.live() or g.testPause then release(); return end
  local kb = collectgarbage("count")
  if not g.on then
    g.on, g.lastKB, g.base, g.debt = true, kb, kb, 0
    log("garbage collector paced by Theatre (Lua memory %.0f MB)", kb / 1024)
  end
  collectgarbage("stop")
  local n = math.max(T.GC_MIN_STEPS, math.floor(kb - g.lastKB)) + g.debt
  local urgent = kb > g.base * T.GC_URGENT
  local stopAt = love.timer.getTime() + T.GC_BUDGET
  local done = 0
  while done < n do
    if collectgarbage("step", 0) then g.base = collectgarbage("count") end
    collectgarbage("stop")
    done = done + 1
    if not urgent and done % 8 == 0 and love.timer.getTime() > stopAt then break end
  end
  g.debt = math.min(n - done, 65536)
  g.lastKB = collectgarbage("count")
end

T.preUpdates[#T.preUpdates + 1] = function() T.timed("GC (Theatre)", T.gcPace) end
T.onFinish[#T.onFinish + 1] = function() T.gc.testPause = false; release() end

return T
