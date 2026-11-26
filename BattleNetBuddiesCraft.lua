-- Battle.net Buddies Craft: Erweiterung für Battle.net Buddies.
-- Tauscht Berufe (mit Stufe) und Rezepte automatisch mit Freunden aus, die das Addon ebenfalls haben,
-- und vermittelt Crafting-Aufträge ("wer baut mir das?") an alle Freunde mit dem Addon.
-- Gesendet und angenommen wird nur mit Freunden, die Battle.net Buddies kennt (Battle.net-Freunde und
-- normale Freundesliste). Nie an Gruppe, Gilde oder Welt.
--
-- Dateien: dieser Hauptteil (Nachrichten, Berufe, Reiter "Craft"), Recipes.lua (Rezepte lesen, teilen,
-- suchen), Orders.lua (Aufträge), Tracker.lua (Materialverfolgung).

local ADDON = "BattleNetBuddiesCraft"
local P = _G.BattleNetBuddies
local API = P and P.API

-- Mindestversion des Kerns: Craft nutzt Schnittstellen von Battle.net Buddies ab 0.14.0. Ist der Kern älter (oder fehlt seine
-- Schnittstelle), lädt Craft nicht, sondern sagt klar, was zu tun ist. Die übrigen Dateien prüfen _G.BattleNetBuddiesCraft und enden dann.
local MIN_CORE = "0.14.0"
local function ver(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.?(%d*)")
  return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
end
local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local coreVersion = getMeta and getMeta("BattleNetBuddies", "Version")
if not API or ver(coreVersion) < ver(MIN_CORE) then
  local de = GetLocale and GetLocale() == "deDE"
  local msg = de and ("Battle.net Buddies Craft braucht Battle.net Buddies ab Version %s (gefunden: %s). Bitte Battle.net Buddies aktualisieren."):format(MIN_CORE, tostring(coreVersion or "?"))
    or ("Battle.net Buddies Craft needs Battle.net Buddies %s or newer (found: %s). Please update Battle.net Buddies."):format(MIN_CORE, tostring(coreVersion or "?"))
  print("|cffffcc5c[BNB Craft]|r " .. msg)
  return
end

local PC = {}

-- Berufe, Rezepte und Aufträge gehören zum einzelnen CHARAKTER, nicht zum Freund (BattleTag): ein Freund mit zwei Charakteren
-- hat sonst überall dieselben Berufe (der zuletzt gesendete überschreibt alles). Seit 0.3.2 Schlüssel je Charakter.
function PC.CharKey(c) return "char:" .. (c.key or (c.name or ""):lower()) end
_G.BattleNetBuddiesCraft = PC

local DE = (GetLocale and GetLocale() == "deDE")
local function L(de, en) return DE and de or en end

local PREFIX = "BNBCraft"      -- Addon-Nachrichten-Prefix (höchstens 16 Zeichen)
local PROTO = 1
local RESEND = 1800            -- Sekunden, nach denen der Stand erneut gesendet wird
local db

PC.L = L
PC.PREFIX = PREFIX

-- Berufsschlüssel (wie im Kern): Namen in beiden Sprachen und Skill-Line-IDs der Classic-Berufe
local PROFS = {
  mining = { "Bergbau", "Mining", 186 }, herbalism = { "Kräuterkunde", "Herbalism", 182 },
  skinning = { "Kürschnerei", "Skinning", 393 }, blacksmithing = { "Schmiedekunst", "Blacksmithing", 164 },
  engineering = { "Ingenieurskunst", "Engineering", 202 }, alchemy = { "Alchemie", "Alchemy", 171 },
  tailoring = { "Schneiderei", "Tailoring", 197 }, leatherworking = { "Lederverarbeitung", "Leatherworking", 165 },
  enchanting = { "Verzauberkunst", "Enchanting", 333 },
}
local SKILL_IDS, NAME_KEYS = {}, {}
for key, d in pairs(PROFS) do
  SKILL_IDS[d[3]] = key
  NAME_KEYS[d[1]:lower()] = key; NAME_KEYS[d[2]:lower()] = key
end
local function profName(key) local d = PROFS[key]; return d and (DE and d[1] or d[2]) or key end
PC.PROFS, PC.ProfName = PROFS, profName
function PC.KeyFromName(name) return NAME_KEYS[(name or ""):lower()] end
function PC.KeyFromSkillLine(id) return SKILL_IDS[id or 0] end

local function say(msg) print("|cffffcc5cBattle.net Buddies Craft:|r " .. msg) end
PC.say = say

-- Hilfen für die weiteren Dateien -------------------------------------------------------------
PC.handlers = {}      -- Nachrichtenart (ein Buchstabe) -> fn(c, rest, sender)
PC.inits = {}         -- nach dem Laden der Daten aufgerufen
PC.tickHooks = {}     -- fn(name, fresh, force) je Freund, der online ist
PC.probeHooks = {}    -- ergänzen /bnbc probe
PC.tabRefresh = {}    -- fn(), wird bei Datenänderung aufgerufen
function PC.OnInit(fn) PC.inits[#PC.inits + 1] = fn end
function PC.DB() return db end
function PC.API() return API end
function PC.RefreshTabs() for _, fn in ipairs(PC.tabRefresh) do pcall(fn) end end

----------------------------------------------------------------------
-- Eigene Berufe lesen
----------------------------------------------------------------------

-- liefert {{key=, skill=, max=}, ...} (höchstens 2). Probiert die moderne und die Classic-Schnittstelle.
local function readOwn()
  local out = {}
  local function add(key, skill, max)
    if not key or #out >= 2 then return end
    for _, o in ipairs(out) do if o.key == key then return end end
    out[#out + 1] = { key = key, skill = tonumber(skill) or 0, max = tonumber(max) or 0 }
  end
  if GetProfessions and GetProfessionInfo then
    pcall(function()
      local a, b = GetProfessions()
      for _, idx in ipairs({ a or false, b or false }) do
        if idx then
          local name, _, skill, max, _, _, line = GetProfessionInfo(idx)
          add(SKILL_IDS[line or 0] or NAME_KEYS[(name or ""):lower()], skill, max)
        end
      end
    end)
  end
  if #out == 0 and GetNumSkillLines and GetSkillLineInfo then
    pcall(function()
      for i = 1, (GetNumSkillLines() or 0) do
        local name, header, _, rank, _, _, maxRank = GetSkillLineInfo(i)
        if not header then add(NAME_KEYS[(name or ""):lower()], rank, maxRank) end
      end
    end)
  end
  return out
end
PC.ReadOwn = readOwn

----------------------------------------------------------------------
-- Nachrichten: "<Art>|<Version>|<Inhalt>", z.B. "P|1|mining:300:300,tailoring:150:225"
----------------------------------------------------------------------

local function encode(list)
  if #list == 0 then return nil end
  local parts = {}
  for _, e in ipairs(list) do parts[#parts + 1] = e.key .. ":" .. e.skill .. ":" .. e.max end
  return "P|" .. PROTO .. "|" .. table.concat(parts, ",")
end

local function decodeBody(body)
  local list = {}
  for part in (body or ""):gmatch("[^,]+") do
    local key, skill, max = part:match("^(%a+):(%d+):(%d+)$")
    if key and PROFS[key] and #list < 2 then
      skill, max = tonumber(skill), tonumber(max)
      list[#list + 1] = { key = key, skill = math.min(skill, 999), max = math.min(max, 999) }
    end
  end
  return list
end

local function decode(text)
  local kind, ver, body = (text or ""):match("^(%a)|(%d+)|(.*)$")
  if kind ~= "P" or tonumber(ver) ~= PROTO then return nil end
  return decodeBody(body)
end
PC.Encode, PC.Decode = encode, decode

-- Zeichen, die das Nachrichtenformat stören würden, aus freiem Text entfernen
function PC.Clean(text, max)
  text = (text or ""):gsub("[|\r\n]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if max and #text > max then text = text:sub(1, max) end
  return text
end

----------------------------------------------------------------------
-- Senden (gedrosselt, nur an gerade online befindliche Freunde)
----------------------------------------------------------------------

local queue, pumping = {}, false
local function rawSend(msg, name)
  local f = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
  if not f then return false end
  f(PREFIX, msg, "WHISPER", name)
  return true
end
local function pump()
  local item = table.remove(queue, 1)
  if not item then pumping = false return end
  if rawSend(item.msg, item.name) then db.stats.sent = (db.stats.sent or 0) + 1 end
  C_Timer.After(0.5, pump)
end
local function enqueue(name, msg)
  queue[#queue + 1] = { name = name, msg = msg }
  if not pumping then pumping = true; C_Timer.After(0.2, pump) end
end
PC.Enqueue = enqueue

-- Nachricht an alle Freunde senden, die gerade online sind; liefert die Zahl der Empfänger
function PC.SendFriends(msg)
  local n = 0
  if not API then return 0 end
  for _, c in ipairs(API.OnlineFriends()) do enqueue(c.name, msg); n = n + 1 end
  return n
end

local lastSent, wasOnline = {}, {}
local function tick(force)
  if not db or not API then return end
  local msg = db.share and encode(readOwn()) or nil
  local nowOnline = {}
  for _, c in ipairs(API.OnlineFriends()) do
    local nm = c.name
    nowOnline[nm] = true
    local fresh = not wasOnline[nm]
    if msg then
      local s = lastSent[nm]
      if force or fresh or not s or s.msg ~= msg or (time() - s.t) > RESEND then
        enqueue(nm, msg)
        lastSent[nm] = { msg = msg, t = time() }
      end
    end
    for _, fn in ipairs(PC.tickHooks) do pcall(fn, nm, fresh, force) end
  end
  wasOnline = nowOnline
  if PC.OnMinute then pcall(PC.OnMinute) end
end
PC.Tick = tick

----------------------------------------------------------------------
-- Empfangen
----------------------------------------------------------------------

local handlers = PC.handlers

handlers.P = function(c, body)
  if not db.receive then return end
  local list = decodeBody(body)
  db.profs[PC.CharKey(c)] = { list = list, t = time(), name = c.name }
  db.stats.received = (db.stats.received or 0) + 1
  db.stats.last = c.name
  API.Refresh()
  PC.RefreshTabs()
end

local function onMessage(prefix, text, channel, sender)
  if prefix ~= PREFIX or not db or not API then return end
  -- nur Flüstern von Namen, die der Kern als Freund kennt; alles andere wird verworfen
  local c = channel == "WHISPER" and API.IsFriend(sender) or nil
  if not c then db.stats.rejected = (db.stats.rejected or 0) + 1 return end
  db.addon[PC.CharKey(c)] = time()   -- dieser Freund hat das Addon
  local kind, ver, rest = (text or ""):match("^(%a)|(%d+)|(.*)$")
  if not kind or tonumber(ver) ~= PROTO then return end
  local h = handlers[kind]
  if h then pcall(h, c, rest, sender) end
end

----------------------------------------------------------------------
-- Anzeige im Kern: Berufe als Symbole und Zeilen im Tooltip
----------------------------------------------------------------------

local function ago(t)
  local d = time() - (t or 0)
  if d < 90 then return L("gerade eben", "just now") end
  if d < 5400 then return L("vor ", "") .. math.floor(d / 60 + 0.5) .. L(" Min.", " min ago") end
  if d < 129600 then return L("vor ", "") .. math.floor(d / 3600 + 0.5) .. L(" Std.", " h ago") end
  return L("vor ", "") .. math.floor(d / 86400 + 0.5) .. L(" Tagen", " days ago")
end
PC.Ago = ago

local function installHooks()
  API.SetProfProvider(function(c)
    if not db.receive then return nil end
    local d = db.profs[PC.CharKey(c)]
    if not d then return nil end
    local keys = {}
    for _, e in ipairs(d.list) do keys[#keys + 1] = e.key end
    return keys
  end)
  API.AddTooltip(function(tt, c)
    local d = db.receive and db.profs[PC.CharKey(c)]
    if not d then return end
    for _, e in ipairs(d.list) do
      tt:AddLine(profName(e.key) .. "  " .. e.skill .. "/" .. e.max, 0.47, 0.87, 0.7)
    end
    tt:AddLine(L("automatisch, Stand ", "automatic, as of ") .. ago(d.t), 0.62, 0.6, 0.72)
  end)
end

----------------------------------------------------------------------
-- Reiter "Craft" im Hauptfenster von Battle.net Buddies
----------------------------------------------------------------------

local ownText, recipesText, friendsText, statText, checks = nil, nil, nil, nil, {}

local function listLine(list)
  local t = {}
  for _, e in ipairs(list) do t[#t + 1] = profName(e.key) .. " " .. e.skill .. "/" .. e.max end
  return table.concat(t, ", ")
end
PC.ListLine = listLine

local function refreshTab()
  if not ownText then return end
  for _, c in ipairs(checks) do c:Refresh() end
  local own = readOwn()
  ownText:SetText(#own > 0 and listLine(own) or L("nicht lesbar (Probe ausführen)", "not readable (run the probe)"))
  -- Rezept-Status: was von dir gelesen wurde und was von Freunden angekommen ist
  if recipesText then
    local mine, n = {}, 0
    for k, d in pairs(db.own or {}) do mine[#mine + 1] = (PC.ProfName and PC.ProfName(k) or k) .. " " .. (d.n or 0); n = n + 1 end
    table.sort(mine)
    local chars, total = 0, 0
    for _, byProf in pairs(db.recipes or {}) do
      chars = chars + 1
      for _, r in pairs(byProf) do total = total + #(r.ids or {}) end
    end
    recipesText:SetText(L("Deine Rezepte: ", "Your recipes: ")
      .. (n > 0 and table.concat(mine, ", ") or L("noch keine gelesen - öffne jeden Beruf einmal im Handwerksfenster", "none read yet - open each profession once in the trade skill window"))
      .. "\n" .. L("Rezepte von Freunden: ", "Friends' recipes: ") .. total .. L(" von ", " from ") .. chars .. L(" Charakteren", " characters"))
  end
  local rows = {}
  for _, d in pairs(db.profs) do rows[#rows + 1] = d end
  table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
  local lines = {}
  for i = 1, math.min(#rows, 8) do
    lines[#lines + 1] = "|cffffcc5c" .. (rows[i].name or "?") .. "|r  " .. listLine(rows[i].list)
      .. "  |cff9a99b8(" .. ago(rows[i].t) .. ")|r"
  end
  if #rows > 8 then lines[#lines + 1] = "|cff9a99b8+" .. (#rows - 8) .. L(" weitere", " more") .. "|r" end
  friendsText:SetText(#lines > 0 and table.concat(lines, "\n")
    or L("Noch keine Daten. Freunde mit Battle.net Buddies Craft erscheinen hier, sobald sie online sind.",
         "No data yet. Friends with Battle.net Buddies Craft show up here once they are online."))
  statText:SetText(L("Gesendet: ", "Sent: ") .. (db.stats.sent or 0) .. L("  Empfangen: ", "  Received: ") .. (db.stats.received or 0)
    .. L("  Abgelehnt (kein Freund): ", "  Rejected (not a friend): ") .. (db.stats.rejected or 0))
end

local function buildTab(page)
  local U = API.UI
  local C = U.C
  local function head(text, y)
    local t = U.Text(page, 12, C.sun); t:SetPoint("TOPLEFT", 12, y); t:SetText(text)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(unpack(C.edge)); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, y - 16); line:SetPoint("TOPRIGHT", -12, y - 16)
  end
  head(L("Teilen und Empfangen", "Sharing and receiving"), -8)
  local info = U.Text(page, 10, C.dim)
  info:SetPoint("TOPLEFT", 12, -30); info:SetWidth(440)
  info:SetText(L("Nur mit Battle.net- und normalen Freunden, die das Addon auch haben, nie mit Gruppe oder Welt.",
    "Only with Battle.net and regular friends who have the addon too, never with group or world."))
  local function chk(label, get, set, y)
    local b = U.Check(page, label, get, set); b:SetPoint("TOPLEFT", 12, y); checks[#checks + 1] = b
  end
  chk(L("Meine Berufe an Freunde senden", "Send my professions to friends"),
    function() return db.share end, function(v) db.share = v end, -48)
  chk(L("Berufe von Freunden empfangen und anzeigen", "Receive and show friends' professions"),
    function() return db.receive end, function(v) db.receive = v; API.Refresh() end, -70)
  chk(L("Rezepte teilen und empfangen", "Share and receive recipes"),
    function() return db.recipesOn end, function(v) db.recipesOn = v; if PC.RecipesChanged then PC.RecipesChanged() end end, -92)
  chk(L("Crafting-Anfragen empfangen", "Receive crafting requests"),
    function() return db.ordersOn end, function(v) db.ordersOn = v end, -114)
  chk(L("Nicht stören (Anfragen still ablehnen)", "Do not disturb (silently ignore requests)"),
    function() return db.dnd end, function(v) db.dnd = v end, -136)
  chk(L("Materialverfolgung anzeigen", "Show material tracker"),
    function() return db.trackShow end, function(v) db.trackShow = v; if PC.TrackerRefresh then PC.TrackerRefresh() end end, -158)

  head(L("Deine Berufe", "Your professions"), -190)
  ownText = U.Text(page, 12, C.text); ownText:SetPoint("TOPLEFT", 12, -212)
  recipesText = U.Text(page, 11, C.dim)
  recipesText:SetPoint("TOPLEFT", 12, -232); recipesText:SetWidth(440); recipesText:SetJustifyV("TOP")
  if recipesText.SetSpacing then recipesText:SetSpacing(3) end
  head(L("Berufe deiner Freunde", "Your friends' professions"), -278)
  friendsText = U.Text(page, 11, C.text)
  friendsText:SetPoint("TOPLEFT", 12, -300); friendsText:SetWidth(440); friendsText:SetJustifyV("TOP")
  if friendsText.SetSpacing then friendsText:SetSpacing(4) end

  statText = U.Text(page, 10, C.dim); statText:SetPoint("BOTTOMLEFT", 12, 40)
  local send = U.FlatButton(page, L("Jetzt senden", "Send now"), 130, 24, function() tick(true); refreshTab() end)
  send:SetPoint("BOTTOMLEFT", 12, 10)
  local probe = U.FlatButton(page, L("Probe in den Chat", "Probe to chat"), 150, 24, function() PC.Probe() end)
  probe:SetPoint("LEFT", send, "RIGHT", 8, 0)
  local clr = U.FlatButton(page, L("Material leeren", "Clear materials"), 130, 24, function()
    if PC.ClearTrack then PC.ClearTrack() end
  end)
  clr:SetPoint("LEFT", probe, "RIGHT", 8, 0)
end

----------------------------------------------------------------------
-- Probe: welche Schnittstellen gibt es in diesem Spiel?
----------------------------------------------------------------------

function PC.Probe()
  local function yn(v) return v and "|cff73dfb3ja|r" or "|cffff6666nein|r" end
  say("Probe (v" .. (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version") or "?") .. ")")
  say("SendAddonMessage " .. yn((C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage)
    .. "  RegisterPrefix " .. yn((C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix)
    .. "  BNSendGameData " .. yn(BNSendGameData or (C_BattleNet and C_BattleNet.SendGameData)))
  say("GetProfessions " .. yn(GetProfessions) .. "  GetProfessionInfo " .. yn(GetProfessionInfo)
    .. "  GetNumSkillLines " .. yn(GetNumSkillLines) .. "  GetSkillLineInfo " .. yn(GetSkillLineInfo))
  say("C_TradeSkillUI " .. yn(C_TradeSkillUI) .. "  GetNumTradeSkills " .. yn(GetNumTradeSkills)
    .. "  GetTradeSkillInfo " .. yn(GetTradeSkillInfo))
  local own = readOwn()
  say(L("Eigene Berufe gelesen: ", "Own professions read: ") .. (#own > 0 and listLine(own) or L("keine", "none")))
  if GetProfessions and GetProfessionInfo then
    pcall(function()
      local a, b = GetProfessions()
      for _, idx in ipairs({ a or false, b or false }) do
        if idx then
          local name, _, skill, max, _, _, line = GetProfessionInfo(idx)
          say("  GetProfessionInfo(" .. idx .. "): " .. tostring(name) .. " " .. tostring(skill) .. "/" .. tostring(max) .. " skillLine=" .. tostring(line))
        end
      end
    end)
  end
  local on = API and API.OnlineFriends() or {}
  local names = {}
  for _, c in ipairs(on) do names[#names + 1] = c.name end
  say(L("Freunde online (Server/Fraktion passend): ", "Friends online (matching realm/faction): ") .. (#names > 0 and table.concat(names, ", ") or L("keine", "none")))
  say(L("Teilen ", "Share ") .. yn(db.share) .. L("  Empfangen ", "  Receive ") .. yn(db.receive)
    .. L("  Rezepte ", "  Recipes ") .. yn(db.recipesOn) .. L("  Anfragen ", "  Requests ") .. yn(db.ordersOn))
  for _, fn in ipairs(PC.probeHooks) do pcall(fn, say, yn) end
end

----------------------------------------------------------------------
-- Start und Befehle
----------------------------------------------------------------------

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "CHAT_MSG_ADDON", "SKILL_LINES_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "FRIENDLIST_UPDATE" }) do
  pcall(f.RegisterEvent, f, e)
end

local debounce
local function later(sec)
  if debounce then return end
  debounce = true
  C_Timer.After(sec, function() debounce = nil; tick() end)
end

f:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "ADDON_LOADED" then
    if a1 ~= ADDON then return end
    -- Umbenennung Postillion Craft -> Battle.net Buddies Craft: alte Daten einmalig übernehmen
    if not BattleNetBuddiesCraftDB then BattleNetBuddiesCraftDB = _G["PostillionCraftDB"] end
    BattleNetBuddiesCraftDB = BattleNetBuddiesCraftDB or {}
    db = BattleNetBuddiesCraftDB
    if db.share == nil then db.share = true end            -- Standard: an
    if db.receive == nil then db.receive = true end
    if db.recipesOn == nil then db.recipesOn = true end
    if db.ordersOn == nil then db.ordersOn = true end
    if db.trackShow == nil then db.trackShow = true end
    db.profs = db.profs or {}
    db.stats = db.stats or {}
    db.addon = db.addon or {}                              -- Charakterschlüssel -> wann zuletzt vom Addon gehört
    -- Altdaten bis 0.3.1 lagen je BattleTag ("tag:..."): verwerfen, die Freunde senden sie je Charakter neu
    for _, t in ipairs({ db.profs, db.addon }) do
      for k in pairs(t) do if tostring(k):find("^tag:") then t[k] = nil end end
    end
    if not API then say(L("Battle.net Buddies fehlt oder ist zu alt (Schnittstelle).", "Battle.net Buddies is missing or too old (API).")) return end
    installHooks()
    API.RegisterTab("craft", "Craft", buildTab, refreshTab)
    PC.tabRefresh[#PC.tabRefresh + 1] = refreshTab
    for _, fn in ipairs(PC.inits) do pcall(fn) end
  elseif event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    elseif RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(PREFIX) end
    if not db or not API then return end
    C_Timer.After(10, tick)
    C_Timer.After(40, tick)
    if C_Timer.NewTicker then C_Timer.NewTicker(60, tick) end
  elseif event == "CHAT_MSG_ADDON" then
    onMessage(a1, a2, a3, a4)
  elseif db and API then
    later(event == "SKILL_LINES_CHANGED" and 5 or 4)   -- Beruf geändert oder Freund online: kurz gebündelt senden
  end
end)

PC.OnMessage = onMessage   -- für Tests

SLASH_BNBCRAFT1 = "/bnbc"
SLASH_BNBCRAFT2 = "/buddiescraft"
SLASH_BNBCRAFT3 = "/ppc"            -- alter Befehl bleibt als Alias
SLASH_BNBCRAFT4 = "/postillioncraft"
SlashCmdList["BNBCRAFT"] = function(msg)
  if not db or not API then return end
  local cmd = (msg or ""):match("^(%S*)"):lower()
  if cmd == "" then API.Open("craft")
  elseif cmd == "probe" then PC.Probe()
  elseif cmd == "senden" or cmd == "send" then
    if not db.share then say(L("Senden ist aus (/bnbc teilen schaltet es ein).", "Sending is off (/bnbc share turns it on).")) return end
    tick(true); say(L("Berufe werden an online befindliche Freunde gesendet.", "Sending professions to friends who are online."))
  elseif cmd == "teilen" or cmd == "share" then
    db.share = not db.share; say(db.share and L("Senden AN", "Sending ON") or L("Senden AUS", "Sending OFF"))
  elseif cmd == "liste" or cmd == "list" then
    for _, d in pairs(db.profs) do say((d.name or "?") .. ": " .. listLine(d.list) .. " (" .. ago(d.t) .. ")") end
  elseif cmd == "rezepte" or cmd == "recipes" then API.Open("recipes")
  elseif cmd == "auftraege" or cmd == "orders" or cmd == "auftrag" then API.Open("orders")
  elseif cmd == "tracker" or cmd == "material" then
    local arg = (msg or ""):match("^%S*%s*(.-)%s*$")
    if PC.TrackerCommand then PC.TrackerCommand(arg) end
  else
    say(L("/bnbc  Reiter öffnen · probe · senden · teilen · liste · rezepte · auftraege · tracker [leeren]",
          "/bnbc  open the tab · probe · send · share · list · recipes · orders · tracker [clear]"))
  end
end
