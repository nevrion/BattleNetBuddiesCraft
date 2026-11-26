-- Battle.net Buddies Craft: Rezepte.
-- Liest die eigenen Rezepte (samt Zutaten) aus dem Handwerksfenster, gibt sie in Paketen an Freunde weiter,
-- empfängt ihre, und bietet Suche ("wer kann X herstellen?") und eine Zeile im Gegenstands-Tooltip.
-- Gespeichert wird je Rezept der HERGESTELLTE Gegenstand (Item-ID), bei Verzauberungen die negative Zauber-ID.
-- ACHTUNG: Die Handwerks-Schnittstelle von WoW Forever ist ungeprüft. Es gibt zwei Lesewege (moderne
-- C_TradeSkillUI und klassische GetTradeSkill*), /bnbc probe zeigt bei geöffnetem Handwerksfenster, was ankommt.

local PC = _G.BattleNetBuddiesCraft
if not PC then return end
local L = PC.L
local db, API

local RESEND = 3600            -- Kopfzeilen höchstens einmal pro Stunde erneut senden
local CHUNK = 190              -- Zeichen Nutzdaten je Nachricht
local index = {}               -- Gegenstand -> Liste der Hersteller {name, prof, skill, max, own}
local sentHdr, asked, served, pending = {}, {}, {}, {}

local function lower(s) return (s or ""):lower() end

----------------------------------------------------------------------
-- Namen und Links
----------------------------------------------------------------------

local function idFromLink(link)
  if type(link) ~= "string" then return nil end
  local id = link:match("item:(%d+)")
  if id then return tonumber(id) end
  local e = link:match("enchant:(%d+)")
  if e then return -tonumber(e) end
  return nil
end
PC.IdFromLink = idFromLink

-- Name zu einer Gegenstands-ID (negativ = Verzauberung). Fordert fehlende Daten an.
function PC.ItemName(id)
  if not id then return "?" end
  if id < 0 then
    local n
    if C_Spell and C_Spell.GetSpellInfo then
      local ok, info = pcall(C_Spell.GetSpellInfo, -id)
      n = ok and type(info) == "table" and info.name or nil
    end
    if not n and GetSpellInfo then n = (GetSpellInfo(-id)) end
    return n or ("#" .. (-id))
  end
  local n
  if C_Item and C_Item.GetItemInfo then n = (C_Item.GetItemInfo(id)) end
  if not n and GetItemInfo then n = (GetItemInfo(id)) end
  if not n then
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return "Item #" .. id
  end
  return n
end

function PC.ItemLink(id)
  if not id then return "?" end
  if id < 0 then return PC.ItemName(id) end
  local l
  if C_Item and C_Item.GetItemInfo then local _, link = C_Item.GetItemInfo(id); l = link end
  if not l and GetItemInfo then local _, link = GetItemInfo(id); l = link end
  return l or PC.ItemName(id)
end

----------------------------------------------------------------------
-- Prüfsumme über eine Liste von IDs (Reihenfolge egal)
----------------------------------------------------------------------

local function hashIds(ids)
  local copy = {}
  for i, v in ipairs(ids) do copy[i] = v end
  table.sort(copy)
  local h = 5381
  for _, id in ipairs(copy) do h = (h * 33 + (id % 2147483647)) % 4294967296 end
  return string.format("%08x", h)
end
PC.HashIds = hashIds

----------------------------------------------------------------------
-- Eigene Rezepte lesen
----------------------------------------------------------------------

local function scanModern()
  local T = C_TradeSkillUI
  if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic and T.GetRecipeInfo) then return end
  local info = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo() or nil
  local key = info and (PC.KeyFromName(info.professionName) or PC.KeyFromSkillLine(info.professionID or info.skillLineID))
  if not key then return end
  local recipes, n = {}, 0
  for _, rid in ipairs(T.GetAllRecipeIDs() or {}) do
    local ri = T.GetRecipeInfo(rid)
    if ri and ri.learned then
      local sch = T.GetRecipeSchematic(rid, false)
      local id = (sch and sch.outputItemID) or -rid
      local reag = {}
      for _, slot in ipairs((sch and sch.reagentSlotSchematics) or {}) do
        local r = slot.reagents and slot.reagents[1]
        if r and r.itemID and slot.quantityRequired then reag[#reag + 1] = { r.itemID, slot.quantityRequired } end
      end
      recipes[id] = { name = ri.name, reag = reag }; n = n + 1
    end
  end
  return key, recipes, n
end

local function scanClassic()
  if not (GetNumTradeSkills and GetTradeSkillInfo and GetTradeSkillLine) then return end
  local line = GetTradeSkillLine()
  local key = PC.KeyFromName(line)
  if not key then return end
  local recipes, n = {}, 0
  for i = 1, (GetNumTradeSkills() or 0) do
    local name, skillType = GetTradeSkillInfo(i)
    if name and skillType ~= "header" and skillType ~= "subheader" then
      local id = idFromLink(GetTradeSkillItemLink and GetTradeSkillItemLink(i))
      if id then
        local reag = {}
        local nr = GetTradeSkillNumReagents and GetTradeSkillNumReagents(i) or 0
        for j = 1, nr do
          local _, _, count = GetTradeSkillReagentInfo(i, j)
          local rid = idFromLink(GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, j))
          if rid and count then reag[#reag + 1] = { rid, count } end
        end
        recipes[id] = { name = name, reag = reag }; n = n + 1
      end
    end
  end
  return key, recipes, n
end

local function ownSkill(key)
  for _, e in ipairs(PC.ReadOwn()) do if e.key == key then return e.skill, e.max end end
  return nil, nil
end

local function friendSkill(fk, key)
  local d = db.profs[fk]
  if d then for _, e in ipairs(d.list) do if e.key == key then return e.skill, e.max end end end
  return nil, nil
end

----------------------------------------------------------------------
-- Index: Gegenstand -> Hersteller
----------------------------------------------------------------------

local function rebuildIndex()
  index = {}
  local function add(id, entry)
    local l = index[id]
    if not l then l = {}; index[id] = l end
    l[#l + 1] = entry
  end
  for key, d in pairs(db.own) do
    local skill, max = ownSkill(key)
    for id in pairs(d.recipes or {}) do add(id, { name = L("Du", "You"), prof = key, skill = skill, max = max, own = true }) end
  end
  if db.recipesOn then
    for fk, byProf in pairs(db.recipes) do
      for key, r in pairs(byProf) do
        local skill, max = friendSkill(fk, key)
        for _, id in ipairs(r.ids or {}) do add(id, { name = r.name or "?", prof = key, skill = skill, max = max, fk = fk }) end
      end
    end
  end
end

function PC.CraftersOf(id) return index[id] or {} end
function PC.OwnRecipe(id)
  for key, d in pairs(db.own) do
    local r = d.recipes and d.recipes[id]
    if r then return r, key end
  end
  return nil
end
function PC.CanCraft(id) return PC.OwnRecipe(id) ~= nil end

function PC.RecipesChanged()
  if not db then return end
  rebuildIndex()
  sentHdr = {}     -- Kopfzeilen neu senden
  if PC.Tick then C_Timer.After(2, function() PC.Tick(false) end) end
  if API then API.Refresh() end
  PC.RefreshTabs()
end

local function scanNow()
  if not db then return end
  local key, recipes, n
  local ok = pcall(function()
    key, recipes, n = scanModern()
    if not key then key, recipes, n = scanClassic() end
  end)
  if not ok or not key or not recipes or n == 0 then return end
  local ids = {}
  for id in pairs(recipes) do ids[#ids + 1] = id end
  local hash = hashIds(ids)
  local cur = db.own[key]
  if cur and cur.hash == hash then cur.recipes = recipes; return end   -- Rezeptliste gleich, nur Zutaten auffrischen
  db.own[key] = { recipes = recipes, n = n, hash = hash, t = time() }
  PC.say(n .. L(" Rezepte erfasst: ", " recipes recorded: ") .. PC.ProfName(key))
  PC.RecipesChanged()
end

local scanQueued
local function scanLater(sec)
  if scanQueued then return end
  scanQueued = true
  C_Timer.After(sec or 1.5, function() scanQueued = nil; scanNow() end)
end

----------------------------------------------------------------------
-- Weitergabe: H (Kopfzeile) -> Q (Anfrage) -> D (Datenpakete)
----------------------------------------------------------------------

PC.tickHooks[#PC.tickHooks + 1] = function(name, fresh, force)
  if not db.recipesOn then return end
  sentHdr[name] = sentHdr[name] or {}
  for key, d in pairs(db.own) do
    local s = sentHdr[name][key]
    if force or fresh or not s or s.hash ~= d.hash or (time() - s.t) > RESEND then
      PC.Enqueue(name, "H|1|" .. key .. "|" .. d.hash .. "|" .. (d.n or 0))
      sentHdr[name][key] = { hash = d.hash, t = time() }
    end
  end
end

PC.handlers.H = function(c, rest)
  if not db.recipesOn then return end
  local key, hash = rest:match("^(%a+)|(%x+)|%d+$")
  if not key or not PC.PROFS[key] then return end
  local fk = PC.CharKey(c)
  local cur = db.recipes[fk] and db.recipes[fk][key]
  if cur and cur.hash == hash then return end
  local ak = fk .. key
  if asked[ak] and time() - asked[ak] < 60 then return end
  asked[ak] = time()
  PC.Enqueue(c.name, "Q|1|" .. key .. "|" .. hash)
end

PC.handlers.Q = function(c, rest)
  if not db.recipesOn then return end
  local key = rest:match("^(%a+)|")
  local d = key and db.own[key]
  if not d then return end
  local sk = c.name .. key
  if served[sk] and time() - served[sk] < 60 then return end
  served[sk] = time()
  local ids = {}
  for id in pairs(d.recipes or {}) do ids[#ids + 1] = id end
  table.sort(ids)
  local chunks, cur, len = {}, {}, 0
  for _, id in ipairs(ids) do
    local s = tostring(id)
    if len + #s + 1 > CHUNK and #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ","); cur, len = {}, 0 end
    cur[#cur + 1] = s; len = len + #s + 1
  end
  if #cur > 0 then chunks[#chunks + 1] = table.concat(cur, ",") end
  for i, body in ipairs(chunks) do
    PC.Enqueue(c.name, string.format("D|1|%s|%s|%d|%d|%s", key, d.hash, i, #chunks, body))
  end
end

PC.handlers.D = function(c, rest)
  if not db.recipesOn then return end
  local key, hash, seq, total, body = rest:match("^(%a+)|(%x+)|(%d+)|(%d+)|(.*)$")
  if not key or not PC.PROFS[key] then return end
  seq, total = tonumber(seq), tonumber(total)
  if total < 1 or total > 80 or seq < 1 or seq > total then return end
  local now = time()
  for k, p in pairs(pending) do if now - p.t > 300 then pending[k] = nil end end
  local pk = c.name .. key .. hash
  local p = pending[pk]
  if not p then p = { total = total, parts = {}, n = 0, t = now }; pending[pk] = p end
  if not p.parts[seq] then p.parts[seq] = body; p.n = p.n + 1 end
  if p.n < p.total then return end
  pending[pk] = nil
  local ids = {}
  for i = 1, p.total do
    for s in (p.parts[i] or ""):gmatch("-?%d+") do
      if #ids < 3000 then ids[#ids + 1] = tonumber(s) end
    end
  end
  if hashIds(ids) ~= hash then return end                    -- unvollständig oder verfälscht: verwerfen
  local fk = PC.CharKey(c)
  db.recipes[fk] = db.recipes[fk] or {}
  db.recipes[fk][key] = { ids = ids, hash = hash, t = now, name = c.name }
  rebuildIndex()
  PC.API().Refresh()
  PC.RefreshTabs()
end

----------------------------------------------------------------------
-- Suche
----------------------------------------------------------------------

function PC.Search(q)
  q = lower((q or ""):gsub("^%s+", ""):gsub("%s+$", ""))
  local out = {}
  for id, list in pairs(index) do
    local name = PC.ItemName(id)
    if q == "" or lower(name):find(q, 1, true) then
      out[#out + 1] = { id = id, name = name, crafters = list }
      if #out >= 400 then break end
    end
  end
  table.sort(out, function(a, b) return lower(a.name) < lower(b.name) end)
  return out
end

local function craftersText(list, max)
  local t = {}
  for i, e in ipairs(list) do
    if i > (max or 3) then t[#t + 1] = "+" .. (#list - (max or 3)); break end
    local s = e.name
    if e.skill and e.max and e.max > 0 then s = s .. " " .. e.skill .. "/" .. e.max end
    t[#t + 1] = s
  end
  return table.concat(t, ", ")
end
PC.CraftersText = craftersText

----------------------------------------------------------------------
-- Tooltip: "Herstellbar von: ..."
----------------------------------------------------------------------

local function addToTooltip(tt, id)
  if not db or not id then return end
  local list = index[id]
  if not list or #list == 0 then return end
  tt:AddLine(L("Herstellbar von: ", "Craftable by: ") .. craftersText(list, 4), 0.47, 0.87, 0.7, true)
end

local function hookTooltips()
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      if tt == GameTooltip or tt == ItemRefTooltip then addToTooltip(tt, data and data.id) end
    end)
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", function(tt)
      local _, link = tt:GetItem()
      local id = idFromLink(link)
      if id then addToTooltip(tt, id); tt:Show() end
    end)
  end
end

----------------------------------------------------------------------
-- Reiter "Rezepte"
----------------------------------------------------------------------

local ROWS, ROW_H = 11, 24
local search, qtyBox, rows, countText, hintText
local results, offset = {}, 0

local function qtyValue()
  local n = tonumber(qtyBox and qtyBox:GetText() or "") or 1
  return math.max(1, math.min(999, math.floor(n)))
end

local function refreshRecipes()
  if not rows then return end
  results = PC.Search(search:GetText() or "")
  local maxOff = math.max(0, #results - ROWS)
  if offset > maxOff then offset = maxOff end
  if offset < 0 then offset = 0 end
  for i = 1, ROWS do
    local r, e = rows[i], results[offset + i]
    if e then
      r.e = e
      r.name:SetText(e.name)
      r.info:SetText(craftersText(e.crafters, 3))
      r:Show()
    else
      r.e = nil; r:Hide()
    end
  end
  local nOwn, nFriends = 0, 0
  for _, d in pairs(db.own) do nOwn = nOwn + (d.n or 0) end
  for _, byProf in pairs(db.recipes) do for _, r in pairs(byProf) do nFriends = nFriends + #(r.ids or {}) end end
  countText:SetText(#results .. L(" Treffer · eigene Rezepte: ", " matches · own recipes: ") .. nOwn
    .. L(" · von Freunden: ", " · from friends: ") .. nFriends)
end

local function buildRecipes(page)
  local U = API.UI
  local C = U.C
  local function head(text, y)
    local t = U.Text(page, 12, C.sun); t:SetPoint("TOPLEFT", 12, y); t:SetText(text)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(unpack(C.edge)); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, y - 16); line:SetPoint("TOPRIGHT", -12, y - 16)
  end
  head(L("Rezepte durchsuchen: wer kann was herstellen?", "Search recipes: who can make what?"), -8)

  local function edit(w)
    local e = CreateFrame("EditBox", nil, page, "BackdropTemplate")
    e:SetSize(w, 24)
    U.Flat(e, C.field)
    e:SetFont(U.FONT, 12, ""); e:SetTextColor(unpack(C.text)); e:SetAutoFocus(false); e:SetTextInsets(8, 8, 0, 0)
    e:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function(s) s:SetBackdropBorderColor(unpack(C.sun)) end)
    e:SetScript("OnEditFocusLost", function(s) s:SetBackdropBorderColor(unpack(C.edge)) end)
    return e
  end
  search = edit(300); search:SetPoint("TOPLEFT", 12, -32)
  search:SetScript("OnTextChanged", function() offset = 0; refreshRecipes() end)
  local ql = U.Text(page, 11, C.dim); ql:SetPoint("LEFT", search, "RIGHT", 12, 0); ql:SetText(L("Menge", "Qty"))
  qtyBox = edit(50); qtyBox:SetPoint("LEFT", ql, "RIGHT", 6, 0); qtyBox:SetText("1")
  qtyBox:SetNumeric(true); qtyBox:SetMaxLetters(3)

  rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, page, "BackdropTemplate")
    b:SetHeight(ROW_H - 2)
    b:SetPoint("TOPLEFT", 12, -66 - (i - 1) * ROW_H); b:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    U.Flat(b, C.card, C.card)
    b.name = U.Text(b, 12, C.text); b.name:SetPoint("LEFT", 8, 0); b.name:SetWidth(190); b.name:SetWordWrap(false)
    b.info = U.Text(b, 10, C.dim); b.info:SetPoint("LEFT", b.name, "RIGHT", 6, 0); b.info:SetPoint("RIGHT", -8, 0)
    b.info:SetJustifyH("RIGHT"); b.info:SetWordWrap(false)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", function(self)
      self:SetBackdropColor(unpack(C.cardHover)); self:SetBackdropBorderColor(unpack(C.sky))
      local e = self.e
      if not e then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(e.name, unpack(C.sun))
      for _, x in ipairs(e.crafters) do
        local s = x.name .. "  (" .. PC.ProfName(x.prof) .. (x.skill and x.max and x.max > 0 and (" " .. x.skill .. "/" .. x.max) or "") .. ")"
        GameTooltip:AddLine(s, 0.8, 0.8, 0.85)
      end
      GameTooltip:AddLine(L("Klick = Auftrag stellen · Rechtsklick = Material verfolgen", "Click = place an order · right-click = track materials"), 0.62, 0.6, 0.72)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
      self:SetBackdropColor(unpack(C.card)); self:SetBackdropBorderColor(unpack(C.card)); GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, button)
      local e = self.e
      if not e then return end
      if button == "RightButton" then
        local rec = PC.OwnRecipe(e.id)
        if rec and PC.TrackList then
          PC.TrackList(rec.reag, qtyValue(), e.name)
        else
          PC.say(L("Material kennt das Addon nur für deine eigenen Rezepte. Frag einen Freund per Auftrag.", "The addon only knows materials of your own recipes. Ask a friend with an order."))
        end
      else
        if PC.PrefillOrder then PC.PrefillOrder(e.id, qtyValue()) end
        API.Open("orders")
      end
    end)
    rows[i] = b
  end
  page:EnableMouseWheel(true)
  page:SetScript("OnMouseWheel", function(_, d) offset = offset - d * 3; refreshRecipes() end)
  countText = U.Text(page, 10, C.dim); countText:SetPoint("BOTTOMLEFT", 12, 12)
end

----------------------------------------------------------------------
-- Probe, Ereignisse, Start
----------------------------------------------------------------------

PC.probeHooks[#PC.probeHooks + 1] = function(say, yn)
  local T = C_TradeSkillUI
  say(L("Rezepte: moderne Schnittstelle ", "Recipes: modern API ") .. yn(T and T.GetAllRecipeIDs and T.GetRecipeSchematic)
    .. L("  klassische ", "  classic ") .. yn(GetNumTradeSkills and GetTradeSkillLine)
    .. "  GetTradeSkillItemLink " .. yn(GetTradeSkillItemLink) .. "  GetTradeSkillReagentInfo " .. yn(GetTradeSkillReagentInfo))
  local key, recipes, n
  pcall(function() key, recipes, n = scanModern(); if not key then key, recipes, n = scanClassic() end end)
  if key then
    say(L("Handwerksfenster lesbar: ", "Trade skill window readable: ") .. PC.ProfName(key) .. " – " .. (n or 0) .. L(" Rezepte", " recipes"))
    local shown = 0
    for id, r in pairs(recipes or {}) do
      local z = {}
      for _, x in ipairs(r.reag or {}) do z[#z + 1] = x[2] .. "x " .. PC.ItemName(x[1]) end
      say("  " .. PC.ItemName(id) .. " <- " .. (#z > 0 and table.concat(z, ", ") or L("keine Zutaten gelesen", "no reagents read")))
      shown = shown + 1
      if shown >= 3 then break end
    end
  else
    say(L("Handwerksfenster: nicht offen oder nicht lesbar (öffne einen Beruf und wiederhole die Probe).", "Trade skill window: not open or not readable (open a profession and repeat the probe)."))
  end
  local c = 0
  for k, d in pairs(db.own) do c = c + 1; say("  " .. L("gespeichert: ", "stored: ") .. PC.ProfName(k) .. " " .. (d.n or 0) .. L(" Rezepte", " recipes")) end
  if c == 0 then say(L("Noch keine eigenen Rezepte gespeichert.", "No own recipes stored yet.")) end
end

PC.OnInit(function()
  db, API = PC.DB(), PC.API()
  db.own = db.own or {}          -- Beruf -> { recipes = { [Item-ID] = {name, reag = {{id, Menge}}} }, n, hash, t }
  db.recipes = db.recipes or {}  -- Charakterschlüssel -> Beruf -> { ids, hash, t, name }
  for k in pairs(db.recipes) do if tostring(k):find("^tag:") then db.recipes[k] = nil end end   -- Altdaten je BattleTag (bis 0.3.1)
  rebuildIndex()
  API.RegisterTab("recipes", L("Rezepte", "Recipes"), buildRecipes, refreshRecipes)
  PC.tabRefresh[#PC.tabRefresh + 1] = function() if rows then refreshRecipes() end end
  hookTooltips()
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED", "GET_ITEM_INFO_RECEIVED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local infoQueued
ev:SetScript("OnEvent", function(_, event)
  if not db then return end
  if event == "GET_ITEM_INFO_RECEIVED" then
    if infoQueued then return end
    infoQueued = true
    C_Timer.After(1, function() infoQueued = nil; if rows then refreshRecipes() end; PC.RefreshTabs() end)
  else
    scanLater(1.5)
  end
end)

PC.ScanNow = scanNow            -- für Tests
PC.RebuildIndex = rebuildIndex
