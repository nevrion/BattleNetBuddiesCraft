-- Battle.net Buddies Craft: Erweiterung für Battle.net Buddies.
-- Tauscht die Hauptberufe (mit Stufe) automatisch mit Freunden aus, die das Addon ebenfalls haben.
-- Gesendet wird nur an Freunde, die Battle.net Buddies kennt (Battle.net-Freunde und normale Freundesliste),
-- empfangen wird nur von ihnen. Nie an Gruppe, Gilde oder Welt.

local ADDON = "BattleNetBuddiesCraft"
local P = _G.BattleNetBuddies
local API = P and P.API
local PC = {}
_G.BattleNetBuddiesCraft = PC

local DE = (GetLocale and GetLocale() == "deDE")
local function L(de, en) return DE and de or en end

local PREFIX = "BNBCraft"   -- Addon-Nachrichten-Prefix (höchstens 16 Zeichen)
local PROTO = 1
local RESEND = 1800            -- Sekunden, nach denen der Stand erneut gesendet wird
local db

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

local function say(msg) print("|cffffcc5cBattle.net Buddies Craft:|r " .. msg) end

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
-- Nachrichten: "P|1|mining:300:300,tailoring:150:225"
----------------------------------------------------------------------

local function encode(list)
  if #list == 0 then return nil end
  local parts = {}
  for _, e in ipairs(list) do parts[#parts + 1] = e.key .. ":" .. e.skill .. ":" .. e.max end
  return "P|" .. PROTO .. "|" .. table.concat(parts, ",")
end

local function decode(text)
  local kind, ver, body = text:match("^(%a)|(%d+)|(.*)$")
  if kind ~= "P" or tonumber(ver) ~= PROTO then return nil end
  local list = {}
  for part in body:gmatch("[^,]+") do
    local key, skill, max = part:match("^(%a+):(%d+):(%d+)$")
    if key and PROFS[key] and #list < 2 then
      skill, max = tonumber(skill), tonumber(max)
      list[#list + 1] = { key = key, skill = math.min(skill, 999), max = math.min(max, 999) }
    end
  end
  return list
end
PC.Encode, PC.Decode = encode, decode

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

local lastSent, wasOnline = {}, {}
local function tick(force)
  if not db or not API or not db.share then return end
  local msg = encode(readOwn())
  local nowOnline = {}
  for _, c in ipairs(API.OnlineFriends()) do
    local nm = c.name
    nowOnline[nm] = true
    if msg then
      local s = lastSent[nm]
      if force or not wasOnline[nm] or not s or s.msg ~= msg or (time() - s.t) > RESEND then
        enqueue(nm, msg)
        lastSent[nm] = { msg = msg, t = time() }
      end
    end
  end
  wasOnline = nowOnline
end
PC.Tick = tick

----------------------------------------------------------------------
-- Empfangen
----------------------------------------------------------------------

local function onMessage(prefix, text, channel, sender)
  if prefix ~= PREFIX or not db or not API then return end
  if not db.receive then return end
  local c = channel == "WHISPER" and API.IsFriend(sender) or nil
  if not c then db.stats.rejected = (db.stats.rejected or 0) + 1 return end   -- nur von echten Freunden
  local list = decode(text or "")
  if not list then return end
  db.profs[API.FriendKey(c)] = { list = list, t = time(), name = c.name }
  db.stats.received = (db.stats.received or 0) + 1
  db.stats.last = c.name
  API.Refresh()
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

local function installHooks()
  API.SetProfProvider(function(c)
    if not db.receive then return nil end
    local d = db.profs[API.FriendKey(c)]
    if not d then return nil end
    local keys = {}
    for _, e in ipairs(d.list) do keys[#keys + 1] = e.key end
    return keys
  end)
  API.AddTooltip(function(tt, c)
    local d = db.receive and db.profs[API.FriendKey(c)]
    if not d then return end
    for _, e in ipairs(d.list) do
      tt:AddLine(profName(e.key) .. "  " .. e.skill .. "/" .. e.max, 0.47, 0.87, 0.7)
    end
    tt:AddLine(L("automatisch, Stand ", "automatic, as of ") .. ago(d.t), 0.62, 0.6, 0.72)
  end)
end

----------------------------------------------------------------------
-- Reiter "Craft" im Battle.net Buddies-Hauptfenster
----------------------------------------------------------------------

local ownText, friendsText, statText, checks = nil, nil, nil, {}

local function listLine(list)
  local t = {}
  for _, e in ipairs(list) do t[#t + 1] = profName(e.key) .. " " .. e.skill .. "/" .. e.max end
  return table.concat(t, ", ")
end

local function refreshTab()
  if not ownText then return end
  for _, c in ipairs(checks) do c:Refresh() end
  local own = readOwn()
  ownText:SetText(#own > 0 and listLine(own) or L("nicht lesbar (Probe ausführen)", "not readable (run the probe)"))
  local rows = {}
  for _, d in pairs(db.profs) do rows[#rows + 1] = d end
  table.sort(rows, function(a, b) return (a.name or "") < (b.name or "") end)
  local lines = {}
  for i = 1, math.min(#rows, 14) do
    lines[#lines + 1] = "|cffffcc5c" .. (rows[i].name or "?") .. "|r  " .. listLine(rows[i].list)
      .. "  |cff9a99b8(" .. ago(rows[i].t) .. ")|r"
  end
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
  head("Battle.net Buddies Craft", -8)
  local info = U.Text(page, 10, C.dim)
  info:SetPoint("TOPLEFT", 12, -30); info:SetWidth(430)
  info:SetText(L("Tauscht deine Berufe automatisch mit Freunden, die das Addon auch haben. Nur Battle.net- und normale Freunde, nie Gruppe oder Welt.",
    "Shares your professions automatically with friends who have the addon too. Only Battle.net and regular friends, never group or world."))
  local c1 = U.Check(page, L("Meine Berufe an Freunde senden", "Send my professions to friends"),
    function() return db.share end, function(v) db.share = v end)
  c1:SetPoint("TOPLEFT", 12, -62)
  local c2 = U.Check(page, L("Berufe von Freunden empfangen und anzeigen", "Receive and show friends' professions"),
    function() return db.receive end, function(v) db.receive = v; API.Refresh() end)
  c2:SetPoint("TOPLEFT", 12, -86)
  checks = { c1, c2 }

  head(L("Deine Berufe", "Your professions"), -118)
  ownText = U.Text(page, 12, C.text); ownText:SetPoint("TOPLEFT", 12, -140)

  head(L("Berufe deiner Freunde", "Your friends' professions"), -170)
  friendsText = U.Text(page, 11, C.text)
  friendsText:SetPoint("TOPLEFT", 12, -192); friendsText:SetWidth(440); friendsText:SetJustifyV("TOP")
  if friendsText.SetSpacing then friendsText:SetSpacing(4) end

  statText = U.Text(page, 10, C.dim); statText:SetPoint("BOTTOMLEFT", 12, 40)
  local send = U.FlatButton(page, L("Jetzt senden", "Send now"), 130, 24, function() tick(true); refreshTab() end)
  send:SetPoint("BOTTOMLEFT", 12, 10)
  local probe = U.FlatButton(page, L("Probe in den Chat", "Probe to chat"), 150, 24, function() PC.Probe() end)
  probe:SetPoint("LEFT", send, "RIGHT", 8, 0)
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
  say(L("Teilen ", "Share ") .. yn(db.share) .. L("  Empfangen ", "  Receive ") .. yn(db.receive))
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
    if db.share == nil then db.share = true end        -- Standard: an
    if db.receive == nil then db.receive = true end
    db.profs = db.profs or {}
    db.stats = db.stats or {}
    if not API then say(L("Battle.net Buddies fehlt oder ist zu alt (Schnittstelle).", "Battle.net Buddies is missing or too old (API).")) return end
    installHooks()
    API.RegisterTab("craft", "Craft", buildTab, refreshTab)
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
  else
    say(L("/bnbc  Reiter öffnen · /bnbc probe · /bnbc senden · /bnbc teilen · /bnbc liste", "/bnbc  open the tab · /bnbc probe · /bnbc send · /bnbc share · /bnbc list"))
  end
end
