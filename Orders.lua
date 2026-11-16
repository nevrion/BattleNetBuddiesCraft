-- Battle.net Buddies Craft: Crafting-Aufträge.
-- Eine Anfrage "wer baut mir das?" geht an alle Freunde mit dem Addon, die gerade online sind. Nur wer das
-- Rezept selbst kennt, sieht einen Hinweis und kann antworten: "Ich bau dir das", mit Entgelt (kostenlos,
-- Trinkgeld, Gold, Verhandlung) und Materialaufteilung (ich stelle / du bringst). Der Auftraggeber wählt
-- eine Antwort aus (Annehmen) und kann das Material, das er selbst bringen muss, verfolgen.
-- Es wird nie Geld oder Material automatisch bewegt, das Addon vermittelt nur die Absprache.
--
-- Nachrichten:
--   R|1|id|item|menge|material|trinkgeld|notiz      Anfrage (material: c = Auftraggeber bringt, k = Handwerker stellt, s = absprechen)
--   A|1|id|entgelt|gold|stelle|bringe|notiz         Antwort (entgelt: f kostenlos, t Trinkgeld, g Gold, n Verhandlung)
--   C|1|id                                           Zusage (Annehmen)
--   X|1|id                                           Anfrage beendet oder vergeben

local PC = _G.BattleNetBuddiesCraft
if not PC then return end
local L = PC.L
local db, API

local EXPIRE = 1800        -- Anfragen verfallen nach 30 Minuten
local RATE = 120           -- höchstens eine Anfrage je Absender alle 2 Minuten
local MAX_INC = 10

local lastReq = {}
local orderItem                    -- Gegenstands-ID der Eingabe im Reiter "Aufträge"
local refreshOrders, showNextToast

----------------------------------------------------------------------
-- Hilfen
----------------------------------------------------------------------

local function split(rest)
  local out = {}
  for field in ((rest or "") .. "|"):gmatch("([^|]*)|") do out[#out + 1] = field end
  return out
end

local function parseList(s)           -- "123:4,55:1" -> {{123,4},{55,1}}
  local out = {}
  for id, n in (s or ""):gmatch("(%-?%d+):(%d+)") do
    if #out < 12 then out[#out + 1] = { tonumber(id), tonumber(n) } end
  end
  return out
end

local function listText(list)
  local t = {}
  for _, x in ipairs(list) do t[#t + 1] = x[2] .. "x " .. PC.ItemName(x[1]) end
  return table.concat(t, ", ")
end

local function newId()
  local chars, id = "0123456789abcdefghijklmnopqrstuvwxyz", ""
  for _ = 1, 6 do local k = math.random(1, #chars); id = id .. chars:sub(k, k) end
  return id
end

local function feeText(fee, gold)
  gold = gold or 0
  if fee == "f" then return L("kostenlos", "free") end
  if fee == "t" then return L("Trinkgeld", "tip") .. (gold > 0 and (" " .. gold .. " g") or "") end
  if fee == "g" then return gold .. " g" end
  return L("Verhandlungssache", "negotiable")
end
PC.FeeText = feeText

local MAT_REQ = {      -- Sicht des Auftraggebers
  c = L("Material bringe ich", "I bring the materials"),
  k = L("Handwerker stellt Material", "Crafter provides materials"),
  s = L("Material nach Absprache", "Materials to be agreed"),
}
local MAT_INC = {      -- Sicht des Handwerkers
  c = L("Auftraggeber bringt das Material", "customer brings the materials"),
  k = L("du sollst das Material stellen", "you are asked to provide the materials"),
  s = L("Material nach Absprache", "materials to be agreed"),
}
local MAT_NEXT = { c = "k", k = "s", s = "c" }

local function say(msg) PC.say(msg) end

----------------------------------------------------------------------
-- Anfrage stellen
----------------------------------------------------------------------

function PC.SendOrder(item, qty, mat, tip, note)
  if not db then return end
  if not item then say(L("Wähle zuerst einen Gegenstand (Link per Shift-Klick oder Namen eines bekannten Rezepts).", "Pick an item first (shift-click a link or type the name of a known recipe).")) return end
  local now = time()
  if now - (db.orders.last or 0) < RATE then
    say(L("Bitte warte kurz, Anfragen sind auf eine alle 2 Minuten begrenzt.", "Please wait a moment, requests are limited to one every 2 minutes."))
    return
  end
  qty = math.max(1, math.min(999, tonumber(qty) or 1))
  tip = math.max(0, math.min(99999, tonumber(tip) or 0))
  mat = MAT_NEXT[mat] and mat or "s"
  note = PC.Clean(note, 50)
  local id = newId()
  local msg = string.format("R|1|%s|%d|%d|%s|%d|%s", id, item, qty, mat, tip, note)
  local n = PC.SendFriends(msg)
  if n == 0 then say(L("Kein Freund mit dem Addon ist gerade online.", "No friend is online right now.")) return end
  db.orders.last = now
  db.orders.out[id] = { id = id, item = item, qty = qty, mat = mat, tip = tip, note = note, t = now, state = "open", answers = {}, sent = n }
  db.orders.current = id
  say(L("Anfrage gesendet an ", "Request sent to ") .. n .. L(" Freunde: ", " friends: ") .. qty .. "x " .. PC.ItemName(item))
  if refreshOrders then refreshOrders() end
  return id
end

local function currentOrder()
  local o = db.orders.current and db.orders.out[db.orders.current]
  return o
end

function PC.CloseOrder(id)
  local o = db.orders.out[id]
  if not o or o.state == "closed" then return end
  o.state = "closed"
  PC.SendFriends("X|1|" .. id)
  if refreshOrders then refreshOrders() end
end

function PC.AcceptAnswer(id, fk)
  local o = db.orders.out[id]
  local a = o and o.answers[fk]
  if not o or not a or o.state ~= "open" then return end
  o.state = "accepted"; o.chosen = fk
  for _, c in ipairs(API.OnlineFriends()) do
    if c.name == a.name then PC.Enqueue(c.name, "C|1|" .. id) else PC.Enqueue(c.name, "X|1|" .. id) end
  end
  say(L("Zusage gesendet an ", "Accepted offer of ") .. a.name .. ". " .. L("Weiter per Flüstern, Post oder Handel.", "Continue by whisper, mail or trade."))
  if refreshOrders then refreshOrders() end
end

-- was der Auftraggeber selbst mitbringen muss = Antwort "bringe"
function PC.TrackBring(id, fk)
  local o = db.orders.out[id]
  local a = o and o.answers[fk]
  if not a then return end
  if #a.bring == 0 then say(L("Bei diesem Angebot musst du kein Material bringen.", "With this offer you do not have to bring any materials.")) return end
  if PC.TrackItems then PC.TrackItems(a.bring, PC.ItemName(o.item) .. " x" .. o.qty) end
end

----------------------------------------------------------------------
-- Empfangen
----------------------------------------------------------------------

PC.handlers.R = function(c, rest)
  if not db.ordersOn or db.dnd then return end
  local f = split(rest)
  local id, item = f[1], tonumber(f[2])
  if not id or id == "" or #id > 8 or not item then return end
  local fk = API.FriendKey(c)
  local now = time()
  if lastReq[fk] and now - lastReq[fk] < RATE then return end      -- zu viele Anfragen vom selben Freund
  lastReq[fk] = now
  if not PC.CanCraft(item) then
    db.stats.ordersSeen = (db.stats.ordersSeen or 0) + 1            -- nur wer das Rezept kennt, sieht etwas
    return
  end
  local count = 0
  for k, e in pairs(db.orders.inc) do
    if now - e.t > EXPIRE then db.orders.inc[k] = nil else count = count + 1 end
  end
  if count >= MAX_INC then return end
  db.orders.inc[fk .. ":" .. id] = {
    fk = fk, from = c.name, id = id, item = item,
    qty = math.max(1, math.min(999, tonumber(f[3]) or 1)),
    mat = MAT_NEXT[f[4] or ""] and f[4] or "s",
    tip = math.max(0, math.min(99999, tonumber(f[5]) or 0)),
    note = PC.Clean(f[6], 50), t = now, state = "new",
  }
  say("|cffffcc5c" .. c.name .. "|r " .. L("sucht einen Handwerker: ", "is looking for a crafter: ") .. (tonumber(f[3]) or 1) .. "x " .. PC.ItemName(item))
  if showNextToast then showNextToast() end
  if refreshOrders then refreshOrders() end
end

PC.handlers.A = function(c, rest)
  local f = split(rest)
  local o = db.orders.out[f[1] or ""]
  if not o or o.state ~= "open" or time() - o.t > EXPIRE then return end
  local fk = API.FriendKey(c)
  o.answers[fk] = {
    fk = fk, name = c.name, fee = (f[2] == "t" or f[2] == "g" or f[2] == "n") and f[2] or "f",
    gold = math.max(0, math.min(99999, tonumber(f[3]) or 0)),
    prov = parseList(f[4]), bring = parseList(f[5]), note = PC.Clean(f[6], 50), t = time(),
  }
  local a = o.answers[fk]
  say("|cffffcc5c" .. c.name .. "|r " .. L("baut dir ", "can make ") .. PC.ItemName(o.item) .. " · " .. feeText(a.fee, a.gold)
    .. (#a.prov > 0 and (" · " .. L("stellt: ", "provides: ") .. listText(a.prov)) or "")
    .. (#a.bring > 0 and (" · " .. L("du bringst: ", "you bring: ") .. listText(a.bring)) or ""))
  if refreshOrders then refreshOrders() end
end

PC.handlers.C = function(c, rest)
  local e = db.orders.inc[API.FriendKey(c) .. ":" .. (rest or "")]
  if not e or e.state ~= "answered" then return end
  e.state = "accepted"
  say("|cffffcc5c" .. c.name .. "|r " .. L("hat dein Angebot angenommen: ", "accepted your offer: ") .. e.qty .. "x " .. PC.ItemName(e.item)
    .. ". " .. L("Melde dich bei ihm (Flüstern, Post oder Handel).", "Get in touch (whisper, mail or trade)."))
  if refreshOrders then refreshOrders() end
end

PC.handlers.X = function(c, rest)
  local e = db.orders.inc[API.FriendKey(c) .. ":" .. (rest or "")]
  if not e then return end
  e.state = "closed"
  if showNextToast then showNextToast() end
  if refreshOrders then refreshOrders() end
end

----------------------------------------------------------------------
-- Antworten (Handwerker)
----------------------------------------------------------------------

function PC.SendAnswer(e, fee, gold, provided, note)
  local rec = PC.OwnRecipe(e.item)
  local prov, bring = {}, {}
  for i, r in ipairs((rec and rec.reag) or {}) do
    local x = r[1] .. ":" .. (r[2] * e.qty)
    if provided[i] then prov[#prov + 1] = x else bring[#bring + 1] = x end
  end
  fee = (fee == "t" or fee == "g" or fee == "n") and fee or "f"
  gold = math.max(0, math.min(99999, tonumber(gold) or 0))
  local head = string.format("A|1|%s|%s|%d|%s|%s|", e.id, fee, gold, table.concat(prov, ","), table.concat(bring, ","))
  local room = math.max(0, 250 - #head)
  local msg = head .. PC.Clean(note, math.min(50, room))
  PC.Enqueue(e.from, msg)
  e.state = "answered"
  say(L("Angebot gesendet an ", "Offer sent to ") .. e.from .. ".")
  if showNextToast then showNextToast() end
  if refreshOrders then refreshOrders() end
end

function PC.IgnoreOrder(e)
  e.state = "ignored"
  if showNextToast then showNextToast() end
  if refreshOrders then refreshOrders() end
end

----------------------------------------------------------------------
-- Aufräumen (jede Minute)
----------------------------------------------------------------------

PC.OnMinute = function()
  if not db then return end
  local now = time()
  for k, e in pairs(db.orders.inc) do
    if now - e.t > EXPIRE then db.orders.inc[k] = nil end
  end
  for id, o in pairs(db.orders.out) do
    if now - o.t > EXPIRE then
      if o.state == "open" then o.state = "closed" end
      if now - o.t > 6 * EXPIRE then db.orders.out[id] = nil end
    end
  end
  if refreshOrders then refreshOrders() end
end

----------------------------------------------------------------------
-- Oberfläche: Hinweisfenster (Toast) und Antwortfenster
----------------------------------------------------------------------

local toast, reply

local function incTerms(e)
  local t = { MAT_INC[e.mat] }
  if e.tip > 0 then t[#t + 1] = L("Trinkgeld ", "tip ") .. e.tip .. " g" end
  if e.note ~= "" then t[#t + 1] = e.note end
  return table.concat(t, " · ")
end

local function buildReply()
  local U = API.UI
  local C = U.C
  local f = U.Panel("BNBCraftReply")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetSize(420, 440)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  f:SetBackdropBorderColor(unpack(C.sun))
  f:EnableMouse(true); f:SetMovable(true); f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  f:Hide()
  if UISpecialFrames then table.insert(UISpecialFrames, "BNBCraftReply") end
  f.title = U.Text(f, 14, C.sun); f.title:SetPoint("TOPLEFT", 14, -12)
  f.sum = U.Text(f, 11, C.dim); f.sum:SetPoint("TOPLEFT", 14, -34); f.sum:SetWidth(390)
  local fl = U.Text(f, 11, C.dim); fl:SetPoint("TOPLEFT", 14, -68); fl:SetText(L("Was willst du dafür?", "What do you want for it?"))
  f.feeBtns = {}
  local fees = { { "f", L("Kostenlos", "Free") }, { "t", L("Trinkgeld", "Tip") }, { "g", L("Gold", "Gold") }, { "n", L("Verhandlung", "Negotiable") } }
  for i, d in ipairs(fees) do
    local b = U.FlatButton(f, d[2], 92, 22, function() f.fee = d[1]; f.Paint() end)
    b:SetPoint("TOPLEFT", 14 + (i - 1) * 98, -86)
    b:SetScript("OnEnter", nil); b:SetScript("OnLeave", nil)
    f.feeBtns[d[1]] = b
  end
  f.gold = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  f.gold:SetSize(70, 22); f.gold:SetPoint("TOPLEFT", 14, -114)
  U.Flat(f.gold, C.field); f.gold:SetFont(U.FONT, 12, ""); f.gold:SetTextColor(unpack(C.text))
  f.gold:SetAutoFocus(false); f.gold:SetTextInsets(6, 6, 0, 0); f.gold:SetNumeric(true); f.gold:SetMaxLetters(5)
  f.gold:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  f.goldL = U.Text(f, 11, C.dim); f.goldL:SetPoint("LEFT", f.gold, "RIGHT", 6, 0); f.goldL:SetText(L("Gold", "gold"))
  local ml = U.Text(f, 11, C.dim); ml:SetPoint("TOPLEFT", 14, -148); ml:SetText(L("Material: wer stellt was? (Klick wechselt)", "Materials: who provides what? (click to toggle)"))
  f.mat = {}
  for i = 1, 8 do
    local row = CreateFrame("Button", nil, f, "BackdropTemplate")
    row:SetHeight(22); row:SetPoint("TOPLEFT", 14, -166 - (i - 1) * 24); row:SetPoint("RIGHT", f, "RIGHT", -14, 0)
    U.Flat(row, C.card, C.card)
    row.name = U.Text(row, 12, C.text); row.name:SetPoint("LEFT", 8, 0); row.name:SetWidth(250); row.name:SetWordWrap(false)
    row.who = U.Text(row, 11, C.sun); row.who:SetPoint("RIGHT", -8, 0)
    row:SetScript("OnClick", function(self) f.prov[self.i] = not f.prov[self.i]; f.Paint() end)
    row.i = i
    f.mat[i] = row
  end
  local nl = U.Text(f, 11, C.dim); nl:SetPoint("TOPLEFT", 14, -362); nl:SetText(L("Notiz (optional)", "Note (optional)"))
  f.note = CreateFrame("EditBox", nil, f, "BackdropTemplate")
  f.note:SetHeight(22); f.note:SetPoint("TOPLEFT", 14, -380); f.note:SetPoint("RIGHT", f, "RIGHT", -14, 0)
  U.Flat(f.note, C.field); f.note:SetFont(U.FONT, 12, ""); f.note:SetTextColor(unpack(C.text))
  f.note:SetAutoFocus(false); f.note:SetTextInsets(6, 6, 0, 0); f.note:SetMaxLetters(50)
  f.note:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  local ok = U.FlatButton(f, L("Angebot senden", "Send offer"), 140, 24, function()
    if f.e then PC.SendAnswer(f.e, f.fee, f.gold:GetText(), f.prov, f.note:GetText()) end
    f:Hide()
  end)
  ok:SetPoint("BOTTOMRIGHT", -14, 10)
  local cancel = U.FlatButton(f, L("Abbrechen", "Cancel"), 100, 24, function() f:Hide() end)
  cancel:SetPoint("RIGHT", ok, "LEFT", -8, 0)
  function f.Paint()
    for k, b in pairs(f.feeBtns) do
      if k == f.fee then b:SetBackdropBorderColor(unpack(C.sun)); b:SetBackdropColor(unpack(C.cardHover)); b.label:SetTextColor(unpack(C.sun))
      else b:SetBackdropBorderColor(unpack(C.edge)); b:SetBackdropColor(unpack(C.card)); b.label:SetTextColor(unpack(C.text)) end
    end
    local useGold = (f.fee == "t" or f.fee == "g")
    f.gold:SetShown(useGold); f.goldL:SetShown(useGold)
    for i, row in ipairs(f.mat) do
      local r = f.reag and f.reag[i]
      if r then
        row.name:SetText(r[2] * (f.e and f.e.qty or 1) .. "x " .. PC.ItemName(r[1]))
        row.who:SetText(f.prov[i] and L("ich stelle", "I provide") or L("du bringst", "you bring"))
        row:Show()
      else row:Hide() end
    end
  end
  return f
end

local function openReply(e)
  reply = reply or buildReply()
  local f = reply
  local rec = PC.OwnRecipe(e.item)
  f.e = e
  f.reag = (rec and rec.reag) or {}
  f.title:SetText(e.from .. L(" sucht: ", " wants: ") .. e.qty .. "x " .. PC.ItemName(e.item))
  f.sum:SetText(incTerms(e))
  f.fee = e.tip > 0 and "t" or "f"
  f.gold:SetText(e.tip > 0 and tostring(e.tip) or "")
  f.prov = {}
  for i = 1, #f.reag do f.prov[i] = (e.mat == "k") end          -- "Handwerker stellt" = alles stellen, sonst nichts vorbelegt
  f.note:SetText("")
  f.Paint()
  f:Show()
end

local function buildToast()
  local U = API.UI
  local C = U.C
  local f = U.Panel("BNBCraftToast")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetSize(400, 92)
  f:SetPoint("TOP", UIParent, "TOP", 0, -140)
  f:SetBackdropBorderColor(unpack(C.sun))
  f:Hide()
  f.t1 = U.Text(f, 13, C.sun); f.t1:SetPoint("TOPLEFT", 12, -10); f.t1:SetWidth(376)
  f.t2 = U.Text(f, 12, C.text); f.t2:SetPoint("TOPLEFT", 12, -30); f.t2:SetWidth(376)
  f.t3 = U.Text(f, 10, C.dim); f.t3:SetPoint("TOPLEFT", 12, -48); f.t3:SetWidth(376)
  local yes = U.FlatButton(f, L("Ich bau das", "I will make it"), 130, 22, function()
    if f.e then openReply(f.e) end
  end)
  yes:SetPoint("BOTTOMLEFT", 12, 8)
  local no = U.FlatButton(f, L("Ignorieren", "Ignore"), 100, 22, function() if f.e then PC.IgnoreOrder(f.e) end end)
  no:SetPoint("LEFT", yes, "RIGHT", 8, 0)
  return f
end

showNextToast = function()
  if not db or not API then return end
  local best
  local now = time()
  for _, e in pairs(db.orders.inc) do
    if e.state == "new" and now - e.t <= EXPIRE and (not best or e.t < best.t) then best = e end
  end
  if not best then if toast then toast:Hide() end return end
  toast = toast or buildToast()
  toast.e = best
  toast.t1:SetText(best.from .. L(" sucht einen Handwerker", " is looking for a crafter"))
  toast.t2:SetText(best.qty .. "x " .. PC.ItemName(best.item))
  toast.t3:SetText(incTerms(best))
  toast:Show()
end

----------------------------------------------------------------------
-- Reiter "Aufträge"
----------------------------------------------------------------------

local W = {}      -- Elemente des Reiters

local function setOrderItem(id)
  orderItem = id
  if W.item then W.item:SetText(id and PC.ItemName(id) or "") end
end

function PC.PrefillOrder(id, qty)
  setOrderItem(id)
  if W.qty and qty then W.qty:SetText(tostring(qty)) end
  if refreshOrders then refreshOrders() end
end

-- Eingabefeld: Gegenstandslink, ID oder Name eines bekannten Rezepts
local function parseItemInput(text)
  text = text or ""
  local id = PC.IdFromLink(text) or tonumber(text)
  if id then return id end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  if #text >= 3 then
    local r = PC.Search(text)
    if r[1] then return r[1].id end
  end
  return nil
end

local function insertLink(link)
  if W.item and W.item:HasFocus() and type(link) == "string" then
    W.item:SetText(link)
    orderItem = PC.IdFromLink(link)
    W.item:ClearFocus()
    return true
  end
end

local ANSWER_ROWS, INC_ROWS = 3, 3

local function buildOrders(page)
  local U = API.UI
  local C = U.C
  local function head(text, y)
    local t = U.Text(page, 12, C.sun); t:SetPoint("TOPLEFT", 12, y); t:SetText(text)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(unpack(C.edge)); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 12, y - 16); line:SetPoint("TOPRIGHT", -12, y - 16)
    return t
  end
  local function edit(w, parent)
    local e = CreateFrame("EditBox", nil, parent or page, "BackdropTemplate")
    e:SetSize(w, 24)
    U.Flat(e, C.field)
    e:SetFont(U.FONT, 12, ""); e:SetTextColor(unpack(C.text)); e:SetAutoFocus(false); e:SetTextInsets(8, 8, 0, 0)
    e:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function(s) s:SetBackdropBorderColor(unpack(C.sun)) end)
    e:SetScript("OnEditFocusLost", function(s) s:SetBackdropBorderColor(unpack(C.edge)) end)
    return e
  end
  head(L("Neue Anfrage an alle Freunde", "New request to all friends"), -8)
  W.item = edit(290); W.item:SetPoint("TOPLEFT", 12, -30)
  W.item:SetScript("OnTextChanged", function(s, user) if user then orderItem = parseItemInput(s:GetText()) end end)
  W.itemHint = U.Text(page, 10, C.dim); W.itemHint:SetPoint("LEFT", W.item, "RIGHT", 8, 0)
  W.itemHint:SetText(L("Link per Shift-Klick oder Name", "shift-click a link or type a name"))
  W.qty = edit(50); W.qty:SetPoint("TOPLEFT", 12, -60); W.qty:SetNumeric(true); W.qty:SetMaxLetters(3); W.qty:SetText("1")
  local ql = U.Text(page, 11, C.dim); ql:SetPoint("LEFT", W.qty, "RIGHT", 6, 0); ql:SetText(L("Stück", "pcs"))
  W.mat = "s"
  W.matBtn = U.FlatButton(page, MAT_REQ.s, 210, 24, function()
    W.mat = MAT_NEXT[W.mat]; W.matBtn.label:SetText(MAT_REQ[W.mat])
  end)
  W.matBtn:SetPoint("LEFT", ql, "RIGHT", 14, 0)
  W.tip = edit(60); W.tip:SetNumeric(true); W.tip:SetMaxLetters(5); W.tip:SetPoint("LEFT", W.matBtn, "RIGHT", 10, 0)
  local tl = U.Text(page, 11, C.dim); tl:SetPoint("LEFT", W.tip, "RIGHT", 6, 0); tl:SetText(L("g Trinkgeld", "g tip"))
  W.note = edit(300); W.note:SetPoint("TOPLEFT", 12, -90); W.note:SetMaxLetters(50)
  local nl = U.Text(page, 10, C.dim); nl:SetPoint("LEFT", W.note, "RIGHT", 8, 0); nl:SetText(L("Notiz (optional)", "note (optional)"))
  local send = U.FlatButton(page, L("An alle Freunde senden", "Send to all friends"), 190, 24, function()
    local item = orderItem or parseItemInput(W.item:GetText())
    PC.SendOrder(item, W.qty:GetText(), W.mat, W.tip:GetText(), W.note:GetText())
  end)
  send:SetPoint("TOPLEFT", 12, -122)
  W.status = U.Text(page, 10, C.dim); W.status:SetPoint("LEFT", send, "RIGHT", 10, 0)

  W.headOwn = head(L("Meine Anfrage und Angebote", "My request and offers"), -160)
  W.close = U.FlatButton(page, L("Schließen", "Close"), 90, 20, function()
    if db.orders.current then PC.CloseOrder(db.orders.current) end
  end)
  W.close:SetPoint("TOPRIGHT", -12, -158)
  W.ownText = U.Text(page, 11, C.text); W.ownText:SetPoint("TOPLEFT", 12, -182); W.ownText:SetWidth(440)
  W.ans = {}
  for i = 1, ANSWER_ROWS do
    local r = CreateFrame("Frame", nil, page, "BackdropTemplate")
    r:SetHeight(44); r:SetPoint("TOPLEFT", 12, -200 - (i - 1) * 48); r:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    U.Flat(r, C.card, C.card)
    r.l1 = U.Text(r, 12, C.sun); r.l1:SetPoint("TOPLEFT", 8, -6); r.l1:SetWidth(300); r.l1:SetWordWrap(false)
    r.l2 = U.Text(r, 10, C.dim); r.l2:SetPoint("TOPLEFT", 8, -24); r.l2:SetWidth(300); r.l2:SetWordWrap(false)
    r.accept = U.FlatButton(r, L("Annehmen", "Accept"), 90, 18, function() PC.AcceptAnswer(r.oid, r.fk) end)
    r.accept:SetPoint("TOPRIGHT", -6, -4)
    r.track = U.FlatButton(r, L("Material", "Materials"), 90, 18, function() PC.TrackBring(r.oid, r.fk) end)
    r.track:SetPoint("TOPRIGHT", -6, -24)
    r.chat = U.FlatButton(r, L("Post", "Mail"), 52, 18, function()
      if not API.OpenMailTo(r.who) then
        PC.say(L("Öffne das Post-Fenster am Briefkasten, dann erneut klicken. Oder flüstere ", "Open the mail window at a mailbox and click again. Or whisper ") .. r.who)
      end
    end)
    r.chat:SetPoint("RIGHT", r.accept, "LEFT", -6, 0)
    r:Hide()
    W.ans[i] = r
  end

  W.headInc = head(L("Anfragen von Freunden", "Requests from friends"), -352)
  W.inc = {}
  for i = 1, INC_ROWS do
    local r = CreateFrame("Frame", nil, page, "BackdropTemplate")
    r:SetHeight(26); r:SetPoint("TOPLEFT", 12, -374 - (i - 1) * 30); r:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    U.Flat(r, C.card, C.card)
    r.l = U.Text(r, 11, C.text); r.l:SetPoint("LEFT", 8, 0); r.l:SetWidth(280); r.l:SetWordWrap(false)
    r.yes = U.FlatButton(r, L("Ich bau das", "I make it"), 90, 18, function() if r.e then openReply(r.e) end end)
    r.yes:SetPoint("RIGHT", -6, 0)
    r.no = U.FlatButton(r, "×", 20, 18, function() if r.e then PC.IgnoreOrder(r.e) end end)
    r.no:SetPoint("RIGHT", r.yes, "LEFT", -4, 0)
    r:Hide()
    W.inc[i] = r
  end
  W.empty = U.Text(page, 10, C.dim); W.empty:SetPoint("TOPLEFT", 12, -378)
  W.empty:SetText(L("Keine offenen Anfragen.", "No open requests."))

  -- Shift-Klick auf Gegenstände füllt das Eingabefeld, solange es den Fokus hat
  if hooksecurefunc then
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", insertLink) end
    if HandleModifiedItemClick then hooksecurefunc("HandleModifiedItemClick", insertLink) end
  end
end

local function answerLines(o, a)
  local l1 = a.name .. "  ·  " .. feeText(a.fee, a.gold) .. (a.note ~= "" and ("  ·  " .. a.note) or "")
  local parts = {}
  if #a.prov > 0 then parts[#parts + 1] = L("stellt: ", "provides: ") .. listText(a.prov) end
  if #a.bring > 0 then parts[#parts + 1] = L("du bringst: ", "you bring: ") .. listText(a.bring) end
  if #parts == 0 then parts[1] = L("Material nach Absprache", "materials to be agreed") end
  return l1, table.concat(parts, "  ·  ")
end

refreshOrders = function()
  if not W.ans or not db then return end
  local o = currentOrder()
  if o then
    local st = o.state == "open" and L("offen", "open") or o.state == "accepted" and L("angenommen", "accepted") or L("beendet", "closed")
    W.ownText:SetText(o.qty .. "x " .. PC.ItemName(o.item) .. "  ·  " .. MAT_REQ[o.mat] .. (o.tip > 0 and ("  ·  " .. o.tip .. " g " .. L("Trinkgeld", "tip")) or "")
      .. "  ·  " .. st .. "  ·  " .. PC.Ago(o.t))
  else
    W.ownText:SetText(L("Noch keine Anfrage gestellt.", "No request placed yet."))
  end
  local list = {}
  if o then for _, a in pairs(o.answers) do list[#list + 1] = a end end
  table.sort(list, function(x, y) return x.t < y.t end)
  for i = 1, ANSWER_ROWS do
    local r, a = W.ans[i], list[i]
    if a then
      r.oid, r.fk, r.who = o.id, a.fk, a.name
      r.l1:SetText((o.chosen == a.fk) and ("|cff73dfb3✓|r " .. a.name) or "")
      local l1, l2 = answerLines(o, a)
      r.l1:SetText(((o.chosen == a.fk) and "|cff73dfb3✓|r " or "") .. l1)
      r.l2:SetText(l2)
      r.accept:SetShown(o.state == "open")
      r:Show()
    else
      r:Hide()
    end
  end
  if #list == 0 and o and o.state == "open" then W.ownText:SetText(W.ownText:GetText() .. "  ·  " .. L("noch keine Angebote", "no offers yet")) end
  -- eingehende Anfragen
  local inc = {}
  for _, e in pairs(db.orders.inc) do if e.state == "new" or e.state == "answered" or e.state == "accepted" then inc[#inc + 1] = e end end
  table.sort(inc, function(x, y) return x.t > y.t end)
  W.empty:SetShown(#inc == 0)
  for i = 1, INC_ROWS do
    local r, e = W.inc[i], inc[i]
    if e then
      r.e = e
      local st = e.state == "answered" and (" |cff9a99b8(" .. L("Angebot gesendet", "offer sent") .. ")|r")
        or e.state == "accepted" and (" |cff73dfb3(" .. L("angenommen", "accepted") .. ")|r") or ""
      r.l:SetText("|cffffcc5c" .. e.from .. "|r  " .. e.qty .. "x " .. PC.ItemName(e.item) .. st)
      r.yes:SetShown(e.state == "new"); r.no:SetShown(e.state == "new")
      r:Show()
    else
      r.e = nil; r:Hide()
    end
  end
  if W.status then W.status:SetText("") end
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------

PC.OnInit(function()
  db, API = PC.DB(), PC.API()
  db.orders = db.orders or {}
  db.orders.out = db.orders.out or {}
  db.orders.inc = db.orders.inc or {}
  API.RegisterTab("orders", L("Aufträge", "Orders"), buildOrders, refreshOrders)
  PC.tabRefresh[#PC.tabRefresh + 1] = function() if W.ans then refreshOrders() end end
  math.randomseed(time())
end)

PC.RefreshOrders = function() if refreshOrders then refreshOrders() end end
PC.ShowToast = function() if showNextToast then showNextToast() end end
