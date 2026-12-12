local lever = {}

lever.pickupRadius = 64
lever.iconScale = 4
lever.worldScaleFactor = 0.6
lever.debugSpawnNearPlayer = false
lever.debugSpawnRadius = 260
lever.frameCount = 5
lever.animSpeed = 0.11

local spawnedOnce = false
local hasSpawnedInLevel = false
local pulled = false
local animating = false
local animTimer = 0
local animFrame = 1
local sharedImage = nil
local quads = {}
local dialogueSource = nil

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

local function ensureSheetLoaded()
  if sharedImage and #quads > 0 then
    return
  end

  local path = "sprites/lever.png"
  sharedImage = love.graphics.newImage(path)
  sharedImage:setFilter("nearest", "nearest")

  local iw, ih = sharedImage:getDimensions()
  local cols = lever.frameCount or 5
  local fw = math.max(1, math.floor(iw / cols))
  local fh = ih

  quads = {}
  for i = 0, cols - 1 do
    local qx = i * fw
    local qw = (i == cols - 1) and math.max(1, iw - qx) or fw
    quads[#quads + 1] = love.graphics.newQuad(qx, 0, qw, fh, iw, ih)
  end
end

local function playLeverDialogueAudio(volume)
  local candidates = {
    "dialogue/lever.mp3",
    "dialogue/lever.ogg",
    "dialogue/lever.wav"
  }
  for _, p in ipairs(candidates) do
    if fileExists(p) then
      if not dialogueSource then
        local okSrc, src = pcall(love.audio.newSource, p, "stream")
        if okSrc and src then
          dialogueSource = src
        end
      end
      if dialogueSource then
        dialogueSource:stop()
        dialogueSource:setVolume(volume or 0.35)
        dialogueSource:play()
      end
      break
    end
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
  local debugRadiusSq = (lever.debugSpawnRadius or 260) * (lever.debugSpawnRadius or 260)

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
          if pdistSq <= debugRadiusSq and pdistSq >= (lever.pickupRadius * lever.pickupRadius) then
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

  if lever.debugSpawnNearPlayer and #nearCandidates > 0 then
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

  local lx, ly
  if lever.debugSpawnNearPlayer and p1x and p1y then
    lx, ly = pickRandomWalkableTile(p1x, p1y, (tileSize or ((scale or 6) * 16)) * 2)
  elseif x and y then
    lx, ly = findFallbackWalkablePosition(x, y)
  else
    local ts = tileSize or ((scale or 6) * 16)
    lx, ly = pickRandomWalkableTile(p1x, p1y, ts * 4)
  end

  lever.x = lx
  lever.y = ly
end

function lever.load(x, y)
  ensureSheetLoaded()

  pulled = false
  animating = false
  animTimer = 0
  animFrame = 1
  hasSpawnedInLevel = false
  lever.pulled = false
  lever.nearPlayer = false
  lever.x = nil
  lever.y = nil

  if isRadioPickedUp() then
    spawnNow(x, y)
  end
end

function lever.resetSpawn()
  spawnedOnce = false
  hasSpawnedInLevel = false
  pulled = false
  animating = false
  animTimer = 0
  animFrame = 1
  lever.pulled = false
  lever.nearPlayer = false
  lever.x = nil
  lever.y = nil
  if dialogueSource then
    dialogueSource:stop()
  end
end

function lever.isNearPlayer()
  if not isRadioPickedUp() or pulled or not lever.x or not lever.y or not p1x or not p1y then
    return false
  end
  local dx = p1x - lever.x
  local dy = p1y - lever.y
  return (dx * dx + dy * dy) <= (lever.pickupRadius * lever.pickupRadius)
end

function lever.update(dt)
  dt = dt or 0
  lever.pulled = pulled

  if not isRadioPickedUp() then
    lever.nearPlayer = false
    return
  end

  if not hasSpawnedInLevel then
    spawnNow()
  end

  lever.nearPlayer = lever.isNearPlayer()

  if animating and #quads > 0 then
    animTimer = animTimer + dt
    local step = lever.animSpeed or 0.11
    while animTimer >= step do
      animTimer = animTimer - step
      if animFrame < #quads then
        animFrame = animFrame + 1
      else
        animFrame = #quads
        animating = false
        break
      end
    end
  end
end

function lever.tryPull()
  if not isRadioPickedUp() or not hasSpawnedInLevel or pulled or animating or not lever.isNearPlayer() then
    return false
  end

  pulled = true
  lever.pulled = true
  lever.nearPlayer = false
  animating = true
  animTimer = 0
  animFrame = 1

  playLeverDialogueAudio(0.35)

  local okSub, subs = pcall(require, "subtitles")
  if okSub and type(subs) == "table" and type(subs.play) == "function" then
    subs.play({
      {
        text = "something shifted overhead... like stone grinding open above the dark.",
        duration = 4.6
      }
    }, { replace = false })
  end

  return true
end

function lever.drawWorld()
  if not isRadioPickedUp() or not hasSpawnedInLevel then
    return
  end
  ensureSheetLoaded()
  if not sharedImage or #quads == 0 or not lever.x or not lever.y then
    return
  end

  local q = quads[math.max(1, math.min(#quads, animFrame))]
  local _, _, qw, qh = q:getViewport()
  local s = (scale or 6) * (lever.worldScaleFactor or 0.6)

  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(sharedImage, q, math.floor(lever.x), math.floor(lever.y), 0, s, s, qw * 0.5, qh * 0.5)
end

local function drawTooltip(sw, sh, font)
  local tipText = "e  pull lever"
  local tw = font:getWidth(tipText)
  local th = font:getHeight()
  local tx = math.floor((sw - tw) * 0.5)
  local ty = math.floor(sh * 0.62)

  love.graphics.setColor(0, 0, 0, 0.35)
  love.graphics.rectangle("fill", tx - 6, ty - 2, tw + 12, th + 4, 2, 2)

  love.graphics.setColor(0.85, 0.87, 0.9, 0.68)
  love.graphics.print(tipText, tx, ty)
end

function lever.drawHud(sw, sh)
  if not isRadioPickedUp() or not hasSpawnedInLevel then
    return
  end
  ensureSheetLoaded()
  if not sharedImage or #quads == 0 then
    return
  end

  if not pulled and lever.nearPlayer then
    local prevFont = love.graphics.getFont()
    local font = hudFont or prevFont
    love.graphics.setFont(font)
    drawTooltip(sw, sh, font)
    love.graphics.setFont(prevFont)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

return lever
