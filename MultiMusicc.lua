--[[
CarMusic v0.6 — CSP *online script* for Assetto Corsa (server-delivered)

v0.5 / v0.6 (the music / network engine is unchanged; v0.6 adds the link + song resolver):
  - play anything: /play <song name> searches a free catalogue (Audius); /play <link> also works with share links
    (Dropbox, Google Drive, GitHub) and web pages that contain an audio file. See CFG.enableSearch / CFG.resolvePages.
  - header: Iran Midnight Club logo + "IranMidNightClub" title (PANEL_TITLE / PANEL_SUBTITLE near the top of the UI code)
  - default theme "Midnight Club" (blue + white like the server logo) + 4 other themes
  - bigger link box with a clear button and live link check
  - smoother: window drag / resize follows the mouse in the same frame, no disk writes while a slider
    is being dragged, fewer allocations per frame, less frequent garbage collection
  - safer start-up: network event + chat hook are created inside pcall (a failure is logged, not fatal)
  - the panel is resizable (drag the corner grip, bottom-right). Content always fits the panel
    and when it gets small, less important parts (tiles, hint texts, command list...) hide
    themselves. It can not be made smaller than MIN_W x MIN_H.

Control panel: open / close it with the chat command /menu (or !menu). Drag it by the header,
its position is saved. Three tabs:
  Music    = live tiles (volume / range / cars playing), now playing + seek bar, link box,
             Play / Stop (Stop keeps the position, Play resumes), volume
  Mute     = mute-all switch + every car that is playing, each with its own Mute switch and volume
  Settings = hearing distance, notifications, theme colour, chat command list

Chat commands still work (typed by the player; '/' or '!' prefix both work):
  /play <direct audio link>   start music on your car (everyone nearby hears it)
  /stop                       stop your music (keeps the position: /play with the same link resumes)
  /menu                       open / close the control panel (also: Ctrl+Shift+M)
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
  -- v0.6: "play anything"
  enableSearch    = true,  -- /play <song name> searches a free music catalogue and plays the first result
  resolvePages    = true,  -- /play <web page link> looks for the audio file inside the page (before: direct links only)
  searchApi       = 'https://api.audius.co', -- catalogue used by the song search (Audius: open API, full-length tracks)
  searchApp       = 'IranMidNightClub',      -- app name sent to the catalogue: letters and digits only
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
local resumeName = nil                 -- v0.6: nice name of the paused song (search results have one)
local RES = { token = 0, busy = false, deadline = 0, label = '', lastAt = -10, input = '' } -- v0.6: link / search resolver state
local musicEvent        -- assigned below (ac.OnlineEvent send function)

-- v0.2: UI state + persistent settings (volume and last link survive restarts)
local store = nil
pcall(function() store = ac.storage({ volume = 100, lastUrl = '', hearDist = 90, notify = 1, themeMC = 1, panelX = 60, panelY = 140, panelW = 440, panelH = 600 }) end)
local masterVolume = ((store and tonumber(store.volume)) or 100) / 100
local hearDist = math.max(CFG.minHear, math.min(CFG.maxHear, (store and tonumber(store.hearDist)) or CFG.hearDistance))
local notifyNearby = not (store and tonumber(store.notify) == 0) -- v0.4: message when a nearby car starts music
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

local toastIcon, toastIconChecked = nil, false
local function getToastIcon() -- icon names differ a bit between CSP versions: try a few, each one guarded
  if not toastIconChecked then
    toastIconChecked = true
    for _, name in ipairs({ 'Music', 'Info', 'Confirm', 'Warning', 'Settings' }) do
      local okI, v = pcall(function() return ui.Icons[name] end)
      if okI and v ~= nil then toastIcon = v break end
    end
  end
  return toastIcon
end

local function notify(text)
  ac.log('[CarMusic] ' .. text)
  uiMsg, uiMsgT = text, now -- v0.2: also shown inside the panel
  local ok = pcall(function() ui.toast(getToastIcon(), text) end)
  if not ok then pcall(function() ac.setSystemMessage('CarMusic', text) end) end
end

-- Safe method call: returns the result, or nil if the method doesn't exist / fails.
local function rawCall(obj, method, ...) return obj[method](obj, ...) end -- (no closure is created per call)
local function call(obj, method, ...)
  if obj == nil then return nil end
  local ok, res = pcall(rawCall, obj, method, ...)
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

local nameCache, nameCacheT = {}, -100 -- names are looked up at most once per car every 2 s (the panel asks every frame)
local function driverName(i)
  if now - nameCacheT > 2 then nameCache, nameCacheT = {}, now end
  local n = nameCache[i]
  if n == nil then
    local ok, v = pcall(ac.getDriverName, i)
    n = (ok and v and v ~= '') and v or ('car ' .. i)
    nameCache[i] = n
  end
  return n
end

local function fmtTime(t)
  t = math.max(0, math.floor(t))
  return string.format('%d:%02d', math.floor(t / 60), t % 60)
end

local function setHearDist(m, persist) -- persist == false: only change it in memory (used while dragging a slider)
  hearDist = math.max(CFG.minHear, math.min(CFG.maxHear, math.floor(m + 0.5)))
  if store and persist ~= false then pcall(function() store.hearDist = hearDist end) end
end

local function preloadDist() return hearDist + CFG.preloadExtra end
local function dropDist() return hearDist + CFG.dropExtra end

local function setMasterVolume(pct, persist) -- persist == false: only change it in memory (slider drag)
  masterVolume = math.max(0, math.min(100, pct)) / 100
  if store and persist ~= false then pcall(function() store.volume = math.floor(masterVolume * 100 + 0.5) end) end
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
  resumeUrl, resumePos = nil, nil
  if musicEvent then musicEvent({ cmd = 2, offset = 0, url = '' }, true) end
  if not silent then notify('Music stopped.') end
end

local function startOwn(url, offset, name)
  if now - lastPlayAt < 1 then return end
  lastPlayAt = now
  offset = offset or 0
  dropStream(0)
  resumeUrl, resumePos = nil, nil
  streams[0] = { url = url, base = offset, t0 = now, owner = true, idx = 0, startOffset = offset, name = name }
  heartbeatTimer = 0
  sendState()
  notify(offset > 2 and ('Resuming at ' .. fmtTime(offset) .. '...') or (name and ('Loading: ' .. name) or 'Loading music... (Stop pauses, Play resumes)'))
end

-- v0.3: Stop = pause. Listeners are told to stop, we remember the position.
local function pauseOwn()
  local wasSearching = RES.busy
  if wasSearching then RES.token, RES.busy = RES.token + 1, false end -- Stop also cancels a search that is still running
  local s = streams[0]
  if wasSearching and not (s and s.owner) then notify('Search cancelled.') return end
  if not (s and s.owner) then
    notify(resumeUrl and 'Already stopped. Press Play to resume.' or 'Nothing is playing.')
    return
  end
  local url, pos = s.url, streamPosition(s)
  stopOwn(true)
  resumeUrl, resumePos, resumeName = url, pos, s.name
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
local function playLink(url, name)
  local own = streams[0]
  if own and own.url == url then notify('Already playing this link.') return end
  local offset = (resumeUrl == url and resumePos) or 0
  startOwn(url, offset, name or (resumeUrl == url and resumeName) or nil)
end

-- ───────────────────────────── v0.6: play anything (share links, web pages, song names) ─────────────────────────────
-- /play and the Play button give the typed text to playInput(). It works out what it is:
--   * a song name (no "http")            -> search the free Audius catalogue, play the first full-length result
--   * Dropbox / Google Drive / GitHub    -> turned into a direct file link
--   * YouTube / Spotify / SoundCloud ... -> refused with an explanation (they have no downloadable audio file)
--   * a link ending in .mp3 / .m4a ...   -> played as before
--   * any other link                     -> its headers are checked first: audio -> played, web page -> the audio file
--                                           inside the page is looked for, anything unclear -> played directly (old behaviour)
-- Every link that comes out of this goes through validUrl() again (same safety rules as a typed link).
-- Nothing here changes how music is shared: the final link is sent to the other players like any other link.
local AUDIO_EXTS = { 'mp3', 'm4a', 'aac', 'wav', 'flac', 'ogg', 'oga', 'opus', 'wma' }
local AUDIO_EXT_SET = {}
for _, e in ipairs(AUDIO_EXTS) do AUDIO_EXT_SET[e] = true end
local UA = 'Mozilla/5.0 (compatible; IranMidNightClubMusic/1.0)'

-- sites that never give out an audio file (and where taking it would break their terms)
local BLOCKED_SITES = { 'youtube.com', 'youtu.be', 'youtube-nocookie.com', 'spotify.com', 'soundcloud.com', 'music.apple.com',
  'deezer.com', 'tidal.com', 'tiktok.com', 'twitch.tv', 'instagram.com', 'facebook.com' }

local function hostOf(url)
  local auth = url:lower():match('^https?://([^/%?#]*)')
  return auth and auth:match('^([^:]+)') or nil
end

local function isBlockedSite(url)
  local host = hostOf(url)
  if not host then return false end
  for _, h in ipairs(BLOCKED_SITES) do
    if host == h or host:sub(-(#h + 1)) == '.' .. h then return true end
  end
  return false
end

local function hasAudioExt(url)
  local path = (url:gsub('[%?#].*$', ''))
  local ext = path:match('%.(%w+)$')
  return ext ~= nil and AUDIO_EXT_SET[ext:lower()] == true
end

-- Dropbox / Google Drive / GitHub "share" links -> direct file links. Returns nil when the link is not one of them.
local function normalizeShareLink(url)
  local host = hostOf(url)
  if not host then return nil end
  if host == 'dropbox.com' or host == 'www.dropbox.com' or host == 'dl.dropbox.com' then
    local base = url:match('^(https?://[^%?#]+)')
    local rlkey = url:match('[%?&]rlkey=([%w_%-]+)')
    return base .. '?' .. (rlkey and ('rlkey=' .. rlkey .. '&') or '') .. 'dl=1'
  elseif host == 'drive.google.com' or host == 'docs.google.com' then
    local id = url:match('/file/d/([%w_%-]+)') or url:match('[%?&]id=([%w_%-]+)')
    if id then return 'https://drive.google.com/uc?export=download&id=' .. id end
  elseif host == 'github.com' or host == 'www.github.com' then
    local user, repo, rest = url:match('^https?://[^/]+/([^/]+)/([^/]+)/blob/([^%?#]+)')
    if user then return 'https://raw.githubusercontent.com/' .. user .. '/' .. repo .. '/' .. rest end
  end
  return nil
end

local function urlEncode(s)
  return (s:gsub('[^%w%-_%.~]', function(c) return string.format('%%%02X', c:byte()) end))
end

local function cutUtf8(s, maxBytes)
  if #s <= maxBytes then return s end
  s = s:sub(1, maxBytes)
  return (s:gsub('[\192-\255][\128-\191]*$', ''))
end

local function cleanName(s)
  s = tostring(s or ''):gsub('[%c]', ' '):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
  return cutUtf8(s, 60)
end

-- "&amp;" / "\/" / "\u0026" -> normal characters (for links found inside HTML or JSON)
local function cleanRef(s)
  s = s:gsub('\\u0026', '&'):gsub('\\u002[fF]', '/'):gsub('\\/', '/')
  s = s:gsub('&amp;', '&'):gsub('&#38;', '&'):gsub('&#x2[fF];', '/'):gsub('&#47;', '/')
  s = s:gsub('^%s+', ''):gsub('%s+$', '')
  return (s:gsub('^[%a%-:]+=', ''))
end

-- "/a/b/../c/./d" -> "/a/c/d"  (a downloader may not tidy these up on its own)
local function removeDotSegments(path)
  path = path:gsub('/%./', '/')
  while true do
    local n
    path, n = path:gsub('/[^/]+/%.%./', '/', 1)
    if n == 0 then break end
  end
  path = path:gsub('^/%.%./', '/'):gsub('/%.$', '/')
  return path
end

local function absoluteUrl(ref, base)
  if ref == '' or ref:find('^data:') or ref:find('^javascript:') or ref:find('^#') or ref:find('^mailto:') then return nil end
  if ref:lower():find('^https?://') then return ref end
  local scheme, origin, path = base:match('^(https?)://([^/%?#]*)([^%?#]*)')
  if not scheme then return nil end
  if ref:sub(1, 2) == '//' then return scheme .. ':' .. ref end
  local refPath, refRest = ref:match('^([^%?#]*)(.*)$')
  if refPath:sub(1, 1) ~= '/' then refPath = (path:match('^(.*/)') or '/') .. refPath end
  return scheme .. '://' .. origin .. removeDotSegments(refPath) .. refRest
end

-- all audio file links found in a web page, best guesses first
local function extractAudioLinks(html, base)
  local out, seen = {}, {}
  local function add(ref)
    if not ref then return end
    local u = absoluteUrl(cleanRef(ref), base)
    if u and not seen[u] then seen[u] = true out[#out + 1] = u end
  end
  if #html > 1500000 then html = html:sub(1, 1500000) end
  -- 1) <meta property="og:audio" content="..."> and friends
  for tag in html:gmatch('<[Mm][Ee][Tt][Aa][^>]*>') do
    local key = (tag:match('[Pp][Rr][Oo][Pp][Ee][Rr][Tt][Yy]%s*=%s*["\']([^"\']+)["\']')
      or tag:match('[Nn][Aa][Mm][Ee]%s*=%s*["\']([^"\']+)["\']') or ''):lower()
    if key == 'og:audio' or key == 'og:audio:url' or key == 'og:audio:secure_url' or key == 'twitter:player:stream' then
      add(tag:match('[Cc][Oo][Nn][Tt][Ee][Nn][Tt]%s*=%s*["\']([^"\']+)["\']'))
    end
  end
  -- 2) <audio src> and <source src type="audio/...">
  for name, attrs in html:gmatch('<(%a+)([^>]*)>') do
    local n = name:lower()
    if n == 'audio' or n == 'source' then
      local ref = attrs:match('[Ss][Rr][Cc]%s*=%s*["\']([^"\']+)["\']')
      if ref then
        local typ = (attrs:match('[Tt][Yy][Pp][Ee]%s*=%s*["\']([^"\']+)["\']') or ''):lower()
        if n == 'audio' or typ:find('^audio') or hasAudioExt(ref) then add(ref) end
      end
    end
  end
  -- 3) JSON-LD / player configs: "contentUrl": "...mp3"
  for ref in html:gmatch('["\']contentUrl["\']%s*:%s*["\']([^"\']+)["\']') do
    if hasAudioExt(cleanRef(ref)) then add(ref) end
  end
  -- 4) anything that looks like a link to an audio file, in page order
  local lower, found = html:lower(), {}
  for _, ext in ipairs(AUDIO_EXTS) do
    local init = 1
    while true do
      local s, e = lower:find('%.' .. ext, init)
      if not s then break end
      init = e + 1
      local nextc = html:sub(e + 1, e + 1)
      if nextc == '' or nextc:find('[%?"\'<>%s\\%)#&;,]') then
        local a = s
        while a > 1 and not html:sub(a - 1, a - 1):find('["\'<>%s%(,]') do a = a - 1 end
        local b = e
        while b < #html and not html:sub(b + 1, b + 1):find('["\'<>%s\\%)]') do b = b + 1 end
        if b - a < 600 then found[#found + 1] = { a, html:sub(a, b) } end
      end
    end
  end
  table.sort(found, function(x, y) return x[1] < y[1] end)
  for i = 1, #found do add(found[i][2]) end
  return out
end

local function pageTitle(html)
  local t = html:match('<[Tt][Ii][Tt][Ll][Ee][^>]*>(.-)</[Tt][Ii][Tt][Ll][Ee]>')
  if not t then return nil end
  t = t:gsub('&amp;', '&'):gsub('&quot;', '"'):gsub('&#39;', "'"):gsub('&lt;', '<'):gsub('&gt;', '>')
  t = cleanName(t)
  return t ~= '' and t or nil
end

local function resolveDone(token, ok, url, name, message)
  if token ~= RES.token then return end -- an old request that was replaced / cancelled / timed out: ignore its answer
  RES.busy = false
  if not ok then notify(message) return end
  if not validUrl(url) then notify('Link rejected: ' .. urlProblem(url)) return end
  if store then pcall(function() store.lastUrl = cutUtf8(RES.input, 150) end) end
  playLink(url, name)
end

-- web.request wrapper: never throws, always answers exactly once through cb(err, response)
local function webRequest(method, url, headers, cb)
  if type(web) ~= 'table' or type(web.request) ~= 'function' then cb('web requests are not available') return end
  local answered = false
  local function once(err, response) if answered then return end answered = true cb(err, response) end
  local ok, e = pcall(web.request, method, url, headers, once)
  if not ok then once(tostring(e)) end
end

-- run fn(err, response) for a request, and turn any error inside it into a normal "failed" answer
local function guarded(token, failMessage, fn)
  return function(err, response)
    if token ~= RES.token then return end
    local ok, e = pcall(fn, err, response)
    if not ok then
      ac.log('[CarMusic] resolver error: ' .. tostring(e))
      resolveDone(token, false, nil, nil, failMessage)
    end
  end
end

local function findInPage(token, url)
  RES.label = 'Looking for the audio file on that page...'
  webRequest('GET', url, { ['User-Agent'] = UA, Accept = 'text/html,application/xhtml+xml,*/*;q=0.5' },
    guarded(token, 'Could not read that page.', function(err, resp)
      if (err and err ~= '') or not resp or type(resp.body) ~= 'string' then
        resolveDone(token, false, nil, nil, 'Could not open that page.') return
      end
      local links = extractAudioLinks(resp.body, url)
      for _, l in ipairs(links) do
        if validUrl(l) then resolveDone(token, true, l, pageTitle(resp.body)) return end
      end
      resolveDone(token, false, nil, nil, #links > 0 and 'The audio on that page can not be used (link too long or not allowed).'
        or 'No audio file found on that page. Try a direct link or a song name.')
    end))
end

local function resolveLink(token, url)
  if isBlockedSite(url) then
    resolveDone(token, false, nil, nil, 'That site only plays inside its own player. Type the song name instead and I will search for it.') return
  end
  local shared = normalizeShareLink(url)
  if shared then resolveDone(token, true, shared) return end
  if hasAudioExt(url) or not CFG.resolvePages then resolveDone(token, true, url) return end
  -- unknown link: look at its headers first (nothing is downloaded), so radio streams still play like before
  RES.label = 'Checking the link...'
  webRequest('GET', url, { ['User-Agent'] = UA, [':headers-only'] = true },
    guarded(token, 'Could not check that link.', function(err, resp)
      if (err and err ~= '') or type(resp) ~= 'table' or not tonumber(resp.status) then
        resolveDone(token, true, url) return -- can not tell: play it directly, exactly like v0.5 did
      end
      local status = tonumber(resp.status)
      if status == 404 or status == 410 then resolveDone(token, false, nil, nil, 'That link does not exist any more (HTTP ' .. status .. ').') return end
      local ct = tostring(resp.headers and resp.headers['content-type'] or ''):lower()
      local len = tonumber(resp.headers and resp.headers['content-length'] or '') or 0
      if (ct:find('text/html', 1, true) or ct:find('xhtml', 1, true)) and len < 3000000 then findInPage(token, url) return end
      resolveDone(token, true, url) -- audio/*, octet-stream, anything else: play directly
    end))
end

local function searchSong(token, query)
  local api = (CFG.searchApi or ''):gsub('/+$', '')
  local app = tostring(CFG.searchApp or 'CarMusic'):gsub('[^%w]', '')
  local probe = urlProblem(api .. '/v1/tracks/x/stream')
  if probe then resolveDone(token, false, nil, nil, 'Song search is not allowed on this server (' .. probe .. ').') return end
  RES.label = 'Searching for "' .. cutUtf8(query, 30) .. '"...'
  webRequest('GET', api .. '/v1/tracks/search?query=' .. urlEncode(query) .. '&limit=8&app_name=' .. app,
    { ['User-Agent'] = UA, Accept = 'application/json' },
    guarded(token, 'The song search sent an unreadable answer.', function(err, resp)
      if (err and err ~= '') or type(resp) ~= 'table' or type(resp.body) ~= 'string' then
        resolveDone(token, false, nil, nil, 'Song search is not reachable right now.') return
      end
      local status = tonumber(resp.status) or 0
      if status ~= 200 then resolveDone(token, false, nil, nil, 'Song search answered with an error (HTTP ' .. status .. ').') return end
      local list = nil
      if type(JSON) == 'table' and type(JSON.parse) == 'function' then
        local okJ, data = pcall(JSON.parse, resp.body)
        if okJ and type(data) == 'table' and type(data.data) == 'table' then list = data.data end
      end
      local id, title, artist
      if list then
        for i = 1, #list do
          local t = list[i]
          if type(t) == 'table' and (type(t.id) == 'string' or type(t.id) == 'number') and t.is_streamable ~= false
             and t.is_stream_gated ~= true and not (type(t.access) == 'table' and t.access.stream == false) then
            id, title = tostring(t.id), t.title
            artist = type(t.user) == 'table' and t.user.name or nil
            break
          end
        end
      else -- no JSON library: take the first track from the raw text
        id = resp.body:match('"id"%s*:%s*"(%w+)"')
        title = resp.body:match('"title"%s*:%s*"([^"]*)"')
      end
      if not id or not id:find('^%w+$') then resolveDone(token, false, nil, nil, 'No song found for "' .. cutUtf8(query, 30) .. '". Try other words.') return end
      local name = cleanName(title or 'Unknown') .. (artist and artist ~= '' and (' - ' .. cleanName(artist)) or '')
      resolveDone(token, true, api .. '/v1/tracks/' .. id .. '/stream?app_name=' .. app, cutUtf8(name, 60))
    end))
end

-- the one entry point: chat /play and the Play button
local function playInput(text)
  text = tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', '')
  if text == '' then notify('Type a song name or paste a link first.') return end
  if #text > 300 then notify('That text is too long.') return end
  if RES.busy then notify('Still working on the last request... (Stop cancels it)') return end
  RES.token = RES.token + 1
  RES.busy, RES.deadline, RES.input, RES.label = true, now + 20, text, 'Working...'
  local token = RES.token
  local isLink = text:lower():find('^https?://') ~= nil
  if not isLink and text:lower():find('^www%.[^%s]+%.[^%s]+') and not text:find('%s') then text, isLink = 'https://' .. text, true end
  if isLink then
    local ok, e = pcall(resolveLink, token, text)
    if not ok then ac.log('[CarMusic] resolver error: ' .. tostring(e)) resolveDone(token, true, text) end -- never worse than before: try it directly
  elseif CFG.enableSearch then
    local ok, e = pcall(searchSong, token, text)
    if not ok then ac.log('[CarMusic] search error: ' .. tostring(e)) resolveDone(token, false, nil, nil, 'Song search failed.') end
  else
    resolveDone(token, false, nil, nil, 'Song search is turned off here. Paste a link instead.')
  end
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
        notify('Could not load that link. Is it a direct audio link (mp3 / aac / radio stream)?')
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
    if notifyNearby and c and c.position:distance(listenerPosition()) < preloadDist() then
      notify(string.format('%s (ID %d) is playing music. Silence it for you with /mute %d or in the music menu.', driverName(idx), idx, idx))
    end
  end
end

local okEv, errEv = pcall(function() musicEvent = ac.OnlineEvent({
  ac.StructItem.key('CarMusic_v1'),
  cmd    = ac.StructItem.byte(),        -- 1 = play / heartbeat, 2 = stop, 3 = seek (jump now)
  offset = ac.StructItem.float(),       -- playback position in seconds
  url    = ac.StructItem.string(160),
}, onMusicEvent) end)
if not okEv then ac.log('[CarMusic] could not create the network event (music sharing is off): ' .. tostring(errEv)) end

-- ───────────────────────────── control panel (v0.4 UI) ─────────────────────────────
-- Everything is drawn with a handful of primitives (rounded rects, circles, clipped text) on top of
-- invisible buttons, so it looks the same on every CSP theme. Colours are created once, not every frame.
-- Window: toggled with /menu, drag it by the header, position is saved.

local PAD = 12
local HEAD_H = 64                -- header height: fixed, same as v0.4
local DEF_W, DEF_H = 440, 600     -- default panel size
local MIN_W, MIN_H = 300, 330     -- smallest size the panel can be dragged to (hard limit)
local MAX_W, MAX_H = 760, 1000    -- biggest size (also limited by the screen)
local PANEL_TITLE    = 'IranMidNightClub'            -- big text in the panel header
local PANEL_SUBTITLE = 'STREAM  /  MUTE  /  DISTANCE' -- small text under it (hidden when the panel is narrow)

-- 5 themes. "Midnight Club" (blue + white, the server logo colours) is the default.
-- light = true -> white text on accent buttons (the other themes use dark text)
local THEMES = {
  { name = 'Midnight Club', short = 'Midnight', c = { 0.08, 0.38, 1.00 }, light = true },
  { name = 'Violet',        short = 'Violet',   c = { 0.64, 0.45, 1.00 } },
  { name = 'Green',         short = 'Green',    c = { 0.32, 0.85, 0.52 } },
  { name = 'Amber',         short = 'Amber',    c = { 1.00, 0.70, 0.28 } },
  { name = 'Pink',          short = 'Pink',     c = { 1.00, 0.42, 0.72 } },
}

-- dark navy surfaces (same feel as the server website)
local COL = {
  bg       = rgbm(0.035, 0.040, 0.065, 0.97),
  header   = rgbm(0.070, 0.085, 0.150, 1),
  card     = rgbm(0.055, 0.065, 0.110, 1),
  edge     = rgbm(1, 1, 1, 0.10),
  edgeHi   = rgbm(1, 1, 1, 0.24),
  inner    = rgbm(0.040, 0.047, 0.082, 1),
  innerHi  = rgbm(0.085, 0.100, 0.170, 1),
  text     = rgbm(0.96, 0.97, 1.00, 1),
  dim      = rgbm(0.60, 0.64, 0.75, 1),
  faint    = rgbm(1, 1, 1, 0.08),
  line     = rgbm(1, 1, 1, 0.12),
  tabOn    = rgbm(0.16, 0.25, 0.57, 1), -- replaced by applyTheme()
  tabHover = rgbm(0.10, 0.12, 0.21, 1),
  btn      = rgbm(0.11, 0.13, 0.22, 1),
  btnHover = rgbm(0.16, 0.19, 0.31, 1),
  dark     = rgbm(0.03, 0.035, 0.06, 1),
  white    = rgbm(1, 1, 1, 1),
  clear    = rgbm(0, 0, 0, 0),
}

-- a "tone" = text colour + soft fill + border, used by pills, tiles and status text
local function tone(r, g, b) return { fg = rgbm(r, g, b, 1), soft = rgbm(r, g, b, 0.14), edge = rgbm(r, g, b, 0.55) } end
local T_OK, T_WARN, T_BAD, T_INFO, T_OFF = tone(0.36, 0.86, 0.53), tone(1.00, 0.72, 0.28), tone(1.00, 0.43, 0.43), tone(0.42, 0.66, 1.00), tone(0.56, 0.59, 0.65)
local T_ACC, ACC, ACC_HOVER, ACC_DOWN
local ONACC = COL.white -- text colour on accent buttons
local themeIdx = 1

local function applyTheme(i)
  themeIdx = THEMES[i] and i or 1
  local th = THEMES[themeIdx]
  local c = th.c
  T_ACC = tone(c[1], c[2], c[3])
  ACC = T_ACC.fg
  ACC_HOVER = rgbm(math.min(1, c[1] * 1.12 + 0.05), math.min(1, c[2] * 1.12 + 0.05), math.min(1, c[3] * 1.12 + 0.05), 1)
  ACC_DOWN = rgbm(c[1] * 0.75, c[2] * 0.75, c[3] * 0.75, 1)
  ONACC = th.light and COL.white or COL.dark
  COL.tabOn = rgbm(c[1] * 0.55 + 0.02, c[2] * 0.55 + 0.03, c[3] * 0.55 + 0.05, 1)
end
applyTheme(store and tonumber(store.themeMC) or 1)

local ALIGN_L, ALIGN_C, ALIGN_R = vec2(0, 0.5), vec2(0.5, 0.5), vec2(1, 0.5)
local CW = DEF_W - PAD * 2 -- content width (updated every frame from the panel width)

-- v0.5: responsive layout. computeLayout() is called every frame with the current panel size and
-- decides what is shown. Nothing is lost: the body also scrolls, this only drops the "nice to have" parts.
local EMBEDDED = false -- true only in the offline test app: the panel then fills the app window (no drag / corner resize)
local LAY = { sub = true, icon = true, pill = true, hints = true, tiles = true, cmds = true, narrow = false }
local function computeLayout(W, H)
  LAY.narrow = W < 350                 -- tighter tabs, no track names in the mute list
  LAY.sub    = W >= 400                -- header sub-title
  LAY.icon   = true                    -- header logo (small enough to always fit)
  LAY.pill   = W >= 370                -- status pill in the header
  LAY.hints  = H >= 480                -- grey description lines
  LAY.tiles  = H >= 560 and W >= 360   -- LIVE tiles card (music tab)
  LAY.cmds   = H >= 560 and W >= 360   -- chat command list (settings tab)
end
local IX, IW = 0, CW         -- inner x / width of the current card (set by cardBegin)
local cardH, cardCur = {}, nil
local dragVal = {}           -- [slider id] = value while the mouse is holding it
local panelDirty = false
local dragActive, resizeActive = false, false -- set while the header / corner grip is held (see applyPanelMotion)

local function hand() if ui.itemHovered() then ui.setMouseCursor(ui.MouseCursor.Hand) end end

local function textW(text, f)
  if f then ui.pushFont(f) end
  local w = ui.measureText(text).x
  if f then ui.popFont() end
  return w
end

-- one line of text inside the current card, clipped with "..." if too long
local function textRow(text, col, f, h, align)
  local y = ui.getCursorY()
  h = h or 18
  if f then ui.pushFont(f) end
  ui.drawTextClipped(text, vec2(IX, y), vec2(IX + IW, y + h), col or COL.text, align or ALIGN_L, true)
  if f then ui.popFont() end
  ui.setCursorX(IX)
  ui.dummy(vec2(IW, h))
end

-- left text + right text on the same line
local function textRow2(left, right, colL, colR, f, h)
  local y = ui.getCursorY()
  h = h or 18
  if f then ui.pushFont(f) end
  local rw = right and (ui.measureText(right).x + 4) or 0
  ui.drawTextClipped(left, vec2(IX, y), vec2(IX + IW - rw - 6, y + h), colL or COL.text, ALIGN_L, true)
  if right then ui.drawTextClipped(right, vec2(IX + IW - rw, y), vec2(IX + IW, y + h), colR or COL.dim, ALIGN_R, false) end
  if f then ui.popFont() end
  ui.setCursorX(IX)
  ui.dummy(vec2(IW, h))
end

local function pillWidth(text) return textW(text, ui.Font.Small) + 28 end

local function drawPill(x, y, text, t, w)
  w = w or pillWidth(text)
  local p1, p2 = vec2(x, y), vec2(x + w, y + 20)
  ui.drawRectFilled(p1, p2, t.soft, 10)
  ui.drawRect(p1, p2, t.edge, 10, ui.CornerFlags.All, 1)
  ui.drawCircleFilled(vec2(x + 11, y + 10), 3, t.fg, 12)
  ui.pushFont(ui.Font.Small)
  ui.drawTextClipped(text, vec2(x + 18, y), vec2(x + w - 6, y + 20), t.fg, ALIGN_C, false)
  ui.popFont()
  return w
end

local function gap(h) ui.dummy(vec2(1, h or 6)) end

-- ── card: rounded box with an accent bar + title and an optional pill on the right.
-- The box is drawn first with last frame's height (one frame of lag is invisible), then the content.
local function cardBegin(id, title, badge, badgeTone)
  local p = ui.getCursor()
  local h = cardH[id] or 90
  local p2 = vec2(p.x + CW, p.y + h)
  ui.drawRectFilled(p, p2, COL.card, 10)
  ui.drawRect(p, p2, COL.edge, 10, ui.CornerFlags.All, 1)
  ui.drawRectFilled(vec2(p.x + 12, p.y + 13), vec2(p.x + 15, p.y + 29), ACC, 1)
  ui.drawTextClipped(title, vec2(p.x + 23, p.y + 10), vec2(p.x + CW - 130, p.y + 32), COL.text, ALIGN_L, true)
  if badge then
    local bw = pillWidth(badge)
    drawPill(p.x + CW - 12 - bw, p.y + 11, badge, badgeTone or T_OFF, bw)
  end
  cardCur = { id = id, x = p.x, y = p.y }
  IX, IW = p.x + 12, CW - 24
  ui.setCursor(vec2(IX, p.y + 40))
end

local function cardEnd()
  local c = cardCur
  local h = ui.getCursorY() - c.y + 8
  cardH[c.id] = h
  ui.setCursor(vec2(c.x, c.y + h))
  ui.dummy(vec2(CW, 6))
  IX, IW = c.x, CW
end

-- ── widgets (all take their x and width explicitly, so they line up inside cards)
local function button(id, text, x, w, h, kind)
  ui.setCursorX(x)
  local p = ui.getCursor()
  local clicked = ui.invisibleButton(id, vec2(w, h))
  local hov, act = ui.itemHovered(), ui.itemActive()
  hand()
  local p2 = vec2(p.x + w, p.y + h)
  if kind == 'accent' then
    ui.drawRectFilled(p, p2, act and ACC_DOWN or hov and ACC_HOVER or ACC, 8)
    ui.drawTextClipped(text, p, p2, ONACC, ALIGN_C, true)
  else
    ui.drawRectFilled(p, p2, act and COL.inner or hov and COL.btnHover or COL.btn, 8)
    ui.drawRect(p, p2, hov and COL.edgeHi or COL.edge, 8, ui.CornerFlags.All, 1)
    ui.drawTextClipped(text, p, p2, kind == 'danger' and T_BAD.fg or COL.text, ALIGN_C, true)
  end
  return clicked
end

-- iOS-style switch with a label; returns true when clicked
local function toggle(id, text, on, x, w)
  ui.setCursorX(x)
  local p = ui.getCursor()
  local clicked = ui.invisibleButton(id, vec2(w, 22))
  local hov = ui.itemHovered()
  hand()
  ui.drawRectFilled(vec2(p.x, p.y + 2), vec2(p.x + 36, p.y + 20), on and ACC or (hov and COL.btnHover or COL.btn), 9)
  ui.drawCircleFilled(vec2(on and (p.x + 27) or (p.x + 9), p.y + 11), 7, on and COL.white or COL.dim, 16)
  if text and text ~= '' then
    ui.drawTextClipped(text, vec2(p.x + 46, p.y), vec2(p.x + w, p.y + 22), (on or hov) and COL.text or COL.dim, ALIGN_L, true)
  end
  return clicked
end

-- slider with the value written in the middle (like the screenshot's "Glass opacity" bar).
-- returns: current value (follows the mouse while dragging), dragging?, value at release (or nil)
local function slider(id, value, minv, maxv, label, x, w, t)
  t = t or T_ACC
  ui.setCursorX(x)
  local p = ui.getCursor()
  local h = 24
  ui.invisibleButton(id, vec2(w, h))
  local hov, act = ui.itemHovered(), ui.itemActive()
  if hov or act then ui.setMouseCursor(ui.MouseCursor.ResizeEW) end
  local v, released = value, nil
  if act then
    local f = math.max(0, math.min(1, (ui.mouseLocalPos().x - p.x - 10) / (w - 20)))
    v = minv + (maxv - minv) * f
    dragVal[id] = v
  elseif dragVal[id] then
    released, dragVal[id] = dragVal[id], nil
    v = released
  end
  local frac = maxv > minv and math.max(0, math.min(1, (v - minv) / (maxv - minv))) or 0
  local p2 = vec2(p.x + w, p.y + h)
  local kx = p.x + 10 + (w - 20) * frac
  ui.drawRectFilled(p, p2, COL.inner, 12)
  ui.drawRectFilled(p, vec2(math.max(p.x + 12, kx + 6), p2.y), t.soft, 12)
  ui.drawRect(p, p2, (hov or act) and COL.edgeHi or COL.edge, 12, ui.CornerFlags.All, 1)
  ui.drawRectFilled(vec2(kx - 5, p.y + 4), vec2(kx + 5, p2.y - 4), act and t.fg or COL.white, 5)
  ui.drawTextClipped(type(label) == 'function' and label(v) or label, p, p2, COL.text, ALIGN_C, false)
  return v, act, released
end

-- big number box with a thin progress line on top
local function tile(x, y, w, h, value, caption, t, frac)
  local p1, p2 = vec2(x, y), vec2(x + w, y + h)
  ui.drawRectFilled(p1, p2, COL.inner, 8)
  ui.drawRect(p1, p2, t.edge, 8, ui.CornerFlags.All, 1)
  ui.drawRectFilled(vec2(x + 8, y + 3), vec2(x + w - 8, y + 5), COL.faint, 1)
  if frac and frac > 0 then ui.drawRectFilled(vec2(x + 8, y + 3), vec2(x + 8 + (w - 16) * math.min(1, frac), y + 5), t.fg, 1) end
  ui.pushFont(ui.Font.Title)
  ui.drawTextClipped(value, vec2(x + 4, y + 8), vec2(x + w - 4, y + h - 20), COL.text, ALIGN_C, true)
  ui.popFont()
  ui.pushFont(ui.Font.Small)
  ui.drawTextClipped(caption, vec2(x + 4, y + h - 21), vec2(x + w - 4, y + h - 5), t.fg, ALIGN_C, true)
  ui.popFont()
end

-- ── status helpers
local function statusText(s)
  if globalMute or mutedCars[s.idx] then return 'muted' end
  if s.status == 'failed' then return s.dead and 'failed (gave up)' or 'failed, retrying' end
  if s.status == 'loading' then return 'loading...' end
  if s.player then return 'playing' end
  return 'out of range' -- no player: too far away, the clock keeps running
end

local function statusTone(s)
  if globalMute or mutedCars[s.idx] then return T_OFF end
  if s.status == 'failed' then return T_BAD end
  if s.status == 'loading' then return T_WARN end
  if s.player then return T_OK end
  return T_OFF
end

local function pillState()
  if globalMute then return 'MUTED', T_BAD end
  local own = streams[0]
  if RES.busy and not own then return 'SEARCHING', T_INFO end
  if own then
    if own.status == 'failed' then return 'FAILED', T_BAD end
    if own.status == 'loading' then return 'LOADING', T_WARN end
    return 'PLAYING', T_OK
  end
  if next(streams) ~= nil then return 'LISTENING', T_INFO end
  if resumeUrl then return 'PAUSED', T_WARN end
  return 'IDLE', T_OFF
end

-- nice track name from a link: last path part, url-decoded, no extension, shortened
local function trackName(url)
  if url:find('/v1/tracks/%w+/stream') then return 'Audius track' end
  local name = url:gsub('[%?#].*$', ''):match('([^/]+)$') or url
  name = name:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end):gsub('%.%w+$', ''):gsub('[_+]', ' ')
  if name == '' then name = 'Unknown track' end
  return name
end

local function screenSize()
  local ok, w, h = pcall(function() local s = ac.getUI().windowSize return s.x, s.y end)
  if ok and tonumber(w) and tonumber(h) and w > 0 and h > 0 then return w, h end
  ok, w, h = pcall(function() local s = ac.getSim() return s.windowWidth, s.windowHeight end)
  if ok and tonumber(w) and tonumber(h) and w > 0 and h > 0 then return w, h end
  return 1920, 1080
end

local function clampPanel(pos)
  local sw, sh = screenSize()
  return vec2(math.max(0, math.min(sw - 120, pos.x)), math.max(0, math.min(sh - 60, pos.y)))
end

local panelPos = clampPanel(vec2(store and tonumber(store.panelX) or 60, store and tonumber(store.panelY) or 140))

-- v0.5: panel size. Always between MIN and MAX, and never bigger than the screen space below / right of the panel.
local function clampSize(w, h)
  local sw, sh = screenSize()
  local maxW = math.max(MIN_W, math.min(MAX_W, sw - panelPos.x))
  local maxH = math.max(MIN_H, math.min(MAX_H, sh - panelPos.y))
  return math.max(MIN_W, math.min(maxW, math.floor(w))), math.max(MIN_H, math.min(maxH, math.floor(h)))
end
local panelW, panelH = clampSize(store and tonumber(store.panelW) or DEF_W, store and tonumber(store.panelH) or DEF_H)
local sizeDirty = false

-- ── server logo (Iran Midnight Club), vectorised from the PNG into convex pieces.
-- Each row: { colour (0 = logo blue, 1 = white), x1, y1, x2, y2, ... } with coordinates in 0..1 of the logo HEIGHT.
-- The logo is 0..LOGO_ASPECT wide. Drawn with ui.pathLineTo + ui.pathFillConvex, so it is sharp at any size.
local LOGO_ASPECT = 0.589
local LOGO = {
  { 0, 0.000, 0.644, 0.150, 0.495, 0.152, 0.851, 0.009, 0.996, 0.000, 0.997 },
  { 0, 0.582, 0.000, 0.589, 0.001, 0.589, 0.385, 0.444, 0.531, 0.439, 0.528, 0.435, 0.315 },
  { 0, 0.582, 0.000, 0.435, 0.315, 0.204, 0.544, 0.195, 0.543, 0.195, 0.397 },
  { 0, 0.582, 0.000, 0.195, 0.397, 0.187, 0.394, 0.427, 0.152 },
  { 0, 0.187, 0.394, 0.008, 0.574, 0.000, 0.574, 0.003, 0.414, 0.416, 0.000, 0.424, 0.003, 0.427, 0.152 },
  { 1, 0.356, 0.681, 0.589, 0.452, 0.588, 0.615, 0.196, 1.000 },
  { 1, 0.356, 0.681, 0.196, 1.000, 0.196, 0.613, 0.348, 0.675 },
  { 1, 0.196, 0.613, 0.397, 0.414, 0.399, 0.572, 0.349, 0.627 },
  { 1, 0.196, 0.613, 0.349, 0.627, 0.348, 0.675 },
}
local LOGO_BLUE, LOGO_WHITE = rgbm(0.0, 0.318, 0.996, 1), rgbm(1, 1, 1, 1) -- the logo keeps its own colours in every theme
local function drawLogo(x, y, h)
  for i = 1, #LOGO do
    local poly = LOGO[i]
    for k = 2, #poly, 2 do ui.pathLineTo(vec2(x + poly[k] * h, y + poly[k + 1] * h)) end
    ui.pathFillConvex(poly[1] == 1 and LOGO_WHITE or LOGO_BLUE)
  end
end

-- ── header: icon, title, status pill, close button. Also the drag handle for the window.
-- Same geometry as v0.4 (64 px high, icon 40 px, title at the same spot); only colours come from the theme.
local function drawHeader(W)
  local x1, y1, x2, y2 = PAD, PAD, W - PAD, PAD + HEAD_H
  ui.drawRectFilled(vec2(x1, y1), vec2(x2, y2), COL.header, 10)
  ui.drawRect(vec2(x1, y1), vec2(x2, y2), COL.edge, 10, ui.CornerFlags.All, 1)

  ui.setCursor(vec2(x1, y1))
  ui.invisibleButton('##cm_drag', vec2(x2 - x1 - 44, HEAD_H))
  dragActive = ui.itemActive() and not EMBEDDED -- the movement itself is applied before the window opens
  if not dragActive and panelDirty then
    panelDirty = false
    if store then pcall(function() store.panelX, store.panelY = math.floor(panelPos.x), math.floor(panelPos.y) end) end
  end

  -- logo (40 px high, same spot the old icon had) + title
  local ix, iy = x1 + 12, y1 + 12
  local tx = x1 + 14
  if LAY.icon then
    drawLogo(ix, iy, 40)
    tx = ix + 40 * LOGO_ASPECT + 14
  end

  local label, t = pillState()
  local pw = LAY.pill and pillWidth(label) or 0
  local rEdge = LAY.pill and (x2 - pw - 50) or (x2 - 44)
  ui.pushFont(ui.Font.Title)
  ui.drawTextClipped(PANEL_TITLE, vec2(tx, iy - 2), vec2(rEdge, iy + 24), COL.text, ALIGN_L, true)
  ui.popFont()
  if LAY.sub then
    ui.pushFont(ui.Font.Small)
    ui.drawTextClipped(PANEL_SUBTITLE, vec2(tx, iy + 24), vec2(rEdge, iy + 40), COL.dim, ALIGN_L, true)
    ui.popFont()
  end
  if LAY.pill then drawPill(x2 - 44 - pw, y1 + 22, label, t, pw) end

  -- close (x)
  local cx, cy = x2 - 34, y1 + 18
  ui.setCursor(vec2(cx, cy))
  if ui.invisibleButton('##cm_close', vec2(26, 28)) then panelOpen = false end
  local hov = ui.itemHovered()
  hand()
  if hov then ui.drawRectFilled(vec2(cx, cy), vec2(cx + 26, cy + 28), COL.btnHover, 6) end
  local c = vec2(cx + 13, cy + 14)
  ui.drawLine(vec2(c.x - 5, c.y - 5), vec2(c.x + 5, c.y + 5), hov and COL.text or COL.dim, 1.6)
  ui.drawLine(vec2(c.x - 5, c.y + 5), vec2(c.x + 5, c.y - 5), hov and COL.text or COL.dim, 1.6)
end

-- ── tab bar
local TABS = { { 'music', 'Music' }, { 'mute', 'Mute' }, { 'settings', 'Settings' } }

local function drawTabs(W, count, y)
  local x = PAD
  local padX = LAY.narrow and 16 or 24
  for i = 1, #TABS do
    local key, name = TABS[i][1], TABS[i][2]
    if key == 'mute' and count > 0 then name = name .. '  ' .. count end
    local w = textW(name) + padX
    ui.setCursor(vec2(x, y))
    if ui.invisibleButton('##tab_' .. key, vec2(w, 26)) then uiTab = key end
    local hov = ui.itemHovered()
    hand()
    local on = uiTab == key
    if on or hov then ui.drawRectFilled(vec2(x, y), vec2(x + w, y + 26), on and COL.tabOn or COL.tabHover, 6, ui.CornerFlags.Top) end
    ui.drawTextClipped(name, vec2(x, y), vec2(x + w, y + 26), (on or hov) and COL.text or COL.dim, ALIGN_C, false)
    x = x + w + 4
  end
  ui.drawRectFilled(vec2(0, y + 26), vec2(W, y + 27), COL.line)
end

-- ── Music tab
local function drawMusicTab(own, count)
  if LAY.hints then
    textRow('Type a song name or paste a link. Everyone near your car hears it.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  if LAY.tiles then
    local label, t = pillState()
    cardBegin('live', 'LIVE', label, t)
    local y, w3 = ui.getCursorY(), (IW - 16) / 3
    local nearby = 0
    for idx in pairs(streams) do if idx ~= 0 then nearby = nearby + 1 end end
    tile(IX, y, w3, 62, string.format('%d%%', math.floor(masterVolume * 100 + 0.5)), 'VOLUME', T_ACC, masterVolume)
    tile(IX + w3 + 8, y, w3, 62, hearDist .. ' m', 'RANGE', T_INFO, (hearDist - CFG.minHear) / (CFG.maxHear - CFG.minHear))
    tile(IX + (w3 + 8) * 2, y, w3, 62, tostring(nearby), nearby == 1 and 'CAR PLAYING' or 'CARS PLAYING', T_WARN, math.min(1, nearby / 5))
    ui.setCursorX(IX)
    ui.dummy(vec2(IW, 62))
    cardEnd()
  end

  if own then
    cardBegin('now', 'NOW PLAYING', 'YOU', T_ACC)
    own.name = own.name or trackName(own.url)
    textRow(own.name, COL.text, nil, 20)
    local pos = streamPosition(own)
    if own.dur and own.seekable then
      textRow2(statusText(own), fmtTime(own.dur), statusTone(own).fg, COL.dim, ui.Font.Small, 16)
      gap(2)
      local dur = own.dur
      local _, _, rel = slider('##cm_seek', math.min(pos, dur), 0, dur,
        function(v) return fmtTime(v) .. '  /  ' .. fmtTime(dur) end, IX, IW, T_ACC)
      if rel then seekOwn(rel) end
    else
      textRow2(statusText(own), own.loaded and ('live  ' .. fmtTime(pos)) or '', statusTone(own).fg, COL.dim, ui.Font.Small, 16)
    end
    cardEnd()
  elseif resumeUrl then
    cardBegin('now', 'NOW PLAYING', 'PAUSED', T_WARN)
    textRow(resumeName or trackName(resumeUrl), COL.text, nil, 20)
    textRow('Stopped at ' .. fmtTime(resumePos) .. ' - press Play to resume', T_WARN.fg, ui.Font.Small, 16)
    cardEnd()
  end

  -- ── link box (v0.5: taller, rounder, clear button, accent ring while typing, live link check)
  cardBegin('link', 'LINK')
  local p = ui.getCursor()
  local clearW = 40                    -- width of the clear button on the right
  local inW = IW - clearW - 6          -- width of the text box
  ui.pushStyleColor(ui.StyleColor.FrameBg, COL.inner)
  ui.pushStyleColor(ui.StyleColor.FrameBgHovered, COL.innerHi)
  ui.pushStyleColor(ui.StyleColor.FrameBgActive, COL.innerHi)
  ui.pushStyleColor(ui.StyleColor.Border, COL.edge)
  ui.pushStyleVar(ui.StyleVar.FrameRounding, 10)
  ui.pushStyleVar(ui.StyleVar.FrameBorderSize, 1)
  ui.pushStyleVar(ui.StyleVar.FramePadding, vec2(14, 11))
  ui.setNextItemWidth(inW)
  local txt, _, enter = ui.inputText('##cm_url', uiText)
  local typing = ui.itemActive()
  local ih = 40 -- real box height from ui.itemRect(), else a good guess
  local okS, r1, r2 = pcall(ui.itemRect)
  if okS and r1 and r2 and tonumber(r1.y) and tonumber(r2.y) and r2.y - r1.y > 20 then ih = r2.y - r1.y end
  ui.popStyleVar(3)
  ui.popStyleColor(4)
  if type(txt) == 'string' then uiText = txt end
  if typing then
    ui.drawRect(vec2(IX, p.y), vec2(IX + inW, p.y + ih), ACC, 10, ui.CornerFlags.All, 1.5)
  end
  if uiText == '' and not typing then
    ui.drawTextClipped('Song name or link  (Ctrl+V)', vec2(IX + 15, p.y), vec2(IX + inW - 12, p.y + ih), COL.dim, ALIGN_L, true)
  end

  -- clear (x) button, same height as the box
  local has = uiText ~= ''
  ui.setCursor(vec2(IX + IW - clearW, p.y))
  local clr = ui.invisibleButton('##cm_clear', vec2(clearW, ih))
  local chov = ui.itemHovered() and has
  if chov then ui.setMouseCursor(ui.MouseCursor.Hand) end
  local q1, q2 = vec2(IX + IW - clearW, p.y), vec2(IX + IW, p.y + ih)
  ui.drawRectFilled(q1, q2, chov and COL.btnHover or COL.btn, 10)
  ui.drawRect(q1, q2, chov and COL.edgeHi or COL.edge, 10, ui.CornerFlags.All, 1)
  local cc, cs = vec2((q1.x + q2.x) / 2, (q1.y + q2.y) / 2), 5
  local xc = has and (chov and COL.text or COL.dim) or COL.faint
  ui.drawLine(vec2(cc.x - cs, cc.y - cs), vec2(cc.x + cs, cc.y + cs), xc, 1.6)
  ui.drawLine(vec2(cc.x - cs, cc.y + cs), vec2(cc.x + cs, cc.y - cs), xc, 1.6)
  if clr and has then uiText = '' end

  gap(6)
  local bw = (IW - 8) / 2
  local play = button('##cm_play', resumeUrl and not own and 'Resume' or 'Play', IX, bw, 36, 'accent')
  ui.sameLine(0, 0)
  local stop = button('##cm_stop', 'Stop', IX + bw + 8, bw, 36)
  if play or enter == true then playInput(uiText) end
  if stop then pauseOwn() end
  gap(2)
  -- live check of what is in the box (only once you stopped typing); otherwise the grey hint
  local trimmed = (uiText or ''):match('^%s*(.-)%s*$')
  local isLink = trimmed:lower():find('^https?://') ~= nil
  local prob = (isLink and not typing) and urlProblem(trimmed) or nil
  if RES.busy then
    textRow(RES.label, T_INFO.fg, ui.Font.Small, 16)
  elseif prob then
    textRow(prob, T_BAD.fg, ui.Font.Small, 16)
  elseif LAY.hints then
    textRow('Song name = online search. Links: mp3, Dropbox, Drive, web pages.', COL.dim, ui.Font.Small, 16)
  end
  cardEnd()

  cardBegin('vol', 'VOLUME', globalMute and 'ALL MUTED' or nil, T_BAD)
  local v, _, vrel = slider('##cm_vol', masterVolume * 100, 0, 100, function(x) return string.format('%d%%', math.floor(x + 0.5)) end, IX, IW, T_ACC)
  if math.abs(v - masterVolume * 100) > 0.01 then setMasterVolume(v, false) end
  if vrel then setMasterVolume(vrel) end -- saved once, when the mouse is released
  if LAY.hints then
    textRow('Your volume for all car music. Only you hear the change.', COL.dim, ui.Font.Small, 16)
  end
  cardEnd()
end

-- ── Mute tab
local function drawMuteTab(count)
  if LAY.hints then
    textRow('Mute or turn down other cars\' music. Only changes what you hear.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  cardBegin('master', 'MASTER', globalMute and 'MUTED' or 'ON', globalMute and T_BAD or T_OK)
  if toggle('##cm_muteall', 'Mute all car music', globalMute, IX, IW) then globalMute = not globalMute end
  cardEnd()

  cardBegin('cars', 'CARS PLAYING', count == 1 and '1 car' or (count .. ' cars'), count > 0 and T_ACC or T_OFF)
  if count == 0 then
    textRow('Nobody is playing music right now.', COL.dim, nil, 20)
  else
    local ids = {}
    for idx in pairs(streams) do ids[#ids + 1] = idx end
    table.sort(ids)
    local listener = listenerPosition()
    for i = 1, #ids do
      local idx = ids[i]
      local s, c = streams[idx], ac.getCar(idx)
      local p = vec2(IX, ui.getCursorY())
      local p2 = vec2(IX + IW, p.y + 86)
      ui.drawRectFilled(p, p2, COL.inner, 8)
      ui.drawRect(p, p2, COL.edge, 8, ui.CornerFlags.All, 1)

      local st, stt = statusText(s), statusTone(s)
      local pw = pillWidth(st)
      drawPill(p2.x - 10 - pw, p.y + 8, st, stt, pw)
      ui.drawTextClipped(string.format('%s%s', driverName(idx), idx == 0 and '  (you)' or ''), vec2(p.x + 10, p.y + 7),
        vec2(p2.x - pw - 18, p.y + 29), COL.text, ALIGN_L, true)
      s.name = s.name or trackName(s.url)
      ui.pushFont(ui.Font.Small)
      local dist = c and string.format('ID %d  -  %d m', idx, math.floor(c.position:distance(listener))) or ('ID ' .. idx)
      local dw = ui.measureText(dist).x + 4
      if not LAY.narrow then ui.drawTextClipped(s.name, vec2(p.x + 10, p.y + 30), vec2(p2.x - dw - 16, p.y + 48), COL.dim, ALIGN_L, true) end
      ui.drawTextClipped(dist, vec2(p2.x - dw - 10, p.y + 30), vec2(p2.x - 10, p.y + 48), COL.dim, ALIGN_R, false)
      ui.popFont()

      ui.setCursor(vec2(p.x + 10, p.y + 54))
      local muted = mutedCars[idx] and true or false
      if toggle('##mute' .. idx, 'Mute', muted, p.x + 10, 84) then mutedCars[idx] = (not muted) or nil end
      ui.sameLine(0, 0)
      local g = slider('##gain' .. idx, (carGain[idx] or 1) * 100, 0, 100,
        function(x) return string.format('%d%%', math.floor(x + 0.5)) end, p.x + 102, IW - 112, T_ACC)
      if math.abs(g - (carGain[idx] or 1) * 100) > 0.01 then carGain[idx] = g / 100 end

      ui.setCursor(vec2(IX, p2.y + 6))
      ui.dummy(vec2(IW, 0))
    end
  end
  cardEnd()
end

-- ── Settings tab
local function drawSettingsTab()
  if LAY.hints then
    textRow('These settings are saved on your PC and only affect you.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  cardBegin('range', 'HEARING DISTANCE', hearDist .. ' m', T_INFO)
  if LAY.hints then
    textRow('How far away other cars\' music still reaches you.', COL.dim, ui.Font.Small, 16)
    textRow('It fades out smoothly and is silent at this distance.', COL.dim, ui.Font.Small, 16)
    gap(2)
  end
  local v, _, rrel = slider('##cm_range', hearDist, CFG.minHear, CFG.maxHear, function(x) return math.floor(x + 0.5) .. ' m' end, IX, IW, T_INFO)
  if math.floor(v + 0.5) ~= hearDist then setHearDist(v, false) end
  if rrel then setHearDist(rrel) end -- saved once, when the mouse is released
  gap(2)
  if button('##cm_range_reset', 'Reset (' .. CFG.hearDistance .. ' m)', IX, 130, 26) then setHearDist(CFG.hearDistance) end
  cardEnd()

  cardBegin('notif', 'NOTIFICATIONS')
  if toggle('##cm_notify', 'Tell me when a nearby car starts music', notifyNearby, IX, IW) then
    notifyNearby = not notifyNearby
    if store then pcall(function() store.notify = notifyNearby and 1 or 0 end) end
  end
  cardEnd()

  -- 5 themes. Wide panel: dot + name. Narrow panel: dots only (the name is in the badge).
  cardBegin('theme', 'THEME', THEMES[themeIdx].name, T_ACC)
  local n = #THEMES
  local gx = 6
  local sw = (IW - (n - 1) * gx) / n
  local labels = sw >= 54
  local sh = labels and 50 or 32
  local y = ui.getCursorY()
  for i = 1, n do
    local x = IX + (i - 1) * (sw + gx)
    ui.setCursor(vec2(x, y))
    if ui.invisibleButton('##theme' .. i, vec2(sw, sh)) and themeIdx ~= i then
      applyTheme(i)
      if store then pcall(function() store.themeMC = i end) end
    end
    local hov, on = ui.itemHovered(), themeIdx == i
    hand()
    local c = THEMES[i].c
    local p1, p2 = vec2(x, y), vec2(x + sw, y + sh)
    ui.drawRectFilled(p1, p2, on and COL.innerHi or COL.inner, 8)
    ui.drawRect(p1, p2, on and ACC or (hov and COL.edgeHi or COL.edge), 8, ui.CornerFlags.All, on and 2 or 1)
    local dc = vec2(x + sw / 2, labels and (y + 18) or (y + sh / 2))
    ui.drawCircleFilled(dc, 8, rgbm(c[1], c[2], c[3], 1), 18)
    if i == 1 then ui.drawCircleFilled(dc, 3.5, COL.white, 12) end -- blue + white = Midnight Club
    if labels then
      ui.pushFont(ui.Font.Small)
      ui.drawTextClipped(THEMES[i].short, vec2(x + 2, y + 30), vec2(x + sw - 2, y + sh - 3), on and COL.text or COL.dim, ALIGN_C, true)
      ui.popFont()
    end
  end
  ui.setCursor(vec2(IX, y + sh + 6))
  cardEnd()

  if LAY.cmds then
    cardBegin('cmds', 'CHAT COMMANDS', '/ or !', T_OFF)
    local rows = {
      { '/menu', 'open / close (Ctrl+Shift+M)' }, { '/play <song or link>', 'search a song / play a link' },
      { '/stop', 'pause (Play resumes)' }, { '/mute [ID or name]', 'mute all, or one car' },
      { '/vol 0-100', 'your music volume' }, { '/range 20-300', 'your hearing distance' },
      { '/playing', 'list cars playing music' },
    }
    for i = 1, #rows do textRow2(rows[i][1], rows[i][2], T_ACC.fg, COL.dim, ui.Font.Small, 17) end
    cardEnd()
  end
end

-- ── whole panel
local function drawPanel()
  local W, H = panelW, panelH
  CW = W - PAD * 2
  computeLayout(W, H)

  ui.drawRectFilled(vec2(0, 0), vec2(W, H), COL.bg, 12)
  ui.drawRect(vec2(0, 0), vec2(W, H), COL.edge, 12, ui.CornerFlags.All, 1)

  local own, count = streams[0], 0
  for _ in pairs(streams) do count = count + 1 end

  drawHeader(W)
  local tabY = PAD + HEAD_H + 10
  drawTabs(W, count, tabY)

  local msg = now - uiMsgT < 8
  local top = tabY + 36
  local bodyH = math.max(40, H - top - (msg and 44 or 24)) -- bottom strip stays free for the resize grip
  ui.setCursor(vec2(PAD, top))
  ui.childWindow('##cm_body', vec2(CW + 8, bodyH), false, bit.bor(ui.WindowFlags.NoBackground, ui.WindowFlags.ThinScrollbar), function()
    IX, IW = 0, CW
    if uiTab == 'mute' then drawMuteTab(count)
    elseif uiTab == 'settings' then drawSettingsTab()
    else drawMusicTab(own, count) end
  end)

  if msg then
    local p1, p2 = vec2(PAD, H - 38), vec2(W - 34, H - 10) -- stops before the resize grip
    ui.drawRectFilled(p1, p2, T_ACC.soft, 8)
    ui.drawRect(p1, p2, T_ACC.edge, 8, ui.CornerFlags.All, 1)
    ui.pushFont(ui.Font.Small)
    ui.drawTextClipped(uiMsg, vec2(p1.x + 10, p1.y), vec2(p2.x - 10, p2.y), COL.text, ALIGN_L, true)
    ui.popFont()
  end

  if not EMBEDDED then
    -- resize grip (bottom-right corner): drag to change the panel size, limited to MIN_W x MIN_H .. MAX_W x MAX_H
    ui.setCursor(vec2(W - 28, H - 28))
    ui.invisibleButton('##cm_resize', vec2(24, 24))
    local gAct, gHov = ui.itemActive(), ui.itemHovered()
    if gAct or gHov then ui.setMouseCursor(ui.MouseCursor.ResizeNWSE or ui.MouseCursor.Hand) end
    resizeActive = gAct
    if not gAct and sizeDirty then
      sizeDirty = false
      if store then pcall(function() store.panelW, store.panelH = panelW, panelH end) end
    end
    local gc = (gAct or gHov) and ACC or COL.dim
    for i = 1, 3 do
      local o = 3 + i * 5
      ui.drawLine(vec2(W - 7, H - 7 - o), vec2(W - 7 - o, H - 7), gc, 1.5)
    end
  end
end

-- never let a UI error break the script, log it once instead
local function safeDraw()
  local ok, err = pcall(drawPanel)
  if not ok and not uiErrLogged then
    uiErrLogged = true
    ac.log('[CarMusic] panel error: ' .. tostring(err))
  end
end

-- floating window, toggled with /menu (WindowBg cleared: the panel draws its own rounded background)
-- v0.5: drag / resize used to be applied inside the window, so the window always showed last frame's
-- position. Now the mouse movement is applied right before the window is placed, in the same frame.
local function applyPanelMotion()
  if not (dragActive or resizeActive) then return end
  local d = ui.mouseDelta()
  if d.x == 0 and d.y == 0 then return end
  if dragActive then
    panelPos, panelDirty = clampPanel(panelPos + d), true
  else
    local nw, nh = clampSize(panelW + d.x, panelH + d.y)
    panelW, panelH, sizeDirty = nw, nh, true
  end
end

-- v0.5: second way to open / close the menu that does not depend on the chat hook: Ctrl+Shift+M.
-- (ui.shortcut ignores key presses while you type in a text box such as the chat.)
local menuKey
pcall(function() menuKey = ui.shortcut({ key = ui.KeyIndex.M, ctrl = true, shift = true }) end)

function script.drawUI()
  if menuKey then
    local okK, hit = pcall(function() return menuKey() end)
    if okK and hit then panelOpen = not panelOpen end
  end
  if not panelOpen then dragActive, resizeActive = false, false return end
  applyPanelMotion()
  ui.pushStyleColor(ui.StyleColor.WindowBg, COL.clear)
  ui.pushStyleColor(ui.StyleColor.Border, COL.clear)
  local ok, err = pcall(ui.toolWindow, 'CarMusicPanel', panelPos, vec2(panelW, panelH), true, true, safeDraw)
  ui.popStyleColor(2)
  if not ok and not uiErrLogged then
    uiErrLogged = true
    ac.log('[CarMusic] window error: ' .. tostring(err))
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
    if arg == '' then notify('Usage: /play <song name or link>') return end
    playInput(arg)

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

-- v0.5: is this chat line from US? Normally our own car is index 0. As a safety net (in case a CSP build reports
-- our own line with another index) the same driver name as car 0 counts as us too.
local function isOwnChat(senderCarIndex)
  if senderCarIndex == 0 then return true end
  local ok, same = pcall(function()
    local me = ac.getDriverName(0)
    return type(senderCarIndex) == 'number' and senderCarIndex > 0 and me ~= nil and me ~= ''
      and ac.getDriverName(senderCarIndex) == me
  end)
  return ok and same == true
end

local chatSeen, chatDiag = 0, 0
local okChat, errChat = pcall(function() ac.onChatMessage(function(message, senderCarIndex)
  if type(message) ~= 'string' then return false end
  log('chat', senderCarIndex, message)
  local own = isOwnChat(senderCarIndex)
  local text = message
  local cmd = text:match('^%s*[/!](%a+)')
  if not cmd and own then -- in case our own line comes with the name in front ("Name: /menu")
    local rest = text:match('^[^/!:]-:%s*([/!]%a+.*)$')
    if rest then text, cmd = rest, rest:match('^%s*[/!](%a+)') end
  end
  local isCmd = cmd ~= nil and COMMANDS[cmd:lower()] == true
  -- diagnosis (always on, but only the first few lines): shows in the CSP log what the chat hook really receives
  chatSeen = chatSeen + 1
  if chatSeen <= 3 and not isCmd then ac.log(string.format('[CarMusic] chat hook is alive: message #%d from index %s (not a music command)', chatSeen, tostring(senderCarIndex))) end
  if isCmd and chatDiag < 8 then
    chatDiag = chatDiag + 1
    ac.log(string.format('[CarMusic] chat hook saw a command: from index %s, own=%s, text=%s', tostring(senderCarIndex), tostring(own), message))
  end
  if not isCmd then return false end
  if own then handleCommand(text) end -- only act on OUR OWN typed commands
  return true -- hide the command text from the chat window
end) end)
if not okChat then ac.log('[CarMusic] could not hook the chat (chat commands are off): ' .. tostring(errChat)) end
ac.log(string.format('[CarMusic] v0.6 loaded | network event: %s | chat commands: %s | menu hotkey: Ctrl+Shift+M',
  okEv and 'ok' or 'FAILED', okChat and 'ok' or 'FAILED'))

-- ───────────────────────────── main loop ─────────────────────────────
function script.update(dt)
  now = now + dt
  if RES.busy and now > RES.deadline then -- v0.6: the web request never answered
    RES.token, RES.busy = RES.token + 1, false
    notify('That took too long. Try again, or paste a direct link.')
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

  -- v0.2: make sure closed streams really get freed (v0.5: max once per 10 s, a full collect can cost a few ms)
  if needGC and now - lastGC > 10 then
    needGC, lastGC = false, now
    pcall(collectgarbage)
  end
end
