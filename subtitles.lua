local subtitles = {}

subtitles.defaultLineDuration = 3.0
subtitles.maxWidthRatio = 0.72
subtitles.topMargin = 22
subtitles.volume = 0.45

local queue = {}
local current = nil
local currentSource = nil

local function stopCurrentSource()
  if currentSource then
    pcall(function()
      currentSource:stop()
    end)
    currentSource = nil
  end
end

local function resolveVolume(volume)
  local vol = volume
  if vol == nil then
    vol = subtitles.volume
  end
  if vol == nil then
    vol = 1.0
  end
  vol = tonumber(vol)
  if not vol then
    vol = 1.0
  end
  return math.max(0, math.min(1, vol))
end

local function tryPlaySound(soundPath, volume)
  if type(soundPath) ~= "string" or soundPath == "" then
    return nil
  end
  if not love.filesystem.getInfo(soundPath) then
    return nil
  end

  local ok, src = pcall(love.audio.newSource, soundPath, "stream")
  if ok and src then
    src:setLooping(false)
    local vol = resolveVolume(volume)
    src:setVolume(vol)
    if vol > 0 then
      pcall(function()
        src:play()
      end)
    end
    return src
  end
  return nil
end

local function normalizeLine(item)
  if type(item) == "string" then
    return {
      text = item,
      duration = subtitles.defaultLineDuration,
      sound = nil,
      volume = nil
    }
  end
  if type(item) == "table" and type(item.text) == "string" then
    return {
      text = item.text,
      duration = item.duration or subtitles.defaultLineDuration,
      sound = item.sound,
      volume = item.volume
    }
  end
  return nil
end

function subtitles.clear()
  queue = {}
  current = nil
  stopCurrentSource()
end

function subtitles.play(lines, opts)
  opts = opts or {}
  if opts.replace ~= false then
    subtitles.clear()
  end

  if type(lines) == "string" then
    lines = {lines}
  end

  if type(lines) ~= "table" then
    return
  end

  for _, item in ipairs(lines) do
    local entry = normalizeLine(item)
    if entry then
      queue[#queue + 1] = entry
    end
  end
end

local function startNextLine()
  stopCurrentSource()
  if #queue == 0 then
    current = nil
    return
  end

  local nextLine = table.remove(queue, 1)
  current = {
    text = nextLine.text,
    duration = nextLine.duration,
    elapsed = 0,
    sound = nextLine.sound,
    volume = nextLine.volume
  }

  if current.sound then
    currentSource = tryPlaySound(current.sound, current.volume)
  end
end

function subtitles.update(dt)
  dt = dt or 0

  if not current then
    if #queue > 0 then
      startNextLine()
    else
      return
    end
  end

  if not current then
    return
  end

  current.elapsed = current.elapsed + dt

  local audioPlaying = false
  if currentSource then
    local ok, playing = pcall(function()
      return currentSource:isPlaying()
    end)
    audioPlaying = ok and playing or false
  end

  if current.elapsed >= current.duration and not audioPlaying then
    startNextLine()
  end
end

function subtitles.isActive()
  return current ~= nil
end

function subtitles.drawHud(sw, sh)
  if not current or not current.text or current.text == "" then
    return
  end

  local prevFont = love.graphics.getFont()
  local font = hudFont or prevFont
  love.graphics.setFont(font)

  local maxBoxW = math.max(240, math.floor(sw * subtitles.maxWidthRatio))
  local padX = 16
  local padY = 10
  local textWLimit = maxBoxW - padX * 2

  local _, wrappedLines = font:getWrap(current.text, textWLimit)
  local lineCount = math.max(1, #wrappedLines)
  local lineHeight = font:getHeight()
  local boxH = lineCount * lineHeight + padY * 2

  local longestW = 0
  for _, wline in ipairs(wrappedLines) do
    local lw = font:getWidth(wline)
    if lw > longestW then
      longestW = lw
    end
  end
  local boxW = math.min(maxBoxW, math.max(120, longestW + padX * 2))

  local bx = math.floor((sw - boxW) * 0.5)
  local by = subtitles.topMargin

  love.graphics.setColor(0.02, 0.03, 0.06, 0.78)
  love.graphics.rectangle("fill", bx, by, boxW, boxH, 4, 4)

  love.graphics.setColor(0.85, 0.88, 0.94, 0.25)
  love.graphics.setLineWidth(1)
  love.graphics.rectangle("line", bx, by, boxW, boxH, 4, 4)

  love.graphics.setColor(0.96, 0.97, 0.99, 0.98)
  love.graphics.printf(current.text, bx + padX, by + padY, boxW - padX * 2, "center")

  love.graphics.setFont(prevFont)
  love.graphics.setColor(1, 1, 1, 1)
end

return subtitles
