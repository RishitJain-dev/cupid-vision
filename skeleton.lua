local skeleton = {}

skeleton.scale = 5 --the size isnt sizing so dont try ts
skeleton.distanceFromPlayer = 42
skeleton.standDistance = nil
skeleton.collisionRadius = 28
skeleton.separationRadius = 54
skeleton.separationStrength = 140
skeleton.speed = 48
skeleton.chaseSpeed = 76
skeleton.detectRange = 900
skeleton.attackRange = 92
skeleton.attackCooldown = 1.25
skeleton.windupTime = 0.25
skeleton.swingDuration = 0.36
skeleton.accuracy = 0.9
skeleton.damage = 15
skeleton.chaseMemory = 3.0

local BASE_SCALE = 6

local sharedSheet
local sharedShadow
local sharedQuads = {idle = {}, walk = {}, attack = {}}

local dirRowMap = {
  down  = 1,
  left  = 2,
  right = 3,
  up    = 4
}

local directions = {
  { 0,  0, "idle"},
  { 0,  1, "down"},
  {-1,  0, "left"},
  { 1,  0, "right"},
  { 0, -1, "up"}
}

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

local function getScaleFactor(inst)
  local activeScale = (inst and inst.scale) or skeleton.scale or scale or BASE_SCALE
  return activeScale / BASE_SCALE
end

local function getScaledAttackRange(inst)
  return ((inst and inst.attackRange) or skeleton.attackRange) * getScaleFactor(inst)
end

local function getScaledCollisionRadius(inst)
  return ((inst and inst.collisionRadius) or skeleton.collisionRadius) * getScaleFactor(inst)
end

local function getScaledSeparationRadius(inst)
  return ((inst and inst.separationRadius) or skeleton.separationRadius) * getScaleFactor(inst)
end

local function detectSpriteRects(imageData, pad)
  local w, h = imageData:getDimensions()
  local visited = {}
  for y = 0, h - 1 do
    visited[y] = {}
  end

  local boxes = {}

  for y = 0, h - 1 do
    for x = 0, w - 1 do
      if not visited[y][x] then
        local _, _, _, a = imageData:getPixel(x, y)
        if a > 0.05 then
          local minX, maxX = x, x
          local minY, maxY = y, y
          local queue = {{x, y}}
          visited[y][x] = true
          local head = 1

          while head <= #queue do
            local cx, cy = queue[head][1], queue[head][2]
            head = head + 1

            if cx < minX then minX = cx end
            if cx > maxX then maxX = cx end
            if cy < minY then minY = cy end
            if cy > maxY then maxY = cy end

            for oy = -2, 2 do
              for ox = -2, 2 do
                local nx, ny = cx + ox, cy + oy
                if nx >= 0 and nx < w and ny >= 0 and ny < h and not visited[ny][nx] then
                  local _, _, _, na = imageData:getPixel(nx, ny)
                  if na > 0.05 then
                    visited[ny][nx] = true
                    queue[#queue + 1] = {nx, ny}
                  end
                end
              end
            end
          end

          if (maxX - minX) >= 4 and (maxY - minY) >= 4 then
            local rx = math.max(0, minX - pad)
            local ry = math.max(0, minY - pad)
            local rw = math.min(w - rx, (maxX - minX + 1) + pad * 2)
            local rh = math.min(h - ry, (maxY - minY + 1) + pad * 2)
            boxes[#boxes + 1] = {
              x = rx,
              y = ry,
              w = rw,
              h = rh,
              cy = (minY + maxY) * 0.5,
              cx = (minX + maxX) * 0.5
            }
          end
        end
      end
    end
  end

  table.sort(boxes, function(a, b)
    if math.abs(a.cy - b.cy) > 10 then
      return a.cy < b.cy
    end
    return a.cx < b.cx
  end)

  local rows = {}
  for _, box in ipairs(boxes) do
    local placed = false
    for _, row in ipairs(rows) do
      if math.abs(row[1].cy - box.cy) <= 10 then
        row[#row + 1] = box
        placed = true
        break
      end
    end
    if not placed then
      rows[#rows + 1] = {box}
    end
  end

  for _, row in ipairs(rows) do
    table.sort(row, function(a, b) return a.cx < b.cx end)
  end

  return rows
end

local function ensureSheetLoaded()
  if sharedSheet then
    return
  end

  local path = "sprites/skeleton sword.png"
  local imgData = love.image.newImageData(path)
  sharedSheet = love.graphics.newImage(imgData)
  sharedSheet:setFilter("nearest", "nearest")

  local shadowPaths = {
    "sprites/skeleton shadow.png",
    "sprites/skeleton_shadow.png",
    "skeleton shadow.png"
  }
  for _, sp in ipairs(shadowPaths) do
    if fileExists(sp) then
      local okShadow, shadowImg = pcall(love.graphics.newImage, sp)
      if okShadow and shadowImg then
        sharedShadow = shadowImg
        sharedShadow:setFilter("nearest", "nearest")
        break
      end
    end
  end

  local sw, sh = sharedSheet:getDimensions()
  local rows = detectSpriteRects(imgData, 1)

  sharedQuads.idle = {}
  sharedQuads.walk = {}
  sharedQuads.attack = {}

  for r = 1, 4 do
    if rows[r] then
      sharedQuads.idle[r] = {}
      for c = 1, #rows[r] do
        local b = rows[r][c]
        sharedQuads.idle[r][c] = love.graphics.newQuad(b.x, b.y, b.w, b.h, sw, sh)
      end
    end
  end

  for r = 5, 8 do
    if rows[r] then
      local idx = r - 4
      sharedQuads.walk[idx] = {}
      for c = 1, #rows[r] do
        local b = rows[r][c]
        sharedQuads.walk[idx][c] = love.graphics.newQuad(b.x, b.y, b.w, b.h, sw, sh)
      end
    end
  end

  for r = 9, 12 do
    if rows[r] then
      local idx = r - 8
      sharedQuads.attack[idx] = {}
      for c = 1, #rows[r] do
        local b = rows[r][c]
        sharedQuads.attack[idx][c] = love.graphics.newQuad(b.x, b.y, b.w, b.h, sw, sh)
      end
    end
  end
end

local function setFacingFromVector(inst, vx, vy)
  if math.abs(vx) > math.abs(vy) then
    inst.facing = (vx < 0) and "left" or "right"
  elseif math.abs(vy) > 0 then
    inst.facing = (vy < 0) and "up" or "down"
  end
end

local function isWalkableCell(col, row)
  if not map or not map[row] or not map[row][col] then
    return false
  end
  if solidTiles and solidTiles[map[row][col]] then
    return false
  end
  return true
end

local function canOccupyPoint(inst, nx, ny)
  local ts = tileSize or ((scale or BASE_SCALE) * 16)
  local activeScale = (inst and inst.scale) or skeleton.scale or scale or BASE_SCALE
  local halfW = math.max(4, activeScale * 2.1)
  local halfH = math.max(4, activeScale * 2.1)

  local pts = {
    {nx - halfW, ny - halfH},
    {nx + halfW, ny - halfH},
    {nx - halfW, ny + halfH},
    {nx + halfW, ny + halfH}
  }
  for _, pt in ipairs(pts) do
    local col = math.floor(pt[1] / ts) + 1
    local row = math.floor(pt[2] / ts) + 1
    if not isWalkableCell(col, row) then
      return false
    end
  end
  return true
end

local function hasLineOfSight(x1, y1, x2, y2)
  local ts = tileSize or ((scale or BASE_SCALE) * 16)
  local dx = x2 - x1
  local dy = y2 - y1
  local dist = math.sqrt(dx * dx + dy * dy)
  local steps = math.max(1, math.ceil(dist / (ts * 0.25)))
  for i = 0, steps do
    local t = i / steps
    local sx = x1 + dx * t
    local sy = y1 + dy * t
    local col = math.floor(sx / ts) + 1
    local row = math.floor(sy / ts) + 1
    if not isWalkableCell(col, row) then
      return false
    end
  end
  return true
end

local function computeGridPath(startX, startY, goalX, goalY)
  local ts = tileSize or ((scale or BASE_SCALE) * 16)
  if not map or #map == 0 or not map[1] then
    return {{x = goalX, y = goalY}}
  end

  local rows = #map
  local cols = #map[1]
  local sc = math.max(1, math.min(cols, math.floor(startX / ts) + 1))
  local sr = math.max(1, math.min(rows, math.floor(startY / ts) + 1))
  local gc = math.max(1, math.min(cols, math.floor(goalX / ts) + 1))
  local gr = math.max(1, math.min(rows, math.floor(goalY / ts) + 1))

  if not isWalkableCell(sc, sr) or not isWalkableCell(gc, gr) then
    return {{x = goalX, y = goalY}}
  end

  if sc == gc and sr == gr then
    return {{x = goalX, y = goalY}}
  end

  local visited = {}
  local parent = {}
  for r = 1, rows do
    visited[r] = {}
    parent[r] = {}
  end

  local queue = {{c = sc, r = sr}}
  visited[sr][sc] = true
  local head = 1
  local found = false
  local bestC, bestR = sc, sr
  local bestDistSq = (gc - sc) ^ 2 + (gr - sr) ^ 2

  local nbrs = {
    { 1,  0},
    {-1,  0},
    { 0,  1},
    { 0, -1}
  }

  while head <= #queue do
    local cur = queue[head]
    head = head + 1

    local dSq = (gc - cur.c) ^ 2 + (gr - cur.r) ^ 2
    if dSq < bestDistSq then
      bestDistSq = dSq
      bestC, bestR = cur.c, cur.r
    end

    if cur.c == gc and cur.r == gr then
      found = true
      break
    end

    for _, d in ipairs(nbrs) do
      local nc, nr = cur.c + d[1], cur.r + d[2]
      if nc >= 1 and nc <= cols and nr >= 1 and nr <= rows and not visited[nr][nc] and isWalkableCell(nc, nr) then
        visited[nr][nc] = true
        parent[nr][nc] = {c = cur.c, r = cur.r}
        queue[#queue + 1] = {c = nc, r = nr}
      end
    end
  end

  local targetC = found and gc or bestC
  local targetR = found and gr or bestR

  local rev = {}
  local cc, cr = targetC, targetR
  while not (cc == sc and cr == sr) do
    rev[#rev + 1] = {
      x = (cc - 0.5) * ts,
      y = (cr - 0.5) * ts
    }
    local p = parent[cr][cc]
    if not p then
      break
    end
    cc, cr = p.c, p.r
  end

  local path = {}
  for i = #rev, 1, -1 do
    path[#path + 1] = rev[i]
  end
  if found then
    path[#path + 1] = {x = goalX, y = goalY}
  end
  return path
end

local function getSeparationVector(inst)
  if type(skeletons) ~= "table" then
    return 0, 0
  end

  local sepRadius = getScaledSeparationRadius(inst)
  local sepRadiusSq = sepRadius * sepRadius
  local strength = inst.separationStrength or skeleton.separationStrength or 140
  local pushX, pushY = 0, 0

  for _, other in ipairs(skeletons) do
    if other ~= inst and other and other.x and other.y then
      local dx = inst.x - other.x
      local dy = inst.y - other.y
      local distSq = dx * dx + dy * dy
      if distSq < sepRadiusSq then
        local dist = math.sqrt(distSq)
        if dist < 0.001 then
          local slot = inst.slotIndex or 1
          local ang = slot * 2.39996
          pushX = pushX + math.cos(ang) * strength
          pushY = pushY + math.sin(ang) * strength
        else
          local factor = (sepRadius - dist) / sepRadius
          pushX = pushX + (dx / dist) * factor * strength
          pushY = pushY + (dy / dist) * factor * strength
        end
      end
    end
  end

  return pushX, pushY
end

local function applySeparationNudge(inst, sepX, sepY, dt)
  local sepLen = math.sqrt(sepX * sepX + sepY * sepY)
  if sepLen < 0.001 then
    return false
  end

  local nudgeX = sepX * dt
  local nudgeY = sepY * dt
  local moved = false

  if canOccupyPoint(inst, inst.x + nudgeX, inst.y + nudgeY) then
    inst.x = inst.x + nudgeX
    inst.y = inst.y + nudgeY
    return true
  end
  if math.abs(nudgeX) > 0.0001 and canOccupyPoint(inst, inst.x + nudgeX, inst.y) then
    inst.x = inst.x + nudgeX
    moved = true
  end
  if math.abs(nudgeY) > 0.0001 and canOccupyPoint(inst, inst.x, inst.y + nudgeY) then
    inst.y = inst.y + nudgeY
    moved = true
  end
  return moved
end

local function resolveSkeletonToSkeletonOverlap(inst)
  if type(skeletons) ~= "table" then
    return
  end

  local minPairDist = getScaledCollisionRadius(inst) * 1.15
  local minPairDistSq = minPairDist * minPairDist

  for _, other in ipairs(skeletons) do
    if other ~= inst and other and other.x and other.y then
      local dx = inst.x - other.x
      local dy = inst.y - other.y
      local distSq = dx * dx + dy * dy

      if distSq < minPairDistSq then
        local dist = math.sqrt(distSq)
        local nx, ny = 1, 0
        if dist > 0.0001 then
          nx = dx / dist
          ny = dy / dist
        else
          local ang = (inst.slotIndex or 1) * 2.39996
          nx, ny = math.cos(ang), math.sin(ang)
        end

        local push = (minPairDist - dist) * 0.5
        local tryX = inst.x + nx * push
        local tryY = inst.y + ny * push

        if canOccupyPoint(inst, tryX, inst.y) then
          inst.x = tryX
        end
        if canOccupyPoint(inst, inst.x, tryY) then
          inst.y = tryY
        end
      end
    end
  end
end

local function pickRandomDirection(inst)
  local choice = directions[love.math.random(#directions)]
  inst.dirX, inst.dirY = choice[1], choice[2]

  if inst.dirX == 0 and inst.dirY == 0 then
    inst.state = "idle"
  else
    inst.state = "walk"
    inst.facing = choice[3]
  end

  inst.animFrame = 1
  inst.animTimer = 0
  inst.moveTimer = 0.8 + love.math.random() * 1.2
end

local function moveStepWithWallSlide(inst, vx, vy, moveSpeed, dt)
  local len = math.sqrt(vx * vx + vy * vy)
  if len < 0.001 then
    return false, 0, 0
  end

  local dirX = vx / len
  local dirY = vy / len
  local stepX = dirX * moveSpeed * dt
  local stepY = dirY * moveSpeed * dt

  local ts = tileSize or ((scale or BASE_SCALE) * 16)
  local maxStep = ts * 0.45
  local totalDist = math.sqrt(stepX * stepX + stepY * stepY)
  if totalDist > maxStep then
    local scaleStep = maxStep / totalDist
    stepX = stepX * scaleStep
    stepY = stepY * scaleStep
  end

  local movedAny = false
  local outX, outY = 0, 0

  if canOccupyPoint(inst, inst.x + stepX, inst.y + stepY) then
    inst.x = inst.x + stepX
    inst.y = inst.y + stepY
    return true, dirX, dirY
  end

  if math.abs(stepX) > 0.0001 and canOccupyPoint(inst, inst.x + stepX, inst.y) then
    inst.x = inst.x + stepX
    movedAny = true
    outX = dirX
  end

  if math.abs(stepY) > 0.0001 and canOccupyPoint(inst, inst.x, inst.y + stepY) then
    inst.y = inst.y + stepY
    movedAny = true
    outY = dirY
  end

  if movedAny then
    return true, outX, outY
  end

  return false, dirX, dirY
end

local function triggerPlayerHurt(inst)
  if p1Health == nil then
    p1Health = 100
  end
  local dmg = (inst and inst.damage) or skeleton.damage
  p1Health = math.max(0, p1Health - dmg)

  p1HurtTimer = 0.45
  playerState = "hurt"

  if type(player) == "table" then
    player.hurtTimer = 0.45
    player.state = "hurt"
    if type(player.onHurt) == "function" then
      player.onHurt(dmg)
    end
  end
end

local function resolveSwordSwing(inst)
  if inst.swingHitLanded then
    return
  end

  if not p1x or not p1y then
    return
  end

  local dx = p1x - inst.x
  local dy = p1y - inst.y
  local dist = math.sqrt(dx * dx + dy * dy)
  local hitRadius = getScaledAttackRange(inst) * 1.25
  local acc = inst.accuracy or skeleton.accuracy or 0.92

  if dist <= hitRadius then
    if not inst.swingHasCheckedHit then
      inst.swingHasCheckedHit = true
      if love.math.random() <= acc then
        inst.swingHitLanded = true
        triggerPlayerHurt(inst)
      end
    end
  end
end

local function getFrameList(animName, dirName)
  local group = sharedQuads[animName] or sharedQuads.walk or sharedQuads.idle
  if not group then
    return nil
  end
  local idx = dirRowMap[dirName] or 1
  return group[idx] or group[1]
end

local function followPathToGoal(inst, goalX, goalY, moveSpeed, dt, stopDist)
  local dxGoal = goalX - inst.x
  local dyGoal = goalY - inst.y
  local distGoal = math.sqrt(dxGoal * dxGoal + dyGoal * dyGoal)
  if distGoal <= (stopDist or 0) then
    return false, 0, 0
  end

  local steerX, steerY = dxGoal, dyGoal
  if not hasLineOfSight(inst.x, inst.y, goalX, goalY) then
    if (inst.pathRecalcTimer or 0) <= 0 or not inst.path or #inst.path == 0 then
      inst.path = computeGridPath(inst.x, inst.y, goalX, goalY)
      inst.pathIndex = 1
      inst.pathRecalcTimer = 0.2
    end

    local wp = inst.path and inst.path[inst.pathIndex or 1]
    if wp then
      local wdx = wp.x - inst.x
      local wdy = wp.y - inst.y
      local wdist = math.sqrt(wdx * wdx + wdy * wdy)
      if wdist < 10 and inst.pathIndex < #inst.path then
        inst.pathIndex = inst.pathIndex + 1
        wp = inst.path[inst.pathIndex]
        wdx = wp.x - inst.x
        wdy = wp.y - inst.y
      end
      steerX, steerY = wdx, wdy
    end
  else
    inst.path = nil
  end

  local movedStep, dirX, dirY = moveStepWithWallSlide(inst, steerX, steerY, moveSpeed, dt)
  local sepX, sepY = getSeparationVector(inst)
  local movedSep = applySeparationNudge(inst, sepX, sepY, dt)

  return (movedStep or movedSep), dirX, dirY
end

function skeleton.new(startX, startY, slotIndex)
  ensureSheetLoaded()

  local ts = tileSize or ((scale or BASE_SCALE) * 16)
  local idx = slotIndex or love.math.random(1, 8)
  local speedJitter = 0.92 + ((idx * 37) % 17) / 100

  local inst = {
    slotIndex = idx,
    speedJitter = speedJitter,
    scale = skeleton.scale,
    distanceFromPlayer = skeleton.distanceFromPlayer,
    collisionRadius = skeleton.collisionRadius,
    separationRadius = skeleton.separationRadius,
    separationStrength = skeleton.separationStrength,
    speed = skeleton.speed,
    chaseSpeed = skeleton.chaseSpeed,
    detectRange = skeleton.detectRange,
    attackRange = skeleton.attackRange,
    attackCooldown = skeleton.attackCooldown,
    windupTime = skeleton.windupTime,
    swingDuration = skeleton.swingDuration,
    accuracy = skeleton.accuracy,
    damage = skeleton.damage,
    chaseMemory = skeleton.chaseMemory,

    x = startX or (ts * 5.5),
    y = startY or (ts * 5.5),
    animTimer = 0,
    animFrame = 1,
    moveTimer = 0,
    dirX = 0,
    dirY = 0,
    lastKnownX = nil,
    lastKnownY = nil,
    chaseMemoryTimer = 0,
    pathRecalcTimer = 0,
    path = nil,
    pathIndex = 1,
    facing = "down",
    state = "idle",
    animSpeed = 0.14,
    attackCooldownTimer = 0,
    stateTimer = 0,
    swingHasCheckedHit = false,
    swingHitLanded = false
  }

  pickRandomDirection(inst)
  return inst
end

function skeleton.load(startX, startY)
  ensureSheetLoaded()
  if p1Health == nil then
    p1Health = 100
  end
  local inst = skeleton.new(startX, startY, 1)
  for k, v in pairs(inst) do
    skeleton[k] = v
  end
end

function skeleton.update(instOrDt, maybeDt)
  local inst
  local dt
  if type(instOrDt) == "table" then
    inst = instOrDt
    dt = maybeDt or 0
  else
    inst = skeleton
    dt = instOrDt or 0
  end

  dt = math.min(dt, 0.05)

  if inst.attackCooldownTimer and inst.attackCooldownTimer > 0 then
    inst.attackCooldownTimer = math.max(0, inst.attackCooldownTimer - dt)
  end

  if inst.chaseMemoryTimer and inst.chaseMemoryTimer > 0 then
    inst.chaseMemoryTimer = math.max(0, inst.chaseMemoryTimer - dt)
  end

  if inst.pathRecalcTimer and inst.pathRecalcTimer > 0 then
    inst.pathRecalcTimer = math.max(0, inst.pathRecalcTimer - dt)
  end

  if p1HurtTimer and p1HurtTimer > 0 then
    p1HurtTimer = math.max(0, p1HurtTimer - dt)
    if type(player) == "table" then
      player.hurtTimer = p1HurtTimer
    end
    if p1HurtTimer == 0 then
      playerState = "idle"
      if type(player) == "table" and player.state == "hurt" then
        player.state = "idle"
      end
    end
  end

  local attackDist = getScaledAttackRange(inst)
  local detectDist = inst.detectRange or skeleton.detectRange
  local walkSpd = (inst.speed or skeleton.speed) * (inst.speedJitter or 1)
  local chaseSpd = (inst.chaseSpeed or skeleton.chaseSpeed) * (inst.speedJitter or 1)

  local hasPlayer = (p1x ~= nil and p1y ~= nil)
  local distToPlayer = math.huge
  local toPlayerX, toPlayerY = 0, 0
  local clearLine = false

  if hasPlayer then
    toPlayerX = p1x - inst.x
    toPlayerY = p1y - inst.y
    distToPlayer = math.sqrt(toPlayerX * toPlayerX + toPlayerY * toPlayerY)
    clearLine = hasLineOfSight(inst.x, inst.y, p1x, p1y)

    if distToPlayer <= detectDist then
      inst.lastKnownX, inst.lastKnownY = p1x, p1y
      inst.chaseMemoryTimer = inst.chaseMemory or skeleton.chaseMemory
    end
  end

  local moved = false

  if inst.state == "windup" then
    if hasPlayer then
      setFacingFromVector(inst, toPlayerX, toPlayerY)
    end
    inst.stateTimer = inst.stateTimer - dt
    if inst.stateTimer <= 0 then
      inst.state = "attack"
      inst.stateTimer = inst.swingDuration or skeleton.swingDuration
      inst.animFrame = 1
      inst.animTimer = 0
      inst.swingHasCheckedHit = false
      inst.swingHitLanded = false
    end
  elseif inst.state == "attack" then
    if hasPlayer then
      setFacingFromVector(inst, toPlayerX, toPlayerY)
    end
    inst.stateTimer = inst.stateTimer - dt
    resolveSwordSwing(inst)

    local frames = getFrameList("attack", inst.facing) or getFrameList("walk", inst.facing)
    if frames and #frames > 0 then
      inst.animTimer = inst.animTimer + dt
      local stepTime = (inst.swingDuration or skeleton.swingDuration) / #frames
      if inst.animTimer >= stepTime then
        inst.animTimer = inst.animTimer - stepTime
        inst.animFrame = math.min(#frames, inst.animFrame + 1)
      end
    end
    if inst.stateTimer <= 0 then
      inst.attackCooldownTimer = inst.attackCooldown or skeleton.attackCooldown
      inst.state = "idle"
      inst.animFrame = 1
      inst.animTimer = 0
    end
  else
    local sepX, sepY = getSeparationVector(inst)
    local hasSep = (sepX * sepX + sepY * sepY) > 4

    if hasPlayer and distToPlayer <= attackDist and clearLine then
      setFacingFromVector(inst, toPlayerX, toPlayerY)
      if (inst.attackCooldownTimer or 0) <= 0 then
        inst.state = "windup"
        inst.stateTimer = inst.windupTime or skeleton.windupTime
        inst.animFrame = 1
        inst.animTimer = 0
      elseif hasSep then
        local didMove = moveStepWithWallSlide(inst, sepX, sepY, walkSpd * 0.75, dt)
        moved = didMove
        inst.state = didMove and "walk" or "idle"
      else
        inst.state = "idle"
      end
    elseif hasPlayer and distToPlayer <= detectDist then
      local stopApproach = math.min(attackDist * 0.55, 24)
      if distToPlayer > stopApproach or hasSep then
        local targetX, targetY = p1x, p1y
        if distToPlayer <= stopApproach and hasSep then
          targetX, targetY = inst.x + sepX, inst.y + sepY
        end
        inst.state = "walk"
        local didMove, ux, uy = followPathToGoal(inst, targetX, targetY, chaseSpd, dt, (distToPlayer <= stopApproach) and 0 or stopApproach)
        moved = didMove
        if didMove and ux and uy then
          setFacingFromVector(inst, ux, uy)
        elseif not didMove then
          setFacingFromVector(inst, toPlayerX, toPlayerY)
        end
      else
        setFacingFromVector(inst, toPlayerX, toPlayerY)
        inst.state = "idle"
      end
    elseif (inst.chaseMemoryTimer or 0) > 0 and inst.lastKnownX and inst.lastKnownY then
      local memDx = inst.lastKnownX - inst.x
      local memDy = inst.lastKnownY - inst.y
      if math.sqrt(memDx * memDx + memDy * memDy) > 12 then
        inst.state = "walk"
        local didMove, ux, uy = followPathToGoal(inst, inst.lastKnownX, inst.lastKnownY, chaseSpd * 0.85, dt, 10)
        moved = didMove
        if didMove and ux and uy then
          setFacingFromVector(inst, ux, uy)
        end
      else
        inst.chaseMemoryTimer = 0
        inst.path = nil
        pickRandomDirection(inst)
      end
    else
      inst.moveTimer = (inst.moveTimer or 0) - dt
      if inst.moveTimer <= 0 then
        pickRandomDirection(inst)
      end
      if inst.state == "walk" and ((inst.dirX or 0) ~= 0 or (inst.dirY or 0) ~= 0) then
        local didMove, ux, uy = moveStepWithWallSlide(inst, inst.dirX * walkSpd, inst.dirY * walkSpd, walkSpd, dt)
        local movedSep = applySeparationNudge(inst, sepX, sepY, dt)
        moved = didMove or movedSep
        if didMove and ux and uy then
          setFacingFromVector(inst, ux, uy)
        elseif not didMove then
          pickRandomDirection(inst)
        end
      end
    end

    local activeAnim = moved and "walk" or "idle"
    local dirRow = getFrameList(activeAnim, inst.facing)
    if dirRow and #dirRow > 0 then
      inst.animTimer = (inst.animTimer or 0) + dt
      local spd = inst.animSpeed or 0.14
      if inst.animTimer >= spd then
        inst.animTimer = inst.animTimer - spd
        inst.animFrame = ((inst.animFrame or 1) % #dirRow) + 1
      end
    end
  end
end

function skeleton.resolveCollision(instOrNothing)
  local inst = (type(instOrNothing) == "table") and instOrNothing or skeleton
  if not inst.x or not inst.y then
    return
  end

  resolveSkeletonToSkeletonOverlap(inst)

  if not p1x or not p1y then
    return
  end

  local minDist = getScaledCollisionRadius(inst)
  local dx = p1x - inst.x
  local dy = p1y - inst.y
  local distSq = dx * dx + dy * dy

  if distSq < (minDist * minDist) then
    local dist = math.sqrt(distSq)
    local nx, ny = 0, 1
    if dist > 0.0001 then
      nx = dx / dist
      ny = dy / dist
    end

    local overlap = minDist - dist
    local ts = tileSize or ((scale or BASE_SCALE) * 16)
    local halfW = ((p1W or 16) * (scale or BASE_SCALE)) * 0.16
    local halfH = ((p1H or 16) * (scale or BASE_SCALE)) * 0.16

    local function tileClear(x, y)
      local pts = {
        {x - halfW, y - halfH},
        {x + halfW, y - halfH},
        {x - halfW, y + halfH},
        {x + halfW, y + halfH}
      }
      for _, pt in ipairs(pts) do
        local col = math.floor(pt[1] / ts) + 1
        local row = math.floor(pt[2] / ts) + 1
        if not isWalkableCell(col, row) then
          return false
        end
      end
      return true
    end

    local tryX = p1x + nx * overlap
    local tryY = p1y + ny * overlap

    local movedPlayerX, movedPlayerY = false, false
    if tileClear(tryX, p1y) then
      p1x = tryX
      movedPlayerX = true
    end
    if tileClear(p1x, tryY) then
      p1y = tryY
      movedPlayerY = true
    end

    if not movedPlayerX and not movedPlayerY then
      local perpX, perpY = -ny, nx
      local slideA_X, slideA_Y = p1x + perpX * overlap, p1y + perpY * overlap
      local slideB_X, slideB_Y = p1x - perpX * overlap, p1y - perpY * overlap
      if tileClear(slideA_X, slideA_Y) then
        p1x, p1y = slideA_X, slideA_Y
      elseif tileClear(slideB_X, slideB_Y) then
        p1x, p1y = slideB_X, slideB_Y
      end
    end

    local newDx = p1x - inst.x
    local newDy = p1y - inst.y
    if (newDx * newDx + newDy * newDy) < (minDist * minDist * 0.95) then
      local skelTryX = inst.x - nx * (overlap * 0.65)
      local skelTryY = inst.y - ny * (overlap * 0.65)
      if canOccupyPoint(inst, skelTryX, inst.y) then
        inst.x = skelTryX
      end
      if canOccupyPoint(inst, inst.x, skelTryY) then
        inst.y = skelTryY
      end
    end
  end
end

function skeleton.drawShadow(instOrNothing)
  ensureSheetLoaded()
  if not sharedShadow then
    return
  end
  local inst = (type(instOrNothing) == "table") and instOrNothing or skeleton
  if not inst.x or not inst.y then
    return
  end

  local s = inst.scale or scale or BASE_SCALE
  local swd, shd = sharedShadow:getDimensions()
  love.graphics.setColor(1, 1, 1, 0.85)
  love.graphics.draw(
    sharedShadow,
    math.floor(inst.x),
    math.floor(inst.y + 10 * s),
    0,
    s,
    s,
    swd * 0.5,
    shd * 0.5
  )
  love.graphics.setColor(1, 1, 1, 1)
end

function skeleton.draw(instOrNothing)
  ensureSheetLoaded()
  local inst = (type(instOrNothing) == "table") and instOrNothing or skeleton

  local activeAnim = "idle"
  if inst.state == "attack" then
    activeAnim = "attack"
  elseif inst.state == "windup" then
    activeAnim = "idle"
  elseif inst.state == "walk" then
    activeAnim = "walk"
  end

  local dirRow = getFrameList(activeAnim, inst.facing)
  local quad = dirRow and dirRow[math.min(inst.animFrame or 1, #dirRow)]
  if not quad then
    return
  end

  local _, _, qw, qh = quad:getViewport()
  local s = inst.scale or scale or BASE_SCALE

  if inst.state == "windup" then
    love.graphics.setColor(1.0, 0.72, 0.72, 1.0)
  else
    love.graphics.setColor(1, 1, 1, 1)
  end

  love.graphics.draw(sharedSheet, quad, math.floor(inst.x), math.floor(inst.y), 0, s, s, qw * 0.5, qh * 0.5)
  love.graphics.setColor(1, 1, 1, 1)
end

return skeleton
