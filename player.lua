local player = {}

local function createGridSheet(path, cols, rows, fps)
  local image = love.graphics.newImage(path)
  image:setFilter("nearest", "nearest")

  local imgW, imgH = image:getDimensions()
  local cellW = imgW / cols
  local cellH = imgH / rows

  local function rowQuads(rowIndex)
    local quads = {}
    local y = (rowIndex - 1) * cellH
    for col = 0, cols - 1 do
      quads[col + 1] = love.graphics.newQuad(col * cellW, y, cellW, cellH, imgW, imgH)
    end
    return quads
  end

  return {
    image = image,
    cellW = cellW,
    cellH = cellH,
    fps = fps,
    time = 0,
    dirs = {
      down = rowQuads(1),
      right = rowQuads(2),
      up = rowQuads(3)
    }
  }
end

function player.load()
  player.idle = createGridSheet("sprites/idle.png", 2, 3, 4)
  player.walk = createGridSheet("sprites/walk.png", 4, 3, 8)
  player.hurt = createGridSheet("sprites/hurt.png", 2, 3, 8)

  p1W, p1H = player.walk.cellW, player.walk.cellH
  p1x, p1y = 200, 200
  p1Health = p1Health or 100
  p1HurtTimer = p1HurtTimer or 0
  facing = "down"
  isMoving = false
end

function player.update(dt)
  if p1HurtTimer and p1HurtTimer > 0 then
    p1HurtTimer = math.max(0, p1HurtTimer - dt)
  end

  local isHurt = (p1HurtTimer or 0) > 0
  local activeSheet = isHurt and player.hurt or (isMoving and player.walk or player.idle)

  activeSheet.time = activeSheet.time + dt

  if activeSheet ~= player.idle then
    player.idle.time = 0
  end
  if activeSheet ~= player.walk then
    player.walk.time = 0
  end
  if activeSheet ~= player.hurt then
    player.hurt.time = 0
  end
end

function player.draw()
  love.graphics.setColor(1, 1, 1, 1)

  local isHurt = (p1HurtTimer or 0) > 0
  local sheet = isHurt and player.hurt or (isMoving and player.walk or player.idle)
  local dirKey = (facing == "left") and "right" or facing
  local quads = sheet.dirs[dirKey] or sheet.dirs.down

  local sx = scale
  local drawW, drawH = sheet.cellW * scale, sheet.cellH * scale
  local drawX = p1x - drawW / 2
  local drawY = p1y - drawH / 2

  if facing == "left" then
    sx = -scale
    drawX = p1x + drawW / 2
  end

  if isHurt then
    love.graphics.setColor(1.0, 0.55, 0.55, 1.0)
  end

  local frame = math.floor(sheet.time * sheet.fps) % #quads + 1
  love.graphics.draw(sheet.image, quads[frame], drawX, drawY, 0, sx, scale)
  love.graphics.setColor(1, 1, 1, 1)
end

return player
