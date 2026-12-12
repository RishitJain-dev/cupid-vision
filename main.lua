local audio = require("audio")
local movement = require("movement")
local player = require("player")

radio = require("radio")
local flashlight = require("flashlight")
local bandage = require("bandage")
local lever = require("lever")
local skeleton = require("skeleton")
local okAstray, astray = pcall(require, "astray")
local subtitles = require("subtitles")

local SECS_PER_DAY = 86400
local CLOCK_START = 2 * 3600 + 54 * 60
local HUD_PAD = 20
local SLOT_PX = 48
local SLOT_GAP = 14

local skelList = {}
local runNum = 0
local baseVisR = 225
local baseWarp = 0.35
local idontknowwhatiamdoing = 0
local shadowStaticShd = nil

local ROOF_STAGES = 7
local ROOF_DELAY = 0.62
local openingRoof = false
local roofDone = false
local roofStage = 0
local roofFrac = 0
local roofClock = 0
local thudTime = 0
local thudPower = 0
local thudSfx = nil
local test67 = 0

local runawaychild = false
local exitCells = {}
local exitMap = {}
local exitEntry = nil
local exitGoal = nil
local exitGoalX, exitGoalY
local exitStepC, exitStepR = 0, 0
local exitLen = 12
local whiteFade = 0

local CREDITS_SECS = 5.5
local endingRun = false
local endingClock = 0
local endingMode = "none"

local function assetExists(p)
  if not p then return false end
  if love.filesystem.getInfo then
    return love.filesystem.getInfo(p) ~= nil
  end
  return love.filesystem.exists and love.filesystem.exists(p) or false
end

local function getThudSfx()
  if thudSfx then return thudSfx end

  local files = {}
  for _, f in ipairs(files) do
    if assetExists(f) then
      local ok, s = pcall(love.audio.newSource, f, "static")
      if ok and s then
        thudSfx = s
        return thudSfx
      end
    end
  end

  if love.sound and love.sound.newSoundData and love.audio and love.audio.newSource then
    local ok, s = pcall(function()
      local sr = 22050
      local n = math.floor(sr * 0.14)
      local buf = love.sound.newSoundData(n, sr, 16, 1)
      for i = 0, n - 1 do
        local t = i / sr
        local env = math.exp(-t * 28.0)
        local hz = math.max(28.0, 92.0 - t * 210.0)
        buf:setSample(i, math.sin(2 * math.pi * hz * t) * env * 0.65)
      end
      return love.audio.newSource(buf, "static")
    end)
    if ok and s then thudSfx = s end
  end

  return thudSfx
end

local function playRoofThud(pct)
  local s = getThudSfx()
  if s then
    s:stop()
    s:setVolume(0.28 + pct * 0.22)
    s:play()
  end
  thudTime = 0.14
  thudPower = 2.2 + pct * 2.5
end

local function clearExitAndRoof()
  openingRoof = false
  roofDone = false
  roofStage = 0
  roofFrac = 0
  roofClock = 0
  thudTime = 0
  thudPower = 0
  runawaychild = false
  exitCells = {}
  exitMap = {}
  exitEntry = nil
  exitGoal = nil
  exitGoalX, exitGoalY = nil, nil
  exitStepC, exitStepR = 0, 0
  whiteFade = 0
  auraclock = 67
  endingRun = false
  endingClock = 0
  endingMode = "none"
end

--clocking it im clocking it
local function fmtClock(sec)
  local s = math.floor(sec) % SECS_PER_DAY
  local h24 = math.floor(s / 3600)
  local m = math.floor((s % 3600) / 120)
  local ap = h24 >= 12 and "PM" or "AM"
  local h12 = h24 % 12
  if h12 == 0 then h12 = 12 end
  return string.format("%d:%02d %s", h12, m, ap)
end

local function cellCenter(c, r)
  return (c - 0.5) * tileSize, (r - 0.5) * tileSize
end

function isCorridorTile(c, r)
  return runawaychild and exitMap[r .. ":" .. c] == true
end

function isTileWalkable(c, r)
  if isCorridorTile(c, r) then return true end
  if type(map) ~= "table" or #map == 0 or not map[1] then return false end
  if r < 1 or r > #map or c < 1 or c > #map[1] then return false end
  local id = map[r][c]
  return id ~= nil and not (solidTiles and solidTiles[id])
end

local function floodFloor(c0, r0)
  local found = {}
  local dists = {}
  if type(map) ~= "table" or #map == 0 or not map[1] then return found, dists end

  local h, w = #map, #map[1]
  if not map[r0] or not map[r0][c0] or (solidTiles and solidTiles[map[r0][c0]]) then
    return found, dists
  end

  for r = 1, h do dists[r] = {} end

  local q = {{col = c0, row = r0, dist = 0}}
  dists[r0][c0] = 0
  local idx = 1
  local steps = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

  while idx <= #q do
    local cur = q[idx]
    idx = idx + 1
    found[#found + 1] = cur

    for _, d in ipairs(steps) do
      local nc, nr = cur.col + d[1], cur.row + d[2]
      if nc >= 1 and nc <= w and nr >= 1 and nr <= h and not dists[nr][nc] then
        local tid = map[nr][nc]
        if not (solidTiles and solidTiles[tid]) then
          dists[nr][nc] = cur.dist + 1
          q[#q + 1] = {col = nc, row = nr, dist = cur.dist + 1}
        end
      end
    end
  end

  return found, dists
end

local function digFloor(grid, c1, r1, c2, r2)
  local h, w = #grid, #grid[1]
  local c, r = c1, r1
  while c ~= c2 do
    if r >= 1 and r <= h and c >= 1 and c <= w then grid[r][c] = 1 end
    c = c + (c < c2 and 1 or -1)
  end
  while r ~= r2 do
    if r >= 1 and r <= h and c >= 1 and c <= w then grid[r][c] = 1 end
    r = r + (r < r2 and 1 or -1)
  end
  if r2 >= 1 and r2 <= h and c2 >= 1 and c2 <= w then grid[r2][c2] = 1 end
end

local function spawnEscapeHall()
  if runawaychild or type(map) ~= "table" or #map < 6 or not map[1] or #map[1] < 6 then
    return
  end

  local h, w = #map, #map[1]
  local pc = math.max(1, math.min(w, math.floor((p1x or tileSize * 2) / tileSize) + 1))
  local pr = math.max(1, math.min(h, math.floor((p1y or tileSize * 2) / tileSize) + 1))
  local reachable = floodFloor(pc, pr)
  if #reachable == 0 then return end

  local outsideLen = 5
  local sides = {
    {entryCol = math.max(2, math.min(w - 1, pc)), entryRow = 2, dc = 0, dr = -1, steps = 2 + outsideLen},
    {entryCol = math.max(2, math.min(w - 1, pc)), entryRow = h - 1, dc = 0, dr = 1, steps = 2 + outsideLen},
    {entryCol = 2, entryRow = math.max(2, math.min(h - 1, pr)), dc = -1, dr = 0, steps = 2 + outsideLen},
    {entryCol = w - 1, entryRow = math.max(2, math.min(h - 1, pr)), dc = 1, dr = 0, steps = 2 + outsideLen}
  }

  local pick = sides[love.math.random(#sides)]

  local nearest = reachable[1]
  local bestD = math.huge
  for _, cell in ipairs(reachable) do
    local d = math.abs(cell.col - pick.entryCol) + math.abs(cell.row - pick.entryRow)
    if d < bestD then
      bestD = d
      nearest = cell
    end
  end

  digFloor(map, nearest.col, nearest.row, pick.entryCol, pick.entryRow)

  exitCells = {}
  exitMap = {}
  for i = 0, pick.steps - 1 do
    local cc = pick.entryCol + pick.dc * i
    local cr = pick.entryRow + pick.dr * i
    exitCells[#exitCells + 1] = {col = cc, row = cr}
    exitMap[cr .. ":" .. cc] = true
    if cr >= 1 and cr <= h and cc >= 1 and cc <= w then
      map[cr][cc] = 1
    end
  end

  runawaychild = true
  exitEntry = exitCells[1]
  exitGoal = exitCells[#exitCells]
  exitStepC, exitStepR = pick.dc, pick.dr
  exitLen = math.max(1, #exitCells)
  exitGoalX, exitGoalY = cellCenter(exitGoal.col, exitGoal.row)
end

local function clampOutsideHall()
  if not runawaychild or not p1x or not p1y or type(map) ~= "table" or not map[1] then
    return
  end

  local maxX = #map[1] * tileSize
  local maxY = #map * tileSize
  if p1x >= 0 and p1x <= maxX and p1y >= 0 and p1y <= maxY then
    return
  end

  local halfLane = tileSize * 0.28
  if exitStepC ~= 0 then
    local cy = (exitEntry.row - 0.5) * tileSize
    p1y = math.max(cy - halfLane, math.min(cy + halfLane, p1y))
    p1x = exitStepC > 0 and math.min(exitGoalX, p1x) or math.max(exitGoalX, p1x)
  elseif exitStepR ~= 0 then
    local cx = (exitEntry.col - 0.5) * tileSize
    p1x = math.max(cx - halfLane, math.min(cx + halfLane, p1x))
    p1y = exitStepR > 0 and math.min(exitGoalY, p1y) or math.max(exitGoalY, p1y)
  end
end

local function tickExitLight(dt)
  if not runawaychild or not exitGoalX or not exitGoalY or not p1x or not p1y then
    whiteFade = 0
    return
  end

  local dx = exitGoalX - p1x
  local dy = exitGoalY - p1y
  local dist = math.sqrt(dx * dx + dy * dy)
  local span = math.max(tileSize * 2, exitLen * tileSize)
  local t = 1.0 - math.min(1.0, dist / span)
  whiteFade = math.max(whiteFade, (t * t) * roofFrac)

  if dist <= tileSize * 0.7 and roofFrac >= 0.4 and not endingRun then
    endingRun = true
    endingClock = 0
    endingMode = "credits"
    whiteFade = 1.0
  end

  if endingRun then
    endingClock = endingClock + dt
    if endingMode == "credits" and endingClock >= CREDITS_SECS then
      endingMode = "black"
    end
  end
end

local function tickRoofOpen(dt)
  if thudTime > 0 then
    thudTime = math.max(0, thudTime - dt)
  end

  if lever and lever.pulled and not runawaychild then
    spawnEscapeHall()
  end

  if lever and lever.pulled and not openingRoof and not roofDone then
    openingRoof = true
    roofStage = 1
    roofClock = 0
    roofFrac = 1 / ROOF_STAGES
    playRoofThud(roofFrac)
  end

  if openingRoof and not roofDone then
    roofClock = roofClock + dt
    if roofClock >= ROOF_DELAY then
      roofClock = roofClock - ROOF_DELAY
      roofStage = math.min(ROOF_STAGES, roofStage + 1)
      roofFrac = roofStage / ROOF_STAGES
      playRoofThud(roofFrac)

      if roofStage >= ROOF_STAGES then
        openingRoof = false
        roofDone = true
        roofFrac = 1.0
      end
    end
  elseif roofDone then
    roofFrac = 1.0
  end

  tickExitLight(dt)
end

local function pickRadioSpot(cells)
  if type(cells) ~= "table" or #cells == 0 then
    return p1x or 200, p1y or 200
  end

  local far, mid = {}, {}
  for _, cell in ipairs(cells) do
    if cell.dist >= 8 then far[#far + 1] = cell
    elseif cell.dist >= 4 then mid[#mid + 1] = cell end
  end

  local pool = (#far > 0 and far) or (#mid > 0 and mid) or cells
  local chosen = pool[love.math.random(#pool)]
  return cellCenter(chosen.col, chosen.row)
end

local function reseedRun()
  runNum = runNum + 1
  local s = math.floor((os.time() % 1000000) * 1000 + (love.timer.getTime() * 100000) % 100000 + runNum * 7919)
  math.randomseed(s)
  love.math.setRandomSeed(s, (s * 1664525 + 1013904223) % 4294967295)
end

local function digBentHall(grid, c1, r1, c2, r2, horizFirst)
  local c, r = c1, r1
  if horizFirst then
    while c ~= c2 do
      grid[r][c] = 1
      c = c + (c < c2 and 1 or -1)
    end
    while r ~= r2 do
      grid[r][c] = 1
      r = r + (r < r2 and 1 or -1)
    end
  else
    while r ~= r2 do
      grid[r][c] = 1
      r = r + (r < r2 and 1 or -1)
    end
    while c ~= c2 do
      grid[r][c] = 1
      c = c + (c < c2 and 1 or -1)
    end
  end
  grid[r2][c2] = 1
end

local function makeBackupMap(w, h)
  local g = {}
  for r = 1, h do
    g[r] = {}
    for c = 1, w do g[r][c] = 2 end
  end

  local rooms = {}
  local tries = 0
  local want = love.math.random(7, 10)

  while #rooms < want and tries < 80 do
    tries = tries + 1
    local rw = love.math.random(3, 5)
    local rh = love.math.random(3, 5)
    local rc = love.math.random(2, math.max(2, w - rw - 1))
    local rr = love.math.random(2, math.max(2, h - rh - 1))

    local hit = false
    for _, rm in ipairs(rooms) do
      if rc <= rm.x2 + 1 and rc + rw - 1 >= rm.x1 - 1 and rr <= rm.y2 + 1 and rr + rh - 1 >= rm.y1 - 1 then
        hit = true
        break
      end
    end

    if not hit then
      for r = rr, rr + rh - 1 do
        for c = rc, rc + rw - 1 do g[r][c] = 1 end
      end
      rooms[#rooms + 1] = {
        x1 = rc, y1 = rr, x2 = rc + rw - 1, y2 = rr + rh - 1,
        cx = math.floor(rc + rw * 0.5), cy = math.floor(rr + rh * 0.5)
      }
    end
  end

  if #rooms == 0 then
    local mc, mr = math.floor(w * 0.5), math.floor(h * 0.5)
    for r = mr - 2, mr + 2 do
      for c = mc - 2, mc + 2 do g[r][c] = 1 end
    end
    return g
  end

  for i = 2, #rooms do
    digBentHall(g, rooms[i - 1].cx, rooms[i - 1].cy, rooms[i].cx, rooms[i].cy, (i % 2) == 0)
  end

  local loops = math.min(3, math.max(1, #rooms - 2))
  for i = 1, loops do
    local a, b = rooms[i], rooms[math.min(#rooms, i + 2)]
    if a and b and a ~= b then
      digBentHall(g, a.cx, a.cy, b.cx, b.cy, ((i + #rooms) % 2) == 1)
    end
  end

  for i = 1, math.min(3, #rooms) do
    local rm = rooms[i]
    local len = love.math.random(3, 5)
    local dir = love.math.random(1, 4)
    local sc, sr = rm.cx, rm.cy
    for _ = 1, len do
      if dir == 1 then sc = math.min(w - 1, sc + 1)
      elseif dir == 2 then sc = math.max(2, sc - 1)
      elseif dir == 3 then sr = math.min(h - 1, sr + 1)
      else sr = math.max(2, sr - 1) end
      g[sr][sc] = 1
    end
  end

  return g
end

local function tryAstrayGrid(mapW, mapH)
  if not (okAstray and astray) then
    return nil
  end

  local ok, grid = pcall(function()
    local rMin = love.math.random(3, 5)
    local rRand = love.math.random(2, 3)
    local rg = astray.RoomGenerator:new(rMin, rRand, rMin, rRand, love.math.random(3, 5))
    local gen = astray.Astray:new(
      love.math.random(6, math.max(6, mapW - 7)),
      love.math.random(6, math.max(6, mapH - 7)),
      love.math.random(30, 55),
      love.math.random(45, 75),
      love.math.random(55, 85),
      rg
    )
    local raw = gen:CellToTiles(gen:Generate(), {
      Wall = "#", Empty = ".", DoorN = ".", DoorS = ".", DoorE = ".", DoorW = "."
    }, mapW, mapH)

    local rows, cols = #raw[1], #raw
    local out = {}
    for r = 1, rows do
      out[r] = {}
      for c = 1, cols do
        out[r][c] = (raw[c][r] == "#") and 2 or 1
      end
    end
    return out
  end)

  if ok and type(grid) == "table" then
    return grid
  end
  return nil
end

local function linkIsolatedFloors(grid)
  local h, w = #grid, #grid[1]
  local floors = {}

  for r = 2, h - 1 do
    for c = 2, w - 1 do
      if grid[r][c] == 1 then floors[#floors + 1] = {col = c, row = r} end
    end
  end

  if #floors == 0 then
    local bak = makeBackupMap(w, h)
    for r = 1, h do grid[r] = bak[r] end
    for r = 2, h - 1 do
      for c = 2, w - 1 do
        if grid[r][c] == 1 then floors[#floors + 1] = {col = c, row = r} end
      end
    end
  end

  local seed = floors[love.math.random(#floors)]
  local seen = {}
  for r = 1, h do seen[r] = {} end

  local q = {{col = seed.col, row = seed.row}}
  seen[seed.row][seed.col] = true
  local head = 1
  local dirs = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}

  while head <= #q do
    local cur = q[head]
    head = head + 1
    for _, d in ipairs(dirs) do
      local nc, nr = cur.col + d[1], cur.row + d[2]
      if nc >= 2 and nc <= w - 1 and nr >= 2 and nr <= h - 1 and not seen[nr][nc] and grid[nr][nc] == 1 then
        seen[nr][nc] = true
        q[#q + 1] = {col = nc, row = nr}
      end
    end
  end

  for _, cell in ipairs(floors) do
    if not seen[cell.row][cell.col] then
      local best = q[1]
      local bestD = math.huge
      for _, v in ipairs(q) do
        local d = math.abs(v.col - cell.col) + math.abs(v.row - cell.row)
        if d < bestD then
          bestD = d
          best = v
        end
      end
      digBentHall(grid, cell.col, cell.row, best.col, best.row, true)

      local c, r = cell.col, cell.row
      while c ~= best.col do
        seen[r][c] = true
        q[#q + 1] = {col = c, row = r}
        c = c + (c < best.col and 1 or -1)
      end
      while r ~= best.row do
        seen[r][c] = true
        q[#q + 1] = {col = c, row = r}
        r = r + (r < best.row and 1 or -1)
      end
      seen[best.row][best.col] = true
    end
  end
end

local function placeSkeletons(cells)
  skelList = {}
  local count = love.math.random(3, 5)

  local pool = {}
  for _, c in ipairs(cells) do
    if c.dist >= 5 then pool[#pool + 1] = c end
  end
  if #pool == 0 then
    for _, c in ipairs(cells) do
      if c.dist >= 2 then pool[#pool + 1] = c end
    end
  end
  if #pool == 0 then pool = cells end

  for i = #pool, 2, -1 do
    local j = love.math.random(i)
    pool[i], pool[j] = pool[j], pool[i]
  end

  local minSepSq = (tileSize * 4) ^ 2

  for _, c in ipairs(pool) do
    if #skelList >= count then break end
    local wx, wy = cellCenter(c.col, c.row)
    local clear = true
    for _, sk in ipairs(skelList) do
      if (wx - sk.x) ^ 2 + (wy - sk.y) ^ 2 < minSepSq then
        clear = false
        break
      end
    end
    if clear then
      local s = skeleton.new(wx, wy, #skelList + 1)
      s.speed = skeleton.speed * (0.95 + love.math.random() * 0.25)
      s.chaseSpeed = skeleton.chaseSpeed * (0.95 + love.math.random() * 0.25)
      skelList[#skelList + 1] = s
    end
  end

  if #skelList == 0 and #pool > 0 then
    local wx, wy = cellCenter(pool[1].col, pool[1].row)
    local s = skeleton.new(wx, wy, 1)
    s.speed = skeleton.speed
    s.chaseSpeed = skeleton.chaseSpeed
    skelList[1] = s
  end
end

local function stepSkeletons(dt)
  for _, sk in ipairs(skelList) do skeleton.update(sk, dt) end
end

local function collideSkeletons()
  for _, sk in ipairs(skelList) do skeleton.resolveCollision(sk) end
end

local function depthY(obj, fallback)
  if type(obj) == "table" then
    if type(obj.getSortY) == "function" then
      local ok, y = pcall(obj.getSortY, obj)
      if ok and type(y) == "number" then return y end
    end
    for _, k in ipairs({"y", "py", "worldY", "drawY"}) do
      if type(obj[k]) == "number" then return obj[k] end
    end
  end
  return fallback or 0
end

local function drawPlayer()
  if shadowStaticShd then
    if shadowStaticShd:hasUniform("time") then shadowStaticShd:send("time", staticTime) end
    love.graphics.setShader(shadowStaticShd)
    player.draw()
  end
  love.graphics.setShader(playerShader)
  player.draw()
  love.graphics.setShader()
end

local function drawSkelShadows()
  for _, sk in ipairs(skelList) do
    if type(skeleton.drawShadow) == "function" then skeleton.drawShadow(sk) end
  end
end

local function drawSkelBody(sk)
  skeletonShader:send("time", staticTime)
  love.graphics.setShader(skeletonShader)
  skeleton.draw(sk)
  love.graphics.setShader()
end

local function pushGrounded(list, mod, fn, onGround)
  if type(mod) ~= "table" or type(fn) ~= "function" or mod.collected then return end
  if onGround == false then return end
  list[#list + 1] = {y = depthY(mod, 0), draw = fn}
end

local function sortedGroundList()
  local list = {
    {y = depthY(player, p1y or 0), draw = drawPlayer}
  }

  for _, sk in ipairs(skelList) do
    list[#list + 1] = {
      y = depthY(sk, sk.y or 0),
      draw = function() drawSkelBody(sk) end
    }
  end

  pushGrounded(list, radio, function()
    if type(radio.drawWorld) == "function" then radio.drawWorld() end
  end, true)

  if type(lever) == "table" and type(lever.drawWorld) == "function" then
    list[#list + 1] = {y = depthY(lever, 0), draw = lever.drawWorld}
  end

  table.sort(list, function(a, b) return (a.y or 0) < (b.y or 0) end)
  return list
end

local function drawFloatingPickups()
  if type(flashlight) == "table" and not flashlight.collected and type(flashlight.drawWorld) == "function" then
    flashlight.drawWorld()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setShader()
  end
  if type(bandage) == "table" and not bandage.collected and type(bandage.drawWorld) == "function" then
    bandage.drawWorld()
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setShader()
  end
end

local function buildFloor()
  reseedRun()
  clearExitAndRoof()

  local mapW, mapH = 28, 28
  local grid = tryAstrayGrid(mapW, mapH) or makeBackupMap(mapW, mapH)

  linkIsolatedFloors(grid)
  map = grid

  local openTiles = {}
  for r = 2, #map - 1 do
    for c = 2, #map[r] - 1 do
      if map[r][c] == 1 then openTiles[#openTiles + 1] = {col = c, row = r} end
    end
  end

  player.load()

  local start = openTiles[love.math.random(#openTiles)]
  if start then
    p1x, p1y = cellCenter(start.col, start.row)
  else
    p1x, p1y = cellCenter(2, 2)
  end

  local c0 = math.max(1, math.min(#map[1], math.floor(p1x / tileSize) + 1))
  local r0 = math.max(1, math.min(#map, math.floor(p1y / tileSize) + 1))
  local reach = floodFloor(c0, r0)

  local rx, ry = pickRadioSpot(reach)
  radio.load(rx, ry)
  flashlight.load()
  bandage.load()
  lever.load()
  placeSkeletons(reach)
  camX, camY = p1x, p1y
end

local function resetRun()
  p1Health = 100
  displayedHealth = 100
  p1HurtTimer = 0
  playerState = "idle"

  inGameClock = CLOCK_START
  staticTime = 0
  staticBurstRemaining = 0.25

  isDead = false
  deathTimer = 0
  clearExitAndRoof()

  if type(radio.resetSpawn) == "function" then radio.resetSpawn() end
  flashlight.resetSpawn()
  bandage.resetSpawn()
  lever.resetSpawn()
  buildFloor()
  subtitles.clear()
end

local function tryShader(list)
  for _, p in ipairs(list) do
    if assetExists(p) then
      local ok, sh = pcall(love.graphics.newShader, p)
      if ok and sh then return sh end
    end
  end
  return nil
end

function love.load()
  scale = 6
  tileSize = 16 * scale
  baseVisR = 225
  visionRadius = baseVisR
  camSpeed = 2.5
  baseWarp = 0.35
  fisheyeStrength = baseWarp

  hudFont = love.graphics.newFont(19)

  p1Health = p1Health or 100
  displayedHealth = p1Health

  isDead = false
  deathTimer = 0
  deathDuration = 2.2

  timeScale = 60.0
  inGameClock = CLOCK_START

  recBlinkTimer = 0
  recDotVisible = true

  staticTime = 0
  staticIntensity = 0.92
  staticStripeRarity = 0.84
  staticChancePerSec = 0.4
  staticBurstRemaining = 0

  audio.load()

  tiles = {
    [1] = love.graphics.newImage("sprites/stonetile.png"),
    [2] = love.graphics.newImage("sprites/stonewall.png")
  }
  for _, img in pairs(tiles) do
    img:setFilter("nearest", "nearest")
  end

  solidTiles = {[2] = true}

  buildFloor()

  local sw, sh = love.graphics.getWidth(), love.graphics.getHeight()
  sceneCanvas = love.graphics.newCanvas(sw, sh)
  postFisheyeCanvas = love.graphics.newCanvas(sw, sh)
  darknessCanvas = love.graphics.newCanvas(sw, sh)
  healthBarCanvas = love.graphics.newCanvas(64, 300)
  visionRadius = flashlight.getVisionRadius(baseVisR)
  lightImg = buildLightImage(visionRadius)
  idontknowwhatiamdoing = visionRadius

  shadowStaticShd = tryShader({
    "shadow_static.glsl", "shaders/shadow_static.glsl",
    "shadow_static.frag", "shaders/shadow_static.frag"
  })

  playerShader = love.graphics.newShader([[
    extern number amount;
    extern vec3 tint;

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
      vec4 texColor = Texel(tex, uv) * color;
      float lum = dot(texColor.rgb, vec3(0.299, 0.587, 0.114));
      vec3 grey = vec3(lum) * tint;
      vec3 finalRgb = mix(texColor.rgb, grey, amount);
      return vec4(finalRgb, texColor.a);
    }
  ]])
  playerShader:send("amount", 0.75)
  playerShader:send("tint", {0.98, 0.98, 0.99})

  skeletonShader = love.graphics.newShader([[
    extern number time;
    extern number desat;
    extern vec3 tint;
    extern vec3 shadowTint;

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
      vec4 texColor = Texel(tex, uv) * color;
      if (texColor.a <= 0.001) {
        return vec4(0.0);
      }

      float lum = dot(texColor.rgb, vec3(0.299, 0.587, 0.114));
      vec3 grey = vec3(lum) * tint;
      vec3 muted = mix(texColor.rgb, grey, desat);

      vec3 shaded = mix(shadowTint, muted, smoothstep(0.05, 0.85, lum));

      float scan = 0.94 + 0.06 * sin(screen_coords.y * 1.5 + time * 12.0);
      vec3 finalRgb = shaded * scan;

      return vec4(clamp(finalRgb, 0.0, 1.0), texColor.a);
    }
  ]])
  skeletonShader:send("desat", 0.82)
  skeletonShader:send("tint", {0.68, 0.72, 0.78})
  skeletonShader:send("shadowTint", {0.03, 0.05, 0.11})

  healthBlurShader = love.graphics.newShader([[
    extern vec2 texelSize;
    extern number blurRadius;
    extern number time;

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
      vec2 r = texelSize * blurRadius;
      vec4 sum = vec4(0.0);

      sum += Texel(tex, uv) * 0.24;
      sum += Texel(tex, uv + vec2(r.x, 0.0)) * 0.13;
      sum += Texel(tex, uv - vec2(r.x, 0.0)) * 0.13;
      sum += Texel(tex, uv + vec2(0.0, r.y)) * 0.13;
      sum += Texel(tex, uv - vec2(0.0, r.y)) * 0.13;
      sum += Texel(tex, uv + vec2(r.x, r.y)) * 0.06;
      sum += Texel(tex, uv - vec2(r.x, r.y)) * 0.06;
      sum += Texel(tex, uv + vec2(r.x, -r.y)) * 0.06;
      sum += Texel(tex, uv - vec2(r.x, -r.y)) * 0.06;

      vec4 tinted = sum * color;
      float grey = dot(tinted.rgb, vec3(0.299, 0.587, 0.114));
      float scan = 0.92 + 0.08 * sin(screen_coords.y * 1.4 + time * 10.0);
      float val = clamp(grey * scan, 0.0, 1.0);
      vec3 glow = vec3(val) + tinted.rgb * 0.22;

      return vec4(clamp(glow, 0.0, 1.0), tinted.a);
    }
  ]])
  healthBlurShader:send("texelSize", {1.0 / 64.0, 1.0 / 300.0})
  healthBlurShader:send("blurRadius", 2.8)

  fisheyeShader = love.graphics.newShader([[
    extern number strength;
    extern number zoom;

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
      vec2 p = uv * 2.0 - 1.0;
      float r2 = dot(p, p);
      vec2 warped = p * (1.0 + strength * r2) / zoom;
      vec2 finalUv = warped * 0.5 + 0.5;
      if (finalUv.x < 0.0 || finalUv.x > 1.0 || finalUv.y < 0.0 || finalUv.y > 1.0) {
        return vec4(0.004, 0.008, 0.02, 1.0);
      }
      return Texel(tex, finalUv) * color;
    }
  ]])
  fisheyeShader:send("strength", fisheyeStrength)
  fisheyeShader:send("zoom", 1.0 + fisheyeStrength * 0.5)

  staticShader = love.graphics.newShader([[
    extern number time;
    extern number intensity;
    extern number stripeRarity;
    extern number pixelSize;

    float hash1(float n) {
      return fract(sin(n) * 43758.5453123);
    }

    float hash2(vec2 p) {
      return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
    }

    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 screen_coords) {
      float tick = floor(time * 28.0);

      vec2 snapCoord = floor(screen_coords / pixelSize) * pixelSize;

      float thickBand = floor(snapCoord.y / (pixelSize * 4.0));
      float thinBand = floor(snapCoord.y / pixelSize);

      float thickSeed = hash1(thickBand * 13.1 + tick * 7.3);
      float thinSeed = hash1(thinBand * 29.7 + tick * 17.9);

      bool isThickBar = thickSeed > stripeRarity;
      bool isThinBar = thinSeed > (stripeRarity + 0.07);

      if (!isThickBar && !isThinBar) {
        return Texel(tex, uv) * color;
      }

      float activeBand = isThinBar ? thinBand : thickBand;

      float tearOffset = (hash1(activeBand * 3.7 + tick * 11.1) - 0.5) * 0.06;
      vec2 tornUv = vec2(clamp(uv.x + tearOffset, 0.0, 1.0), uv.y);
      vec4 baseScene = Texel(tex, tornUv) * color;

      float segX = floor(snapCoord.x / (pixelSize * 6.0));
      float segMask = hash2(vec2(segX, activeBand + tick * 5.0));
      if (segMask < 0.22) {
        return baseScene;
      }

      vec2 grainCell = vec2(
        floor(snapCoord.x / pixelSize),
        floor(snapCoord.y / pixelSize)
      );
      float n1 = hash2(grainCell + vec2(tick * 41.0, activeBand * 9.0));
      float n2 = hash2(grainCell - vec2(1.0, 0.0) + vec2(tick * 41.0, activeBand * 9.0));
      float snow = mix(n1, n2, 0.35);

      float shade = floor(snow * 4.0) / 3.0;

      float rowMod = mod(floor(snapCoord.y / pixelSize), 2.0);
      if (rowMod != 0.0) {
        shade *= 0.72;
      }

      vec3 staticRgb = vec3(shade);
      if (isThinBar) {
        staticRgb.r = clamp(shade * 1.12, 0.0, 1.0);
        staticRgb.b = clamp(shade * 0.92, 0.0, 1.0);
      }

      float barAlpha = isThinBar ? intensity : (intensity * 0.82);
      vec3 finalRgb = mix(baseScene.rgb, staticRgb, barAlpha);
      return vec4(finalRgb, baseScene.a);
    }
  ]])
end

function buildLightImage(radius)
  local r = math.max(32, math.floor(radius))
  local size = r * 2
  local imgData = love.image.newImageData(size, size)
  local cx, cy = r, r
  for y = 0, size - 1 do
    for x = 0, size - 1 do
      local dx = (x + 0.5) - cx
      local dy = (y + 0.5) - cy
      local dist = math.sqrt(dx * dx + dy * dy)
      local t = math.min(dist / r, 1)
      local alpha = math.pow(t, 1.4)
      imgData:setPixel(x, y, 0.004, 0.008, 0.02, alpha)
    end
  end
  local img = love.graphics.newImage(imgData)
  img:setFilter("linear", "linear")
  return img
end

function love.update(dt)
  audio.update(dt)
  subtitles.update(dt)
  flashlight.update(dt)
  bandage.update(dt)
  lever.update(dt)
  tickRoofOpen(dt)

  p1Health = math.max(0, math.min(100, p1Health or 100))
  displayedHealth = displayedHealth + (p1Health - displayedHealth) * math.min(1, dt * 10)

  local hurtFrac = 1.0 - (displayedHealth / 100)
  fisheyeStrength = baseWarp + hurtFrac * 0.08
  fisheyeShader:send("strength", fisheyeStrength)
  fisheyeShader:send("zoom", 1.0 + fisheyeStrength * 0.5)

  local scaledBase = math.floor(baseVisR * (1.0 - hurtFrac * 0.14))
  visionRadius = math.floor(flashlight.getVisionRadius(scaledBase))
  if math.abs(visionRadius - idontknowwhatiamdoing) >= 2 then
    lightImg = buildLightImage(visionRadius)
    idontknowwhatiamdoing = visionRadius
  end

  if not isDead and p1Health <= 0 then
    isDead = true
    deathTimer = 0
    staticBurstRemaining = deathDuration
  end

  if isDead then
    deathTimer = deathTimer + dt
    staticTime = staticTime + dt * 1.8
    staticBurstRemaining = math.max(staticBurstRemaining, 0.2)
    if deathTimer >= deathDuration then resetRun() end
    return
  end

  if not endingRun then
    local ox, oy = p1x, p1y
    movement.update(dt)
    if runawaychild and ox == p1x and oy == p1y then
      local spd = 240
      local vx, vy = 0, 0
      if love.keyboard.isDown("w", "up") then vy = vy - 1 end
      if love.keyboard.isDown("s", "down") then vy = vy + 1 end
      if love.keyboard.isDown("a", "left") then vx = vx - 1 end
      if love.keyboard.isDown("d", "right") then vx = vx + 1 end
      if vx ~= 0 or vy ~= 0 then
        local mag = math.sqrt(vx * vx + vy * vy)
        local nx = p1x + (vx / mag) * spd * dt
        local ny = p1y + (vy / mag) * spd * dt
        local nc = math.floor(nx / tileSize) + 1
        local nr = math.floor(ny / tileSize) + 1
        if isTileWalkable(nc, nr) then
          p1x, p1y = nx, ny
        end
      end
    end
    clampOutsideHall()
    radio.update(dt)
    stepSkeletons(dt)
    collideSkeletons()
  end

  tickExitLight(dt)

  inGameClock = (inGameClock + dt * timeScale) % SECS_PER_DAY

  recBlinkTimer = recBlinkTimer + dt
  if recBlinkTimer >= 0.6 then
    recBlinkTimer = recBlinkTimer - 0.6
    recDotVisible = not recDotVisible
  end

  staticTime = staticTime + dt
  if staticBurstRemaining > 0 then
    staticBurstRemaining = math.max(0, staticBurstRemaining - dt)
  elseif love.math.random() < staticChancePerSec * dt then
    staticBurstRemaining = love.math.random(0.08, 0.35)
  end
end

function drawMap()
  local floorImg = tiles and tiles[1]
  local wallImg = tiles and tiles[2]

  for r = 1, #map do
    for c = 1, #map[r] do
      local id = map[r][c]
      local img = tiles[id]
      if img then
        local x, y = (c - 1) * tileSize, (r - 1) * tileSize

        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(img, x, y, 0, scale, scale)

        if runawaychild and not solidTiles[id] and exitGoalX and exitGoalY then
          local cx, cy = cellCenter(c, r)
          local dx, dy = exitGoalX - cx, exitGoalY - cy
          local d = math.sqrt(dx * dx + dy * dy)
          local prox = math.max(0, 1.0 - d / (exitLen * tileSize))
          if prox > 0.02 then
            love.graphics.setColor(1, 1, 1, prox * 0.72 * roofFrac)
            love.graphics.rectangle("fill", x, y, tileSize, tileSize)
          end
        end

        if solidTiles[id] then
          local lip = math.max(2, math.floor(scale * 0.75))
          love.graphics.setColor(1, 1, 1, 0.14)
          love.graphics.rectangle("fill", x, y, tileSize, lip)

          love.graphics.setColor(0, 0, 0, 0.35)
          love.graphics.rectangle("fill", x, y + tileSize - lip * 2, tileSize, lip * 2)

          local below = map[r + 1] and map[r + 1][c]
          if (below and not solidTiles[below]) or isCorridorTile(c, r + 1) then
            love.graphics.setColor(0, 0, 0, 0.45)
            love.graphics.rectangle("fill", x, y + tileSize, tileSize, math.floor(tileSize * 0.35))
          end
        end
      end
    end
  end

  if runawaychild and floorImg then
    local rows, cols = #map, #map[1]
    for i, cell in ipairs(exitCells) do
      if cell.row < 1 or cell.row > rows or cell.col < 1 or cell.col > cols then
        local x, y = (cell.col - 1) * tileSize, (cell.row - 1) * tileSize
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(floorImg, x, y, 0, scale, scale)

        if wallImg then
          if exitStepC == 0 then
            love.graphics.draw(wallImg, x - tileSize, y, 0, scale, scale)
            love.graphics.draw(wallImg, x + tileSize, y, 0, scale, scale)
          else
            love.graphics.draw(wallImg, x, y - tileSize, 0, scale, scale)
            love.graphics.draw(wallImg, x, y + tileSize, 0, scale, scale)
          end
        end

        local prog = i / math.max(1, #exitCells)
        love.graphics.setColor(1, 1, 1, math.min(0.95, prog * 0.9 * math.max(0.25, roofFrac)))
        love.graphics.rectangle("fill", x, y, tileSize, tileSize)
      end
    end

    local pulse = 0.55 + 0.45 * math.sin(staticTime * 6.0)
    for i, cell in ipairs(exitCells) do
      local cx, cy = cellCenter(cell.col, cell.row)
      local prog = i / math.max(1, #exitCells)
      love.graphics.setColor(1, 1, 1, (0.2 + prog * 0.65) * pulse)
      love.graphics.circle("fill", cx, cy, 7 + prog * 6)
    end
  end

  love.graphics.setColor(1, 1, 1, 1)
end

local function drawHealthBar(sh)
  local prevCanvas = love.graphics.getCanvas()
  local prevShader = love.graphics.getShader()

  local barW = 14
  local barH = math.min(240, math.floor(sh * 0.34))
  local x = 22
  local y = math.floor((sh - barH) * 0.5)

  love.graphics.setCanvas(healthBarCanvas)
  love.graphics.clear(0, 0, 0, 0)

  love.graphics.setColor(0.08, 0.08, 0.08, 0.72)
  love.graphics.rectangle("fill", 4, 4, barW + 8, barH + 8, 3, 3)

  love.graphics.setColor(0.2, 0.2, 0.2, 0.85)
  love.graphics.rectangle("fill", 8, 8, barW, barH, 2, 2)

  local ratio = math.max(0, math.min(1, (displayedHealth or 100) / 100))
  local fillH = math.floor(barH * ratio)
  local fillY = 8 + (barH - fillH)

  local pulse = 1.0
  if (p1Health or 100) <= 35 then
    pulse = 0.72 + 0.28 * math.sin(staticTime * 11.0)
  end

  if fillH > 0 then
    love.graphics.setColor(0.86 * pulse, 0.86 * pulse, 0.86 * pulse, 0.95)
    love.graphics.rectangle("fill", 8, fillY, barW, fillH, 2, 2)

    love.graphics.setColor(1, 1, 1, 0.9)
    love.graphics.rectangle("fill", 8, fillY, barW, math.min(3, fillH), 1, 1)
  end

  love.graphics.setColor(0.75, 0.75, 0.75, 0.55)
  for i = 1, 4 do
    local tickY = 8 + math.floor((barH * i) / 5)
    love.graphics.rectangle("fill", 20, tickY, 5, 1)
  end

  love.graphics.setCanvas(prevCanvas)
  healthBlurShader:send("time", staticTime)
  love.graphics.setShader(healthBlurShader)
  love.graphics.setColor(1, 1, 1, 1)

  local pad = 8
  local cropQuad = love.graphics.newQuad(0, 0, barW + pad * 2 + 12, barH + pad * 2, 64, 300)
  love.graphics.draw(healthBarCanvas, cropQuad, x - pad, y - pad)

  love.graphics.setShader(prevShader)
  love.graphics.setColor(1, 1, 1, 1)
end

local function slotScale(mod)
  if type(mod) ~= "table" or not mod.image then return 1 end
  local iw, ih = mod.image:getDimensions()
  return SLOT_PX / math.max(1, iw, ih)
end

local function drawInventory(sw, sh)
  local slotIdx = 0
  local cy = sh - HUD_PAD - SLOT_PX * 0.5

  local function drawItem(mod, alpha)
    if type(mod) ~= "table" or not mod.collected or not mod.image then return end
    local iw, ih = mod.image:getDimensions()
    local sc = slotScale(mod)
    local rx = sw - HUD_PAD - slotIdx * (SLOT_PX + SLOT_GAP) - SLOT_PX * 0.5
    love.graphics.setColor(1, 1, 1, alpha or 0.95)
    love.graphics.draw(mod.image, math.floor(rx), math.floor(cy), 0, sc, sc, iw * 0.5, ih * 0.5)
    love.graphics.setColor(1, 1, 1, 1)
    slotIdx = slotIdx + 1
  end

  drawItem(radio, 0.95)
  if type(flashlight) == "table" and flashlight.collected then
    local fa = (type(flashlight.isActive) == "function" and flashlight.isActive()) and 0.95 or 0.5
    drawItem(flashlight, fa)
  end
  if type(bandage) == "table" and bandage.collected and not bandage.used then
    drawItem(bandage, 0.95)
  end
end

local function drawHud(sw, sh)
  local prevFont = love.graphics.getFont()
  love.graphics.setFont(hudFont)

  local pad = 16
  local bx, by = 8, 4

  local timeStr = fmtClock(inGameClock)
  local timeW, timeH = hudFont:getWidth(timeStr), hudFont:getHeight()

  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", pad - bx, pad - by, timeW + bx * 2, timeH + by * 2)
  love.graphics.setColor(1, 1, 1, 0.92)
  love.graphics.print(timeStr, pad, pad)

  local recText = isDead and "LOST" or "REC"
  local recTextW = hudFont:getWidth(recText)
  local dotR = math.max(7, math.floor(timeH * 0.24))
  local gap = 10
  local totalW = recTextW + gap + dotR * 2
  local rightX = sw - pad - totalW

  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", rightX - bx, pad - by, totalW + bx * 2, timeH + by * 2)
  love.graphics.setColor(1, 1, 1, 0.95)
  love.graphics.print(recText, rightX, pad)

  if recDotVisible then
    love.graphics.setColor(0.95, 0.12, 0.12, 1)
    love.graphics.circle("fill", rightX + recTextW + gap + dotR, pad + timeH * 0.5, dotR)
  end

  if runawaychild and not endingRun then
    local cue = "EXIT OPEN. FIND THE CORRIDOR AND FOLLOW THE LIGHT. GOOD LUCK."
    local cw = hudFont:getWidth(cue)
    local cx = math.floor((sw - cw) * 0.5)
    love.graphics.setColor(0, 0, 0, 0.65)
    love.graphics.rectangle("fill", cx - bx, pad - by, cw + bx * 2, timeH + by * 2)
    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.print(cue, cx, pad)
  end

  love.graphics.setFont(prevFont)
  love.graphics.setColor(1, 1, 1, 1)

  drawHealthBar(sh)

  local origR, origF, origB = radio.drawHud, flashlight.drawHud, bandage.drawHud
  radio.drawHud = function(w, h)
    if not radio.collected and radio.nearPlayer and type(origR) == "function" then origR(w, h) end
  end
  flashlight.drawHud = function(w, h)
    if not flashlight.collected and flashlight.nearPlayer and type(origF) == "function" then origF(w, h) end
  end
  bandage.drawHud = function(w, h)
    if not bandage.collected and bandage.nearPlayer and type(origB) == "function" then origB(w, h) end
  end

  if type(radio.drawHud) == "function" then radio.drawHud(sw, sh) end
  flashlight.drawHud(sw, sh)
  bandage.drawHud(sw, sh)
  lever.drawHud(sw, sh)
  drawInventory(sw, sh)

  radio.drawHud, flashlight.drawHud, bandage.drawHud = origR, origF, origB
  subtitles.drawHud(sw, sh)
end

local function drawEndScreen(sw, sh)
  if not endingRun then return end

  if endingMode == "credits" then
    love.graphics.setColor(0.02, 0.02, 0.03, 0.96)
    love.graphics.rectangle("fill", 0, 0, sw, sh)

    local prevFont = love.graphics.getFont()
    love.graphics.setFont(hudFont)

    local lines = {
      "CREDITS",
      "",
      "Design & Code — Rishit Jain",
      "Dungeon Generator — Astray",
      "Audio & Shaders — LÖVE Framework",
      "",
      "Thank you for playing"
    }
    local lh = hudFont:getHeight() + 10
    local top = math.floor((sh - #lines * lh) * 0.5)

    for i, line in ipairs(lines) do
      local lx = math.floor((sw - hudFont:getWidth(line)) * 0.5)
      love.graphics.setColor(1, 1, 1, i == 1 and 1.0 or 0.85)
      love.graphics.print(line, lx, top + (i - 1) * lh)
    end

    love.graphics.setFont(prevFont)
    love.graphics.setColor(1, 1, 1, 1)
  elseif endingMode == "black" then
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

local function drawDeathScreen(sw, sh)
  if not isDead then return end

  local p = math.min(1, deathTimer / deathDuration)
  local pulse = 0.5 + 0.5 * math.sin(deathTimer * 28.0)

  local flash = math.max(0, 1.0 - p * 4.0) * 0.65
  if flash > 0 then
    love.graphics.setColor(1, 1, 1, flash)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
  end

  love.graphics.setColor(0.004, 0.008, 0.02, math.min(0.96, p * 1.15))
  love.graphics.rectangle("fill", 0, 0, sw, sh)

  love.graphics.setColor(0.85, 0.85, 0.85, 0.14 + 0.12 * pulse)
  for i = 1, 6 do
    love.graphics.rectangle("fill", 0, (deathTimer * 420 + i * 97) % sh, sw, 2 + (i % 3) * 2)
  end

  local prevFont = love.graphics.getFont()
  love.graphics.setFont(hudFont)
  local msg = "NO SIGNAL"
  local mw, mh = hudFont:getWidth(msg), hudFont:getHeight()
  local jx = math.sin(deathTimer * 55) * 3 * (1 - p * 0.5)
  local jy = math.cos(deathTimer * 43) * 2 * (1 - p * 0.5)

  love.graphics.setColor(1, 1, 1, 0.85 * (0.4 + 0.6 * pulse))
  love.graphics.print(msg, math.floor((sw - mw) * 0.5 + jx), math.floor((sh - mh) * 0.5 + jy))
  love.graphics.setFont(prevFont)
  love.graphics.setColor(1, 1, 1, 1)
end

function love.draw()
  local sw, sh = love.graphics.getWidth(), love.graphics.getHeight()
  local dp = isDead and math.min(1, deathTimer / deathDuration) or 0
  local z = 1.0 + dp * 0.25

  local tf = thudTime > 0 and (thudTime / 0.14) or 0
  local jx = (isDead and math.sin(deathTimer * 60) * 8 * (1 - dp * 0.6) or 0) + math.sin(staticTime * 95) * thudPower * tf
  local jy = (isDead and math.cos(deathTimer * 52) * 8 * (1 - dp * 0.6) or 0) + math.cos(staticTime * 83) * thudPower * tf

  local ox = sw * 0.5 - camX + jx
  local oy = sh * 0.5 - camY + jy

  love.graphics.setCanvas(sceneCanvas)
  love.graphics.clear(0.02, 0.04, 0.1, 1)

  love.graphics.push()
  love.graphics.translate(sw * 0.5, sh * 0.5)
  love.graphics.scale(z, z)
  love.graphics.translate(-sw * 0.5 + ox, -sh * 0.5 + oy)

  drawMap()
  drawSkelShadows()
  drawFloatingPickups()

  for _, item in ipairs(sortedGroundList()) do
    item.draw()
  end

  love.graphics.pop()

  local spx = (p1x + ox - sw * 0.5) * z + sw * 0.5
  local spy = (p1y + oy - sh * 0.5) * z + sh * 0.5

  love.graphics.setCanvas(darknessCanvas)
  love.graphics.clear(0.004, 0.008, 0.02, 1)

  love.graphics.setBlendMode("replace")
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(lightImg, spx - visionRadius, spy - visionRadius)

  if roofFrac > 0 then
    local oh = math.min(sh, math.floor(sh * roofFrac))
    if oh > 0 then
      love.graphics.setColor(0.004, 0.008, 0.02, 0.25)
      love.graphics.rectangle("fill", 0, 0, sw, oh)
    end
  end

  if runawaychild and whiteFade > 0 then
    love.graphics.setColor(1, 1, 1, math.min(1, whiteFade * 1.15))
    love.graphics.rectangle("fill", 0, 0, sw, sh)
  end
  love.graphics.setBlendMode("alpha")

  love.graphics.setCanvas(sceneCanvas)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(darknessCanvas, 0, 0)

  if runawaychild and whiteFade > 0 then
    love.graphics.setColor(1, 1, 1, math.min(1, whiteFade))
    love.graphics.rectangle("fill", 0, 0, sw, sh)
    love.graphics.setColor(1, 1, 1, 1)
  end

  if staticBurstRemaining > 0 then
    love.graphics.setCanvas(postFisheyeCanvas)
    love.graphics.setShader(fisheyeShader)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(sceneCanvas, 0, 0)
    love.graphics.setCanvas()

    staticShader:send("time", staticTime)
    staticShader:send("intensity", staticIntensity)
    staticShader:send("stripeRarity", staticStripeRarity)
    staticShader:send("pixelSize", scale)
    love.graphics.setShader(staticShader)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(postFisheyeCanvas, 0, 0)
    love.graphics.setShader()
  else
    love.graphics.setCanvas()
    love.graphics.setShader(fisheyeShader)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(sceneCanvas, 0, 0)
    love.graphics.setShader()
  end

  drawHud(sw, sh)
  drawDeathScreen(sw, sh)
  drawEndScreen(sw, sh)
end

function love.keypressed(key)
  if key == "escape" then
    love.event.quit()
  elseif key == "e" then
    if not radio.tryCollect() and not lever.tryPull() and not flashlight.tryCollect() then
      bandage.tryCollect()
    end
  elseif key == "h" then
    if type(bandage.tryUse) == "function" then bandage.tryUse() end
  end
end
