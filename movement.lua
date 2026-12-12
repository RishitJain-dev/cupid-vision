local player = require("player")
local movement = {}

local function canMoveTo(nx, ny)
  local halfW = (p1W * scale) * 0.15
  local halfH = (p1H * scale) * 0.15
  local points = {
    {nx - halfW, ny - halfH},
    {nx + halfW, ny - halfH},
    {nx - halfW, ny + halfH},
    {nx + halfW, ny + halfH}
  }
  for _, pt in ipairs(points) do
    local col = math.floor(pt[1] / tileSize) + 1
    local row = math.floor(pt[2] / tileSize) + 1
    if not map[row] or not map[row][col] or solidTiles[map[row][col]] then
      return false
    end
  end
  return true
end

function movement.update(dt)
  local speed = 200
  local nx, ny = 0, 0
  isMoving = false

  if love.keyboard.isDown("left", "a") then
    nx = nx - 1
    facing = "left"
    isMoving = true
  end
  if love.keyboard.isDown("right", "d") then
    nx = nx + 1
    facing = "right"
    isMoving = true
  end
  if love.keyboard.isDown("up", "w") then
    ny = ny - 1
    facing = "up"
    isMoving = true
  end
  if love.keyboard.isDown("down", "s") then
    ny = ny + 1
    facing = "down"
    isMoving = true
  end

  if nx ~= 0 and ny ~= 0 then
    local invLen = 1 / math.sqrt(nx * nx + ny * ny)
    nx = nx * invLen
    ny = ny * invLen
  end

  ------------------------------------------------------------------------------------------------thiiiiiiiiiiiiiiiiiiiiiiii was gi  ahtout i need help i was uh gonna do smn but liek zkilll issue

  local dx = nx * speed * dt
  local dy = ny * speed * dt

  if dx ~= 0 and canMoveTo(p1x + dx, p1y) then
    p1x = p1x + dx
  end
  if dy ~= 0 and canMoveTo(p1x, p1y + dy) then
    p1y = p1y + dy
  end

  player.update(dt)

  local factor = 1 - math.exp(-camSpeed * dt)
  camX = camX + (p1x - camX) * factor
  camY = camY + (p1y - camY) * factor
end

return movement
