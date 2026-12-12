local radio = {}

radio.pickupRadius = 64
radio.iconScale = 4
radio.worldScaleFactor = 0.6
radio.debugSpawnNearPlayer = false
radio.debugSpawnRadius = 260
radio.pingIntervalMin = 4.5
radio.pingIntervalMax = 7.5
radio.pingDuration = 0.85

local spawnedOnce = false
local dialogueTriggered = false
local pingCooldown = 2.5
local pingActiveTimer = 0
local helloSource = nil

local function fileExists(path)
  if not path then
    return false
  end
  if love.filesystem and type(love.filesystem.getInfo) == "function" then
    return love.filesystem.getInfo(path) ~= nil
  end
  if love.filesystem and type(love.filesystem.exists) == "function" then
    return love.filesystem.exists(path)
  end
  return false
end

local function getHelloSource()
  if helloSource then
    return helloSource
  end
  local path = "dialogue/hello.mp3"
  if fileExists(path) then
    local okSrc, src = pcall(love.audio.newSource, path, "stream")
    if okSrc and src then
      helloSource = src
    end
  end
  return helloSource
end

local function playHelloAudio(volume)
  if dialogueTriggered then
    return
  end
  dialogueTriggered = true

  local src = getHelloSource()
  if src then
    src:stop()
    src:setVolume(volume or 0.3)
    src:play()
  end
end

local function isWalkableWorld(wx, wy)
  if not map or #map == 0 or not map[1] then
    return true
  end
  local ts = tileSize or ((scale or 6) * 16)
  local col = math.floor(wx / ts) + 1
  local row = math.floor(wy / ts) + 1
  if not map[row] or not map[row][col] then
    return false
  end
  if solidTiles and solidTiles[map[row][col]] then
    return false
  end
  return true
end

local function findFallbackWalkablePosition(fallbackX, fallbackY)
  if isWalkableWorld(fallbackX, fallbackY) then
    return fallbackX, fallbackY
  end
  if type(map) == "table" then
    local ts = tileSize or ((scale or 6) * 16)
    for r = 1, #map do
      for c = 1, #map[r] do
        if not (solidTiles and solidTiles[map[r][c]]) then
          return (c - 0.5) * ts, (r - 0.5) * ts
        end
      end
    end
  end
  return fallbackX, fallbackY
end

local function pickRandomWalkableTile(avoidX, avoidY, minDist)
  if type(map) ~= "table" or #map == 0 or not map[1] then
    return avoidX or 200, avoidY or 200
  end

  local ts = tileSize or ((scale or 6) * 16)
  local candidates = {}
  local nearCandidates = {}
  local fallback = nil
  local minDistSq = (minDist or 0) * (minDist or 0)
  local debugRadiusSq = (radio.debugSpawnRadius or 260) * (radio.debugSpawnRadius or 260)

  for r = 1, #map do
    for c = 1, #map[r] do
      if not (solidTiles and solidTiles[map[r][c]]) then
        local wx = (c - 0.5) * ts
        local wy = (r - 0.5) * ts
        if not fallback then
          fallback = { x = wx, y = wy }
        end

        if p1x and p1y then
          local pdx = wx - p1x
          local pdy = wy - p1y
          local pdistSq = pdx * pdx + pdy * pdy
          if pdistSq <= debugRadiusSq and pdistSq >= (radio.pickupRadius * radio.pickupRadius) then
            nearCandidates[#nearCandidates + 1] = { x = wx, y = wy }
          end
        end

        if avoidX and avoidY then
          local dx = wx - avoidX
          local dy = wy - avoidY
          if (dx * dx + dy * dy) >= minDistSq then
            candidates[#candidates + 1] = { x = wx, y = wy }
          end
        else
          candidates[#candidates + 1] = { x = wx, y = wy }
        end
      end
    end
  end

  if radio.debugSpawnNearPlayer and #nearCandidates > 0 then
    local pick = nearCandidates[love.math.random(1, #nearCandidates)]
    return pick.x, pick.y
  end

  if #candidates > 0 then
    local pick = candidates[love.math.random(1, #candidates)]
    return pick.x, pick.y
  end
  if fallback then
    return fallback.x, fallback.y
  end
  return avoidX or 200, avoidY or 200
end

function radio.load(x, y)
  radio.image = love.graphics.newImage("sprites/radio.png")
  radio.image:setFilter("nearest", "nearest")

  radio.collected = false
  radio.nearPlayer = false
  pingCooldown = 2.0 + love.math.random() * 2.0
  pingActiveTimer = 0

  if spawnedOnce and radio.x and radio.y then
    local fx, fy = findFallbackWalkablePosition(radio.x, radio.y)
    radio.x, radio.y = fx, fy
    return
  end

  spawnedOnce = true
  local rx, ry
  if radio.debugSpawnNearPlayer and p1x and p1y then
    rx, ry = pickRandomWalkableTile(p1x, p1y, (tileSize or ((scale or 6) * 16)) * 2)
  elseif x and y then
    rx, ry = findFallbackWalkablePosition(x, y)
  else
    local ts = tileSize or ((scale or 6) * 16)
    rx, ry = pickRandomWalkableTile(p1x, p1y, ts * 4)
  end

  radio.x = rx
  radio.y = ry
end

function radio.resetSpawn()
  spawnedOnce = false
  dialogueTriggered = false
  radio.x = nil
  radio.y = nil
  radio.collected = false
  radio.nearPlayer = false
  pingActiveTimer = 0
  if helloSource then
    helloSource:stop()
  end
end

function radio.isNearPlayer()
  if radio.collected or not radio.x or not radio.y or not p1x or not p1y then
    return false
  end
  local dx = p1x - radio.x
  local dy = p1y - radio.y
  return (dx * dx + dy * dy) <= (radio.pickupRadius * radio.pickupRadius)
end

function radio.update(dt)
  dt = dt or 0
  radio.nearPlayer = radio.isNearPlayer()

  if radio.collected or not radio.x or not radio.y then
    pingActiveTimer = 0
    return
  end

  if pingActiveTimer > 0 then
    pingActiveTimer = math.max(0, pingActiveTimer - dt)
  else
    pingCooldown = pingCooldown - dt
    if pingCooldown <= 0 then
      pingActiveTimer = radio.pingDuration
      pingCooldown = radio.pingIntervalMin + love.math.random() * (radio.pingIntervalMax - radio.pingIntervalMin)
    end
  end
end

function radio.tryCollect()
  if radio.collected or not radio.isNearPlayer() then
    return false
  end

  radio.collected = true
  radio.nearPlayer = false
  pingActiveTimer = 0

  playHelloAudio(0.3)

  local okSub, subtitles = pcall(require, "subtitles")
  if okSub and type(subtitles) == "table" and type(subtitles.play) == "function" then
    subtitles.play({
      {
        text = "static crackles... hello? - hello? if anyone is hearing this. you are in danger.",
        duration = 6.8
      },
      {
        text = "you need to run; get out. they are coming.",
        duration = 5.0
      },
      {
        text = "there are creatures here. they follow you. they can smell you from a mile away (っ °Д °;)っ",
        duration = 4.4
      }
    }, { replace = false })
  end

  return true
end

function radio.drawWorld()
  if radio.collected or not radio.image or not radio.x or not radio.y then
    return
  end

  local s = (scale or 6) * (radio.worldScaleFactor or 0.6)
  local w, h = radio.image:getDimensions()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(radio.image, math.floor(radio.x), math.floor(radio.y), 0, s, s, w * 0.5, h * 0.5)
end

local function drawTooltip(sw, sh, font)
  local tipText = "e  collect"
  local tw = font:getWidth(tipText)
  local th = font:getHeight()
  local tx = math.floor((sw - tw) * 0.5)
  local ty = math.floor(sh * 0.62)

  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", tx - 6, ty - 2, tw + 12, th + 4, 2, 2)

  love.graphics.setColor(0.85, 0.87, 0.9, 0.68)
  love.graphics.print(tipText, tx, ty)
end

local function getCornerPingAnchor(sw, sh, dx, dy)
  local marginX = 56
  local topY = 74
  local bottomY = sh - 74

  local onRight = (dx >= 0)
  local onBottom = (dy >= 0)

  local cx = onRight and (sw - marginX) or marginX
  local cy = onBottom and bottomY or topY
  return cx, cy
end

local function drawCornerPing(sw, sh)
  if radio.collected or pingActiveTimer <= 0 or not radio.x or not radio.y then
    return
  end

  local originX = p1x or camX or radio.x
  local originY = p1y or camY or radio.y
  local dx = radio.x - originX
  local dy = radio.y - originY
  if (dx * dx + dy * dy) < 4 then
    return
  end

  local progress = 1.0 - (pingActiveTimer / radio.pingDuration)
  local alpha = (1.0 - progress) * 0.9
  local angle = math.atan2(dy, dx)
  local cx, cy = getCornerPingAnchor(sw, sh, dx, dy)

  love.graphics.push()
  love.graphics.translate(cx, cy)

  local waveRadius = 8 + progress * 16
  love.graphics.setColor(0.85, 0.95, 1.0, alpha * 0.55)
  love.graphics.setLineWidth(2)
  love.graphics.circle("line", 0, 0, waveRadius)

  love.graphics.rotate(angle)
  love.graphics.setColor(0.95, 0.98, 1.0, alpha)
  love.graphics.polygon("fill", 11, 0, -5, -7, -1, 0, -5, 7)

  love.graphics.pop()
  love.graphics.setLineWidth(1)
end

function radio.drawHud(sw, sh)
  if not radio.image then
    return
  end

  local prevFont = love.graphics.getFont()
  local font = hudFont or prevFont
  love.graphics.setFont(font)

  if not radio.collected then
    local questText = "Find the radio"
    local qx = 22
    local qy = sh - 44
    love.graphics.setColor(0, 0, 0, 0.55)
    love.graphics.rectangle("fill", qx - 6, qy - 4, font:getWidth(questText) + 12, font:getHeight() + 8)
    love.graphics.setColor(1, 1, 1, 0.95)
    love.graphics.print(questText, qx, qy)

    drawCornerPing(sw, sh)

    if radio.nearPlayer then
      drawTooltip(sw, sh, font)
    end
  end

  love.graphics.setFont(prevFont)
  love.graphics.setColor(1, 1, 1, 1)
end

return radio
