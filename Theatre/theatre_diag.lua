-- Theatre: diagnostics. Cheap enough to stay on.
--   Long frames   any frame over 100 ms while live is logged with Lua's memory and the time spent in
--                 each timed part (T.timed spans: update, draw, GC, the Gamiseus-mod fixes, the game's
--                 runTime0 / buttonEngine / steamz).
--   Census        once per begin, at the first long frame: the sizes of the big lists.
--   G             pauses the garbage collector for 60 s, then times one full collection (a test aid).
--   Profile       a frame over PROFILE_MS starts LuaJIT's sampling profiler (jit.profile) for PROFILE_S seconds,
--                 then logs where the time went: the busiest call stacks and lines (up to PROFILE_RUNS per begin).

local T = Theatre
local log = T.log

local lastKB, skip, censusDone = nil, false, false

function T.census()
  local parts = {}
  for _, name in ipairs({ "forest", "rocks", "buildings", "placeables", "groundType", "bgPatch", "leaves", "deco",
      "lootables", "deployedTroops", "deployedVehicles", "particles", "losBlockers", "mineField" }) do
    local l = player[name]
    if type(l) == "table" and #l > 0 then parts[#parts + 1] = name .. " " .. #l end
  end
  log("diagnostic: census: %s; Lua memory %.0f MB", table.concat(parts, ", "), collectgarbage("count") / 1024)
end

-- The collector pause (G).
local pausedUntil = nil
function T.toggleGCPause()
  if not T.live() then return end
  if pausedUntil then pausedUntil = love.timer.getTime(); return end   -- ends at the next update
  T.gc.testPause = true
  collectgarbage("stop")
  pausedUntil = love.timer.getTime() + 60
  log("diagnostic: garbage collector paused for 60 s (Lua memory %.0f MB)", collectgarbage("count") / 1024)
end

local function pauseCheck()
  if not pausedUntil or love.timer.getTime() < pausedUntil then return end
  pausedUntil = nil
  T.gc.testPause = false
  local before = collectgarbage("count")
  collectgarbage("restart")
  local t0 = love.timer.getTime()
  collectgarbage("collect")
  log("diagnostic: garbage collector restarted; one full collection took %.0f ms (Lua memory %.0f -> %.0f MB)",
    (love.timer.getTime() - t0) * 1000, before / 1024, collectgarbage("count") / 1024)
  skip = true   -- that frame is ours
end

-- The sampling profiler (LuaJIT's jit.profile; nothing if it is missing).
T.PROFILE_MS, T.PROFILE_S, T.PROFILE_RUNS, T.PROFILE_GAP = 250, 6, 3, 60
local okProf, jprof = pcall(require, "jit.profile")
local prof = { runs = 0, last = -math.huge }

local function top(counts, n)
  local list = {}
  for k, v in pairs(counts) do list[#list + 1] = { k = k, v = v } end
  table.sort(list, function(a, b) return a.v > b.v end)
  local out = {}
  for i = 1, math.min(n, #list) do out[i] = list[i] end
  return out
end

local function profileStop()
  if not prof.on then return end
  prof.on = false
  pcall(jprof.stop)
  local total = prof.total
  if total == 0 then return end
  local lines = { string.format("diagnostic: profile of %.0f s after a slow frame (%d samples of 1 ms):", T.PROFILE_S, total) }
  lines[#lines + 1] = "  busiest call stacks (caller > callee; % of samples):"
  for _, e in ipairs(top(prof.stacks, 12)) do
    lines[#lines + 1] = string.format("  %5.1f%%  %s", e.v * 100 / total, e.k)
  end
  lines[#lines + 1] = "  busiest lines:"
  for _, e in ipairs(top(prof.lines, 12)) do
    lines[#lines + 1] = string.format("  %5.1f%%  %s", e.v * 100 / total, e.k)
  end
  log("%s", table.concat(lines, "\n"))
end

T.profileStop = profileStop

local function profileStart()
  if not okProf or prof.on or prof.runs >= T.PROFILE_RUNS then return end
  local now = love.timer.getTime()
  if now - prof.last < T.PROFILE_GAP then return end
  prof.on, prof.runs, prof.last, prof.until_ = true, prof.runs + 1, now, now + T.PROFILE_S
  prof.stacks, prof.lines, prof.total = {}, {}, 0
  local ok = pcall(jprof.start, "fi1", function(thread, samples)
    prof.total = prof.total + samples
    local st = jprof.dumpstack(thread, "F > ", -6):gsub(" > $", "")
    prof.stacks[st] = (prof.stacks[st] or 0) + samples
    local ln = jprof.dumpstack(thread, "l", 1)
    prof.lines[ln] = (prof.lines[ln] or 0) + samples
  end)
  if not ok then prof.on = false; return end
  log("diagnostic: slow frames: profiling the next %.0f s", T.PROFILE_S)
end

-- First of the pre-update steps: report the last frame, then start timing this one.
table.insert(T.preUpdates, 1, function(dt)
  local kb = collectgarbage("count")
  if skip then skip = false; dt = 0 end
  pauseCheck()
  if dt > 0.1 and dt < 5 and T.live() then
    if not censusDone then censusDone = true; pcall(T.census) end
    local parts = {}
    for label, ms in pairs(T.spans) do
      if ms >= 5 then parts[#parts + 1] = string.format("%s %.0f", label, ms) end
    end
    table.sort(parts)
    local wf = ""
    local win = T.wf and T.wf.win
    if win then wf = string.format("; Wayfinder window %.1f x %.1f km", (win.x2 - win.x1) / 1000, (win.y2 - win.y1) / 1000) end
    log("diagnostic: %.0f ms frame; Lua memory %.0f MB (%.0f MB the frame before); ms in: %s%s", dt * 1000, kb / 1024,
      (lastKB or kb) / 1024, #parts > 0 and table.concat(parts, ", ") or "none of the timed parts", wf)
    if dt * 1000 >= T.PROFILE_MS then profileStart() end
  end
  if prof.on and (love.timer.getTime() >= prof.until_ or not T.live()) then profileStop() end
  lastKB = kb
  for k in pairs(T.spans) do T.spans[k] = nil end
  T.updateStart = love.timer.getTime()
end)

-- The game's update in parts (love.update calls these three).
T.installs[#T.installs + 1] = function()
  for _, name in ipairs({ "runTime0", "buttonEngine", "steamz" }) do
    T.wrap(name, function(orig, ...)
      if not T.live() then return orig(...) end
      return T.timed("game " .. name, orig, ...)
    end)
  end
end

T.onBegin[#T.onBegin + 1] = function() censusDone = false; prof.runs, prof.last = 0, -math.huge end
T.onFinish[#T.onFinish + 1] = function()
  profileStop()
  if pausedUntil then pausedUntil = nil; T.gc.testPause = false; collectgarbage("restart") end
end

return T
