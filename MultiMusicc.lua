--[[
CarMusic v0.2 — CSP *online script* for Assetto Corsa (server-delivered)

NEW in v0.2: control panel (no typing of links needed). Open / close it with
the chat command /menu. The panel has three tabs:
  Music    = link box, Play / Stop (Stop keeps the position, Play resumes), seek bar, volume
  Mute     = mute-all button + every car that is playing, each with its own Mute button and volume
  Settings = hearing distance (how far away music still reaches you), interface options

Chat commands still work (typed by the player; '/' or '!' prefix both work):
  /play <direct audio link>   start music on your car (everyone nearby hears it)
  /stop                       stop your music (keeps the position: /play with the same link resumes)
  /menu                       open / close the control panel
  /mute                       toggle: mute ALL car music for you (local only)
  /mute <ID or name>          toggle: mute one car's music for you (local only)
  /vol <0-100>                your personal master volume for car music
  /range <20-300>             your hearing distance in metres (music is silent beyond it)
  /playing                    list cars that are playing music (with IDs)

How it works:
  Only a small message goes over the network: { cmd, offset, url }.
  Every listener's own game streams the audio from the URL (nothing is relayed
  through the server) and sets the volume from the distance to the car.
  The owner re-sends the current position every few seconds, so players who
  join late (or drift) get back in sync.
  Beyond the hearing distance (default CFG.hearDistance, every player can change theirs in the
  panel's Settings tab or with /range) the car is silent; a bit further the
  stream is closed completely (no bandwidth used). No limit on how many cars
  can play at once.

PRIVACY NOTE: every listener's PC connects to the link the owner posts, so the
link's host sees listeners' IPs. On a public server set CFG.allowedHosts to
hosts you trust, otherwise anybody can use this as an IP grabber.

Install (server): host this file somewhere every client can download, e.g. a raw
GitHub / gist link, then add to cfg/csp_extra_options.ini on the server:

  [SCRIPT_1]
  SCRIPT = "https://example.com/car_music.lua"

Local testing: put the file in assettocorsa/extension/lua/online/ (see CSP docs).

NOTE: written against the CSP Lua SDK without being able to run it in-game.
Every call that I am not 100% sure about is wrapped in pcall, so the worst case
is "feature silently does nothing" rather than a crash. Turn on CFG.debug and
read Documents/Assetto Corsa/logs/custom_shaders_patch.log when testing.
]]

-- ───────────────────────────── settings ─────────────────────────────
local CFG = {
  fullVolumeDist  = 8,    -- m : full volume inside this radius
  hearDistance    = 90,   -- m : DEFAULT hearing distance: beyond it -> silent (each player can change theirs)
  minHear         = 20,   -- m : lowest / highest value the hearing-distance setting allows
  maxHear         = 300,
  preloadExtra    = 30,   -- m : start buffering this far beyond the hearing distance (volume 0), so music is instant when you get close
  dropExtra       = 60,   -- m : beyond hearing distance + this the stream is closed completely
  curvePower      = 2,    -- 1 = linear falloff, 2 = faster/more natural falloff
  heartbeat       = 12,   -- s : owner re-broadcasts the playback position
  driftTolerance  = 4,    -- s : re-seek if a listener is off by more than this
  loadTimeout     = 25,   -- s : give up if a link doesn't start in this time
  retryDelay      = 30,   -- s : wait before retrying a failed link
  maxRetries      = 3,    -- v0.2: listeners stop trying a link after this many failures (owner: 1)
  maxUrlLength    = 155,  -- chars (network message limit is 175 bytes total; keep string(160) below in sync)
  allowedHosts    = {},   -- {} = any host. e.g. { 'cdn.myserver.com', 'files.catbox.moe' }
  blockPrivateHosts = true, -- v0.2: refuse localhost / LAN IPs (stops people poking your router via a "song" link)
  debug           = false, -- verbose logging into the CSP log
}

-- ───────────────────────────── state ─────────────────────────────
local streams = {}      -- [carIndex] = { url, base, t0, owner, player, loaded, seeked, vol, ... }
local mutedCars = {}    -- [carIndex] = true (local only, per session)
local carGain = {}      -- v0.2: [carIndex] = 0..1 personal gain for that car (local only)
local lastEvent = {}    -- [carIndex] = time of last accepted network message (spam guard)
local lastNew = {}      -- [carIndex] = time a new link was last accepted from that car (spam guard)
local globalMute = false
local now = 0           -- script clock in seconds
local heartbeatTimer = 0
local lastPlayAt = -10
local resumeUrl, resumePos = nil, nil  -- v0.3: where Stop left off, so Play can resume
local seekPending, seekPendingT = nil, 0 -- v0.3: slider target waiting to be applied
local musicEvent        -- assigned below (ac.OnlineEvent send function)

-- v0.2: UI state + persistent settings (volume and last link survive restarts)
local store = nil
pcall(function() store = ac.storage({ volume = 100, lastUrl = '', hearDist = 90, classic = 0 }) end)
local masterVolume = ((store and tonumber(store.volume)) or 100) / 100
local hearDist = math.max(CFG.minHear, math.min(CFG.maxHear, (store and tonumber(store.hearDist)) or CFG.hearDistance))
local classicUI = (store and tonumber(store.classic) == 1) or false -- plain sliders instead of the custom bars
local panelOpen = false
local uiText = (store and type(store.lastUrl) == 'string') and store.lastUrl or ''
local uiMsg, uiMsgT = '', -100
local uiErrLogged = false
local uiTab = 'music' -- 'music' | 'mute' | 'settings'
local needGC, lastGC = false, 0

-- ───────────────────────────── helpers ─────────────────────────────
local function log(...)
  if CFG.debug then ac.log('[CarMusic]', ...) end
end

local function notify(text)
  ac.log('[CarMusic] ' .. text)
  uiMsg, uiMsgT = text, now -- v0.2: also shown inside the panel
  local ok = pcall(function() ui.toast(ui.Icons.Info or ui.Icons.Confirm or ui.Icons.Warning, text) end)
  if not ok then pcall(function() ac.setSystemMessage('CarMusic', text) end) end
end

-- Safe method call: returns the result, or nil if the method doesn't exist / fails.
local function call(obj, method, ...)
  if obj == nil then return nil end
  local ok, res = pcall(function(...) return obj[method](obj, ...) end, ...)
  if ok then return res end
  log('call failed:', method, res)
  return nil
end

-- v0.2: true for localhost / LAN / link-local / CGNAT hosts and hosts without a dot
local function privateHost(host)
  host = host:gsub('%.+$', '') -- FIX: "localhost." (trailing dot) used to slip through
  if host == 'localhost' or host:find('%.local$') or host:find('%.internal$') or host:find('^%[') then return true end
  if not host:find('%.') then return true end
  -- FIX: short / hex IP forms like 127.1 or 0x7f.0.0.1 still reach localhost on Windows; block any
  -- numeric host that is not a plain 4-part address, and any hex part
  if host:find('^0x') or host:find('%.0x') then return true end
  if host:find('^[%d%.]+$') and not host:find('^%d+%.%d+%.%d+%.%d+$') then return true end
  local a, b = host:match('^(%d+)%.(%d+)%.%d+%.%d+$')
  if a then
    a, b = tonumber(a), tonumber(b)
    return a == 0 or a == 10 or a == 127
        or (a == 169 and b == 254)
        or (a == 172 and b >= 16 and b <= 31)
        or (a == 192 and b == 168)
        or (a == 100 and b >= 64 and b <= 127)
  end
  return false
end

-- v0.2.1: returns nil if the link is fine, otherwise a short reason
local function urlProblem(url)
  if type(url) ~= 'string' or #url < 10 then return 'link is empty or too short' end
  if #url > CFG.maxUrlLength then
    return string.format('link is too long (%d characters, max %d)', #url, CFG.maxUrlLength)
  end
  if url:find('[%c%s]') then return 'link contains spaces or line breaks' end
  -- only http(s): blocks file:// and \\server\share paths on other people's PCs
  -- look at the whole authority part, reject user@host tricks
  -- (http://good.com:80@evil.com/ used to pass the allowedHosts check)
  local auth = url:lower():match('^https?://([^/%?#]*)')
  if not auth then return 'link must start with http:// or https://' end
  if auth:find('[@\\]') then return 'link has "@" or "\\" in the host part' end
  local host = auth:match('^([^:]+)')
  if not host or host == '' then return 'link has no host name' end
  if CFG.blockPrivateHosts and privateHost(host) then
    return 'link points to a local/private address (set CFG.blockPrivateHosts = false only for local testing)'
  end
  if #CFG.allowedHosts > 0 then
    for _, h in ipairs(CFG.allowedHosts) do
      h = h:lower()
      if host == h or host:sub(-(#h + 1)) == '.' .. h then return nil end
    end
    return 'host is not allowed (allowed: ' .. table.concat(CFG.allowedHosts, ', ') .. ')'
  end
  return nil
end

local function validUrl(url)
  return urlProblem(url) == nil
end

local function listenerPosition()
  local ok, pos = pcall(ac.getCameraPosition) -- camera, so free-cam / replay work too
  if ok and pos then return pos end
  return ac.getCar(0).position
end

local function distanceVolume(d)
  local full = math.min(CFG.fullVolumeDist, hearDist * 0.4)
  if d <= full then return 1 end
  if d >= hearDist then return 0 end
  local k = 1 - (d - full) / (hearDist - full)
  return k ^ CFG.curvePower
end

local function streamPosition(s)
  return s.base + (now - s.t0)
end

local function driverName(i)
  local ok, n = pcall(ac.getDriverName, i)
  return (ok and n and n ~= '') and n or ('car ' .. i)
end

local function fmtTime(t)
  t = math.max(0, math.floor(t))
  return string.format('%d:%02d', math.floor(t / 60), t % 60)
end

local function setHearDist(m)
  hearDist = math.max(CFG.minHear, math.min(CFG.maxHear, math.floor(m + 0.5)))
  if store then pcall(function() store.hearDist = hearDist end) end
end

local function preloadDist() return hearDist + CFG.preloadExtra end
local function dropDist() return hearDist + CFG.dropExtra end

local function setMasterVolume(pct)
  masterVolume = math.max(0, math.min(100, pct)) / 100
  if store then pcall(function() store.volume = math.floor(masterVolume * 100 + 0.5) end) end
end

-- ───────────────────────────── player lifecycle ─────────────────────────────
local function destroyPlayer(s)
  if s.player then
    -- FIX: ui.MediaPlayer has no dispose(). The stream is closed when the object is garbage-collected,
    -- so silence + pause it now and force a GC soon (see needGC in script.update)
    call(s.player, 'setVolume', 0)
    call(s.player, 'pause')
    needGC = true
  end
  s.player, s.loaded, s.seeked, s.vol = nil, false, false, nil
end

local function dropStream(idx)
  local s = streams[idx]
  if not s then return end
  destroyPlayer(s)
  streams[idx] = nil
end

-- v0.2: count failures; give up instead of retrying a dead link forever
local function registerFail(s)
  s.fails = (s.fails or 0) + 1
  s.status = 'failed'
  s.retryAt = now + CFG.retryDelay
  if s.owner or s.fails >= CFG.maxRetries then s.dead = true end
end

local function createPlayer(s)
  local ok, p = pcall(function()
    local pl = ui.MediaPlayer(s.url)
    pl:setAutoPlay(true)
    pl:setVolume(0)
    return pl
  end)
  if not ok or not p then
    log('could not create MediaPlayer:', p)
    registerFail(s)
    return
  end
  s.player, s.loaded, s.seeked, s.vol, s.createdAt, s.status = p, false, false, nil, now, 'loading'
end

-- ───────────────────────────── own music (sending side) ─────────────────────────────
local function sendState(force)
  local s = streams[0]
  if not (s and s.owner and musicEvent) then return end
  musicEvent({ cmd = force and 3 or 1, offset = streamPosition(s), url = s.url }, true) -- true = also repeat for newly connected players
end

local function stopOwn(silent)
  if not streams[0] then
    if not silent then notify('Nothing is playing.') end
    return
  end
  dropStream(0)
  resumeUrl, resumePos, seekPending = nil, nil, nil
  if musicEvent then musicEvent({ cmd = 2, offset = 0, url = '' }, true) end
  if not silent then notify('Music stopped.') end
end

local function startOwn(url, offset)
  if now - lastPlayAt < 1 then return end
  lastPlayAt = now
  offset = offset or 0
  dropStream(0)
  resumeUrl, resumePos, seekPending = nil, nil, nil
  streams[0] = { url = url, base = offset, t0 = now, owner = true, idx = 0, startOffset = offset }
  heartbeatTimer = 0
  sendState()
  notify(offset > 2 and ('Resuming at ' .. fmtTime(offset) .. '...') or 'Loading music... (Stop pauses, Play resumes)')
end

-- v0.3: Stop = pause. Listeners are told to stop, we remember the position.
local function pauseOwn()
  local s = streams[0]
  if not (s and s.owner) then
    notify(resumeUrl and 'Already stopped. Press Play to resume.' or 'Nothing is playing.')
    return
  end
  local url, pos = s.url, streamPosition(s)
  stopOwn(true)
  resumeUrl, resumePos = url, pos
  notify('Stopped at ' .. fmtTime(pos) .. '. Press Play to resume.')
end

-- v0.3: jump to a time in the current song (own music only)
local function seekOwn(t)
  local s = streams[0]
  if not (s and s.owner and s.dur) then return end
  t = math.max(0, math.min(t, s.dur - 1))
  s.base, s.t0 = t, now
  s.seekHoldUntil = now + 6 -- don't let the (still old) player position overwrite our clock (FIX: 0.7 s was too short for a web stream)
  if s.player and s.loaded then call(s.player, 'setCurrentTime', t) end
  heartbeatTimer = 0
  sendState(true) -- cmd 3: listeners jump right away instead of waiting for the drift check
end

-- v0.3: Play button / /play: same link as the one we stopped -> resume, otherwise start from 0
local function playLink(url)
  local own = streams[0]
  if own and own.url == url then notify('Already playing this link.') return end
  local offset = (resumeUrl == url and resumePos) or 0
  startOwn(url, offset)
end

-- ───────────────────────────── per-frame player update ─────────────────────────────
local function updatePlayer(s, d)
  local p = s.player

  -- 1) wait until the stream is actually loaded
  -- FIX: isLive() / isPlaying() don't exist on ui.MediaPlayer (real names: playing(), currentTime(),
  -- duration(), ended(), seeking(), hasAudio()). With the old names a live radio stream (duration 0)
  -- never counted as loaded and always "failed" after loadTimeout. Now: a file shows a duration,
  -- a live stream shows its playback clock moving.
  if not s.loaded then
    local dur = call(p, 'duration')
    local ct = call(p, 'currentTime')
    if (dur and dur > 0) or (ct and ct > 0) then
      s.loaded, s.everLoaded, s.loadedAt, s.status = true, true, now, 'playing'
    elseif now - s.createdAt > CFG.loadTimeout then
      destroyPlayer(s)
      registerFail(s)
      if s.owner then
        notify('Could not load that link. Is it a direct audio link (mp3/aac/ogg/stream)?')
        stopOwn(true) -- v0.2: tell the others to stop trying too
      end
      return
    end
  end

  -- 2) once loaded, jump to where the song should be now
  -- v0.2: only seek real files (known duration). Seeking a live radio stream can
  -- restart or break it. If no duration shows up within 3 s we treat it as live.
  if s.loaded and not s.seeked then
    local dur = call(p, 'duration')
    if dur and dur > 0 and dur < 1e7 then
      s.seeked, s.seekable, s.dur = true, true, dur
      local pos = streamPosition(s)
      if pos > 2 and pos < dur - 1 then
        call(p, 'setCurrentTime', pos)
        -- FIX: the seek takes time; without this the owner read the old position (~0) right after,
        -- reset its clock to 0 and broadcast 0, so Resume / unmute sent everyone back to the start
        s.seekHoldUntil = now + 6
      end
    elseif now - s.loadedAt > 5 then -- FIX: 3 s was short for a slow host to report the duration
      s.seeked, s.seekable = true, false
    end
  end

  -- 3) owner: keep our clock glued to the real playback position, detect end of song
  if s.owner then
    if not s.everLoaded then
      s.base, s.t0 = s.startOffset or 0, now -- still buffering: position stays at the start offset
    elseif s.loaded and s.seeked and s.seekable then
      local ct = call(p, 'currentTime')
      -- FIX: after a seek, only trust the player once it has stopped seeking AND reports a time
      -- close to where we told it to go (or the hold timed out)
      if ct and not call(p, 'seeking')
          and (now >= (s.seekHoldUntil or 0) or math.abs(ct - streamPosition(s)) < 3) then
        s.base, s.t0, s.seekHoldUntil = ct, now, nil
      end
      if call(p, 'ended') == true or (s.dur and s.base >= s.dur - 0.4) then -- FIX: also use ended()
        stopOwn(true)
        notify('Song finished.')
        return
      end
    end
  end

  -- 4) volume from distance (v0.2: times your gain for this car)
  local vol = distanceVolume(d) * masterVolume * (carGain[s.idx] or 1)
  if math.abs(vol - (s.vol or -1)) > 0.01 then
    s.vol = vol
    call(p, 'setVolume', vol)
  end
end

-- ───────────────────────────── incoming network messages ─────────────────────────────
local function onMusicEvent(sender, msg)
  if not sender then return end -- FIX: sender is nil if the message doesn't come from a known car
  local idx = sender.index
  if idx == 0 then return end -- ignore echoes of ourselves

  local cmd, offset, url = msg.cmd, msg.offset, msg.url -- copy out of the shared proxy

  if cmd == 2 then
    dropStream(idx)
    return
  end
  if cmd ~= 1 and cmd ~= 3 then return end -- 1 = play/heartbeat, 3 = owner seeked: jump now

  -- spam guard. FIX: a NEW link has its own timer, so "seek, then quickly play another song"
  -- is no longer dropped (listeners used to keep the old song until the next heartbeat, 12 s later)
  local cur = streams[idx]
  local isNew = not (cur and cur.url == url)
  local guard = isNew and lastNew or lastEvent
  if now - (guard[idx] or -10) < (isNew and 0.9 or (cmd == 3 and 0.15 or 0.8)) then return end
  guard[idx] = now
  lastEvent[idx] = now

  if not validUrl(url) then
    log('rejected url from car', idx)
    return
  end
  if not (offset >= 0 and offset < 86400) then offset = 0 end -- also catches NaN

  local s = streams[idx]
  if s and s.url == url then
    -- heartbeat: refresh our clock, fix drift if needed
    s.base, s.t0 = offset, now
    if s.player and s.loaded and s.seeked and s.seekable then -- v0.2: never "fix drift" on live streams
      local ct = call(s.player, 'currentTime')
      if ct and (cmd == 3 or math.abs(ct - offset) > CFG.driftTolerance) then
        call(s.player, 'setCurrentTime', offset)
      end
    end
  else
    dropStream(idx)
    streams[idx] = { url = url, base = offset, t0 = now, idx = idx }
    local c = ac.getCar(idx)
    if c and c.position:distance(listenerPosition()) < preloadDist() then
      notify(string.format('%s (ID %d) is playing music. Mute it from the Car Music panel.', driverName(idx), idx))
    end
  end
end

musicEvent = ac.OnlineEvent({
  ac.StructItem.key('CarMusic_v1'),
  cmd    = ac.StructItem.byte(),        -- 1 = play / heartbeat, 2 = stop, 3 = seek (jump now)
  offset = ac.StructItem.float(),       -- playback position in seconds
  url    = ac.StructItem.string(160),
}, onMusicEvent)

-- ───────────────────────────── control panel (v0.2) ─────────────────────────────
-- ── look & feel helpers ──
-- Every fancy call is optional: if a style/draw function is missing the panel falls back to plain widgets.
local WHITE = { 0.95, 0.96, 0.98 }
local ACCENT, ACCENT_DK = { 0.30, 0.62, 1.00 }, { 0.20, 0.42, 0.80 }
local GREEN, RED, GRAY = { 0.17, 0.56, 0.33 }, { 0.78, 0.26, 0.26 }, { 0.27, 0.29, 0.35 }
local TAB_ON, TAB_OFF = { 0.45, 0.53, 0.62 }, { 0.15, 0.16, 0.20 }
local TXT_DIM, TXT_OK, TXT_WARN, TXT_BAD = { 0.62, 0.64, 0.70 }, { 0.40, 0.85, 0.55 }, { 0.95, 0.75, 0.30 }, { 0.95, 0.40, 0.40 }
local PILL_OK, PILL_WARN, PILL_BAD, PILL_OFF = { 0.10, 0.32, 0.20 }, { 0.35, 0.27, 0.08 }, { 0.38, 0.13, 0.13 }, { 0.18, 0.19, 0.24 }

local CAN_DRAW = pcall(function()
  assert(type(ui.drawRectFilled) == 'function' and type(ui.drawCircleFilled) == 'function'
    and type(ui.getCursor) == 'function' and type(ui.pushStyleColor) == 'function' and ui.StyleColor ~= nil)
end)

local function C(c, k) k = k or 1 return rgbm(math.min(1, c[1] * k), math.min(1, c[2] * k), math.min(1, c[3] * k), 1) end

local function coloredText(text, c)
  if not pcall(ui.textColored, text, C(c)) then ui.text(text) end
end

local function gap(h) pcall(function() ui.dummy(vec2(0, h or 4)) end) end

local function colorButton(label, size, c)
  local n = 0
  if c then
    pcall(function()
      ui.pushStyleColor(ui.StyleColor.Button, C(c)) n = n + 1
      ui.pushStyleColor(ui.StyleColor.ButtonHovered, C(c, 1.2)) n = n + 1
      ui.pushStyleColor(ui.StyleColor.ButtonActive, C(c, 0.85)) n = n + 1
    end)
  end
  local pressed = ui.button(label, size)
  if n > 0 then pcall(ui.popStyleColor, n) end
  return pressed
end

local function fullWidth() pcall(function() ui.setNextItemWidth(ui.availableSpaceX()) end) end

-- section title with a small accent bar in front of it
local function section(title)
  gap(6)
  if CAN_DRAW then
    pcall(function()
      local p = ui.getCursor()
      ui.drawRectFilled(vec2(p.x, p.y + 1), vec2(p.x + 3, p.y + 15), C(ACCENT), 1)
    end)
  end
  coloredText('   ' .. title, WHITE)
  gap(2)
end

-- Spotify-style bar: thin line, filled part, round drag point.
-- Interaction is a normal (invisible) ImGui slider, so dragging / clicking is as reliable as a plain slider;
-- the line and the knob are drawn on top of it. Returns the new value if the user changed it (else nil).
local function bar(id, value, minv, maxv, width, minDelta, col)
  local fancy = CAN_DRAW and not classicUI
  local px, py, n = 0, 0, 0
  if fancy and not pcall(function() local p = ui.getCursor() px, py = p.x, p.y end) then fancy = false end
  if fancy then
    pcall(function()
      local clear = rgbm(0, 0, 0, 0)
      for _, name in ipairs({ 'FrameBg', 'FrameBgHovered', 'FrameBgActive', 'SliderGrab', 'SliderGrabActive', 'Text' }) do
        ui.pushStyleColor(ui.StyleColor[name], clear)
        n = n + 1
      end
    end)
  end
  pcall(function() ui.setNextItemWidth(width) end)
  local v = ui.slider(id, value, minv, maxv, '%.0f')
  local hovered, active = false, false
  if fancy then pcall(function() hovered, active = ui.itemHovered(), ui.itemActive() end) end
  if n > 0 then pcall(ui.popStyleColor, n) end

  local changed = type(v) == 'number' and math.abs(v - value) > (minDelta or 1e-6)
  local shown = type(v) == 'number' and v or value
  if fancy and n >= 6 then
    pcall(function()
      local q = ui.getCursor()
      local cy = py + math.max(12, q.y - py - 4) / 2
      local x0, x1 = px + 7, px + width - 7
      local frac = (maxv > minv) and math.max(0, math.min(1, (shown - minv) / (maxv - minv))) or 0
      local xf = x0 + (x1 - x0) * frac
      local hot = hovered or active
      ui.drawRectFilled(vec2(x0, cy - 2), vec2(x1, cy + 2), rgbm(1, 1, 1, 0.16), 2)
      ui.drawRectFilled(vec2(x0, cy - 2), vec2(math.max(x0 + 1, xf), cy + 2), C(hot and (col or ACCENT) or { 0.86, 0.88, 0.92 }), 2)
      ui.drawCircleFilled(vec2(xf, cy), hot and 7 or 5, rgbm(1, 1, 1, 1), 18)
    end)
  end
  if changed then return v end
  return nil
end

-- nice track name from a link: last path part, url-decoded, no extension, shortened
local function trackName(url)
  local name = url:gsub('[%?#].*$', ''):match('([^/]+)$') or url
  name = name:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end):gsub('%.%w+$', ''):gsub('[_+]', ' ')
  if name == '' then name = 'Unknown track' end
  if #name > 44 then
    local cut = 42
    while cut > 1 and name:byte(cut + 1) and name:byte(cut + 1) >= 0x80 and name:byte(cut + 1) < 0xC0 do cut = cut - 1 end
    name = name:sub(1, cut) .. '...'
  end
  return name
end

local function statusText(s)
  if globalMute or mutedCars[s.idx] then return 'muted' end
  if s.status == 'failed' then return s.dead and 'failed (gave up)' or 'failed, retrying' end
  if s.status == 'loading' then return 'loading...' end
  if s.player then return 'playing' end
  return 'out of range' -- no player: too far away, the clock keeps running
end

local function statusColor(s)
  if globalMute or mutedCars[s.idx] then return TXT_DIM end
  if s.status == 'failed' then return TXT_BAD end
  if s.status == 'loading' then return TXT_WARN end
  if s.player then return TXT_OK end
  return TXT_DIM
end

-- ── header: title + status pill
local function pillState()
  if globalMute then return 'MUTED', PILL_BAD end
  local own = streams[0]
  if own then
    if own.status == 'failed' then return 'FAILED', PILL_BAD end
    if own.status == 'loading' then return 'LOADING', PILL_WARN end
    return 'PLAYING', PILL_OK
  end
  if next(streams) ~= nil then return 'LISTENING', PILL_OK end
  return 'IDLE', PILL_OFF
end

local function drawHeader()
  local bigFont = pcall(function() ui.pushFont(ui.Font.Title) end)
  coloredText('CAR MUSIC', WHITE)
  if bigFont then pcall(ui.popFont) end
  local label, col = pillState()
  local pw = 92
  pcall(function() ui.sameLine(ui.windowWidth() - pw - 18) end)
  colorButton(label .. '##pill', vec2(pw, 22), col)
  coloredText('STREAM  /  MUTE  /  DISTANCE', TXT_DIM)
end

-- ── Music tab: link, now playing, volume
local function drawMusicTab(own)
  section('LINK')
  fullWidth()
  local txt, _, enter = ui.inputText('##cm_url', uiText)
  if type(txt) == 'string' then uiText = txt end
  gap(2)
  local w = (ui.availableSpaceX() - 8) / 2
  if colorButton('Play##play', vec2(w, 30), GREEN) or enter == true then
    local u = (uiText or ''):match('^%s*(.-)%s*$')
    if validUrl(u) then
      if store then pcall(function() store.lastUrl = u end) end
      playLink(u)
    else
      notify('Link rejected: ' .. urlProblem(u))
    end
  end
  ui.sameLine()
  if colorButton('Stop##stop', vec2(w, 30), RED) then pauseOwn() end

  section('NOW PLAYING')
  if own then
    own.name = own.name or trackName(own.url)
    ui.text(own.name)
    coloredText(statusText(own), statusColor(own))
    local pos = streamPosition(own)
    if own.dur and own.seekable then
      local shown = seekPending or math.min(pos, own.dur)
      coloredText(fmtTime(shown), TXT_DIM)
      ui.sameLine()
      local v = bar('##cm_seek', shown, 0, own.dur, math.max(60, ui.availableSpaceX() - 46), 0.5)
      if v then seekPending, seekPendingT = v, now end
      ui.sameLine()
      coloredText(fmtTime(own.dur), TXT_DIM)
    else
      coloredText('time ' .. fmtTime(pos), TXT_DIM)
    end
  elseif resumeUrl then
    ui.text(trackName(resumeUrl))
    coloredText('Stopped at ' .. fmtTime(resumePos) .. ' - press Play to resume', TXT_WARN)
  else
    coloredText('Nothing playing. Paste a link above and press Play.', TXT_DIM)
  end

  section('VOLUME')
  local v = bar('##cm_vol', masterVolume * 100, 0, 100, math.max(60, ui.availableSpaceX() - 46), 0.01)
  if v then setMasterVolume(v) end
  ui.sameLine()
  coloredText(string.format('%d%%', math.floor(masterVolume * 100 + 0.5)), TXT_DIM)
  if globalMute then
    gap(4)
    coloredText('All car music is muted (Mute tab).', TXT_BAD)
  end
end

-- ── Mute tab: mute all + every car that is playing
local function drawMuteTab()
  section('MASTER')
  if colorButton((globalMute and 'Unmute all car music' or 'Mute all car music') .. '##muteall',
      vec2(ui.availableSpaceX(), 32), globalMute and RED or GRAY) then
    globalMute = not globalMute
  end

  local ids = {}
  for idx in pairs(streams) do ids[#ids + 1] = idx end
  table.sort(ids)
  section('CARS PLAYING (' .. #ids .. ')')
  if #ids == 0 then
    coloredText('Nobody is playing music right now.', TXT_DIM)
    return
  end

  local listener = listenerPosition()
  for _, idx in ipairs(ids) do
    local s = streams[idx]
    local c = ac.getCar(idx)
    ui.pushID(idx)
    ui.text(string.format('%s%s  (ID %d)', driverName(idx), idx == 0 and ' - you' or '', idx))
    s.name = s.name or trackName(s.url)
    coloredText(s.name, TXT_DIM)
    coloredText(statusText(s), statusColor(s))
    if c then
      ui.sameLine()
      coloredText(string.format('   %d m away', math.floor(c.position:distance(listener))), TXT_DIM)
    end
    local muted = mutedCars[idx] and true or false
    if colorButton((muted and 'Muted' or 'Mute') .. '##mute', vec2(66, 0), muted and RED or GRAY) then
      mutedCars[idx] = (not muted) or nil
    end
    ui.sameLine()
    local g = bar('##gain', (carGain[idx] or 1) * 100, 0, 100, math.max(50, ui.availableSpaceX() - 46), 0.01)
    if g then carGain[idx] = g / 100 end
    ui.sameLine()
    coloredText(string.format('%d%%', math.floor((carGain[idx] or 1) * 100 + 0.5)), TXT_DIM)
    gap(2) ui.separator()
    ui.popID()
  end
end

-- ── Settings tab: hearing distance, interface
local function drawSettingsTab()
  section('HEARING DISTANCE')
  coloredText('How far away other cars\' music still reaches you.', TXT_DIM)
  coloredText('It fades out smoothly and is silent at this distance.', TXT_DIM)
  gap(2)
  local v = bar('##cm_range', hearDist, CFG.minHear, CFG.maxHear, math.max(60, ui.availableSpaceX() - 56), 0.5)
  if v then setHearDist(v) end
  ui.sameLine()
  ui.text(hearDist .. ' m')
  gap(2)
  if colorButton('Reset (' .. CFG.hearDistance .. ' m)##range_reset', vec2(120, 24), GRAY) then setHearDist(CFG.hearDistance) end
  coloredText('Only changes what YOU hear, other players keep their own setting.', TXT_DIM)

  section('INTERFACE')
  if ui.checkbox('Classic sliders (use if the bars look wrong)##classic', classicUI) then
    classicUI = not classicUI
    if store then pcall(function() store.classic = classicUI and 1 or 0 end) end
  end

  section('CHAT COMMANDS')
  coloredText('/menu  /play  /stop  /mute  /vol  /range  /playing', TXT_DIM)
end

local function drawPanel(floating)
  local own = streams[0]
  local count = 0
  for _ in pairs(streams) do count = count + 1 end

  drawHeader()
  gap(4)
  if colorButton('Music##tab_music', vec2(84, 26), uiTab == 'music' and TAB_ON or TAB_OFF) then uiTab = 'music' end
  ui.sameLine()
  if colorButton('Mute' .. (count > 0 and (' (' .. count .. ')') or '') .. '##tab_mute', vec2(count > 0 and 96 or 84, 26),
      uiTab == 'mute' and TAB_ON or TAB_OFF) then uiTab = 'mute' end
  ui.sameLine()
  if colorButton('Settings##tab_settings', vec2(84, 26), uiTab == 'settings' and TAB_ON or TAB_OFF) then uiTab = 'settings' end
  gap(2) ui.separator()

  if uiTab == 'mute' then drawMuteTab()
  elseif uiTab == 'settings' then drawSettingsTab()
  else drawMusicTab(own) end

  if now - uiMsgT < 8 then
    gap(4) ui.separator() gap(2)
    ui.textWrapped(uiMsg)
  end
  if floating then
    gap(6)
    if colorButton('Close##close', vec2(ui.availableSpaceX(), 26), TAB_OFF) then panelOpen = false end
  end
end

-- never let a UI error break the script, log it once instead
local function safeDraw(floating)
  local ok, err = pcall(drawPanel, floating)
  if not ok and not uiErrLogged then
    uiErrLogged = true
    ac.log('[CarMusic] panel error: ' .. tostring(err))
  end
end

-- floating window, toggled with /menu
function script.drawUI()
  if panelOpen then
    local ok, err = pcall(function()
      -- FIX: signature is toolWindow(id, pos, size, noPadding, inputs, content). Passing the function
      -- as 4th argument left inputs = false, so no button / slider / text box in the panel could be clicked.
      ui.toolWindow('CarMusicPanel', vec2(60, 140), vec2(420, 540), false, true, function() safeDraw(true) end)
    end)
    if not ok and not uiErrLogged then
      uiErrLogged = true
      ac.log('[CarMusic] window error: ' .. tostring(err))
    end
  end
end

-- ───────────────────────────── chat commands ─────────────────────────────
local COMMANDS = { play = true, stop = true, mute = true, vol = true, playing = true, menu = true, range = true }

local function resolveCar(arg)
  local count = ac.getSim().carsCount
  local n = tonumber(arg)
  if n then
    n = math.floor(n)
    local c = (n >= 0 and n < count) and ac.getCar(n) or nil
    if c and c.isConnected ~= false then return n end
    return nil, 'No car with ID ' .. n .. '.'
  end
  local q, matches = arg:lower(), {}
  for i = 0, count - 1 do
    local c = ac.getCar(i)
    if c and c.isConnected ~= false and driverName(i):lower():find(q, 1, true) then
      matches[#matches + 1] = i
    end
  end
  if #matches == 1 then return matches[1] end
  if #matches == 0 then return nil, 'Nobody matches "' .. arg .. '".' end
  local list = {}
  for _, i in ipairs(matches) do list[#list + 1] = driverName(i) .. ' = ' .. i end
  return nil, 'Several matches, use the ID: ' .. table.concat(list, ', ')
end

local function handleCommand(text)
  local cmd, arg = text:match('^%s*[/!](%a+)%s*(.-)%s*$')
  if not cmd then return end
  cmd = cmd:lower()

  if cmd == 'play' then
    if arg == '' then notify('Usage: /play <direct audio link>') return end
    if not validUrl(arg) then
      notify('Link rejected: ' .. urlProblem(arg))
      return
    end
    playLink(arg)

  elseif cmd == 'stop' then
    pauseOwn()

  elseif cmd == 'menu' then
    panelOpen = not panelOpen

  elseif cmd == 'mute' then
    if arg == '' then
      globalMute = not globalMute
      notify(globalMute and 'All car music muted (only for you).' or 'Car music unmuted.')
    else
      local idx, err = resolveCar(arg)
      if not idx then notify(err) return end
      mutedCars[idx] = (not mutedCars[idx]) or nil
      notify(string.format('%s (ID %d): %s', driverName(idx), idx, mutedCars[idx] and 'muted' or 'unmuted'))
    end

  elseif cmd == 'range' then
    local m = tonumber(arg)
    if not m then
      notify(string.format('Hearing distance: %d m. Usage: /range %d-%d', hearDist, CFG.minHear, CFG.maxHear))
      return
    end
    setHearDist(m)
    notify(string.format('Hearing distance: %d m', hearDist))

  elseif cmd == 'vol' then
    local v = tonumber(arg)
    if not v then
      notify(string.format('Car music volume: %d%%. Usage: /vol 0-100', math.floor(masterVolume * 100 + 0.5)))
      return
    end
    setMasterVolume(v)
    for _, s in pairs(streams) do s.vol = nil end -- force re-apply
    notify(string.format('Car music volume: %d%%', math.floor(masterVolume * 100 + 0.5)))

  elseif cmd == 'playing' then
    local list = {}
    for idx in pairs(streams) do
      list[#list + 1] = string.format('%s = %d%s', driverName(idx), idx, mutedCars[idx] and ' (muted)' or '')
    end
    table.sort(list)
    notify(#list == 0 and 'Nobody is playing music.' or ('Playing: ' .. table.concat(list, ', ')))
  end
end

ac.onChatMessage(function(message, senderCarIndex)
  log('chat', senderCarIndex, message)
  local cmd = message:match('^%s*[/!](%a+)')
  if not cmd or not COMMANDS[cmd:lower()] then return false end
  if senderCarIndex == 0 then handleCommand(message) end -- only act on OUR OWN typed commands
  return true -- hide the command text from the chat window
end)

-- ───────────────────────────── main loop ─────────────────────────────
function script.update(dt)
  now = now + dt
  if seekPending and now - seekPendingT > 0.25 then -- slider released / paused
    local t = seekPending
    seekPending = nil
    seekOwn(t)
  end
  local listener = listenerPosition()

  for idx, s in pairs(streams) do
    local c = ac.getCar(idx)
    if not c or c.isConnected == false then
      dropStream(idx)
    elseif s.owner and s.dur and streamPosition(s) > s.dur + 2 then
      -- v0.2: song ended while our own player was closed (free cam far away / muted)
      stopOwn(true)
      notify('Song finished.')
    else
      local d = c.position:distance(listener)
      local muted = globalMute or mutedCars[idx]

      if s.player and (muted or d > dropDist()) then
        destroyPlayer(s) -- too far / muted: close the stream
      elseif not s.player and not s.dead and not muted and d <= preloadDist() and now >= (s.retryAt or 0) then
        createPlayer(s) -- close enough: start buffering
        if s.dead and s.owner then -- v0.2: our own link can't even be opened
          notify('Could not open that link.')
          stopOwn(true)
        end
      end

      if s.player then updatePlayer(s, d) end
    end
  end

  local own = streams[0]
  if own and own.owner then
    heartbeatTimer = heartbeatTimer + dt
    if heartbeatTimer >= CFG.heartbeat then
      heartbeatTimer = 0
      sendState()
    end
  end

  -- v0.2: make sure closed streams really get freed (max once per 5 s)
  if needGC and now - lastGC > 5 then
    needGC, lastGC = false, now
    pcall(collectgarbage)
  end
end
