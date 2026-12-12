local bandage = {}

bandage.pickupRadius = 64
bandage.iconScale = 4
bandage.worldScaleFactor = 0.6
bandage.debugSpawnNearPlayer = false
bandage.debugSpawnRadius = 260
bandage.healAmount = 35

local spawnedOnce = false
local hasSpawnedInLevel = false
local healSource = nil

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

local function isRadioPickedUp()
  return type(radio) == "table" and radio.collected == true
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
  local debugRadiusSq = (bandage.debugSpawnRadius or 260) * (bandage.debugSpawnRadius or 260)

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
          if pdistSq <= debugRadiusSq and pdistSq >= (bandage.pickupRadius * bandage.pickupRadius) then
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

  if bandage.debugSpawnNearPlayer and #nearCandidates > 0 then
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

local function spawnNow(x, y)
  if hasSpawnedInLevel then
    return
  end
  hasSpawnedInLevel = true
  spawnedOnce = true

  local bx, by
  if bandage.debugSpawnNearPlayer and p1x and p1y then
    bx, by = pickRandomWalkableTile(p1x, p1y, (tileSize or ((scale or 6) * 16)) * 2)
  elseif x and y then
    bx, by = findFallbackWalkablePosition(x, y)
  else
    local ts = tileSize or ((scale or 6) * 16)
    bx, by = pickRandomWalkableTile(p1x, p1y, ts * 4)
  end

  bandage.x = bx
  bandage.y = by
end

function bandage.load(x, y)
  if not bandage.image then
    bandage.image = love.graphics.newImage("sprites/bandage.png")
    bandage.image:setFilter("nearest", "nearest")
  end

  bandage.collected = false
  bandage.used = false
  bandage.nearPlayer = false
  hasSpawnedInLevel = false
  bandage.x = nil
  bandage.y = nil

  if isRadioPickedUp() then
    spawnNow(x, y)
  end
end

function bandage.resetSpawn()
  spawnedOnce = false
  hasSpawnedInLevel = false
  bandage.x = nil
  bandage.y = nil
  bandage.collected = false
  bandage.used = false
  bandage.nearPlayer = false
  if healSource then
    healSource:stop()
  end
end

function bandage.isNearPlayer()
  if not isRadioPickedUp() or bandage.collected or bandage.used or not bandage.x or not bandage.y or not p1x or not p1y then
    return false
  end
  local dx = p1x - bandage.x
  local dy = p1y - bandage.y
  return (dx * dx + dy * dy) <= (bandage.pickupRadius * bandage.pickupRadius)
end

function bandage.update(dt)
  if not isRadioPickedUp() then
    bandage.nearPlayer = false
    return
  end

  if not hasSpawnedInLevel then
    spawnNow()
  end

  bandage.nearPlayer = bandage.isNearPlayer()
end

function bandage.tryCollect()
  if not isRadioPickedUp() or bandage.collected or bandage.used or not bandage.isNearPlayer() then
    return false
  end

  bandage.collected = true
  bandage.nearPlayer = false
  return true
end

function bandage.tryUse()
  if not isRadioPickedUp() or not bandage.collected or bandage.used then
    return false
  end

  bandage.used = true
  p1Health = math.min(100, (p1Health or 100) + (bandage.healAmount or 35))

  local soundPath = "dialogue/bandage.mp3"
  if fileExists(soundPath) then
    if not healSource then
      local okSrc, src = pcall(love.audio.newSource, soundPath, "stream")
      if okSrc and src then
        healSource = src
      end
    end
    if healSource then
      healSource:stop()
      healSource:setVolume(0.35)
      healSource:play()
    end
  end

  local okSub, subs = pcall(require, "subtitles")
  if okSub and type(subs) == "table" and type(subs.play) == "function" then
    subs.play({
      {
        text = "wrapping the cut... that should stop the bleeding.",
        duration = 3.6
      }
    }, { replace = false })
  end

  return true
end

function bandage.drawWorld()
  if not isRadioPickedUp() or not hasSpawnedInLevel or bandage.collected or bandage.used or not bandage.image or not bandage.x or not bandage.y then
    return
  end

  local s = (scale or 6) * (bandage.worldScaleFactor or 0.6)
  local w, h = bandage.image:getDimensions()
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(bandage.image, math.floor(bandage.x), math.floor(bandage.y), 0, s, s, w * 0.5, h * 0.5)
end

local function drawTooltip(sw, sh, font)
  local tipText = "e  collect medkit"
  local tw = font:getWidth(tipText)
  local th = font:getHeight()
  local tx = math.floor((sw - tw) * 0.5)
  local ty = math.floor(sh * 0.62)

  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", tx - 6, ty - 2, tw + 12, th + 4, 2, 2)

  love.graphics.setColor(0.85, 0.87, 0.9, 0.68)
  love.graphics.print(tipText, tx, ty)
end

function bandage.drawHud(sw, sh)
  if not isRadioPickedUp() or not hasSpawnedInLevel or bandage.collected or bandage.used or not bandage.image then
    return
  end

  if bandage.nearPlayer then
    local prevFont = love.graphics.getFont()
    local font = hudFont or prevFont
    love.graphics.setFont(font)
    drawTooltip(sw, sh, font)
    love.graphics.setFont(prevFont)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

return bandage
