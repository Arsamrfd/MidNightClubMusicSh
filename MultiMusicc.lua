--[[
CarMusic v0.21 — CSP *online script* for Assetto Corsa (server-delivered)

v0.21: Search, passenger management, starter-only seeking, driver playback and local bass control.

v0.20: Named local playlists (300 tracks each), cabin timeline, asynchronous media startup and remote player reuse.

v0.19:
  - Saved song list: 80 songs, stored more safely. Cabin Music tab has no voice button (see the Mic tab).

v0.18:
  - 13 m reference distance for car audio. Solo retains full-range monitoring.
  - Keep playback running during positioning retries. Use directional balance
    and distance while the native FMOD transform is unavailable.

v0.16 (spatial playback):
  - Track each car independently, mute invalid positions, show actual playback mode.
  - Prefer audible cars over preloads. Track occlusion where supported, mild Doppler.

v0.15 (SONGS tab = playlist):
  - New tab "Songs": add a song by pasting its link, up to HUD.max (80). ONLY THE LINK is saved (on your PC); the title is
    read from the link. It is the same list the heart button on the Music tab fills.
  - Click a song to play it. Hover a song and two icons appear: edit (change the link) and delete.
  - Next / Previous (HUD buttons) use this list.
  - When a song ends (and repeat is OFF) the next song of the list starts, after the last one the list starts again.
    Also when the song you played from the Music tab is not in the list: then the first song of the list is next.
    With repeat ON the same song loops, as before. Nothing is saved yet = the song just ends, as before.
  - A link that plays nothing for 30 s (CFG.loadTimeout) is dead: it is marked "failed" in the list and the next song starts.
    Songs marked failed are skipped by the automatic "next" for 5 minutes. If every song is dead it stops (no endless loop).

v0.14 (bug fixes + usability, from a code audit):
  - LONG LINKS: the network message only holds 155 characters, so links with Persian / Arabic file names (6 characters per
    letter when encoded) were rejected. Now a link that does not fit is sent in a compact form (letters as plain UTF-8,
    "https://" left out) and expanded again on the other side. Links up to CFG.maxUrlLong (400) are accepted.
    If it still does not fit you get a clear message. Short links are sent exactly as before.
  - The round HUD button PLAYS the link you pasted when it is a different valid link (it used to pause the current song).
  - The last 0.4 s of every song were cut when repeat is off (now 0.15 s, only repeat uses the early 0.4 s).
  - A song whose owner stopped but whose "stop" message got lost (or who crashed) no longer plays on forever:
    a car silent for CFG.staleAfter (45 s, the heartbeat is every 12 s) is dropped.
  - A mute belonged to the car SLOT: when that player left, the next driver in the slot was muted too. Mutes now end when the
    player leaves or a different driver sits in the slot.
  - /solo accepts names too, says so when the car is not playing (it used to end the solo silently), and muting the player you
    solo ends the solo.
  - The HUD said "Loading..." while your song played fine but your camera was far from your car; the Mute tab could show a
    stale "loading..." after a slot was lost.
  - Hiding the panel with the x now tells you how to get it back (/menu or Ctrl+Shift+M).

v0.13 (performance hardening, all on the listener's side, nothing changes on the network):
  - A song that is slow to start (CFG.slotGrace, 8 s) or has failed no longer blocks a "slot": the next closest working
    song takes it. The slow one keeps trying in the background. A link that failed before only gets a slot when one is free.
  - A car that changes song again within CFG.songCooldown (3 s) is not followed every time: only the LATEST song is opened,
    when the cooldown is over (it is started at the right position). Before, every change opened a new stream.
  - New streams are opened at most one per CFG.createGap (0.5 s) (your own song is never delayed).
  - A car that becomes closer only takes a slot from a song that is already playing after being closer for
    CFG.slotDwell (3 s). Your own car and the car you sit in take it at once.
  - Freeing closed streams (garbage collection) is done in small steps over a few frames, not one big collect.

v0.12 (volumes + solo):
  - Default volume is 65 % for everyone: the MASTER volume slider AND the per-player volume slider (Mute tab).
    Anything a player changes is saved and stays: the master volume on this PC, the per-player volumes by driver
    name (so a friend keeps your 40 % next session). Players who had never touched the master volume (old default 80)
    are moved to 65. Change the defaults with CFG.defVolume / CFG.defCarGain.
    Note: the two multiply, 65 % x 65 % is about 42 % of full level.
  - SOLO tick on every player's name (Mute tab, or /solo <id>): you hear ONLY that player, from anywhere on the map
    (3D, full level, distance and the 3 songs limit do not apply to it). Untick to hear everyone again.
    It ends by itself when that player stops their music. Only changes what you hear.

v0.11 (crowded places, e.g. a pit full of music):
  - Only the CLOSEST songs are heard at once. Default 2, every player can set 1..5 in Settings > CROWDED PLACES
    (or /songs 1-5); the server owner changes the default with CFG.defMaxSongs.
  - Priority: the car your camera is in, then your own car, then the closest cars. A song that already has a slot keeps it
    unless another car is clearly closer (CFG.slotKeep), so two neighbouring cars do not swap all the time.
  - The song in 2nd place plays quieter (CFG.rankDuck). Songs fade in / out when slots change (no sudden cuts).
  - Songs over the limit are not streamed at all (saves bandwidth), they show as "over limit" in the Mute tab.
  - Purely local: the network message is unchanged.

v0.10 (UI + repeat): the Music tab is now a PLAYER.
  - The LIVE tiles (volume / range / cars playing), the NOW PLAYING card and the Play / Stop buttons are gone.
    In their place is a player HUD: song title, small line under it (host / status), heart, previous, play / pause,
    next, repeat, a seek bar you can DRAG (the song jumps when you let go) and the time on both ends.
  - Under the HUD there is only the link box: paste a link, press Enter or the play button.
  - REPEAT (button on the right of the HUD, saved): when the song ends it starts again instead of stopping.
    Listeners loop with you (the owner sends a "jump to 0" message, the network message itself is unchanged).
  - HEART saves the current song to your own list (max HUD.max songs, kept on your PC).
    NEXT plays the next saved song, PREVIOUS restarts the song (or goes to the previous saved song
    when you are in the first 3 seconds).
  - When a song ends with repeat off, the HUD keeps showing it, paused at 0:00, so one press on play plays it again.

v0.9.2: the default music volume for new players is 80 % (players who already saved a volume keep theirs).

v0.9.1: bug fixes (other players' chat is no longer hidden, less work per frame).

v0.9 (UI): MINIMIZE. The "x" in the panel header is now a "–" that shrinks the panel into a small floating
  MUSIC button (drag it anywhere, click it to open the panel again). The button has a tiny x that hides it
  completely. Players see the button right after joining, so nobody has to type /menu every time.
  /menu or Ctrl+Shift+M: opens the panel / minimizes it again (and brings the button back if it was hidden).
  The state (open / minimized / hidden) and the button position are remembered.

v0.8 / v0.7 (sound only, the network message is still unchanged):
  - 3D position is always on (no switch). The rings + song name above cars are GONE.
  - OUTSIDE VOLUME is AUTO by default: it is your music volume minus a little, so it always depends on it:
        volume 100 %       -> outside 70 %
        volume 80 %        -> outside 60 %   (between 80 and 100 it slides smoothly: 90 % -> 65 %)
        volume 50 .. 80 %  -> outside = volume - 20
        volume under 50 %  -> outside = volume - 10
    (the outside level is never lower than half of your volume, so quiet settings do not vanish outside)
    The slider shows that outside volume. Touch it and auto turns off (switch "Auto" back on any time).
  - MUSIC COMES THROUGH THE CAR: sitting in the cockpit, the song is placed at your dashboard (a bit ahead
    and below your eyes) with a tight 3D radius, so it has a real direction: it turns with you when you
    look left / right and sounds like the car's speakers, not like a flat song laid over the game.

v0.6 (sound + in-world effects. The network message is unchanged, so v0.5 and v0.6 players hear each other):
  - COCKPIT / OUTSIDE MIX: music is at full level when your camera is inside the car that plays it
    (cockpit or dash camera) and quieter when you are outside (chase / bonnet / bumper / free camera).
    Other cars' music is also muffled by YOUR cabin while you sit in your cockpit.
    Levels change smoothly when you switch camera (no pops). Both levels are in Settings > 3D SOUND.
  - 3D POSITION: every song is played from the position of its car through the game's 3D audio
    (FMOD): you hear it left / right / behind you, it follows the car as it drives past and it reacts to
    tunnel reverb. If positioning fails the stream keeps playing during retries.
  - Settings > 3D SOUND: cockpit / outside mix with its levels.

v0.5 (UI only, the music / network code is unchanged):
  - header: Iran Midnight Club logo + "IranMidNightClub" title (PANEL_TITLE / PANEL_SUBTITLE near the top of the UI code)
  - default theme "Midnight Club" (blue + white like the server logo) + 4 other themes
  - bigger link box with a clear button and live link check
  - smoother: window drag / resize follows the mouse in the same frame, no disk writes while a slider
    is being dragged, fewer allocations per frame, less frequent garbage collection
  - safer start-up: network event + chat hook are created inside pcall (a failure is logged, not fatal)
  - the panel is resizable (drag the corner grip, bottom-right). Content always fits the panel
    and when it gets small, less important parts (tiles, hint texts, command list...) hide
    themselves. It can not be made smaller than MIN_W x MIN_H.

Control panel: open / minimize it with the chat command /menu (or !menu). Drag it by the header,
its position is saved. Three tabs:
  Music    = player HUD (title, seek bar, prev / play-pause / next, heart, repeat), link box, volume
  Mute     = mute-all switch + every car that is playing, each with its own Mute switch and volume
  Settings = hearing distance, notifications, theme colour, chat command list

Chat commands still work (typed by the player; '/' or '!' prefix both work):
  /play <direct audio link>   start music on your car (everyone nearby hears it)
  /stop                       stop your music (keeps the position: /play with the same link resumes)
  /menu                       open / minimize the control panel (also: Ctrl+Shift+M)
  /mute                       toggle: mute ALL car music for you (local only)
  /mute <ID or name>          toggle: mute one car's music for you (local only)
  /vol <0-100>                your personal master volume for car music
  /range <20-300>             your hearing distance in metres (music is silent beyond it)
  /songs <1-5>                how many songs you hear at once (the closest ones)
  /solo <id or name>          hear only that player (from anywhere), /solo again ends it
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
  hearDistance    = 90,   -- m : DEFAULT hearing distance: beyond it -> silent (each player can change theirs)
  minHear         = 20,   -- m : lowest / highest value the hearing-distance setting allows
  maxHear         = 300,
  preloadExtra    = 30,   -- m : start buffering this far beyond the hearing distance (volume 0), so music is instant when you get close
  dropExtra       = 60,   -- m : beyond hearing distance + this the stream is closed completely
  heartbeat       = 12,   -- s : owner re-broadcasts the playback position
  driftTolerance  = 4,    -- s : re-seek if a listener is off by more than this
  loadTimeout     = 30,   -- s : a link that plays nothing for this long is dead (own song: skip to the next one)
  retryDelay      = 30,   -- s : wait before retrying a failed link
  maxRetries      = 3,    -- v0.2: listeners stop trying a link after this many failures (owner: 1)
  maxUrlLength    = 155,  -- bytes that fit in ONE network message (limit is 175 bytes in total; keep string(160) below in sync)
  maxUrlLong      = 400,  -- v0.14: longest link accepted. Longer than maxUrlLength is sent in a compact form (see HUD.wireUrl)
  allowedHosts    = {},   -- {} = any host. e.g. { 'cdn.myserver.com', 'files.catbox.moe' }
  blockPrivateHosts = true, -- v0.2: refuse localhost / LAN IPs (stops people poking your router via a "song" link)
  debug           = false, -- verbose logging into the CSP log

  -- v0.6: 3D sound + cockpit / outside mix
  spatialMin      = 13,   -- m, fixed FMOD reference distance set when creating the player
  occlusion       = true, -- requires track support
  edgeFadeFrom    = 0.6,  -- (3D mode) our own fade-out starts at this part of the hearing distance and reaches 0 at 100 %
  emitHeight      = 0.6,  -- m : the music comes from this high above the car's origin
  doppler         = 0.15, -- set to 0 for constant pitch
  envSmooth       = 5,    -- how fast levels follow a camera change (higher = faster)
  defOutside      = 70,   -- % : outside volume used when auto is switched off the first time
  defCabin        = 45,   -- % : default "cabin muffles other cars" while you sit in your own cockpit
  dashFwd         = 0.55, -- m : in the cockpit the music sits this far ahead of the car's centre ...
  dashUp          = 0.40, -- m : ... and this high (about where a dashboard / speakers are)

  -- v0.11: crowded places
  defMaxSongs     = 2,    -- default for "songs heard at once" (every player can change theirs: 1..5)
  rankDuck        = 0.5,  -- the 2nd, 3rd ... song plays at this part of the volume (the closest one is at 1)
  slotKeep        = 6,    -- m : a song that has a slot keeps it unless another car is this much closer
  slotFade        = 2.5,  -- how fast songs fade in / out when slots change (per second; 2.5 = about 0.4 s)

  -- v0.12: default volumes (percent / 0..1). A player's own choice is saved and wins over these.
  defVolume       = 65,   -- master volume slider
  defCarGain      = 0.65, -- per-player volume slider (Mute tab)

  -- v0.13: performance hardening
  slotGrace       = 8,    -- s : a song still not playing after this long stops blocking a slot (it keeps loading)
  songCooldown    = 3,    -- s : a car that changes song faster than this: only the latest song is opened, after the cooldown
  createGap       = 0.5,  -- s : open at most one new stream per this time
  slotDwell       = 3,    -- s : a closer car must stay closer this long before it replaces a song that is playing

  -- v0.14
  staleAfter      = 45,   -- s : a car we heard nothing from for this long (the heartbeat is every 12 s) is not playing any more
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
local resumeUrl, resumePos, resumeDur = nil, nil, nil  -- v0.3: where pause left off, so play can resume (v0.10: + song length for the HUD bar)
local musicEvent        -- assigned below (ac.OnlineEvent send function)

-- v0.2: UI state + persistent settings (volume and last link survive restarts)
local store = nil
pcall(function() store = ac.storage({ volume = CFG.defVolume, volSet = 0, gains = '', lastUrl = '', hearDist = 90, notify = 1, themeMC = 1, panelX = 60, panelY = 140, panelW = 440, panelH = 600,
  panelMode = 2, pillX = -1, pillY = -1, mix = 1, outAuto = 1, outLevel = CFG.defOutside, cabin = CFG.defCabin, rep = 0, favs = '', favs2 = '', favs3 = '', favs4 = '', favs5 = '', favs6 = '', favs7 = '', favs8 = '', favs9 = '', favs10 = '', favs11 = '', favs12 = '', favs13 = '', favs14 = '', favs15 = '', favs16 = '', favs17 = '', favs18 = '', favs19 = '', favs20 = '', favs21 = '', playlistIndex = '', maxSongs = CFG.defMaxSongs }) end)
-- v0.12: 65 % unless the player chose a value themselves (volSet = 1, or a saved value that is not the old default 80)
local savedVol = store and tonumber(store.volume)
local keepVol = store and (tonumber(store.volSet) == 1 or (savedVol and savedVol ~= 80))
local masterVolume = ((keepVol and savedVol) or CFG.defVolume) / 100
local hearDist = math.max(CFG.minHear, math.min(CFG.maxHear, (store and tonumber(store.hearDist)) or CFG.hearDistance))
local notifyNearby = not (store and tonumber(store.notify) == 0) -- v0.4: message when a nearby car starts music

-- v0.6: 3D sound settings + live camera state (one table = one local variable)
local SND = {
  mix     = not (store and tonumber(store.mix) == 0),      -- cockpit louder / outside quieter
  auto    = not (store and tonumber(store.outAuto) == 0),  -- outside volume follows your volume
  outside = math.max(0.1, math.min(1, ((store and tonumber(store.outLevel)) or CFG.defOutside) / 100)), -- manual outside volume (same scale as your volume)
  cabin   = math.max(0, math.min(0.8, ((store and tonumber(store.cabin)) or CFG.defCabin) / 100)),
  camCar  = nil,   -- index of the car whose cabin the camera is in right now (nil = camera is outside)

}
-- v0.10: player HUD state (repeat switch + saved songs). Its functions are defined further down.
local HUD = { repeatOn = (store and tonumber(store.rep) == 1) or false, favs = {}, max = 300, maxChars = 300 * (CFG.maxUrlLong + 1),
  -- v0.15: song list tab
  dead = {}, titles = {}, addText = '', editIdx = nil, editText = '', editFocus = false,
  -- v0.11: songs heard at once + the list used to rank the streams
  maxSongs = math.max(1, math.min(5, math.floor((store and tonumber(store.maxSongs)) or CFG.defMaxSongs))), slotList = {}, slotT = 0,
  -- v0.13
  deferred = {}, lastCreate = -10, gcLeft = 0, gcFrames = 0,
  -- v0.14
  muteNames = {}, cleanT = 0 }
HUD.cmp = function(a, b) return a.key < b.key end
-- v0.9: panel mode: 1 = open, 2 = minimized to a small MUSIC button (default), 0 = hidden (only /menu brings it back)
local panelMode = 2
if store and tonumber(store.panelMode) and tonumber(store.panelMode) >= 0 and tonumber(store.panelMode) <= 2 then
  panelMode = math.floor(tonumber(store.panelMode))
end
local pillRelayout = true -- put the button where the panel's top-right corner is (until you drag the button yourself)
local function setPanelMode(m)
  if m == 2 and panelMode ~= 2 then pillRelayout = true end
  panelMode = m
  if store then pcall(function() store.panelMode = m end) end
end
local uiText = (store and type(store.lastUrl) == 'string') and store.lastUrl or ''
local uiMsg, uiMsgT = '', -100
local uiErrLogged = false
local uiTab = 'music' -- 'music' | 'songs' | 'mute' | 'settings'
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
  if #url > CFG.maxUrlLong then
    return string.format('link is too long (%d characters, max %d)', #url, CFG.maxUrlLong)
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

-- v0.14: LONG LINKS. One network message holds CFG.maxUrlLength (155) bytes. A link that is longer is sent in a compact form:
--   "~s" or "~h" (= https / http) + the rest of the link, where %XX groups that form valid UTF-8 letters (Persian, Arabic ...)
--   are written as the real letters: 6 characters per letter become 2 bytes. The receiver turns it back (HUD.expandUrl).
-- Short links are never touched, so nothing changes for them.
local function utf8Run(bytes) -- true if bytes is a row of complete, valid multi-byte UTF-8 letters
  local i, n = 1, #bytes
  while i <= n do
    local b = bytes:byte(i)
    local len = (b >= 0xC2 and b <= 0xDF) and 2 or (b >= 0xE0 and b <= 0xEF) and 3 or (b >= 0xF0 and b <= 0xF4) and 4 or 0
    if len == 0 or i + len - 1 > n then return false end
    for k = 1, len - 1 do
      local c = bytes:byte(i + k)
      if c < 0x80 or c > 0xBF then return false end
    end
    i = i + len
  end
  return true
end

local function squeezeUrl(s)
  local out, i, n = {}, 1, #s
  while i <= n do
    local j, run = i, {}
    while s:sub(j, j) == '%' and s:sub(j + 1, j + 2):match('^%x%x$') and tonumber(s:sub(j + 1, j + 2), 16) >= 0x80 do
      run[#run + 1] = string.char(tonumber(s:sub(j + 1, j + 2), 16))
      j = j + 3
    end
    if #run > 0 then
      local bytes = table.concat(run)
      out[#out + 1] = utf8Run(bytes) and bytes or s:sub(i, j - 1) -- not valid UTF-8: leave it encoded
      i = j
    else
      out[#out + 1] = s:sub(i, i)
      i = i + 1
    end
  end
  return table.concat(out)
end

-- what is sent over the network for this link (nil = it does not fit even in the compact form)
function HUD.wireUrl(url)
  if #url <= CFG.maxUrlLength then return url end
  local scheme, rest = url:match('^(https?)://(.*)$')
  if not scheme then return nil end
  local wire = '~' .. (scheme == 'https' and 's' or 'h') .. squeezeUrl(rest)
  if #wire > CFG.maxUrlLength then return nil end
  return wire
end

function HUD.expandUrl(w)
  if type(w) ~= 'string' or w:sub(1, 1) ~= '~' then return w end
  local sc, rest = w:match('^~([sh])(.*)$')
  if not sc then return w end -- not a valid compact link: urlProblem() rejects it
  rest = rest:gsub('[\128-\255]', function(ch) return string.format('%%%02X', ch:byte()) end)
  return (sc == 's' and 'https://' or 'http://') .. rest
end

-- v0.10: saved songs (heart). Links separated by a space (links can not contain spaces).
-- Slot 1 retains the legacy keys and backup. User input is never a filename.
do
  local names, active, slots = { 'My Songs' }, 1, 16
  local keys, layout, stores = {}, {}, { [1] = store }
  for i=1,21 do
    local key = i==1 and 'favs' or 'favs'..i
    keys[i], layout[key] = key, ''
  end
  local dir
  pcall(function() dir=ac.getFolder(ac.FolderID.Cfg)..'/imc_music_' end)
  local function read(name)
    if not dir then return end
    local ok,v=pcall(function() return io.load(dir..name..'.txt') end)
    if ok and type(v)=='string' then return v end
  end
  local function write(name,data)
    if not dir then return false end
    local ok,result=pcall(function() return io.save(dir..name..'.txt',data) end)
    return ok and result~=false
  end
  local function saveIndex()
    local rows={tostring(active)}
    for i=1,slots do
      if names[i] then rows[#rows+1]=i..' '..names[i] end
    end
    local data=table.concat(rows,'\n')
    local ok=store and pcall(function() store.playlistIndex=data end)
    if not write('playlists',data) and not ok then notify('Could not save playlist names.') end
  end
  local index=(store and store.playlistIndex) or ''
  if index=='' then index=read('playlists') or '' end
  for id,name in index:gmatch('\n(%d+) ([^\r\n]+)') do
    id=tonumber(id)
    if id>=1 and id<=slots then names[id]=name end
  end
  local function filename() return active==1 and 'songs' or 'list_'..active end
  function HUD.saveFavs()
    HUD.results,HUD.searchKeys=nil,nil
    local db,parts,k=stores[active],{},1
    for _,u in ipairs(HUD.favs) do
      if parts[k] and #parts[k]+#u+1>6500 then k=k+1 end
      parts[k]=parts[k] and (parts[k]..' '..u) or u
    end
    local ok=db and pcall(function()
      for i,key in ipairs(keys) do db[key]=parts[i] or '' end
    end)
    if not write(filename(),table.concat(HUD.favs,'\n')) and not ok then notify('Could not save songs.') end
  end
  function HUD.choose(id,fresh,initial)
    if not names[id] then return end
    active=id
    HUD.results,HUD.searchKeys,HUD.query=nil,nil,""
    if id>1 and not stores[id] then
      pcall(function() stores[id]=ac.storage(layout,'IMCMusicList'..id..'_') end)
    end
    HUD.favs,HUD.editIdx,HUD.editFocus,HUD.page,HUD.listName={},nil,false,1,''
    if fresh then HUD.saveFavs() else
      local data=read(filename())
      if not data or not data:match('%S') then
        local db,parts=stores[id],{}
        if db then for i,key in ipairs(keys) do parts[i]=db[key] or '' end end
        data=table.concat(parts,' ')
      end
      local seen={}
      for u in data:gmatch('%S+') do
        if #HUD.favs<HUD.max and not seen[u] and validUrl(u) then
          seen[u]=true
          HUD.favs[#HUD.favs+1]=u
        end
      end
    end
    if not initial then saveIndex() end
  end
  function HUD.nameList(create)
    local name=HUD.listName:match('^%s*(.-)%s*$')
    if name=='' or #name>64 or name:find('%c') or name:find('##',1,true) then
      notify('Enter a playlist name (up to 64 bytes).') return
    end
    local free
    for i=1,slots do
      if names[i] and names[i]:lower()==name:lower() then notify('Name already used.') return end
      if not names[i] and not free then free=i end
    end
    if create then
      if not free then notify('All 16 playlist slots are in use.') return end
      names[free]=name
      HUD.choose(free,true)
    else
      names[active],HUD.listName=name,''
      saveIndex()
    end
  end
  function HUD.removeEmpty()
    if active==1 or #HUD.favs>0 then return end
    names[active]=nil
    HUD.choose(1)
  end
  function HUD.listPicker(id,x,w)
    ui.setCursorX(x) ui.setNextItemWidth(w)
    ui.combo('##playlist'..id,names[active],function()
      for i=1,slots do
        if names[i] and ui.selectable(names[i]..'##list'..i,i==active) then HUD.choose(i) end
      end
    end)
    return active
  end
  local previous=tonumber(index:match('^(%d+)'))
  HUD.choose(names[previous] and previous or 1,false,true)
end


local function listenerPosition()
  local ok, pos = pcall(ac.getCameraPosition) -- camera, so free-cam / replay work too
  if ok and pos then return pos end
  return ac.getSim().cameraPosition or ac.getCar(0).position
end

-- v0.6: is the camera inside a cabin? (cockpit camera or dash camera of the focused car)
-- (v0.9.1: the helper functions are created once, not every frame)
local function camInsideCar()
  local sim = ac.getSim()
  local f = sim.focusedCar
  if not f or f < 0 then return false end
  local m = sim.cameraMode
  if m == ac.CameraMode.Cockpit or (m == ac.CameraMode.Drivable and sim.driveableCameraMode == ac.DrivableCamera.Dash) then
    return f
  end
  local c = ac.getCar(f)
  return c and c.isCameraOnBoard and f or false
end
local function camNearOwnCar() return ac.getCar(0).position:closerToThan(listenerPosition(), 1.6) end
local function updateCamState()
  local prev = SND.camCar
  local ok, inside = pcall(camInsideCar)
  if ok then
    SND.camCar = inside or nil
  else -- those sim fields are missing on this CSP version: guess from the distance to our own car
    local okG, near = pcall(camNearOwnCar)
    SND.camCar = (okG and near) and 0 or nil
  end
  if HUD.cabin and HUD.cabin.seat>0 then -- passenger: inside only while the camera really is in the host car
    local c = ac.getCar(HUD.cabin.host)
    SND.camCar = (c and listenerPosition():closerToThan(c.position, 2.4)) and HUD.cabin.host or nil
  end
  if prev ~= SND.camCar then HUD.slotT = 0 end
end

-- v0.6: level for the music of car `idx` that depends on where the camera is
--   camera inside the car that plays  -> 1 (full)
--   camera inside ANOTHER car         -> 1 - cabin muffling (your cabin blocks the other car's stereo)
--   camera outside every car          -> outside volume
-- v0.8: OUTSIDE VOLUME, in % on the same scale as your music volume.
--   auto: your volume minus a bit (100 -> 70, 80 -> 60, 50..80 -> minus 20, under 50 -> minus 10)
local function outsideAbs()
  if not SND.auto then return SND.outside * 100 end
  local v = masterVolume * 100
  local cut
  if v > 80 then cut = 20 + (math.min(v, 100) - 80) / 20 * 10 -- 80 -> 20 less, 100 -> 30 less
  elseif v >= 50 then cut = 20
  else cut = 10 end
  return math.max(v - cut, v * 0.5)
end

-- the same thing as a multiplier of what the music plays at in the cockpit (never louder than the cockpit)
local function outsideLevel()
  local v = masterVolume * 100
  if v < 0.5 then return 1 end
  return math.max(0, math.min(1, outsideAbs() / v))
end

local function envTarget(idx)
  if not SND.mix then return 1 end
  local cc = SND.camCar
  if cc == nil then return outsideLevel() end
  if cc == idx then return 1 end
  return 1 - SND.cabin
end

-- v0.6: distance fade used in 3D mode. The game's 3D engine already makes far cars quieter
-- (min distance CFG.spatialMin), we only add a smooth fade-out near the hearing distance.
local function edgeGain(d)
  local from = math.max(CFG.spatialMin, hearDist * CFG.edgeFadeFrom)
  if d <= from then return 1 end
  if d >= hearDist then return 0 end
  local k = 1 - (d - from) / (hearDist - from)
  return k * k * (3 - 2 * k)
end

local function saveSnd(key, value)
  if store then pcall(function() store[key] = value end) end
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
  if store and persist ~= false then pcall(function() store.volume = math.floor(masterVolume * 100 + 0.5) store.volSet = 1 end) end
end

-- ───────────────────────────── cabin reverb ─────────────────────────────
-- ui.MediaPlayer has no DSP support. So while the camera is inside the cabin car, the song file is downloaded once
-- and played by ac.AudioEvent with a small-room reverb. The MediaPlayer keeps running muted as the clock.
-- If anything fails (live radio, unsupported format, CSP refuses the file) the normal sound simply stays.
HUD.rv = { bass = 0, amount = 35, cache = {}, order = {}, n = 0, maxBytes = 30 * 1024 * 1024, maxDur = 1200 }
pcall(function()
  HUD.rv.store = ac.storage({ amount = 35, bass = 0 }, 'IMC54reverb')
  HUD.rv.bass=math.max(-6,math.min(24,tonumber(HUD.rv.store.bass) or 0))
  HUD.rv.amount = math.max(0, math.min(100, tonumber(HUD.rv.store.amount) or 35))
end)

function HUD.rv.set(v)
  HUD.rv.amount = math.max(0, math.min(100, math.floor(v + 0.5)))
  pcall(function() HUD.rv.store.amount = HUD.rv.amount end)
end

function HUD.rv.drop(s)
  local r = s.rv
  s.rv = nil
  if r and r.ev then pcall(function() r.ev.volume = 0 r.ev:stop() r.ev:dispose() end) end
end

local function audioExt(b) -- only formats the game's FMOD can certainly open
  local a, c = b:byte(1), b:byte(2)
  if b:sub(1, 3) == 'ID3' or (a == 0xFF and (c == 0xFB or c == 0xF3 or c == 0xF2)) then return '.mp3' end
  if b:sub(1, 4) == 'OggS' then return '.ogg' end
  if b:sub(1, 4) == 'RIFF' then return '.wav' end
  if b:sub(1, 4) == 'fLaC' then return '.flac' end
end

function HUD.rv.fetch(url)
  local e = { state = 'loading' }
  HUD.rv.cache[url] = e
  local function fail(why)
    e.state = 'failed'
    ac.log('[CarMusic] cabin reverb off for this song: ' .. tostring(why):sub(1, 200))
  end
  local ok, why = pcall(web.get, url, function(err, res)
    local done, reason = pcall(function()
      assert(not err and res and res.status >= 200 and res.status < 300, err or 'download failed')
      local body = res.body
      assert(body and #body > 1000 and #body <= HUD.rv.maxBytes, 'file is empty or larger than 30 MB')
      local ext = assert(audioExt(body), 'format without reverb support (use mp3 / ogg / wav / flac)')
      HUD.rv.n = HUD.rv.n + 1
      -- unique name: CSP reuses an already loaded file when the name is the same
      local path = ac.getFolder(ac.FolderID.AppDataTemp) .. '/imc_cabin_' .. os.time() .. '_' .. HUD.rv.n .. ext
      io.save(path, body)
      assert(io.fileExists(path), 'CSP did not allow saving the file')
      e.path, e.state = path, 'ready'
      HUD.rv.order[#HUD.rv.order + 1] = url
      while #HUD.rv.order > 3 do -- keep only the last few files on disk
        local old = table.remove(HUD.rv.order, 1)
        local o = HUD.rv.cache[old]
        HUD.rv.cache[old] = nil
        if o and o.path then pcall(io.deleteFile, o.path) end
      end
    end)
    if not done then fail(reason) end
  end)
  if not ok then fail(why) end
end

local function reverbStart(r, path)
  local ev = ac.AudioEvent.fromFile({ filename = path, use3D = false, loop = true, dsp = { ac.AudioDSP.SFXReverb, ac.AudioDSP.ThreeEQ } }, false)
  r.ev = ev
  ev.volume = 0
  ev.cameraInteriorMultiplier, ev.cameraExteriorMultiplier, ev.cameraTrackMultiplier = 1, 1, 1
  -- SFXReverb: decay ms, early ms, late ms, HF ref, HF decay %, diffusion, density, shelf Hz, shelf dB, high cut, early/late %
  for i, v in ipairs({ 280, 4, 7, 4500, 55, 100, 100, 250, 2, 7000, 65 }) do ev:setDSPParameter(0, i - 1, v) end
  ev:setDSPParameter(0, 12, 0) -- dry signal unchanged
  ev:setDSPParameter(1,3,150) -- FMOD ThreeEQ low/mid crossover (Hz)
  ev:setDSPParameter(1,0,HUD.rv.bass)
  ev:setDSPParameter(0,11,-80)
  ev:start()
end

-- returns true when the reverb copy is in sync and audible (the MediaPlayer must then be silent)
function HUD.rv.update(s, want, vol, clock)
  if not want then
    if s.rv then HUD.rv.drop(s) end
    return false
  end
  local e = HUD.rv.cache[s.url]
  if not e then HUD.rv.fetch(s.url) return false end
  if e.state ~= 'ready' then return false end
  local r = s.rv
  if not r then r = { nextSeek = 0, tries = 0, born = now } s.rv = r end
  local ok, synced = pcall(function()
    if not r.ev then reverbStart(r, e.path) end
    local t = r.ev:getTimelinePosition()
    if t < 0 then assert(now - r.born < 4, 'file could not be played') return false end
    local good = math.abs(t - clock) <= 0.35
    if good then
      r.tries = 0
    elseif now >= r.nextSeek then
      r.ev:seek(clock + 0.05)
      r.nextSeek, r.tries = now + 1.2, r.tries + 1
      assert(r.tries <= 6, 'could not keep in sync')
    end
    local bass=HUD.rv.bass
    local amount=HUD.cabin and HUD.rv.amount or 0
    if r.bass~=bass then r.ev:setDSPParameter(1,0,bass) r.bass=bass end
    if r.amount~=amount then
      r.ev:setDSPParameter(0,11,amount>0 and -24+amount*.18 or -80)
      r.amount=amount
    end
    r.ev.volume=good and math.min(vol*10^(-math.max(0,bass)*.55/20),1.35*10^(-math.max(0,bass)/20)) or 0
    return good
  end)
  if not ok then
    e.state = 'failed'
    ac.log('[CarMusic] cabin reverb off for this song: ' .. tostring(synced):sub(1, 200))
    HUD.rv.drop(s)
    return false
  end
  r.on = synced
  return synced
end

function HUD.rv.label(s)
  if HUD.rv.amount<=0 and HUD.rv.bass==0 then return 'Effects off' end
  if not s then return 'Effects start with the music' end
  if s.rv and s.rv.on then return 'Cabin effects active' end
  local e = HUD.rv.cache[s.url]
  if e and e.state == 'failed' then return 'Effects unavailable (normal sound)' end
  if s.loaded and s.seeked and not s.seekable then return 'No effects on live radio' end
  if e and e.state == 'loading' then return 'Loading effects...' end
  return 'Effects work inside the car'
end

-- ───────────────────────────── player lifecycle ─────────────────────────────
-- Initialize Media Foundation asynchronously, before receiving a song.
HUD.mediaReady=false
if not pcall(function()
  ui.MediaPlayer.supportedAsync(function(ok)
    HUD.mediaReady=true
    HUD.unsupported=ok==false
    if HUD.unsupported then ac.log('[CarMusic] Media Foundation unavailable') end
  end)
end) then HUD.mediaReady=true end
HUD.freePlayers={}
local function destroyPlayer(s)
  HUD.rv.drop(s)
  if s.player then
    -- FIX: ui.MediaPlayer has no dispose(). The stream is closed when the object is garbage-collected,
    -- so silence + pause it now and force a GC soon (see needGC in script.update)
    call(s.player, 'setVolume', 0)
    call(s.player, 'pause')
    -- Detach the URL so an idle decoder cannot keep downloading.
    if not s.owner and not s.soloMode and not s.balanceOnly and s.loaded
        and #HUD.freePlayers<2 and pcall(rawCall,s.player,'setSource',nil) then
      HUD.freePlayers[#HUD.freePlayers+1]={p=s.player,basic=s.basic3D}
    else
      needGC=true
    end
    s.status = nil -- v0.14: no player: no stale "loading..." / "playing" label
  end
  s.player, s.loaded, s.seeked, s.vol = nil, false, false, nil
  s.audio, s.spatialOK, s.env, s.lostAt, s.envT = nil, false, nil, nil, nil
  s.route, s.nextPlace, s.issue, s.pan = nil, nil, nil, nil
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

-- Use 3D in both profiles. Some older CSP builds reject optional effects.
local function makePlayer(url, solo, basic, balanceOnly)
  local options = { use3D = true, rawOutput = false, minDistance = solo and 10000 or CFG.spatialMin }
  if solo then options.maxDistance = 100000 end
  if not basic then
    options.useOcclusion, options.reverbResponse, options.dopplerEffect = CFG.occlusion, true, CFG.doppler
  else
    options.dopplerEffect = 0
  end
  -- Only use the default decoder if BOTH 3D constructors were rejected.
  local pl
  if balanceOnly then pl = ui.MediaPlayer(url) else pl = ui.MediaPlayer(url, options) end
  pl:setVolume(0)
  pl:setAutoPlay(true)
  return pl
end

local function createPlayer(s)
  local solo = HUD.solo == s.idx
  local ok,p
  if not solo and not s.owner and #HUD.freePlayers>0 then
    local entry=table.remove(HUD.freePlayers)
    ok=pcall(function()
      entry.p:setVolume(0)
      call(entry.p,"setBalance",0)
      entry.p:setAutoPlay(true)
      entry.p:setSource(s.url)
      entry.p:play()
    end)
    if ok then p,s.basic3D=entry.p,entry.basic end
  end
  if not p then ok,p=pcall(makePlayer,s.url,solo,s.basic3D) end
  if (not ok or not p) and not s.basic3D then
    ac.log('[CarMusic] car ' .. s.idx .. ' retrying with basic 3D settings')
    s.basic3D = true
    ok, p = pcall(makePlayer, s.url, solo, true)
  end
  if not ok or not p then
    ac.log('[CarMusic] car ' .. s.idx .. ' 3D constructor unavailable, using directional balance')
    ok, p = pcall(makePlayer, s.url, solo, true, true)
    s.balanceOnly = ok and p ~= nil
  else
    s.balanceOnly = false
  end
  if not ok or not p then
    registerFail(s)
    return
  end
  s.player, s.loaded, s.seeked, s.vol, s.createdAt, s.status = p, false, false, nil, now, 'loading'
  s.spatialOK, s.audio, s.slotGain, s.soloMode = false, nil, 0, solo
end

-- Keep the source in car-local axes, transformed to world coordinates every frame.
local EMIT_POS, EMIT_TMP, EMIT_ZERO = vec3(), vec3(), vec3()
local function moveEmitter(s, c)
  local inside = SND.camCar == s.idx
  if inside then
    local rear=HUD.cabin and HUD.cabin.host==s.idx and HUD.cabin.seat>=2
    c.position:addScaled(c.look, CFG.dashFwd-(rear and .32 or 0), EMIT_TMP)
    EMIT_TMP:addScaled(c.up, CFG.dashUp, EMIT_POS)
  else
    c.position:addScaled(c.up, CFG.emitHeight, EMIT_POS)
  end
  if not (math.abs(EMIT_POS.x) < math.huge and math.abs(EMIT_POS.y) < math.huge
      and math.abs(EMIT_POS.z) < math.huge) then return false end
  local a = s.audio
  if not a then
    a = s.player:audio()
    if not a then return false, 'no FMOD event' end
    s.audio = a
  end
  if not s.route or s.route == 'event' then
    local ok, result = pcall(rawCall, a, 'setPosition', EMIT_POS, c.look, c.up,
      not s.basic3D and CFG.doppler > 0 and c.velocity or EMIT_ZERO)
    if ok and result ~= false then
      s.route = 'event'
      return true
    end
    -- The public event API can expose a writable transform even if setPosition fails.
    local readable, transform = pcall(rawCall, a, 'getTransformationRaw')
    if readable and transform then
      s.route = 'matrix'
    elseif type(a) == 'table' and a._owner == s.player then
      -- CSP's MediaPlayer proxy can fail both method lookups (_mmfac scope).
      -- Same typed mat4x4 as getTransformationRaw in common/ac_ui.lua. No pointer casts.
      s.route = 'compat'
    else
      return false, result or 'setPosition rejected'
    end
    if not s.issue then ac.log('[CarMusic] car ' .. s.idx .. ' trying 3D transform (' .. s.route .. ')') end
  end
  local m
  if s.route == 'matrix' then
    m = a:getTransformationRaw()
  else
    local extra = s.player._extra
    if extra == nil or extra.within_range < 0 then return false, 'no FMOD event' end
    m = extra.transform
  end
  -- Copy the normalized car axes. Never retain a matrix reference across frames.
  m:set(c.transform)
  m.position:set(EMIT_POS)
  return m.position:distance(EMIT_POS) < 0.01, 'transform mismatch'
end
local function placeEmitter(s, c)
  if s.balanceOnly or now < (s.nextPlace or 0) then return false end
  local ok, placed, reason = pcall(moveEmitter, s, c)
  if ok and placed then
    if s.issue then ac.log('[CarMusic] car ' .. s.idx .. ' 3D restored via ' .. s.route) end
    s.issue, s.lostAt, s.nextPlace = nil, nil, nil
    return true
  end
  local err = tostring(ok and (reason or 'invalid position') or placed)
  if not s.issue then
    s.issue = err:find('FMOD', 1, true) and 'FMOD' or '3D'
    ac.log('[CarMusic] car ' .. s.idx .. ' directional balance while retrying 3D: ' .. err:sub(1, 200))
  end
  s.audio, s.route, s.lostAt = nil, nil, s.lostAt or now
  if now - s.lostAt > 0.5 then s.nextPlace = now + 0.5 end
  return false
end

-- Keep the same decoder and playback clock on a failed native position update.
-- Positive balance points to the listener's right, including in free camera.
local function cameraBalance(c, listener)
  local sim = ac.getSim()
  local f, u = sim.cameraLook, sim.cameraUp
  local x, y, z = c.position.x-listener.x, c.position.y-listener.y, c.position.z-listener.z
  local side = x*(f.y*u.z-f.z*u.y) + y*(f.z*u.x-f.x*u.z) + z*(f.x*u.y-f.y*u.x)
  return math.max(-0.9, math.min(0.9, side / math.max(1.5, math.sqrt(x*x+y*y+z*z))))
end
local function updateBalance(s, c, listener)
  local pan = 0
  if not s.spatialOK then
    local ok, value = pcall(cameraBalance, c, listener)
    if ok and value == value then pan = value end
  end
  if math.abs(pan - (s.pan or 0)) > 0.002 or (pan == 0 and s.pan and s.pan ~= 0) then
    if pcall(rawCall, s.player, 'setBalance', pan) then s.pan = pan end
  end
end

-- ───────────────────────────── own music (sending side) ─────────────────────────────
local function sendState(force)
  local s = streams[0]
  if not (s and s.owner and musicEvent) then return end
  if HUD.private then
    local b=HUD.cabin
    if not b or b.seat~=0 then return end
    for i=1,4 do
      local id=b['u'..i]
      if id>=0 then musicEvent({cmd=force and 5 or 4,offset=streamPosition(s),url=HUD.wireUrl(s.url) or ''},false,id) end
    end
  else
    musicEvent({cmd=force and 3 or 1,offset=streamPosition(s),url=HUD.wireUrl(s.url) or ''},true)
  end
end

local function stopOwn(silent)
  if not streams[0] then
    if not silent then notify('Nothing is playing.') end
    return
  end
  dropStream(0)
  HUD.dj=nil
  HUD.pending = nil
  resumeUrl, resumePos, resumeDur = nil, nil, nil
  if musicEvent then musicEvent({ cmd = 2, offset = 0, url = '' }, true) end
  if not silent then notify('Music stopped.') end
end

-- nil is the local driver. A passenger ID comes only from the Walk seat bridge.
function HUD.onBoard(id)
  local b=HUD.cabin
  if not b or b.seat~=0 or not id or id<0 then return false end
  for i=1,4 do if b['u'..i]==id then return true end end
  return false
end
function HUD.driverSeek() return HUD.dj==nil end
local function startOwn(url, offset, dj)
  if HUD.riding() and HUD.cabin.allow~=1 then notify('Playback is disabled in this cabin.') return end
  if HUD.cabin and HUD.cabin.seat>0 then
    HUD.pending=nil
    if HUD.route then HUD.route(1,0,url) end
    return
  end
  if HUD.riding() and now<(HUD.djCooldown or 0) and not HUD.startPending then return end
  if not HUD.wireUrl(url) then -- v0.14: does not fit in a network message even in the compact form: nobody else could hear it
    notify('This link is too long to share (even compressed). Please use a shorter link.')
    return
  end
  -- v0.10: listeners drop new links that come faster than ~1 s apart, so a start that is too soon waits (see script.update)
  if HUD.riding() then HUD.djCooldown=now+.34 end
  if now - lastPlayAt < 1 then HUD.pending = { url, offset or 0, dj } return end
  HUD.pending = nil
  if dj and not HUD.onBoard(dj) then return end
  HUD.dj,HUD.nextRights=dj,0
  lastPlayAt = now
  offset = offset or 0
  dropStream(0)
  resumeUrl, resumePos, resumeDur = nil, nil, nil
  streams[0] = { url = url, base = offset, t0 = now, owner = true, idx = 0, startOffset = offset }
  HUD.slotT = 0 -- v0.11: rank the songs again right away
  heartbeatTimer = 0
  sendState()
  notify(offset > 2 and ('Resuming at ' .. fmtTime(offset) .. '...') or 'Loading music...')
end

-- v0.3: Stop = pause. Listeners are told to stop, we remember the position.
local function pauseOwn()
  local s = streams[0]
  if not (s and s.owner) then
    HUD.pending = nil
    notify(resumeUrl and 'Already paused. Press play to resume.' or 'Nothing is playing.')
    return
  end
  local url, pos, dur, dj = s.url, streamPosition(s), s.dur, HUD.dj
  stopOwn(true)
  HUD.dj=dj
  resumeUrl, resumePos, resumeDur = url, pos, dur
  notify('Paused at ' .. fmtTime(pos) .. '.')
end

-- v0.3: jump to a time in the current song (own music only)
local function seekOwn(t,requester)
  if requester~=HUD.dj or (requester and not HUD.onBoard(requester)) then return end
  local s = streams[0]
  if not (s and s.owner and s.dur) then return end
  t = math.max(0, math.min(t, s.dur - 1))
  s.base, s.t0 = t, now
  s.seekHoldUntil = now + 6 -- don't let the (still old) player position overwrite our clock (FIX: 0.7 s was too short for a web stream)
  if s.player and s.loaded then HUD.seekPlayer(s.player, t) end
  heartbeatTimer = 0
  sendState(true) -- cmd 3: listeners jump right away instead of waiting for the drift check
end

-- v0.3: Play button / /play: same link as the one we stopped -> resume, otherwise start from 0
local function playLink(url,dj)
  local own = streams[0]
  if own and own.url == url then notify('Already playing this link.') return end
  local offset = (resumeUrl == url and resumePos) or 0
  if resumeUrl==url then dj=HUD.dj end
  startOwn(url,offset,dj)
end

-- ───────────────────────────── v0.10: player logic (repeat, saved songs, prev / next) ─────────────────────────────
-- seek a player AND make sure it plays: a stream that already reached its end has to be started again
function HUD.seekPlayer(p, t)
  if not p then return end
  call(p, 'setCurrentTime', t)
  if call(p, 'playing') == false then call(p, 'play') end
end

-- our song reached its end and REPEAT is on: start it again. Listeners get the usual "jump" message (cmd 3, offset 0).
function HUD.loopOwn(s)
  s.base, s.t0 = 0, now
  s.seekHoldUntil = now + 6         -- ignore the old (end of song) player position for a while
  s.loopHold, s.loopVerify = now + 2.5, now + 2 -- (verify BEFORE the hold ends, else a failed loop would keep postponing its own check)
  if s.player and s.loaded then HUD.seekPlayer(s.player, 0) end
  heartbeatTimer = 0
  sendState(true)
end

-- 2 s after a loop: if the player did not really start over (some streams ignore a seek after the end), reopen the stream
function HUD.verifyLoop(s)
  s.loopVerify = nil
  local p = s.player
  if not p then return end
  if call(p, 'seeking') == true and (s.loopWait or 0) < 4 then -- a slow stream is still busy seeking: look again in a second
    s.loopWait, s.loopVerify = (s.loopWait or 0) + 1, now + 1
    return
  end
  s.loopWait = nil
  local ct = call(p, 'currentTime')
  if call(p, 'ended') == true or (ct and ct - streamPosition(s) > 4) then
    log('repeat: the player did not restart, reopening the stream')
    s.base, s.t0 = 0, now
    destroyPlayer(s) -- created again on the next frame, seeks to our clock (about 0) once loaded
  end
end

-- our song reached its end and REPEAT is off: stop, but keep it in the HUD (paused at 0:00) so play starts it again
function HUD.finishOwn(s)
  local url, dur = s.url, s.dur
  local nxt = HUD.nextIndex(url, true) -- v0.15: the next song of the saved list, if there is one
  stopOwn(true)
  if nxt then
    notify('Next song: ' .. HUD.titleOf(HUD.favs[nxt]))
    HUD.queueFav(nxt)
    return
  end
  resumeUrl, resumePos, resumeDur = url, 0, dur
  notify('Song finished.')
end

-- v0.15: index of the song that follows `url` in the saved list (wraps around). If `url` is not in the list: the first song.
-- nil when there is nothing else to play (empty list, or `url` is the only song). skipDead: skip songs that failed lately.
function HUD.nextIndex(url, skipDead)
  local n = #HUD.favs
  if n == 0 then return nil end
  local i = HUD.favIndex(url or '')
  for step = 1, n do
    local k = ((i or 0) + step - 1) % n + 1
    if k ~= i and not (skipDead and HUD.isDead(HUD.favs[k])) then return k end
  end
  return nil
end

function HUD.isDead(url)
  local t = HUD.dead[url]
  return t ~= nil and now - t < 300
end

-- v0.15: start a saved song from inside the per-frame loop. NOT with startOwn: adding a stream there, while the loop walks
-- over `streams`, is not allowed in Lua. HUD.pending is started by script.update, outside the loop.
function HUD.queueFav(i)
  local u = HUD.favs[i]
  if not u then return end
  uiText = u
  if store then pcall(function() store.lastUrl = u end) end
  HUD.pending = { u, 0 }
end

-- v0.15: our own song never started (dead link): mark it, tell the others to stop, play the next song of the list
function HUD.ownFailed(s, why)
  local url = s.url
  HUD.dead[url] = now
  stopOwn(true)
  local nxt = HUD.nextIndex(url, true)
  if nxt then
    notify(string.format('That link is dead (%s). Next song: %s', why, HUD.titleOf(HUD.favs[nxt])))
    HUD.queueFav(nxt)
  else
    notify('Could not load that link. Is it a direct audio link (mp3 / aac / radio stream)?')
  end
end

function HUD.favIndex(url)
  for i = 1, #HUD.favs do if HUD.favs[i] == url then return i end end
end


-- link of the song the HUD is showing (playing or paused)
function HUD.current()
  local s = streams[0]
  if s then return s.url end
  return resumeUrl
end

function HUD.toggleFav()
  local u = HUD.current()
  if not u then notify('Play a song first, then tap the heart to save it.') return end
  local i = HUD.favIndex(u)
  if i then
    table.remove(HUD.favs, i)
    notify('Removed from your saved songs.')
  else
    if #HUD.favs >= HUD.max then notify('Your saved list is full (' .. HUD.max .. ' songs). Remove one first.') return end
    HUD.favs[#HUD.favs + 1] = u
    notify('Saved to your Songs list.')
  end
  HUD.editIdx = nil
  HUD.saveFavs()
end

function HUD.toggleRepeat()
  HUD.repeatOn = not HUD.repeatOn
  if store then pcall(function() store.rep = HUD.repeatOn and 1 or 0 end) end
  notify(HUD.repeatOn and 'Repeat on: the song starts again when it ends.' or 'Repeat off.')
end

-- play whatever is in the link box (Enter key)
-- a DIFFERENT valid link is waiting in the link box while a song plays? (then the round button plays it instead of pausing)
function HUD.boxNew()
  local own = streams[0]
  if not own then return nil end
  local u = (uiText or ''):match('^%s*(.-)%s*$')
  if u ~= '' and u ~= own.url and validUrl(u) then return u end
  return nil
end

function HUD.playBox()
  local u = (uiText or ''):match('^%s*(.-)%s*$')
  local prob = urlProblem(u)
  if prob then notify('Link rejected: ' .. prob) return end
  if store then pcall(function() store.lastUrl = u end) end
  playLink(u)
end

-- big round button: pause when playing, otherwise play the link in the box, otherwise resume the paused song
function HUD.playPause()
  if HUD.pending then return end -- a start is already waiting for its turn (under a second)
  if streams[0] and not HUD.boxNew() then pauseOwn() return end
  local u = (uiText or ''):match('^%s*(.-)%s*$')
  if u ~= '' and u ~= resumeUrl then HUD.playBox()
  elseif resumeUrl then playLink(resumeUrl)
  else notify('Paste a direct audio link first.') end
end

function HUD.playFav(i)
  local u = HUD.favs[i]
  if not u then return end
  uiText = u
  if store then pcall(function() store.lastUrl = u end) end
  if HUD.riding() then playLink(u) return end
  startOwn(u, 0)
end

function HUD.restart()
  if not HUD.driverSeek() then return end
  local s = streams[0]
  if s then
    if s.dur and s.seekable then seekOwn(0) else startOwn(s.url, 0) end
  elseif resumeUrl then
    resumePos = 0
  end
end

function HUD.nextSong()
  if #HUD.favs == 0 then notify('Your Songs list is empty. Add links in the Songs tab (or tap the heart).') return end
  local i = HUD.favIndex(HUD.current() or '')
  HUD.playFav(i and (i % #HUD.favs + 1) or 1)
end

function HUD.prevSong()
  local s = streams[0]
  local pos = s and streamPosition(s) or resumePos or 0
  local i = HUD.favIndex(HUD.current() or '')
  if pos > 3 or not i or #HUD.favs < 2 then HUD.restart() return end
  HUD.playFav((i - 2) % #HUD.favs + 1)
end

-- v0.19: keyboard / wheel shortcuts for next / previous song (bound at the bottom of the Music tab, kept in controls.ini)
pcall(function()
  HUD.keyNext = ac.ControlButton('imc.music/Next song')
  HUD.keyPrev = ac.ControlButton('imc.music/Previous song')
end)

-- d = 1 next, -1 previous. A passenger changes the host car's song, everybody else their own
function HUD.skip(d)
  local n = #HUD.favs
  if n == 0 then notify('Your Songs list is empty. Add links in the Songs tab (or tap the heart).') return end
  local c = HUD.cabin
  local rider = c and c.seat > 0
  local url
  if rider then url = streams[c.host] and streams[c.host].url else url = HUD.current() end
  local i = HUD.favIndex(url or '')
  local k = i and (i - 1 + d) % n + 1 or (d > 0 and 1 or n)
  if rider then HUD.route(1, 0, HUD.favs[k]) else HUD.playFav(k) end
end

function HUD.pollKeys()
  local ok, typing = pcall(function() return ac.getUI().wantCaptureText end)
  if ok and typing then return end
  if HUD.keyNext and HUD.keyNext:pressed() then HUD.skip(1) end
  if HUD.keyPrev and HUD.keyPrev:pressed() then HUD.skip(-1) end
end

-- ───────────────────────────── v0.12: solo + per-player volume ─────────────────────────────
-- v0.14: a mute belongs to the PERSON, not to the car slot. The driver's name is remembered; script.update ends the mute
-- when that player leaves or another driver sits in the slot (slots are reused all the time on a server).
function HUD.setMute(idx, on)
  if on then
    mutedCars[idx] = true
    HUD.muteNames[idx] = driverName(idx)
    if HUD.solo == idx then HUD.solo = nil end -- muting the player you solo ends the solo
  else
    mutedCars[idx], HUD.muteNames[idx] = nil, nil
  end
end

-- Per-player volume: saved by DRIVER NAME (car numbers change between sessions). carGain[idx] reads it, default CFG.defCarGain.
HUD.gains = {}
function HUD.encName(n) return (n:gsub('[^%w]', function(ch) return string.format('%%%02X', ch:byte()) end)) end
function HUD.decName(n) return (n:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)) end
if store and type(store.gains) == 'string' then
  for k, v in store.gains:gmatch('([^;=]+)=(%d+)') do HUD.gains[HUD.decName(k)] = math.min(100, tonumber(v)) / 100 end
end
setmetatable(carGain, { __index = function(_, idx) return HUD.gains[driverName(idx)] or CFG.defCarGain end })

function HUD.setGain(idx, g) HUD.gains[driverName(idx)] = math.max(0, math.min(1, g)) end

function HUD.saveGains() -- only values that differ from the default need to be stored
  local t, n = {}, 0
  for name, g in pairs(HUD.gains) do
    if n < 100 and not name:match('^car %d+$') and math.abs(g - CFG.defCarGain) > 0.005 then
      n = n + 1
      t[n] = HUD.encName(name) .. '=' .. math.floor(g * 100 + 0.5)
    end
  end
  saveSnd('gains', table.concat(t, ';'))
end

-- is this car's music silenced for us? (mute all / mute this car / solo on somebody else)
function HUD.isMuted(idx)
  return (globalMute or mutedCars[idx] or (HUD.solo ~= nil and HUD.solo ~= idx)) and true or false
end

-- HUD.solo = car index we listen to exclusively (nil = off). Not saved: it is a "right now" thing.
function HUD.toggleSolo(idx)
  if HUD.solo == idx then
    HUD.solo = nil
    notify('Solo off: you hear everyone again.')
  else
    HUD.solo = idx
    mutedCars[idx] = nil -- asking to hear somebody wins over an old mute
    globalMute = false
    notify(string.format('Solo: you only hear %s (from anywhere).', driverName(idx)))
  end
  HUD.slotT = 0
end

-- ───────────────────────────── v0.11: crowded places ─────────────────────────────
-- Only the closest HUD.maxSongs songs get a "slot" (slotOn); the others are closed and show as "over limit".
-- Priority: the car the camera sits in, then your own car, then by distance. A song that already has a slot gets
-- CFG.slotKeep metres of head start, so two cars side by side do not trade places every moment.
function HUD.assignSlots(listener)
  local list, n = HUD.slotList, 0
  for i = #list, 1, -1 do list[i] = nil end
  for idx, s in pairs(streams) do
    local was, ws = s.slotOn, s.wantSince
    s.slotOn, s.rank, s.limited, s.wantSince = false, nil, false, nil
    local c = ac.getCar(idx)
    -- (v0.13) a link that failed waits for its retry WITHOUT holding a slot
    if c and c.isConnected ~= false and not s.dead and not HUD.isMuted(idx)
       and not (s.status == 'failed' and now < (s.retryAt or 0)) then
      local d = c.position:distance(listener)
      if d <= preloadDist() or HUD.solo == idx then
        if s.player and not s.loaded and not s.owner and now - (s.createdAt or now) > CFG.slotGrace then
          -- (v0.13) slow to start: keeps loading in the background but does not block a closer song that works
          s.slotOn, s.rank = true, 99
        else
          local key = d - (was and CFG.slotKeep or 0)
          local pri = false
          if SND.camCar == idx or (HUD.cabin and HUD.cabin.host == idx) then key, pri = key - 2000, true elseif idx == 0 then key, pri = key - 1000, true end
          if (s.fails or 0) > 0 and not s.loaded then key = key + 5000 end -- failed before: only if a slot is free
          local audible = d < hearDist or HUD.solo == idx
          if not audible then key = key + 10000 end
          n = n + 1
          list[n] = { idx = idx, key = key, was = was, pri = pri, ws = ws, audible = audible }
        end
      end
    end
  end
  if n > 1 then table.sort(list, HUD.cmp) end
  local N = HUD.maxSongs
  if n > N then
    -- (v0.13) dwell: a car that would take the slot of a song that is playing must stay "in" for CFG.slotDwell
    local holdersBelow = false
    for j = N + 1, n do if list[j].was and list[j].audible then holdersBelow = true break end end
    local changed = false
    for i = 1, N do
      local e = list[i]
      if not e.was and not e.pri and holdersBelow then
        local s = streams[e.idx]
        s.wantSince = e.ws or now
        if now - s.wantSince < CFG.slotDwell then e.key = e.key + 1e6 changed = true end
      end
    end
    if changed then table.sort(list, HUD.cmp) end
  end
  for i = 1, n do
    local s = streams[list[i].idx]
    s.rank = i
    if i <= N then s.slotOn = true else s.limited = true end
  end
end

-- ───────────────────────────── per-frame player update ─────────────────────────────
local function updatePlayer(s, d, c, listener)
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
      if s.owner then HUD.dead[s.url] = nil end -- v0.15: it works
    elseif now - s.createdAt > CFG.loadTimeout then
      destroyPlayer(s)
      registerFail(s)
      if s.owner then HUD.ownFailed(s, 'nothing played for ' .. CFG.loadTimeout .. ' s') end -- v0.15: next song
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
      if s.loopVerify and now >= s.loopVerify then
        HUD.verifyLoop(s)
        if not s.player then return end
      end
      if (call(p, 'ended') == true or (s.dur and s.base >= s.dur - (HUD.repeatOn and 0.4 or 0.15))) and now >= (s.loopHold or 0) then -- FIX: also use ended()
        if HUD.repeatOn then
          HUD.loopOwn(s) -- v0.10: repeat: start over
        else
          HUD.finishOwn(s)
          return
        end
      end
    end
  end

  if s.loaded then
    s.spatialOK = placeEmitter(s, c)
    if not s.spatialOK or (s.pan and s.pan ~= 0) then updateBalance(s, c, listener) end
  end

  -- 4) volume = distance x your volume x your gain for this car x cockpit / outside level (smoothed)
  local env = HUD.solo == s.idx and 1 or envTarget(s.idx) -- v0.12: solo: no cockpit / outside mix
  if HUD.cabin and HUD.cabin.host==s.idx then
    env=env*(HUD.cabin.duck==1 and .38 or .97)
  elseif HUD.cabin and HUD.solo==nil then env=env*.91 end
  local dtv = math.min(0.1, now - (s.envT or now))
  s.envT = now
  s.env = s.env and (s.env + (env - s.env) * math.min(1, dtv * CFG.envSmooth)) or env
  -- v0.11: the closest song is at full level, the next ones quieter, songs without a slot fade out (then the stream is closed)
  local tg = s.slotOn and ((s.rank or 1) <= 1 and 1 or CFG.rankDuck) or 0
  local sg = s.slotGain or 0
  if sg < tg then sg = math.min(tg, sg + dtv * CFG.slotFade) elseif sg > tg then sg = math.max(tg, sg - dtv * CFG.slotFade) end
  s.slotGain = sg
  local vol = edgeGain(d) * masterVolume * (carGain[s.idx] or 1) * s.env * sg
  -- Native FMOD handles its own rolloff. Mirror it only in the balance path.
  if not s.spatialOK and d > CFG.spatialMin then vol = vol * CFG.spatialMin / d end
  if not s.loaded or not (vol > 0) then vol = 0 end
  local listening=HUD.cabin and HUD.cabin.host or 0
  local wet = (HUD.rv.bass~=0 or (HUD.cabin and HUD.rv.amount>0)) and vol>0
    and now-(s.loadedAt or now)>2 and listening==s.idx and SND.camCar==s.idx
    and s.loaded and s.seekable and s.dur and s.dur < HUD.rv.maxDur and true or false
  local clock = wet and (call(p, 'currentTime') or streamPosition(s)) or 0
  if HUD.rv.update(s, wet, vol, clock) then vol = 0 end
  if s.vol == nil or (vol == 0 and s.vol ~= 0) or math.abs(vol - s.vol) > 0.0005 then
    local ok = pcall(rawCall, p, 'setVolume', vol)
    if ok then s.vol = vol elseif vol == 0 then destroyPlayer(s) end
  end
end

-- ───────────────────────────── incoming network messages ─────────────────────────────
-- another car's song starts (or changes). v0.13: only a car that was NOT playing before gets the "is playing music" message
-- (before, skipping songs gave a message every time).
function HUD.startRemote(idx, url, offset)
  local had = streams[idx] ~= nil
  dropStream(idx)
  streams[idx] = { url = url, base = offset, t0 = now, idx = idx, openAfter = now+0.20 }
  HUD.slotT = 0 -- v0.11: rank the songs again right away
  local c = ac.getCar(idx)
  if not had and notifyNearby and c and c.position:distance(listenerPosition()) < preloadDist() then
    notify(string.format('%s (ID %d) is playing music. Silence it for you with /mute %d or in the music menu.', driverName(idx), idx, idx))
  end
end

HUD.privateStreams={}
local function onMusicEvent(sender, msg)
  if not sender then return end -- FIX: sender is nil if the message doesn't come from a known car
  local idx = sender.index
  if idx == 0 then return end -- ignore echoes of ourselves

  local cmd, offset, url = msg.cmd, msg.offset, msg.url -- copy out of the shared proxy
  if cmd==4 or cmd==5 then
    if not HUD.cabin or HUD.cabin.host~=idx or sender.sessionID~=HUD.cabin.driver then return end
    HUD.privateStreams[idx]=sender.sessionID
    cmd=cmd==4 and 1 or 3
  elseif cmd==1 or cmd==2 or cmd==3 then HUD.privateStreams[idx]=nil end
  url = HUD.expandUrl(url) -- v0.14: compact long link -> normal link

  if cmd == 2 then
    HUD.deferred[idx] = nil
    if HUD.solo == idx then
      HUD.solo = nil
      notify(driverName(idx) .. ' stopped the music. Solo is off, you hear everyone again.')
    end
    dropStream(idx)
    return
  end
  if cmd ~= 1 and cmd ~= 3 then return end -- 1 = play/heartbeat, 3 = owner seeked: jump now

  -- spam guard. FIX: a NEW link has its own timer, so "seek, then quickly play another song"
  -- is no longer dropped (listeners used to keep the old song until the next heartbeat, 12 s later)
  local cur = streams[idx]
  local isNew = not (cur and cur.url == url)
  if isNew then
    if now - (lastNew[idx] or -10) < CFG.songCooldown then
      -- v0.13: this car changed song a moment ago. Remember only the LATEST song, it is opened when the cooldown is over
      -- (script.update), so skipping through songs does not open a new stream every time.
      lastEvent[idx] = now
      if validUrl(url) and offset >= 0 and offset < 86400 then HUD.deferred[idx] = { url = url, offset = offset, t = now } end
      return
    end
    lastNew[idx] = now
  elseif cmd==3 and now-(cur.lastSeekMsg or -10)<0.10 then
    return
  elseif cmd~=3 and not HUD.deferred[idx] and now-(lastEvent[idx] or -10)<0.8 then
    return
  end
  lastEvent[idx] = now
  HUD.deferred[idx] = nil

  if not validUrl(url) then
    log('rejected url from car', idx)
    return
  end
  if not (offset >= 0 and offset < 86400) then offset = 0 end -- also catches NaN

  local s = streams[idx]
  if s and s.url == url then
    if cmd==3 then s.lastSeekMsg=now end
    -- heartbeat: refresh our clock, fix drift if needed
    s.base, s.t0 = offset, now
    if s.player and s.loaded and s.seeked and s.seekable then -- v0.2: never "fix drift" on live streams
      local ct = call(s.player, 'currentTime')
      if ct and (cmd == 3 or math.abs(ct - offset) > CFG.driftTolerance) then
        HUD.seekPlayer(s.player, offset)
      end
    end
  else
    HUD.startRemote(idx, url, offset)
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
local PANEL_SUBTITLE = 'Creator:UrLikeMine'            -- small text under it (hidden when the panel is narrow)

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
  if HUD.isMuted(s.idx) then return 'muted' end
  if s.status == 'failed' then return s.dead and 'failed (gave up)' or 'failed, retrying' end
  if s.status == 'loading' then return 'loading...' end
  if s.player then
    if not s.spatialOK then return 'pan' end
    if HUD.solo == s.idx then return 'solo 3D' end
    return s.route == 'event' and '3D' or '3D matrix'
  end
  if s.limited then return 'over limit' end -- v0.11: closer songs have the slots
  return 'out of range' -- no player: too far away, the clock keeps running
end

local function statusTone(s)
  if HUD.isMuted(s.idx) then return T_OFF end
  if s.issue or (s.player and s.balanceOnly) then return T_WARN end
  if HUD.solo == s.idx and s.player then return T_ACC end
  if s.status == 'failed' then return T_BAD end
  if s.status == 'loading' then return T_WARN end
  if s.player then return T_OK end
  return T_OFF
end

local function pillState()
  if globalMute then return 'MUTED', T_BAD end
  if HUD.solo then return 'SOLO', T_ACC end
  local own = streams[0]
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

  -- minimize (–): the panel shrinks into the small MUSIC button
  local cx, cy = x2 - 34, y1 + 18
  ui.setCursor(vec2(cx, cy))
  if ui.invisibleButton('##cm_min', vec2(26, 28)) then setPanelMode(2) end
  local hov = ui.itemHovered()
  hand()
  if hov then ui.drawRectFilled(vec2(cx, cy), vec2(cx + 26, cy + 28), COL.btnHover, 6) end
  local c = vec2(cx + 13, cy + 14)
  ui.drawLine(vec2(c.x - 6, c.y + 3), vec2(c.x + 6, c.y + 3), hov and COL.text or COL.dim, 2)
end

-- ── tab bar
local TABS = { { 'music', 'Music' }, { 'songs', 'Songs' }, { 'mute', 'Mute' }, { 'settings', 'Settings' } }

-- IMC Cabin 5.3. Only the local driver emits CarMusic_v1.
do
local ok,why=pcall(function()
  local A=ac.StructItem
  local I=A.int32
  local b=ac.connect({A.key('IMC54_Cabin'),voice=I(),beat=I(),token=I(),host=I(),driver=I(),seat=I(),mask=I(),right=I(),stopped=I(),x=I(),y=I(),duck=I(),allow=I(),share=I(),u1=I(),u2=I(),u3=I(),u4=I(),
    cmd=I(),arg=I(),ticket=I(),seq=I(),wire=A.string(160),rx=I(),rxarg=I(),rxid=I(),rxwire=A.string(160)})

  local last=b.rxid
  local beat=b.beat
  local seen=-10
  -- Walk 5.5 forwards a payload only for op 1. This non-URL marker
  -- stays on the confirmed rider channel. Reject seeks for an old track.
  local function trackTag(s)
    local wire=HUD.wireUrl(s.url) or ''
    local n=0
    for i=1,#wire do n=(n*31+wire:byte(i))%10000019 end
    return tostring(n)
  end
  local grant,rights
  pcall(function()
    grant=ac.OnlineEvent({A.key('IMC_MusicSeek21'),tag=A.string(16),driver=I()},function(c,d)
      if not c or not HUD.cabin or b.seat<=0 or c.index~=b.host or c.sessionID~=b.driver or d.driver~=b.driver then return end
      rights={tag=d.tag,driver=b.driver,token=b.token,untilAt=now+5}
    end)
  end)
  function HUD.canSeek(s)
    if b.seat==0 then return HUD.driverSeek() end
    return s and rights and rights.token==b.token and rights.driver==b.driver and now<rights.untilAt and rights.tag==trackTag(s)
  end
  local function execute(op,wire,requester)
    if requester and not HUD.onBoard(requester) then return end
    if (op==3 or op==4 or (op==1 and wire:sub(1,6)=='!seek:')) and requester~=HUD.dj then return end
    local s=streams[0]
    if op==1 then
      local tag,ms=wire:match('^!seek:(%d+):(%d+)$')
      if tag then
        if s and s.seekable and s.dur and tag==trackTag(s) and #ms<=10 then seekOwn(tonumber(ms)/1000,requester) end
        return
      end
      local url=HUD.expandUrl(wire)
      if validUrl(url) and HUD.wireUrl(url) then playLink(url,requester) end
    elseif op==2 then
      if s then pauseOwn() elseif resumeUrl then playLink(resumeUrl) end
    elseif op==3 or op==4 then
      local delta=op==3 and -15 or 15
      if s and s.seekable and s.dur then seekOwn(streamPosition(s)+delta,requester)
      elseif not s and resumeDur then resumePos=math.max(0,math.min(resumeDur-1,(resumePos or 0)+delta)) end
    end
  end
  local lastMask,refresh='',0
  function HUD.cabinUpdate()
    if beat~=b.beat then beat=b.beat seen=now end
    local c=ac.getCar(b.host)
    HUD.cabin=beat>0 and now-seen<1 and c and c.isConnected and c.sessionID==b.driver and b or nil
    for i,id in pairs(HUD.privateStreams) do
      if not HUD.cabin or b.host~=i or b.driver~=id then
        HUD.privateStreams[i]=nil HUD.deferred[i]=nil dropStream(i)
      end
    end
    if not HUD.cabin then
      rights=nil
      if now-seen>2 and HUD.dj then
        if streams[0] then stopOwn(true) end
        HUD.dj,resumeUrl,resumePos,resumeDur=nil,nil,nil,nil
      end
      if HUD.private then
        HUD.pending=nil
        if streams[0] then stopOwn(true) end
        HUD.private=false
      end
      last=b.rxid
      if uiTab=='cabin' then uiTab='music' end
      return
    end
    if b.seat>0 then
      if streams[0] then stopOwn(true) end
      HUD.pending=nil HUD.private=false HUD.dj=nil
    else
      if HUD.dj and not HUD.onBoard(HUD.dj) then
        if streams[0] then stopOwn(true) end
        HUD.dj,resumeUrl,resumePos,resumeDur=nil,nil,nil,nil
      end
      local song=streams[0]
      if grant and HUD.dj and song and now>=(HUD.nextRights or 0) then
        HUD.nextRights=now+2
        pcall(grant,{tag=trackTag(song),driver=b.driver},false,HUD.dj)
      end
      local private=b.share==0
      local mask=table.concat({b.u1,b.u2,b.u3,b.u4},'/')
      if private~=not not HUD.private then
        HUD.private=private
        if private and musicEvent then musicEvent({cmd=2,offset=0,url=''},true) end
        sendState(true) refresh=now+3
      elseif lastMask~=mask or (private and now>=refresh) then
        sendState() refresh=now+3
      end
      lastMask=mask
    end
    if last~=b.rxid then
      last=b.rxid
      if b.host==0 and b.seat==0 and b.allow==1 and b.mask>0 then execute(b.rx,b.rxwire,b.rxarg) end
    end
  end
  local function command(op,arg,url)
    local wire=''
    if url then
      local problem=urlProblem(url)
      if problem then notify(problem) return end
      wire=HUD.wireUrl(url)
      if not wire then notify('Link too long to share') return end
    end
    if (op==3 or op==4) and not HUD.canSeek(streams[b.host]) then
      notify('Only the person who started this song can seek.') return
    end
    if op<10 and b.allow~=1 then return end
    if op<10 and b.seat==0 then
      execute(op,wire) return
    end

    b.ticket=b.token b.cmd=op b.arg=arg or 0 b.wire=wire b.seq=(b.seq+1)%10000000
  end
  HUD.route=command
  function HUD.cabinSeek(s,t)
    if not s or s~=streams[b.host] or not s.seekable or not s.dur then return end
    if not HUD.canSeek(s) then return end
    if b.seat==0 then seekOwn(t) return end
    if b.allow~=1 then return end
    b.ticket,b.cmd,b.arg=b.token,1,0
    b.wire='!seek:'..trackTag(s)..':'..math.floor(math.max(0,math.min(s.dur,t))*1000)
    b.seq=(b.seq+1)%10000000
  end
  local function occupied(n)
    return n==0 or math.floor(b.mask/2^(n-1))%2==1
  end
  local names={[0]='Driver','Front','Left','Mid','Right'}
  local red,grey=rgbm(.78,.15,.19,1),rgbm(.24,.27,.32,1)
  local function seats()
    local count=1
    for i=1,4 do if occupied(i) then count=count+1 end end
    cardBegin('imcSeats','SEATS',count==5 and 'FULL' or count..' / 5',count==5 and T_BAD or T_ACC)
    local size=math.min(54,math.floor((IW-24)/3))
    local y=ui.getCursorY()
    local function seat(n,col,row)
      local x=IX+IW*.5+(col-1)*(size+9)-size*.5
      local p=vec2(x,y+row*(size+8))
      local q=p+vec2(size,size)
      ui.setCursor(p)
      local clicked=ui.invisibleButton('##seat52_'..n,vec2(size,size))
      local taken=occupied(n)
      if not taken and b.seat>0 then
        hand()
        if clicked then
          if b.stopped==1 then command(11,n) else notify('Stop before changing seats') end
        end
      end
      ui.drawRectFilled(p,q,taken and red or grey,8)
      if n==b.seat then ui.drawRect(p,q,COL.white,8,ui.CornerFlags.All,2) end
      ui.drawTextClipped(n==b.seat and 'YOU' or names[n],p,q,COL.white,ALIGN_C,true)
    end
    seat(b.right==1 and 1 or 0,0,0)
    seat(b.right==1 and 0 or 1,2,0)
    for n=2,4 do seat(n,n-2,1) end
    ui.setCursor(vec2(IX,y+2*size+14))
    textRow('Grey = free    /    Red = taken',COL.dim,ui.Font.Small)
    if b.seat==0 and b.mask>0 then
      if b.stopped==1 then
        for n=1,4 do
          local id=b['u'..n]
          if id>=0 then
            local key=n*256+id
            local confirm=HUD.kickKey==key and now<(HUD.kickUntil or 0) and HUD.kickToken==b.token
            local name='ID '..id
            for j=1,ac.getSim().carsCount-1 do
              local c=ac.getCar(j)
              if c and c.isConnected and c.sessionID==id then name=driverName(j) break end
            end
            if button('##kick'..key,(confirm and 'Confirm kick' or 'Kick')..'  /  '..names[n]..'  /  '..name,IX,IW,26,'danger') then
              if confirm then command(14,key) HUD.kickKey=nil
              else HUD.kickKey,HUD.kickUntil,HUD.kickToken=key,now+3,b.token end
            end
          end
        end
      else HUD.kickKey=nil textRow('Stop to remove passengers.',COL.dim,ui.Font.Small) end
    end
    if b.seat>0 then
      textRow(b.stopped==1 and 'Select an empty seat' or 'Seat changes at a stop only',COL.text,ui.Font.Small)
      local function adjust(title,id,value,limit)
        local v,active,done=slider('##seatAxis'..id,value,-limit,limit,function(t)return string.format('%s   %+.0f cm',title,t)end,IX,IW)
        if active or done then command(id,math.floor(v+.5)) end
      end
      adjust('Left / Right',12,b.x,18)
      adjust('Down / Up',13,b.y,22)
    end
    cardEnd()
  end
  local box=''
  function HUD.cabinTab()
    if not HUD.cabin then return end
    local s=streams[b.host]
    cardBegin('imcStereo','CABIN MUSIC',s and fmtTime(streamPosition(s)) or 'IDLE',T_ACC)
    textRow(driverName(b.host),COL.dim,ui.Font.Small)
    textRow(s and trackName(s.url) or 'Paused or idle',COL.text)
    local paused=not s and b.seat==0 and resumeUrl and resumeDur and resumeUrl
    local track=s or paused
    local dur=s and s.seekable and s.dur or paused and resumeDur
    local position=s and streamPosition(s) or resumePos or 0
    local y=ui.getCursorY()
    local f,drag,released=HUD.seekBar('##cabSeek',dur and math.min(1,math.max(0,position/dur)) or 0,
      IX,y,IW,dur and HUD.canSeek(s))
    ui.setCursor(vec2(IX,y+23))
    if dur then
      textRow(fmtTime(f*dur)..' / '..fmtTime(dur),drag and ACC or COL.dim,ui.Font.Small)
      if released and HUD.dragTrack==track then
        if paused then resumePos=math.min(released*dur,math.max(0,dur-1))
        else HUD.cabinSeek(s,released*dur) end
      end
    end
    if dur and not HUD.canSeek(s) then textRow('Seek locked to the song starter',COL.dim,ui.Font.Small) end
    if drag and not HUD.dragTrack then HUD.dragTrack=track elseif not drag then HUD.dragTrack=nil end
    local rv, rvActive, rvDone = slider('##reverb54', HUD.rv.amount, 0, 100,
      function(x) return 'Cabin reverb  ' .. math.floor(x + 0.5) .. '%' end, IX, IW, T_ACC)
    if rvDone then HUD.rv.set(rv) elseif rvActive then HUD.rv.amount = math.floor(rv + 0.5) end -- save on release only
    HUD.bassControl("cab")
    textRow(HUD.rv.label(s), COL.dim, ui.Font.Small)
    if button('##guest53','Share Music with Others   /   '..(b.share==1 and 'ON' or 'OFF'),IX,IW,27,'accent') then command(10,1-b.share) end
    do
      local function row(items)
        local y=ui.getCursorY()
        local w=(IW-5*(#items-1))/#items
        for i,k in ipairs(items) do
          ui.setCursor(vec2(IX,y))
          if button('##cab52'..k[1],k[1],IX+(w+5)*(i-1),w,27,'normal') then k[2]() end
        end
        ui.setCursor(vec2(IX,y+32))
      end
      row({{'-15s',function()command(3)end},{'Play / Pause',function()command(2)end},{'+15s',function()command(4)end}})
      textRow('Direct audio link',COL.dim,ui.Font.Small)
      ui.setCursorX(IX) ui.setNextItemWidth(IW)
      box=ui.inputText('##imc52url',box) or box
      if button('##play52','Play on this car',IX,IW,28,'accent') then command(1,0,box:match('^%s*(.-)%s*$')) end
      if #HUD.favs>0 then
        local function step(d)
          local i=s and HUD.favIndex(s.url) or nil
          command(1,0,HUD.favs[i and (i-1+d)%#HUD.favs+1 or (d>0 and 1 or #HUD.favs)])
        end
        row({{'Prev saved',function()step(-1)end},{'Next saved',function()step(1)end}})
      end
    end
    cardEnd()
    seats()
    cardBegin('imcSaved','MY PLAYLIST')
    HUD.listPicker('cab',IX,IW)
    local first,last,results=HUD.pageRange('cab')
    for row=first,last do
        local i=results[row]
        local u=HUD.favs[i]
        if button('##cabFav'..i,trackName(u),IX,IW,26,'normal') then command(1,0,u) end
    end
    cardEnd()
  end
end)
if not ok then ac.log('Optional IMC Cabin: '..tostring(why)) end
end

-- Cabin Music tab: while you share a car. Passenger (seat > 0), or driver (seat 0) with somebody on board
function HUD.riding() return HUD.cabin ~= nil and (HUD.cabin.seat > 0 or HUD.cabin.mask > 0) end

local function drawTabs(W, count, y)
  local riding = HUD.riding()
  if riding then TABS[5]=TABS[5] or {'cabin','Cabin Music'} TABS[5][2]=W>=400 and 'Cabin Music' or 'Cabin' else TABS[5]=nil end
  local x = PAD
  local padX = LAY.narrow and 16 or 24
  for i = 1, #TABS do
    local key, name = TABS[i][1], TABS[i][2]
    if key == 'mute' and count > 0 then name = name .. '  ' .. count end
    if riding then
      if key=='mute' then name='Mute' elseif key=='settings' and W<390 then name='Setup' end
    end
    local w = riding and ((W-2*PAD-16)*(i==5 and .29 or .1775)) or textW(name)+padX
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

-- ── v0.10: player HUD (the card in the Music tab). Everything is drawn with the same primitives as the rest of the panel.
HUD.off = rgbm(1, 1, 1, 0.22) -- colour of a button that has nothing to do right now

-- heart outline, right half, normalised (x = -1..1, y down). The left half is the mirror image.
HUD.heart = {}
for i = 0, 16 do
  local t = math.pi * i / 16
  local x = 16 * math.sin(t) ^ 3
  local y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
  HUD.heart[#HUD.heart + 1] = { x / 16, -(y + 2.5) / 16 }
end

function HUD.heartIcon(cx, cy, r, filled, col)
  local pts = HUD.heart
  local n = #pts
  if filled then -- two convex halves
    for i = 1, n do ui.pathLineTo(vec2(cx + pts[i][1] * r, cy + pts[i][2] * r)) end
    ui.pathFillConvex(col)
    for i = 1, n do ui.pathLineTo(vec2(cx - pts[i][1] * r, cy + pts[i][2] * r)) end
    ui.pathFillConvex(col)
  else
    for i = 1, n - 1 do
      local a, b = pts[i], pts[i + 1]
      ui.drawLine(vec2(cx + a[1] * r, cy + a[2] * r), vec2(cx + b[1] * r, cy + b[2] * r), col, 1.6)
      ui.drawLine(vec2(cx - a[1] * r, cy + a[2] * r), vec2(cx - b[1] * r, cy + b[2] * r), col, 1.6)
    end
  end
end

-- play / pause / prev / next / repeat symbols, centred on cx, cy. s = half size.
function HUD.icon(kind, cx, cy, s, col)
  if kind == 'play' then
    ui.pathLineTo(vec2(cx - s * 0.38, cy - s * 0.55))
    ui.pathLineTo(vec2(cx - s * 0.38, cy + s * 0.55))
    ui.pathLineTo(vec2(cx + s * 0.58, cy))
    ui.pathFillConvex(col)
  elseif kind == 'pause' then
    ui.drawRectFilled(vec2(cx - s * 0.46, cy - s * 0.55), vec2(cx - s * 0.12, cy + s * 0.55), col, 1.5)
    ui.drawRectFilled(vec2(cx + s * 0.12, cy - s * 0.55), vec2(cx + s * 0.46, cy + s * 0.55), col, 1.5)
  elseif kind == 'prev' then
    ui.drawRectFilled(vec2(cx - s * 0.58, cy - s * 0.5), vec2(cx - s * 0.38, cy + s * 0.5), col, 1)
    ui.pathLineTo(vec2(cx + s * 0.58, cy - s * 0.5))
    ui.pathLineTo(vec2(cx + s * 0.58, cy + s * 0.5))
    ui.pathLineTo(vec2(cx - s * 0.26, cy))
    ui.pathFillConvex(col)
  elseif kind == 'next' then
    ui.drawRectFilled(vec2(cx + s * 0.38, cy - s * 0.5), vec2(cx + s * 0.58, cy + s * 0.5), col, 1)
    ui.pathLineTo(vec2(cx - s * 0.58, cy - s * 0.5))
    ui.pathLineTo(vec2(cx - s * 0.58, cy + s * 0.5))
    ui.pathLineTo(vec2(cx + s * 0.26, cy))
    ui.pathFillConvex(col)
  else -- repeat: a rounded loop with an arrow head on the top (pointing right) and on the bottom (pointing left)
    local w, h = s, s * 0.62
    ui.drawRect(vec2(cx - w, cy - h), vec2(cx + w, cy + h), col, h * 0.8, ui.CornerFlags.All, 1.6)
    ui.pathLineTo(vec2(cx + 1, cy - h - 3.5)); ui.pathLineTo(vec2(cx + 1, cy - h + 3.5)); ui.pathLineTo(vec2(cx + 6, cy - h))
    ui.pathFillConvex(col)
    ui.pathLineTo(vec2(cx - 1, cy + h - 3.5)); ui.pathLineTo(vec2(cx - 1, cy + h + 3.5)); ui.pathLineTo(vec2(cx - 6, cy + h))
    ui.pathFillConvex(col)
  end
end

-- invisible button centred on cx, cy. returns: clicked, hovered
function HUD.hit(id, cx, cy, w, h)
  ui.setCursor(vec2(cx - w / 2, cy - h / 2))
  local clicked = ui.invisibleButton(id, vec2(w, h))
  local hov = ui.itemHovered()
  if hov then ui.setMouseCursor(ui.MouseCursor.Hand) end
  return clicked, hov
end

-- the time bar with a drag point. frac = 0..1. Returns: shown fraction, dragging?, fraction at release (or nil).
-- enabled == false: just a flat line (live streams, nothing loaded)
function HUD.seekBar(id, frac, x, y, w, enabled)
  ui.setCursor(vec2(x, y))
  ui.invisibleButton(id, vec2(w, 22))
  local hov, act = ui.itemHovered(), ui.itemActive()
  local released
  if enabled then
    if hov or act then ui.setMouseCursor(ui.MouseCursor.Hand) end
    if act then
      dragVal[id] = math.max(0, math.min(1, (ui.mouseLocalPos().x - x) / w))
    elseif dragVal[id] then
      released, dragVal[id] = dragVal[id], nil
    end
  else
    dragVal[id] = nil
  end
  local dragging = dragVal[id] ~= nil
  local f = dragVal[id] or released or frac or 0
  local cy = y + 11
  ui.drawRectFilled(vec2(x, cy - 2), vec2(x + w, cy + 2), COL.line, 2)
  if f > 0 then ui.drawRectFilled(vec2(x, cy - 2), vec2(x + w * f, cy + 2), ACC, 2) end
  if enabled then ui.drawCircleFilled(vec2(x + w * f, cy), (act or hov) and 7 or 5.5, COL.white, 16) end
  return f, dragging, released
end

function HUD.draw(own)
  local p = ui.getCursor()
  local W = CW
  local x0, x1 = p.x + 16, p.x + W - 16
  local stacked = W < 360 -- narrow panel: title on top, buttons below it
  local top = p.y + 16
  local cy, cx0, tw, barY
  if stacked then
    tw, cy, cx0, barY = x1 - x0, top + 75, p.x + (W - 182) / 2, top + 106
  else
    cx0 = x1 - 182
    tw, cy, barY = cx0 - 12 - x0, top + 22, top + 54
  end
  local h = barY - p.y + 48
  local box2 = vec2(p.x + W, p.y + h)
  ui.drawRectFilled(p, box2, COL.card, 14)
  ui.drawRect(p, box2, COL.edge, 14, ui.CornerFlags.All, 1)

  -- what is shown: the song we play, or the one we paused / that just ended
  local url = own and own.url or resumeUrl
  local title, titleCol, sub, subCol = 'No song playing', COL.dim, 'Paste a link below, then press play', COL.dim
  if url then
    if url ~= HUD.nameUrl then
      HUD.nameUrl, HUD.name, HUD.host = url, trackName(url), url:match('^https?://([^/%?#:]+)') or ''
    end
    title, titleCol, sub = HUD.name, COL.text, HUD.host
    if own then
      if HUD.solo and HUD.solo ~= 0 and not globalMute then sub, subCol = 'Solo: you only hear ' .. driverName(HUD.solo), T_WARN.fg
      elseif HUD.isMuted(0) then sub, subCol = 'Muted (only for you)', T_WARN.fg
      elseif own.status == 'failed' then sub, subCol = 'Could not load this link', T_BAD.fg
      elseif own.player and not own.loaded then sub, subCol = 'Loading...', T_WARN.fg end -- v0.14: only while a player really is loading
    else
      sub, subCol = 'Paused  -  ' .. sub, T_WARN.fg
    end
  end
  ui.pushFont(ui.Font.Title)
  ui.drawTextClipped(title, vec2(x0, top - 2), vec2(x0 + tw, top + 26), titleCol, ALIGN_L, true)
  ui.popFont()
  ui.pushFont(ui.Font.Small)
  ui.drawTextClipped(sub, vec2(x0, top + 26), vec2(x0 + tw, top + 44), subCol, ALIGN_L, true)
  ui.popFont()

  -- progress
  local pos, dur, live = 0, nil, false
  if own then
    pos = streamPosition(own)
    if own.dur and own.seekable then dur = own.dur end
    live = own.loaded and own.seekable == false
  elseif resumeUrl then
    pos, dur = resumePos or 0, resumeDur
  end
  if dur then pos = math.max(0, math.min(pos, dur)) end
  local f, dragging, rel = HUD.seekBar('##cm_seek', dur and pos / dur or 0, x0, barY, x1 - x0, dur ~= nil and HUD.driverSeek())
  if rel and dur and HUD.driverSeek() then
    if own then seekOwn(rel * dur) else resumePos = rel * dur end
  end
  ui.pushFont(ui.Font.Small)
  ui.drawTextClipped(fmtTime(dragging and dur and f * dur or pos), vec2(x0, barY + 22), vec2(x0 + 70, barY + 40), COL.dim, ALIGN_L, false)
  ui.drawTextClipped(dur and fmtTime(dur) or (live and 'LIVE' or '0:00'), vec2(x1 - 70, barY + 22), vec2(x1, barY + 40), COL.dim, ALIGN_R, false)
  ui.popFont()

  -- buttons: heart | previous | play-pause | next | repeat
  local c1, c2, c3, c4, c5 = cx0 + 15, cx0 + 49, cx0 + 91, cx0 + 133, cx0 + 167
  local liked = url and HUD.favIndex(url)

  local clk, hov = HUD.hit('##cm_heart', c1, cy, 30, 30)
  if hov then ui.drawCircleFilled(vec2(c1, cy), 15, COL.btnHover, 20) end
  HUD.heartIcon(c1, cy, 8.5, liked ~= nil and liked ~= false, liked and ACC or (not url and HUD.off) or (hov and COL.text or COL.dim))
  if clk then HUD.toggleFav() end

  clk, hov = HUD.hit('##cm_prev', c2, cy, 30, 30)
  if hov then ui.drawCircleFilled(vec2(c2, cy), 15, COL.btnHover, 20) end
  HUD.icon('prev', c2, cy, 7.5, url and (hov and COL.white or COL.text) or HUD.off)
  if clk then HUD.prevSong() end

  clk, hov = HUD.hit('##cm_pp', c3, cy, 46, 46)
  local act = ui.itemActive()
  ui.drawCircleFilled(vec2(c3, cy), 22, act and ACC_DOWN or hov and ACC_HOVER or ACC, 32)
  HUD.icon((own and not HUD.boxNew()) and 'pause' or 'play', c3, cy, 10, ONACC)
  if clk then HUD.playPause() end

  clk, hov = HUD.hit('##cm_next', c4, cy, 30, 30)
  local hasFavs = #HUD.favs > 0
  if hov then ui.drawCircleFilled(vec2(c4, cy), 15, COL.btnHover, 20) end
  HUD.icon('next', c4, cy, 7.5, hasFavs and (hov and COL.white or COL.text) or HUD.off)
  if clk then HUD.nextSong() end

  clk, hov = HUD.hit('##cm_rep', c5, cy, 30, 30)
  if HUD.repeatOn then ui.drawCircleFilled(vec2(c5, cy), 15, T_ACC.soft, 20)
  elseif hov then ui.drawCircleFilled(vec2(c5, cy), 15, COL.btnHover, 20) end
  HUD.icon('repeat', c5, cy, 8, HUD.repeatOn and ACC or (hov and COL.text or COL.dim))
  if clk then HUD.toggleRepeat() end

  ui.setCursor(vec2(p.x, p.y + h))
  ui.dummy(vec2(CW, 8))
end

-- v0.12: the little tick box (solo) on a player's name. Returns true when clicked.
function HUD.tick(id, x, y, on)
  ui.setCursor(vec2(x, y))
  local clicked = ui.invisibleButton(id, vec2(20, 20))
  local hov = ui.itemHovered()
  if hov then ui.setMouseCursor(ui.MouseCursor.Hand) end
  local a, b = vec2(x, y), vec2(x + 20, y + 20)
  ui.drawRectFilled(a, b, on and ACC or (hov and COL.btnHover or COL.card), 5)
  ui.drawRect(a, b, on and ACC or COL.edge, 5, ui.CornerFlags.All, 1.5)
  if on then
    ui.drawLine(vec2(x + 5, y + 10.5), vec2(x + 8.7, y + 14.2), ONACC, 2.2)
    ui.drawLine(vec2(x + 8.7, y + 14.2), vec2(x + 15.2, y + 6), ONACC, 2.2)
  end
  return clicked
end

-- ── Music tab
local function drawMusicTab(own, count)
  if LAY.hints then
    textRow('Paste a direct audio link. Everyone near your car hears it.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  -- v0.10: the player HUD (replaces the LIVE tiles and the NOW PLAYING card)
  HUD.draw(own)
  if LAY.hints then
    textRow('Heart saves to your Songs tab. Next / Prev use that list.', COL.dim, ui.Font.Small, 16)
    gap(4)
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
    ui.drawTextClipped('Paste a direct audio link here  (Ctrl+V)', vec2(IX + 15, p.y), vec2(IX + inW - 12, p.y + ih), COL.dim, ALIGN_L, true)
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
  if enter == true then HUD.playBox() end -- Enter plays the link (the round play button in the HUD does too)
  gap(2)
  -- live check of what is in the box (only once you stopped typing); otherwise the grey hint
  local trimmed = (uiText or ''):match('^%s*(.-)%s*$')
  local prob = (trimmed ~= '' and not typing) and urlProblem(trimmed) or nil
  if prob then
    textRow(prob, T_BAD.fg, ui.Font.Small, 16)
  elseif LAY.hints then
    textRow('Press Enter or play. Direct mp3 / aac / radio links only.', COL.dim, ui.Font.Small, 16)
  end
  cardEnd()

  -- v0.6: the badge also shows where the game thinks your camera is (handy to check the cockpit / outside mix)
  local zone, zoneTone
  if globalMute then zone, zoneTone = 'ALL MUTED', T_BAD
  elseif SND.mix then
    if SND.camCar ~= nil then zone, zoneTone = 'COCKPIT', T_ACC else zone, zoneTone = 'OUTSIDE', T_OFF end
  end
  cardBegin('vol', 'VOLUME', zone, zoneTone)
  local v, _, vrel = slider('##cm_vol', masterVolume * 100, 0, 100, function(x) return string.format('%d%%', math.floor(x + 0.5)) end, IX, IW, T_ACC)
  if math.abs(v - masterVolume * 100) > 0.01 then setMasterVolume(v, false) end
  if vrel then setMasterVolume(vrel) end -- saved once, when the mouse is released
  if LAY.hints then
    textRow('Your volume for all car music. Only you hear the change.', COL.dim, ui.Font.Small, 16)
  end
  cardEnd()

  if HUD.keyNext and HUD.keyPrev then
    cardBegin('keys', 'SHORTCUTS', nil, T_INFO)
    for _, row in ipairs({ { 'Next song', HUD.keyNext }, { 'Previous song', HUD.keyPrev } }) do
      textRow(row[1], COL.text, ui.Font.Small, 16)
      ui.setCursorX(IX)
      row[2]:control(vec2(IW, 28))
      gap(4)
    end
    cardEnd()
  end
end

-- ── Mute tab
local function drawMuteTab(count)
  if LAY.hints then
    textRow('Mute or turn down other cars\' music. Only changes what you hear.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  cardBegin('master', 'MASTER', globalMute and 'MUTED' or (HUD.solo and 'SOLO' or 'ON'), globalMute and T_BAD or (HUD.solo and T_ACC or T_OK))
  if toggle('##cm_muteall', 'Mute all car music', globalMute, IX, IW) then globalMute = not globalMute end
  if HUD.solo and not globalMute then
    textRow('Hearing only ' .. driverName(HUD.solo) .. '. Untick the name to hear all.', T_ACC.fg, ui.Font.Small, 16)
  end
  cardEnd()

  cardBegin('cars', 'CARS PLAYING', count == 1 and '1 car' or (count .. ' cars'), count > 0 and T_ACC or T_OFF)
  if count == 0 then
    textRow('Nobody is playing music right now.', COL.dim, nil, 20)
  else
    if LAY.hints then
      textRow('Tick a name to hear only that player, from anywhere.', COL.dim, ui.Font.Small, 16)
      gap(2)
    end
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
      ui.drawTextClipped(string.format('%s%s', driverName(idx), idx == 0 and '  (you)' or ''), vec2(p.x + 36, p.y + 7),
        vec2(p2.x - pw - 18, p.y + 29), COL.text, ALIGN_L, true)
      if HUD.tick('##solo' .. idx, p.x + 10, p.y + 8, HUD.solo == idx) then HUD.toggleSolo(idx) end -- v0.12: solo tick
      s.name = s.name or trackName(s.url)
      ui.pushFont(ui.Font.Small)
      local dist = c and string.format('ID %d  -  %d m', idx, math.floor(c.position:distance(listener))) or ('ID ' .. idx)
      local dw = ui.measureText(dist).x + 4
      if not LAY.narrow then ui.drawTextClipped(s.name, vec2(p.x + 10, p.y + 30), vec2(p2.x - dw - 16, p.y + 48), COL.dim, ALIGN_L, true) end
      ui.drawTextClipped(dist, vec2(p2.x - dw - 10, p.y + 30), vec2(p2.x - 10, p.y + 48), COL.dim, ALIGN_R, false)
      ui.popFont()

      ui.setCursor(vec2(p.x + 10, p.y + 54))
      local muted = mutedCars[idx] and true or false
      if toggle('##mute' .. idx, 'Mute', muted, p.x + 10, 84) then HUD.setMute(idx, not muted) end
      ui.sameLine(0, 0)
      local g, _, grel = slider('##gain' .. idx, carGain[idx] * 100, 0, 100,
        function(x) return string.format('%d%%', math.floor(x + 0.5)) end, p.x + 102, IW - 112, T_ACC)
      if math.abs(g - carGain[idx] * 100) > 0.01 then HUD.setGain(idx, g / 100) end
      if grel then HUD.saveGains() end -- v0.12: saved once, when the mouse is released

      ui.setCursor(vec2(IX, p2.y + 6))
      ui.dummy(vec2(IW, 0))
    end
  end
  cardEnd()
end

-- ── Songs tab (v0.15)
-- title + host of a link, cached (the text is built once, not every frame)
function HUD.titleOf(url)
  local t = HUD.titles[url]
  if not t then
    HUD.titleN = (HUD.titleN or 0) + 1
    if HUD.titleN > 200 then HUD.titles, HUD.titleN = {}, 1 end -- keep the cache small
    t = { trackName(url), url:match('^https?://([^/%?#:]+)') or '' }
    HUD.titles[url] = t
  end
  return t[1], t[2]
end

function HUD.favChars()
  local n = 0
  for i = 1, #HUD.favs do n = n + #HUD.favs[i] + 1 end
  return n
end

function HUD.addSong(text)
  local u = (text or ''):match('^%s*(.-)%s*$')
  local prob = urlProblem(u)
  if prob then notify('Link rejected: ' .. prob) return false end
  if HUD.favIndex(u) then notify('That song is already in your list.') return false end
  if #HUD.favs >= HUD.max or HUD.favChars() + #u + 1 > HUD.maxChars then
    notify('Your list is full (' .. HUD.max .. ' songs). Delete one first.')
    return false
  end
  HUD.favs[#HUD.favs + 1] = u
  HUD.query=""
  HUD.page=math.ceil(#HUD.favs/15)
  HUD.dead[u] = nil
  HUD.editIdx = nil
  HUD.saveFavs()
  notify('Added: ' .. HUD.titleOf(u))
  return true
end

function HUD.deleteSong(i)
  local u = HUD.favs[i]
  if not u then return end
  table.remove(HUD.favs, i)
  HUD.editIdx = nil
  HUD.saveFavs()
  notify('Removed: ' .. HUD.titleOf(u))
end

function HUD.startEdit(i)
  HUD.editIdx, HUD.editText, HUD.editFocus = i, HUD.favs[i] or '', true
end

function HUD.saveEdit()
  local i = HUD.editIdx
  local old = i and HUD.favs[i]
  if not old then HUD.editIdx = nil return end
  local u = (HUD.editText or ''):match('^%s*(.-)%s*$')
  if u == old then HUD.editIdx = nil return end
  local prob = urlProblem(u)
  if prob then notify('Link rejected: ' .. prob) return end
  local dup = HUD.favIndex(u)
  if dup and dup ~= i then notify('That link is already in your list.') return end
  if HUD.favChars() - #old + #u > HUD.maxChars then notify('Your list is too long to save this link.') return end
  HUD.favs[i] = u
  HUD.dead[old], HUD.dead[u] = nil, nil
  HUD.editIdx = nil
  HUD.saveFavs()
  notify('Link updated.')
end

-- play from the list: the song that is paused / playing right now continues, any other starts from the beginning
function HUD.selectSong(i)
  local u = HUD.favs[i]
  if not u then return end
  if streams[0] and streams[0].url == u then HUD.restart()
  elseif not streams[0] and resumeUrl == u then playLink(u)
  else HUD.playFav(i) end
end

-- text box in the style of the link box. Returns: text, enter pressed, typing, box height
function HUD.urlInput(id, text, x, y, w, padY, focus)
  ui.setCursor(vec2(x, y))
  ui.pushStyleColor(ui.StyleColor.FrameBg, COL.inner)
  ui.pushStyleColor(ui.StyleColor.FrameBgHovered, COL.innerHi)
  ui.pushStyleColor(ui.StyleColor.FrameBgActive, COL.innerHi)
  ui.pushStyleColor(ui.StyleColor.Border, COL.edge)
  ui.pushStyleVar(ui.StyleVar.FrameRounding, 10)
  ui.pushStyleVar(ui.StyleVar.FrameBorderSize, 1)
  ui.pushStyleVar(ui.StyleVar.FramePadding, vec2(14, padY or 11))
  if focus then pcall(ui.setKeyboardFocusHere, 0) end
  ui.setNextItemWidth(w)
  local txt, _, enter = ui.inputText(id, text)
  local typing = ui.itemActive()
  local ih = 40
  local okS, r1, r2 = pcall(ui.itemRect)
  if okS and r1 and r2 and tonumber(r1.y) and tonumber(r2.y) and r2.y - r1.y > 20 then ih = r2.y - r1.y end
  ui.popStyleVar(3)
  ui.popStyleColor(4)
  if typing then ui.drawRect(vec2(x, y), vec2(x + w, y + ih), ACC, 10, ui.CornerFlags.All, 1.5) end
  return (type(txt) == 'string') and txt or text, enter == true, typing, ih
end

-- pencil / bin / check / cross symbols, centred on cx, cy
function HUD.songIcon(kind, cx, cy, col)
  if kind == 'edit' then
    ui.drawLine(vec2(cx - 2.6, cy + 2.6), vec2(cx + 4.6, cy - 4.6), col, 3.4)
    ui.pathLineTo(vec2(cx - 6, cy + 6)); ui.pathLineTo(vec2(cx - 1.8, cy + 4.2)); ui.pathLineTo(vec2(cx - 4.2, cy + 1.8))
    ui.pathFillConvex(col)
  elseif kind == 'delete' then
    ui.drawLine(vec2(cx - 6, cy - 3.5), vec2(cx + 6, cy - 3.5), col, 1.8)
    ui.drawLine(vec2(cx - 2, cy - 6), vec2(cx + 2, cy - 6), col, 1.8)
    ui.drawRect(vec2(cx - 4.5, cy - 2.5), vec2(cx + 4.5, cy + 6.5), col, 1.5, ui.CornerFlags.All, 1.6)
    ui.drawLine(vec2(cx - 1.5, cy), vec2(cx - 1.5, cy + 4), col, 1.3)
    ui.drawLine(vec2(cx + 1.5, cy), vec2(cx + 1.5, cy + 4), col, 1.3)
  elseif kind == 'ok' then
    ui.drawLine(vec2(cx - 5.5, cy + 0.5), vec2(cx - 1.8, cy + 4.2), col, 2.2)
    ui.drawLine(vec2(cx - 1.8, cy + 4.2), vec2(cx + 5.5, cy - 4.5), col, 2.2)
  else -- cancel
    ui.drawLine(vec2(cx - 4.5, cy - 4.5), vec2(cx + 4.5, cy + 4.5), col, 1.9)
    ui.drawLine(vec2(cx - 4.5, cy + 4.5), vec2(cx + 4.5, cy - 4.5), col, 1.9)
  end
end

-- one song of the list. Returns what was asked: 'play' | 'edit' | 'delete' | 'ok' | 'cancel' | nil
function HUD.songRow(i, url, cur)
  local h = 54
  local x, y = IX, ui.getCursorY()
  local p, p2 = vec2(x, y), vec2(x + IW, y + h)
  local cyc = y + h / 2
  local c1, c2 = p2.x - 51, p2.x - 17 -- centres of the two 34 px icon zones on the right
  local action
  if HUD.editIdx == i then
    -- edit mode: the link in a text box, check (save) and cross (cancel)
    ui.drawRectFilled(p, p2, COL.inner, 8)
    ui.drawRect(p, p2, ACC, 8, ui.CornerFlags.All, 1.5)
    local txt, enter, _, ih = HUD.urlInput('##cm_songedit', HUD.editText, x + 7, y + (h - 40) / 2, IW - 68 - 14, 9, HUD.editFocus)
    HUD.editFocus = false
    HUD.editText = txt
    local okClk, okHov = HUD.hit('##songok' .. i, c1, cyc, 34, 34)
    if okHov then ui.drawCircleFilled(vec2(c1, cyc), 13, T_OK.soft, 20) end
    HUD.songIcon('ok', c1, cyc, okHov and T_OK.fg or COL.text)
    local xClk, xHov = HUD.hit('##songcancel' .. i, c2, cyc, 34, 34)
    if xHov then ui.drawCircleFilled(vec2(c2, cyc), 13, COL.btnHover, 20) end
    HUD.songIcon('cancel', c2, cyc, xHov and COL.text or COL.dim)
    if okClk or enter then action = 'ok' elseif xClk then action = 'cancel' end
  else
    -- normal mode. The click areas do not overlap: song | edit | delete
    ui.setCursor(p)
    local playClk = ui.invisibleButton('##song' .. i, vec2(IW - 68, h))
    local hovA = ui.itemHovered()
    local edClk, hovE = HUD.hit('##songedit' .. i, c1, cyc, 34, h)
    local delClk, hovD = HUD.hit('##songdel' .. i, c2, cyc, 34, h)
    local hov = hovA or hovE or hovD
    local isCur = url == cur
    ui.drawRectFilled(p, p2, hov and COL.innerHi or COL.inner, 8)
    ui.drawRect(p, p2, isCur and ACC or (hov and COL.edgeHi or COL.edge), 8, ui.CornerFlags.All, isCur and 1.5 or 1)
    if isCur then ui.drawRectFilled(vec2(x + 6, y + 13), vec2(x + 9, y + h - 13), ACC, 1) end
    local title, host = HUD.titleOf(url)
    local dead = HUD.isDead(url)
    ui.drawTextClipped(title, vec2(x + 17, y + 7), vec2(p2.x - 88, y + 30), dead and COL.dim or COL.text, ALIGN_L, true)
    ui.pushFont(ui.Font.Small)
    ui.drawTextClipped(host, vec2(x + 17, y + 30), vec2(p2.x - 88, y + 48), COL.dim, ALIGN_L, true)
    ui.popFont()
    if hov then
      -- the two icons only show while the mouse is on the song
      if hovE then ui.drawCircleFilled(vec2(c1, cyc), 13, T_ACC.soft, 20) end
      HUD.songIcon('edit', c1, cyc, hovE and ACC or COL.text)
      if hovD then ui.drawCircleFilled(vec2(c2, cyc), 13, T_BAD.soft, 20) end
      HUD.songIcon('delete', c2, cyc, hovD and T_BAD.fg or COL.text)
    else
      local label, tone
      if isCur and streams[0] then label, tone = 'playing', T_OK
      elseif isCur then label, tone = 'paused', T_WARN
      elseif dead then label, tone = 'failed', T_BAD end
      if label then
        local pw = pillWidth(label)
        drawPill(p2.x - 12 - pw, y + (h - 22) / 2, label, tone, pw)
      end
    end
    if edClk then action = 'edit' elseif delClk then action = 'delete' elseif playClk then action = 'play' end
  end
  ui.setCursor(vec2(IX, y + h + 6))
  ui.dummy(vec2(IW, 1))
  return action
end

-- Keep original indices for edits, deletion and playback in filtered results.
function HUD.fold(txt)
  return (txt:lower():gsub('ي','ی'):gsub('ك','ک'):gsub('‌',' '):gsub('[_+%-]',' '):gsub('%s+',' '))
end
function HUD.filtered(query)
  if HUD.results and HUD.query==query then return HUD.results end
  if HUD.query~=query then HUD.page,HUD.editIdx,HUD.editFocus=1,nil,false end
  HUD.query=query
  local keys=HUD.searchKeys or {}
  HUD.searchKeys=keys
  local words,found={},{}
  for w in HUD.fold(query):gmatch('%S+') do words[#words+1]=w end
  for i,u in ipairs(HUD.favs) do
    local include=true
    if #words>0 then
      if not keys[i] then keys[i]=HUD.fold(trackName(u)..' '..u) end
      for _,w in ipairs(words) do if not keys[i]:find(w,1,true) then include=false break end end
    end
    if include then found[#found+1]=i end
  end
  HUD.results=found
  return found
end
function HUD.pageRange(tag)
  local top=ui.getCursorY()
  local query,_,typing,h=HUD.urlInput('##find'..tag,HUD.query,IX,top,IW-58,6)
  if query=='' and not typing then
    ui.drawTextClipped('Search by name or link',vec2(IX+13,top),vec2(IX+IW-62,top+h),COL.dim,ALIGN_L,true)
  end
  ui.setCursor(vec2(IX,top))
  if button('##clearFind'..tag,'Clear',IX+IW-53,53,h,'normal') then query='' end
  ui.setCursor(vec2(IX,top+h+5))
  local results=HUD.filtered(query)
  if #results==0 then textRow(#HUD.favs>0 and 'No matches' or 'Playlist empty',COL.dim,ui.Font.Small)
  elseif query~='' then textRow(#results..' / '..#HUD.favs..' songs',COL.dim,ui.Font.Small) end
  local pages=math.max(1,math.ceil(#results/15))
  HUD.page=math.min(HUD.page,pages)
  if pages>1 then
    local y=ui.getCursorY()
    if button('##back'..tag,'<',IX,40,24,'normal') then HUD.page=math.max(1,HUD.page-1) HUD.editIdx=nil end
    ui.setCursor(vec2(IX,y))
    if button('##forward'..tag,'>',IX+IW-40,40,24,'normal') then HUD.page=math.min(pages,HUD.page+1) HUD.editIdx=nil end
    ui.drawTextClipped('Page '..HUD.page..' / '..pages,vec2(IX+42,y),vec2(IX+IW-42,y+24),COL.dim,ALIGN_C,true)
    ui.setCursor(vec2(IX,y+29))
  end
  return (HUD.page-1)*15+1,math.min(#results,HUD.page*15),results
end

local function drawSongsTab()
  cardBegin('lists','PLAYLISTS',#HUD.favs..' / '..HUD.max,T_ACC)
  local id=HUD.listPicker('songs',IX,IW)
  gap(4)
  ui.setCursorX(IX) ui.setNextItemWidth(IW)
  HUD.listName=ui.inputText('##listname',HUD.listName) or HUD.listName
  textRow('Enter a name to create or rename a playlist.',COL.dim,ui.Font.Small,17)
  local y,w=ui.getCursorY(),(IW-6)/2
  if button('##newList','Create',IX,w,26,'accent') then HUD.nameList(true) end
  ui.setCursor(vec2(IX,y))
  if button('##renameList','Rename',IX+w+6,w,26,'normal') then HUD.nameList(false) end
  ui.setCursor(vec2(IX,y+30))
  if id>1 and #HUD.favs==0 and button('##emptyList','Delete empty playlist',IX,IW,25,'danger') then HUD.removeEmpty() end
  local current=HUD.riding() and streams[HUD.cabin.host] or streams[0]
  if current and not HUD.favIndex(current.url) and button('##saveLive','Add playing song',IX,IW,25,'normal') then HUD.addSong(current.url) end
  cardEnd()
  if LAY.hints then
    textRow('Click a song to play it. When a song ends, the next one plays.', COL.dim, ui.Font.Small, 16)
    textRow('Next / Previous use this list. Hover a song to edit or delete it.', COL.dim, ui.Font.Small, 16)
    gap(4)
  end

  -- ── add a song
  local n = #HUD.favs
  cardBegin('addsong', 'ADD A SONG', n .. ' / ' .. HUD.max, n >= HUD.max and T_WARN or T_OFF)
  local p = ui.getCursor()
  local addW = 64
  local inW = IW - addW - 6
  local txt, enter, typing, ih = HUD.urlInput('##cm_addsong', HUD.addText, IX, p.y, inW, 11)
  HUD.addText = txt
  if txt == '' and not typing then
    ui.drawTextClipped('Paste a direct audio link here', vec2(IX + 15, p.y), vec2(IX + inW - 12, p.y + ih), COL.dim, ALIGN_L, true)
  end
  ui.setCursor(vec2(IX + IW - addW, p.y))
  local addClk = button('##cm_addbtn', 'Add', IX + IW - addW, addW, ih, 'accent')
  if addClk or enter then
    if HUD.addSong(HUD.addText) then HUD.addText = '' end
  end
  ui.setCursor(vec2(IX, p.y + ih + 6))
  local tr = (HUD.addText or ''):match('^%s*(.-)%s*$')
  local prob = (tr ~= '' and not typing) and (urlProblem(tr) or (HUD.favIndex(tr) and 'this song is already in your list')) or nil
  if prob then
    textRow(prob, T_BAD.fg, ui.Font.Small, 16)
  elseif LAY.hints then
    textRow('Only the link is saved. Direct mp3 / aac / radio links only.', COL.dim, ui.Font.Small, 16)
  end
  cardEnd()

  -- ── the list
  cardBegin('songs', 'MY SONGS', n > 0 and (n == 1 and '1 song' or n .. ' songs') or nil, T_ACC)
  if n == 0 then
    textRow('No songs yet. Add a link above, or tap the heart', COL.dim, nil, 20)
    textRow('on the Music tab to save the song you are playing.', COL.dim, nil, 20)
  else
    local cur = HUD.current()
    local act, which
    local first,last,results=HUD.pageRange("songs")
    for row=first,last do
      local i=results[row]
      local a = HUD.songRow(i, HUD.favs[i], cur)
      if a and not act then act, which = a, i end
    end
    if act == 'play' then HUD.selectSong(which)
    elseif act == 'edit' then HUD.startEdit(which)
    elseif act == 'delete' then HUD.deleteSong(which)
    elseif act == 'ok' then HUD.saveEdit()
    elseif act == 'cancel' then HUD.editIdx = nil end
  end
  cardEnd()
end

-- ── Settings tab
function HUD.bassControl(id)
  local v,active,done=slider('##bass21'..id,HUD.rv.bass,-6,24,
    function(x) return string.format('Bass   %+.0f dB',x) end,IX,IW,T_ACC)
  if active or done then HUD.rv.bass=math.floor(v+.5) end
  if done then pcall(function() HUD.rv.store.bass=HUD.rv.bass end) end
end

local function drawSettingsTab()
  cardBegin('bass21','BASS','LOCAL',T_ACC)
  HUD.bassControl('settings')
  textRow('Inside your car or cabin. Files up to 30 MB.',COL.dim,ui.Font.Small)
  textRow('0 dB = neutral. Live radio is bypassed.',COL.dim,ui.Font.Small)
  cardEnd()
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

  -- v0.11: how many songs are heard at once (pit lane, grid ...)
  cardBegin('crowd', 'CROWDED PLACES', 'max ' .. HUD.maxSongs, T_INFO)
  if LAY.hints then
    textRow('Pit or grid full of music? Only the closest songs play,', COL.dim, ui.Font.Small, 16)
    textRow('the others stay silent. Your own car comes first.', COL.dim, ui.Font.Small, 16)
    gap(2)
  end
  local mv, _, mrel = slider('##cm_maxsongs', HUD.maxSongs, 1, 5,
    function(x) local k = math.floor(x + 0.5) return k .. (k == 1 and ' song' or ' songs') .. ' at once' end, IX, IW, T_INFO)
  local mk = math.floor(mv + 0.5)
  if mk ~= HUD.maxSongs then HUD.maxSongs, HUD.slotT = mk, 0 end
  if mrel then saveSnd('maxSongs', math.floor(mrel + 0.5)) end -- saved once, when the mouse is released
  cardEnd()

  -- v0.6 / v0.7: 3D sound
  local active, retrying = false, false
  for _, s in pairs(streams) do
    if s.player then
      active = active or s.spatialOK
      retrying = retrying or s.issue or s.balanceOnly
    end
  end
  cardBegin('sound', '3D SOUND  v0.20', retrying and 'PAN' or active and '3D' or 'IDLE',
    retrying and T_WARN or active and T_OK or T_OFF)
  if toggle('##cm_mix', 'Cockpit louder, outside quieter', SND.mix, IX, IW) then
    SND.mix = not SND.mix
    saveSnd('mix', SND.mix and 1 or 0)
  end
  if SND.mix then
    gap(4)
    if toggle('##cm_outauto', 'Auto outside volume (follows your volume)', SND.auto, IX, IW) then
      if SND.auto then SND.outside = math.max(0.1, math.min(1, outsideAbs() / 100)) end -- going manual: start from what auto had
      SND.auto = not SND.auto
      saveSnd('outAuto', SND.auto and 1 or 0)
      if not SND.auto then saveSnd('outLevel', math.floor(SND.outside * 100 + 0.5)) end
    end
    gap(4)
    local shown = math.max(10, math.min(100, outsideAbs()))
    local ov, _, orel = slider('##cm_outside', shown, 10, 100,
      function(x) return 'Outside volume  ' .. math.floor(x + 0.5) .. '%' .. (SND.auto and '  (auto)' or '') end, IX, IW, T_ACC)
    if math.abs(ov - shown) > 0.01 then -- you touched it: auto goes off
      if SND.auto then SND.auto = false; saveSnd('outAuto', 0) end
      SND.outside = ov / 100
    end
    if orel then saveSnd('outLevel', math.floor(orel + 0.5)) end
    gap(4)
    local cv, _, crel = slider('##cm_cabin', SND.cabin * 100, 0, 80,
      function(x) return 'Cabin muffles other cars  ' .. math.floor(x + 0.5) .. '%' end, IX, IW, T_INFO)
    if math.abs(cv - SND.cabin * 100) > 0.01 then SND.cabin = cv / 100 end
    if crel then saveSnd('cabin', math.floor(crel + 0.5)) end
  end
  if retrying then
    gap(2)
    textRow('Using balance and distance where 3D is unavailable.', T_WARN.fg, ui.Font.Small, 16)
  elseif LAY.hints then
    gap(2)
    textRow('Inside the playing car = full volume. Only changes what you hear.', COL.dim, ui.Font.Small, 16)
  end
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
      { '/menu', 'open / minimize (Ctrl+Shift+M)' }, { '/play <link>', 'play a link on your car' },
      { '/stop', 'pause (Play resumes)' }, { '/mute [ID or name]', 'mute all, or one car' },
      { '/vol 0-100', 'your music volume' }, { '/range 20-300', 'your hearing distance' },
      { '/playing', 'list cars playing music' }, { '/songs 1-5', 'songs heard at once' }, { '/solo ID|name', 'hear only one player' },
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
    elseif uiTab == 'songs' then drawSongsTab()
    elseif uiTab == 'settings' then drawSettingsTab()
    elseif uiTab == 'cabin' and HUD.riding() then HUD.cabinTab()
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

-- v0.9: the minimized state: a small floating button (drag it, click it to open the panel)
local PILL_W, PILL_H = 112, 34
local pillPos = nil
local pillUserPlaced = false
if store and tonumber(store.pillX) and tonumber(store.pillX) >= 0 and tonumber(store.pillY) and tonumber(store.pillY) >= 0 then
  pillUserPlaced = true -- (clampPanel is defined above, positions are clamped to the screen)
  pillPos = clampPanel(vec2(tonumber(store.pillX), tonumber(store.pillY)))
end
local pillDrag, pillMoved, pillDirty = false, false, false

local function drawPill()
  local W, H = PILL_W, PILL_H
  local others = 0
  for idx in pairs(streams) do if idx ~= 0 then others = others + 1 end end
  local own = streams[0] ~= nil
  local t = own and T_OK or (others > 0 and T_ACC or T_OFF)

  ui.drawRectFilled(vec2(0, 0), vec2(W, H), COL.bg, 17)
  ui.drawRect(vec2(0, 0), vec2(W, H), t.edge, 17, ui.CornerFlags.All, 1)

  ui.setCursor(vec2(0, 0))
  local clicked = ui.invisibleButton('##cm_pill', vec2(W - 28, H))
  pillDrag = ui.itemActive()
  local hov = ui.itemHovered()
  hand()
  if hov or pillDrag then ui.drawRectFilled(vec2(3, 3), vec2(W - 28, H - 3), COL.btnHover, 14) end
  ui.drawCircleFilled(vec2(17, H / 2), 4.5, t.fg, 14)
  ui.pushFont(ui.Font.Small)
  local label = 'MUSIC'
  if own then label = label .. '  ON' elseif others > 0 then label = label .. '  ' .. others end
  ui.drawTextClipped(label, vec2(30, 0), vec2(W - 28, H), COL.text, ALIGN_L, true)
  ui.popFont()

  -- hide completely (x)
  ui.setCursor(vec2(W - 27, 5))
  local hide = ui.invisibleButton('##cm_pillx', vec2(22, H - 10))
  local hh = ui.itemHovered()
  hand()
  if hh then ui.drawRectFilled(vec2(W - 27, 5), vec2(W - 5, H - 5), COL.btnHover, 8) end
  local cx, cy = W - 16, H / 2
  ui.drawLine(vec2(cx - 3.5, cy - 3.5), vec2(cx + 3.5, cy + 3.5), hh and COL.text or COL.dim, 1.4)
  ui.drawLine(vec2(cx - 3.5, cy + 3.5), vec2(cx + 3.5, cy - 3.5), hh and COL.text or COL.dim, 1.4)

  if clicked and not pillMoved then setPanelMode(1) end -- a drag is not a click
  if not pillDrag then pillMoved = false end
  if hide then
    setPanelMode(0)
    notify('Music panel hidden. Type /menu or press Ctrl+Shift+M to bring it back.')
  end
  if not pillDrag and pillDirty then
    pillDirty = false
    if store and pillPos then pcall(function() store.pillX, store.pillY = pillPos.x, pillPos.y end) end
  end
end

function script.drawUI()
  if menuKey then
    local okK, hit = pcall(menuKey)
    if okK and hit then setPanelMode(panelMode == 1 and 2 or 1) end
  end
  if panelMode == 0 then dragActive, resizeActive, pillDrag = false, false, false return end

  if panelMode == 2 then
    dragActive, resizeActive = false, false
    if pillRelayout and not pillUserPlaced or not pillPos then
      pillRelayout = false
      pillPos = clampPanel(vec2(panelPos.x + panelW - PILL_W - 6, panelPos.y + 6))
    end
    if pillDrag then -- moving the button: same trick as the panel (applied before the window is opened)
      local d = ui.mouseDelta()
      if d.x ~= 0 or d.y ~= 0 then
        pillPos, pillMoved, pillDirty, pillUserPlaced = clampPanel(pillPos + d), true, true, true
      end
    end
    ui.pushStyleColor(ui.StyleColor.WindowBg, COL.clear)
    ui.pushStyleColor(ui.StyleColor.Border, COL.clear)
    local okP, errP = pcall(ui.toolWindow, 'CarMusicPill', pillPos, vec2(PILL_W, PILL_H), true, true, drawPill)
    ui.popStyleColor(2)
    if not okP and not uiErrLogged then
      uiErrLogged = true
      ac.log('[CarMusic] button error: ' .. tostring(errP))
    end
    return
  end

  pillDrag = false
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
local COMMANDS = { play = true, stop = true, mute = true, vol = true, playing = true, menu = true, range = true, songs = true, solo = true }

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
    setPanelMode(panelMode == 1 and 2 or 1)

  elseif cmd == 'mute' then
    if arg == '' then
      globalMute = not globalMute
      notify(globalMute and 'All car music muted (only for you).' or 'Car music unmuted.')
    else
      local idx, err = resolveCar(arg)
      if not idx then notify(err) return end
      HUD.setMute(idx, not mutedCars[idx])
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

  elseif cmd == 'solo' then
    if arg == '' then
      if HUD.solo then HUD.toggleSolo(HUD.solo) else notify('Usage: /solo <car ID or name> (IDs: /playing). Use /solo again to hear everyone.') end
    else
      local idx, err = resolveCar(arg) -- v0.14: names work too
      if not idx then notify(err) return end
      if not streams[idx] then
        notify(string.format('%s (ID %d) is not playing music.', driverName(idx), idx))
        return
      end
      HUD.toggleSolo(idx)
    end

  elseif cmd == 'songs' then
    local n = tonumber(arg)
    if not n then
      notify(string.format('Songs heard at once: %d. Usage: /songs 1-5', HUD.maxSongs))
      return
    end
    HUD.maxSongs, HUD.slotT = math.max(1, math.min(5, math.floor(n + 0.5))), 0
    saveSnd('maxSongs', HUD.maxSongs)
    notify(string.format('You hear up to %d song%s at once (the closest ones).', HUD.maxSongs, HUD.maxSongs == 1 and '' or 's'))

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

local okChat, errChat = pcall(function() ac.onChatMessage(function(message, senderCarIndex)
  if type(message) ~= 'string' then return false end
  log('chat', senderCarIndex, message)
  local cmd = message:match('^%s*[/!](%a+)')
  if not cmd or not COMMANDS[cmd:lower()] then return false end
  if senderCarIndex ~= 0 then return false end -- v0.9.1: other players' messages stay visible
  handleCommand(message) -- only act on OUR OWN typed commands
  return true -- hide our own command text from the chat window
end) end)
if not okChat then ac.log('[CarMusic] could not hook the chat (chat commands are off): ' .. tostring(errChat)) end
ac.log(string.format('[CarMusic] v0.21 loaded | network event: %s | chat commands: %s | menu hotkey: Ctrl+Shift+M | 3D sound: %s',
  okEv and 'ok' or 'FAILED', okChat and 'ok' or 'FAILED', 'preferred'))

-- ───────────────────────────── main loop ─────────────────────────────
function script.update(dt)
  now = now + dt
  if HUD.cabinUpdate and not pcall(HUD.cabinUpdate) then HUD.cabin=nil end
  if HUD.pending and now - lastPlayAt >= 1 then -- a play that had to wait (see startOwn)
    local pd = HUD.pending
    HUD.pending = nil
    HUD.startPending=true
    startOwn(pd[1], pd[2], pd[3])
    HUD.startPending=nil
  end
  if HUD.unsupported and streams[0] then stopOwn(true) notify('Media Foundation is unavailable.') end
  if not HUD.riding() and uiTab=='cabin' then uiTab='music' end
  if HUD.pollKeys then pcall(HUD.pollKeys) end
  updateCamState()
  local listener = listenerPosition()

  for idx, dfr in pairs(HUD.deferred) do -- v0.13: songs that waited for their car's cooldown
    if now - (lastNew[idx] or -10) >= CFG.songCooldown then
      HUD.deferred[idx] = nil
      lastNew[idx] = now
      HUD.startRemote(idx, dfr.url, dfr.offset + (now - dfr.t)) -- the song kept playing meanwhile
    end
  end

  HUD.cleanT = HUD.cleanT - dt -- v0.14: a mute ends when its player is gone or replaced by somebody else
  if HUD.cleanT <= 0 then
    HUD.cleanT = 1
    for idx in pairs(mutedCars) do
      local c = ac.getCar(idx)
      local gone = not c or c.isConnected == false
      local was = HUD.muteNames[idx]
      if not gone and was and not was:match('^car %d+$') then
        local nm = driverName(idx)
        if nm ~= was and not nm:match('^car %d+$') then gone = true end
      end
      if gone then mutedCars[idx], HUD.muteNames[idx] = nil, nil end
    end
  end

  HUD.slotT = HUD.slotT - dt -- v0.11: who gets a slot (4 times a second is plenty)
  if HUD.slotT <= 0 then
    HUD.slotT = 0.25
    HUD.assignSlots(listener)
  end

  for idx, s in pairs(streams) do
    local c = ac.getCar(idx)
    if not c or c.isConnected == false then
      if HUD.solo == idx then HUD.solo = nil end -- the soloed player left
      HUD.deferred[idx] = nil
      dropStream(idx)
    elseif not s.owner and now - (lastEvent[idx] or s.t0) > CFG.staleAfter then
      -- v0.14: nothing heard from this car for a long time (its "stop" message was lost, or it crashed): not playing any more
      log('no message from car', idx, 'for', CFG.staleAfter, 's: dropping its music')
      if HUD.solo == idx then HUD.solo = nil end
      dropStream(idx)
    elseif s.owner and s.dur and streamPosition(s) > s.dur + 2 then
      -- v0.2: song ended while our own player was closed (free cam far away / muted)
      if HUD.repeatOn then HUD.loopOwn(s) else HUD.finishOwn(s) end
    else
      local d = c.position:distance(listener)
      if HUD.solo == idx then d = 0 end -- v0.12: solo: heard from anywhere
      local muted = HUD.isMuted(idx)
      if s.player and (s.soloMode or false) ~= (HUD.solo == idx) then destroyPlayer(s) end -- solo on / off: switch 3D attenuation profile

      if s.player and (muted or d > dropDist() or (not s.slotOn and (s.slotGain or 0) <= 0.01)) then
        destroyPlayer(s) -- too far / muted / faded out because other songs are closer: close the stream
      elseif not s.player and s.slotOn and not s.dead and not muted and now >= (s.retryAt or 0)
             and (HUD.mediaReady or now>10) and not HUD.unsupported
             and (s.owner and d<=preloadDist() or d<=hearDist)
             and (s.owner or (masterVolume>0 and (carGain[idx] or 1)>0 and now>=(s.openAfter or 0) and not HUD.deferred[idx]))
             and (s.owner or now - HUD.lastCreate >= CFG.createGap) then -- v0.13: one new stream per CFG.createGap
        HUD.lastCreate = now
        createPlayer(s) -- close enough: start buffering
        if s.dead and s.owner then -- v0.2: our own link can't even be opened
          HUD.ownFailed(s, 'could not be opened')
        end
      end

      if s.player then updatePlayer(s, d, c, listener) end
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
  -- v0.13: not one big collect (a few ms in a single frame): small steps over the next frames, 2 full cycles
  -- (the first may already have marked the old player as alive)
  if needGC and now - lastGC > 10 then
    needGC, lastGC = false, now
    HUD.gcLeft, HUD.gcFrames = 2, 0
  end
  if HUD.gcLeft > 0 then
    HUD.gcFrames = HUD.gcFrames + 1
    local okG, done = pcall(collectgarbage, 'step', 120)
    if not okG or done then HUD.gcLeft = HUD.gcLeft - 1 end
    if HUD.gcFrames > 600 then HUD.gcLeft = 0 end -- leave remaining work to incremental GC
  end
end
