-- Battle.net Buddies Craft: Materialverfolgung.
-- Eine eigene, verschiebbare Liste "Material" (bewusst nicht im Blizzard-Questtracker, das ist fehleranfällig):
-- je Zutat "Name  gefunden/benötigt", Taschen und Bank zählen, grün und abgehakt wenn genug da ist.
-- Quellen: eigene Rezepte (Reiter Rezepte, Rechtsklick) und "du bringst" aus einem Angebot eines Freundes.
-- Wird dieselbe Quelle erneut verfolgt, ersetzt sie die alte (kein doppeltes Zählen); gleiche Zutaten aus
-- verschiedenen Quellen werden addiert.

local PC = _G.BattleNetBuddiesCraft
if not PC then return end
local L = PC.L
local db, API

local MAXL = 14
local frame
local lines = {}

local function have(id)
  if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, true) or 0 end
  if GetItemCount then return GetItemCount(id, true) or 0 end
  return 0
end

-- Zutaten aller Quellen zusammenzählen: { {id, nötig}, ... } nach Namen sortiert
local function aggregate()
  local need, order = {}, {}
  for _, src in pairs(db.tracks) do
    for _, x in ipairs(src.list) do
      if not need[x[1]] then need[x[1]] = 0; order[#order + 1] = x[1] end
      need[x[1]] = need[x[1]] + x[2]
    end
  end
  local out = {}
  for _, id in ipairs(order) do out[#out + 1] = { id, need[id] } end
  table.sort(out, function(a, b) return PC.ItemName(a[1]):lower() < PC.ItemName(b[1]):lower() end)
  return out
end

local function savePos()
  local p, _, rp, x, y = frame:GetPoint()
  db.trackPos = { p, rp, x, y }
end

local function placeFrame()
  frame:ClearAllPoints()
  local w = db.trackPos
  if w and w[1] then
    frame:SetPoint(w[1], UIParent, w[2], w[3], w[4])
  elseif ObjectiveTrackerFrame and ObjectiveTrackerFrame:IsShown() then
    frame:SetPoint("TOPRIGHT", ObjectiveTrackerFrame, "BOTTOMRIGHT", 0, -12)
  else
    frame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 120)
  end
end

local function build()
  local U = API.UI
  local C = U.C
  frame = U.Panel("BNBCraftTracker")
  frame:SetFrameStrata("MEDIUM")
  frame:SetWidth(240)
  frame:EnableMouse(true); frame:SetMovable(true); frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(s) s:StartMoving() end)
  frame:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); savePos() end)
  frame.title = U.Text(frame, 12, C.sun); frame.title:SetPoint("TOPLEFT", 10, -8); frame.title:SetText(L("Material", "Materials"))
  local clear = U.FlatButton(frame, L("Leeren", "Clear"), 50, 16, function() PC.ClearTrack() end)
  clear:SetPoint("TOPRIGHT", -30, -6)
  local close = U.FlatButton(frame, "×", 18, 16, function() db.trackShow = false; PC.TrackerRefresh(); PC.RefreshTabs() end)
  close:SetPoint("TOPRIGHT", -8, -6)
  for i = 1, MAXL do
    local r = {}
    r.name = U.Text(frame, 11, C.text); r.name:SetPoint("TOPLEFT", 10, -28 - (i - 1) * 16); r.name:SetWidth(150); r.name:SetWordWrap(false)
    r.cnt = U.Text(frame, 11, C.text); r.cnt:SetPoint("TOPRIGHT", -10, -28 - (i - 1) * 16); r.cnt:SetJustifyH("RIGHT")
    lines[i] = r
  end
  frame.more = U.Text(frame, 10, C.dim)
  placeFrame()
end

function PC.TrackerRefresh()
  if not db or not API then return end
  local list = aggregate()
  if #list == 0 or not db.trackShow then if frame then frame:Hide() end return end
  if not frame then build() end
  local shown = math.min(#list, MAXL)
  for i = 1, MAXL do
    local r, x = lines[i], list[i]
    if x and i <= shown then
      local n = have(x[1])
      local done = n >= x[2]
      r.name:SetText((done and "|cff73dfb3✓|r " or "") .. PC.ItemName(x[1]))
      r.name:SetTextColor(done and 0.45 or 0.93, done and 0.87 or 0.92, done and 0.7 or 0.97)
      r.cnt:SetText(math.min(n, 9999) .. "/" .. x[2])
      r.cnt:SetTextColor(done and 0.45 or 1, done and 0.87 or 0.8, done and 0.7 or 0.36)
      r.name:Show(); r.cnt:Show()
    else
      r.name:Hide(); r.cnt:Hide()
    end
  end
  if #list > MAXL then
    frame.more:ClearAllPoints(); frame.more:SetPoint("TOPLEFT", 10, -28 - MAXL * 16)
    frame.more:SetText("+" .. (#list - MAXL) .. L(" weitere", " more")); frame.more:Show()
  else
    frame.more:Hide()
  end
  frame:SetHeight(36 + shown * 16 + (#list > MAXL and 14 or 0))
  frame:Show()
end

-- Zutatenliste {{id, Menge}} einer Quelle verfolgen (ersetzt dieselbe Quelle)
function PC.TrackItems(list, label)
  if not db or not list or #list == 0 then return end
  db.tracks[label or "?"] = { list = list, t = time() }
  db.trackShow = true
  PC.TrackerRefresh()
  PC.RefreshTabs()
  PC.say(L("Material wird verfolgt: ", "Tracking materials: ") .. (label or "?"))
end

-- Zutaten eines Rezepts (je einmal) mit Stückzahl malnehmen
function PC.TrackList(reag, qty, label)
  local out = {}
  qty = math.max(1, tonumber(qty) or 1)
  for _, r in ipairs(reag or {}) do out[#out + 1] = { r[1], r[2] * qty } end
  if #out == 0 then PC.say(L("Für dieses Rezept sind keine Zutaten gespeichert.", "No materials stored for this recipe.")) return end
  PC.TrackItems(out, (label or "?") .. " x" .. qty)
end

function PC.ClearTrack()
  if not db then return end
  db.tracks = {}
  PC.TrackerRefresh()
end

PC.OnInit(function()
  db, API = PC.DB(), PC.API()
  db.tracks = db.tracks or {}      -- Quelle -> { list = {{id, Menge}}, t }
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "BANKFRAME_OPENED", "GET_ITEM_INFO_RECEIVED" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  local queued
  ev:SetScript("OnEvent", function()
    if queued then return end
    queued = true
    C_Timer.After(0.5, function() queued = nil; PC.TrackerRefresh() end)
  end)
  C_Timer.After(3, PC.TrackerRefresh)
end)

-- /bnbc tracker [leeren]
function PC.TrackerCommand(arg)
  arg = (arg or ""):lower()
  if arg == "leeren" or arg == "clear" then PC.ClearTrack() return end
  db.trackShow = not db.trackShow
  PC.TrackerRefresh(); PC.RefreshTabs()
  PC.say(db.trackShow and L("Materialverfolgung AN", "Material tracker ON") or L("Materialverfolgung AUS", "Material tracker OFF"))
end
