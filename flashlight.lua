local flashlight = {}

flashlight.pickupRadius = 64
flashlight.iconScale = 3
flashlight.worldScaleFactor = 0.3
flashlight.duration = 15.0
flashlight.screenVisionFactor = 0.65
flashlight.activeVisionFloor = 380
flashlight.debugSpawnNearPlayer = false
flashlight.debugSpawnRadius = 260

local activeTimer = 0
local spawnedOnce = false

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

local function pickRandomWalkableTile(avoidX, avoidY, minDist)
  if type(map) ~= "table" or #map == 0 or not map[1] then
    return avoidX or 200, avoidY or 200
  end

  local ts = tileSize or ((scale or 6) * 16)
  local candidates = {}
  local nearCandidates = {}
  local fallback = nil
  local minDistSq = (minDist or 0) * (minDist or 0)
  local debugRadiusSq = (flashlight.debugSpawnRadius or 260) * (flashlight.debugSpawnRadius or 260)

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
          if pdistSq <= debugRadiusSq and pdistSq >= (flashlight.pickupRadius * flashlight.pickupRadius) then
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

  if flashlight.debugSpawnNearPlayer and #nearCandidates > 0 then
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

function flashlight.load(x, y)
  flashlight.image = love.graphics.newImage("sprites/flashlight.png")
  flashlight.image:setFilter("nearest", "nearest")

  activeTimer = 0
  flashlight.collected = false
  flashlight.nearPlayer = false

  if spawnedOnce and flashlight.x and flashlight.y then
    return
  end

  spawnedOnce = true
  local fx, fy
  if x and y then
    fx, fy = x, y
  else
    local ts = tileSize or ((scale or 6) * 16)
    fx, fy = pickRandomWalkableTile(p1x, p1y, ts * 4)
  end

  flashlight.x = fx
  flashlight.y = fy
end

function flashlight.resetSpawn()
  spawnedOnce = false
  flashlight.x = nil
  flashlight.y = nil
  flashlight.collected = false
  flashlight.nearPlayer = false
  activeTimer = 0
end

function flashlight.isActive()
  return activeTimer > 0
end

function flashlight.getTimeLeft()
  return math.max(0, activeTimer)
end

function flashlight.getVisionRadius(baseRadius)
  local base = baseRadius or visionRadius or 225
  if activeTimer <= 0 then
    return base
  end
  local sw, sh = love.graphics.getDimensions()
  local screenBoost = math.min(sw, sh) * (flashlight.screenVisionFactor or 0.65)
  return math.max(base + 140, math.min(flashlight.activeVisionFloor or 380, screenBoost))
end

function flashlight.isNearPlayer()
  if flashlight.collected or not flashlight.x or not flashlight.y or not p1x or not p1y then
    return false
  end
  local dx = p1x - flashlight.x
  local dy = p1y - flashlight.y
  return (dx * dx + dy * dy) <= (flashlight.pickupRadius * flashlight.pickupRadius)
end

function flashlight.update(dt)
  dt = dt or 0

  if activeTimer > 0 then
    activeTimer = math.max(0, activeTimer - dt)
  end

  if not flashlight.collected then
    flashlight.nearPlayer = flashlight.isNearPlayer()
  else
    flashlight.nearPlayer = false
  end
end

function flashlight.tryCollect()
  if not flashlight.collected and flashlight.isNearPlayer() then
    flashlight.collected = true
    flashlight.nearPlayer = false
    activeTimer = flashlight.duration

    local okSub, subtitles = pcall(require, "subtitles")
    if okSub and type(subtitles) == "table" and type(subtitles.play) == "function" then
      subtitles.play({
        {
          text = "it wont last long, its battery has almost run out.",
          duration = 3.2
        }
      }, { replace = false })
    end

    return true
  end
  return false
end

function flashlight.drawWorld()
  if flashlight.collected or not flashlight.image or not flashlight.x or not flashlight.y then
    return
  end

  local s = (scale or 6) * (flashlight.worldScaleFactor or 0.3)
  local w, h = flashlight.image:getDimensions()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(flashlight.image, math.floor(flashlight.x), math.floor(flashlight.y), 0, s, s, w * 0.5, h * 0.5)
end

local function drawTooltip(sw, sh, font)
  local tipText = "e  flashlight"
  local tw = font:getWidth(tipText)
  local th = font:getHeight()
  local tx = math.floor((sw - tw) * 0.5)
  local ty = math.floor(sh * 0.68)

  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", tx - 6, ty - 2, tw + 12, th + 4, 2, 2)

  love.graphics.setColor(0.85, 0.87, 0.9, 0.68)
  love.graphics.print(tipText, tx, ty)
end

function flashlight.drawHud(sw, sh)
  if not flashlight.image then
    return
  end

  if not flashlight.collected and flashlight.nearPlayer then
    local prevFont = love.graphics.getFont()
    local font = hudFont or prevFont
    love.graphics.setFont(font)
    drawTooltip(sw, sh, font)
    love.graphics.setFont(prevFont)
    love.graphics.setColor(1, 1, 1, 1)
    return
  end

  if flashlight.collected then
    local radio = package.loaded["radio"]
    local rightEdge = sw - 20
    if type(radio) == "table" and radio.collected and radio.image then
      local rw = radio.image:getWidth() * (radio.iconScale or 3)
      rightEdge = rightEdge - rw - 14
    end

    local iw, ih = flashlight.image:getDimensions()
    local iconScale = flashlight.iconScale or 3
    local drawW = iw * iconScale
    local drawH = ih * iconScale
    local ix = rightEdge - drawW * 0.5
    local iy = sh - 20 - drawH * 0.5

    if activeTimer > 0 then
      love.graphics.setColor(1, 1, 1, 0.95)
    else
      love.graphics.setColor(0.55, 0.55, 0.6, 0.5)
    end

    love.graphics.draw(flashlight.image, math.floor(ix), math.floor(iy), 0, iconScale, iconScale, iw * 0.5, ih * 0.5)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

return flashlight
