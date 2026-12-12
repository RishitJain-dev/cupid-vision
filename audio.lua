local audio = {}

function audio.load()
  audio.noise = love.audio.newSource("sfx/noise.wav", "static")
  audio.noise:setLooping(true)
  audio.noise:play()

  audio.static = love.audio.newSource("sfx/ostatic.wav", "static")
  audio.timer = 0
  audio.nextPlay = love.math.random() * 4 + 1
end

function audio.update(dt)
  audio.timer = audio.timer + dt

  if audio.timer >= audio.nextPlay then
    audio.timer = 0
    audio.nextPlay = love.math.random() * 4 + 1

    local vol = 0.25 + love.math.random() * 0.55
    local pitch = 0.8 + love.math.random() * 0.45

    audio.static:stop()
    audio.static:setVolume(vol)
    audio.static:setPitch(pitch)
    audio.static:play()
  end
end

return audio
