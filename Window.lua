local _, ns = ...

local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local math_max = math.max
local string_format = string.format

local CreateFrame = CreateFrame
local UIParent = UIParent

local Window = {}
ns.Window = Window

local frame = nil
local titleText = nil
local spellsTab = nil
local profsTab = nil
local scrollChild = nil
local rows = {}
local goButtons = {}
local headerButtons = {}
local showAllCheck = nil

local function GetRow(index)
    local fs = rows[index]
    if fs then return fs end
    fs = scrollChild:CreateFontString(nil, "OVERLAY")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    fs:SetJustifyH("LEFT")
    fs:SetWidth(356)
    fs:SetWordWrap(false)
    rows[index] = fs
    return fs
end

local function GetGoButton(index)
    local btn = goButtons[index]
    if btn then return btn end
    local tmpl = BackdropTemplateMixin and "BackdropTemplate" or nil
    btn = CreateFrame("Button", nil, scrollChild, tmpl)
    btn:SetSize(34, 15)
    if btn.SetBackdrop then
        btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        btn:SetBackdropColor(0.14, 0.28, 0.18, 0.95)
        btn:SetBackdropBorderColor(0.35, 0.88, 0.50, 0.9)
    end
    local lbl = btn:CreateFontString(nil, "OVERLAY")
    lbl:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    lbl:SetPoint("CENTER")
    lbl:SetTextColor(0.60, 1.0, 0.72, 1)
    lbl:SetText("Go")
    btn:SetScript("OnClick", function(self)
        if self.trainer and ns.SetTrainerWaypoint then
            ns.SetTrainerWaypoint(self.trainer)
        end
    end)
    goButtons[index] = btn
    return btn
end

local function GetHeaderButton(index)
    local btn = headerButtons[index]
    if btn then return btn end
    btn = CreateFrame("Button", nil, scrollChild)
    btn:SetSize(305, 16)
    btn:SetScript("OnClick", function(self)
        if self.profName and ns.db then
            if type(ns.db.collapsedProfs) ~= "table" then ns.db.collapsedProfs = {} end
            ns.db.collapsedProfs[self.profName] = not ns.db.collapsedProfs[self.profName]
            Window.Refresh()
        end
    end)
    headerButtons[index] = btn
    return btn
end

local function HideHeaderButtons(fromIdx)
    for i = fromIdx, #headerButtons do
        headerButtons[i]:Hide()
    end
end

local function HideGoButtons(fromIdx)
    for i = fromIdx, #goButtons do
        goButtons[i]:Hide()
    end
end

local function HideRows(fromIdx)
    for i = fromIdx, #rows do
        rows[i]:Hide()
    end
end

local function AddLine(idx, y, text, r, g, b, fontSize)
    idx = idx + 1
    local fs = GetRow(idx)
    fs:SetFont("Fonts\\FRIZQT__.TTF", fontSize or 11, "OUTLINE")
    fs:SetTextColor(r or 1, g or 1, b or 1, 1)
    fs:SetText(text)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 6, y)
    fs:Show()
    return idx, y - math_max(15, (fontSize or 11) + 4)
end

local function BuildSpellsView()
    local classFile, className, playerLvl = ns.GetPlayerClassAndLevel()
    local upcomingMax = playerLvl + (ns.db and ns.db.showUpcoming or 4)

    -- Prefer live trainer cache if populated; fall back to built-in Classic catalog.
    local trained = ns.db and ns.db.trainedClassSpells and ns.db.trainedClassSpells[classFile]
    local source = {}
    local fromLive = false
    if trained and #trained > 0 then
        fromLive = true
        for i = 1, #trained do
            local e = trained[i]
            source[#source + 1] = { level = e.level, name = e.name, rank = e.rank or "", cost = e.cost or 0 }
        end
    else
        local base = ns.CLASS_SPELLS and ns.CLASS_SPELLS[classFile] or {}
        for i = 1, #base do
            local e = base[i]
            source[#source + 1] = { level = e[1], name = e[2], rank = e[3] or "", cost = 0 }
        end
    end

    local knownMap = ns.BuildKnownSpellMap and ns.BuildKnownSpellMap() or nil
    local avail = {}
    local upcoming = {}
    for i = 1, #source do
        local s = source[i]
        local alreadyKnown = knownMap and ns.IsSpellKnownInMap(knownMap, s.name, s.rank)
        if not alreadyKnown then
            if s.level <= playerLvl then
                avail[#avail + 1] = s
            elseif s.level <= upcomingMax then
                upcoming[#upcoming + 1] = s
            end
        end
    end

    local idx, y, gIdx = 0, -6, 0
    local srcLabel = fromLive and "live costs" or "~est. costs (visit trainer for exact)"
    idx, y = AddLine(idx, y, string_format("%s (Lv %d) — %s", className, playerLvl, srcLabel), 0.72, 0.78, 0.86, 10)
    local nearest = ns.GetNearestTrainer and ns.GetNearestTrainer(classFile)
    if nearest then
        idx, y = AddLine(idx, y, string_format("Nearest: %s (%s %.1f, %.1f)", nearest.name, nearest.zone, nearest.x, nearest.y), 0.45, 0.88, 0.98, 10)
        gIdx = gIdx + 1
        local gb = GetGoButton(gIdx)
        gb.trainer = nearest
        gb:ClearAllPoints()
        gb:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", -4, y + 15)
        gb:Show()
    end
    y = y - 4

    local totalCopper = 0
    local anyEst = false
    for i = 1, #avail do
        local s = avail[i]
        if s.cost and s.cost > 0 then
            totalCopper = totalCopper + s.cost
        else
            totalCopper = totalCopper + (ns.EstimateSpellCost and ns.EstimateSpellCost(s.level) or 0)
            anyEst = true
        end
    end
    local totalStr = ""
    if #avail > 0 and totalCopper > 0 then
        totalStr = "  —  Total: " .. (anyEst and "~" or "") .. ns.FormatMoney(totalCopper)
    end
    idx, y = AddLine(idx, y, string_format("Available Now (Lv <= %d)  [%d]%s", playerLvl, #avail, totalStr), 0.35, 0.92, 0.56, 12)
    if #avail == 0 then
        idx, y = AddLine(idx, y, "  No spells listed at or below your current level.", 0.65, 0.65, 0.65, 11)
    else
        for i = #avail, 1, -1 do
            local s = avail[i]
            local rankStr = (s.rank ~= "") and (" (" .. s.rank .. ")") or ""
            local costVal = (s.cost and s.cost > 0) and s.cost or (ns.EstimateSpellCost and ns.EstimateSpellCost(s.level) or 0)
            local costPrefix = (s.cost and s.cost > 0) and "  " or "  ~"
            local costStr = (costVal > 0) and (costPrefix .. ns.FormatMoney(costVal)) or ""
            idx, y = AddLine(idx, y, string_format("  [Lv %d] %s%s%s", s.level, s.name, rankStr, costStr), 0.96, 0.96, 0.96, 11)
        end
    end

    y = y - 8
    idx, y = AddLine(idx, y, string_format("Upcoming (Next %d Levels)  [%d]", ns.db.showUpcoming or 4, #upcoming), 1.0, 0.82, 0.25, 12)
    if #upcoming == 0 then
        idx, y = AddLine(idx, y, "  Nothing upcoming in the next few levels.", 0.65, 0.65, 0.65, 11)
    else
        for i = 1, #upcoming do
            local s = upcoming[i]
            local rankStr = (s.rank ~= "") and (" (" .. s.rank .. ")") or ""
            local costVal = (s.cost and s.cost > 0) and s.cost or (ns.EstimateSpellCost and ns.EstimateSpellCost(s.level) or 0)
            local costPrefix = (s.cost and s.cost > 0) and "  " or "  ~"
            local costStr = (costVal > 0) and (costPrefix .. ns.FormatMoney(costVal)) or ""
            idx, y = AddLine(idx, y, string_format("  [Lv %d] %s%s%s", s.level, s.name, rankStr, costStr), 0.84, 0.84, 0.84, 11)
        end
    end

    HideRows(idx + 1)
    HideGoButtons(gIdx + 1)
    HideHeaderButtons(1)
    scrollChild:SetHeight(math_max(280, -y + 12))
end

local function BuildProfsView()
    local profs = (ns.Scanner and ns.Scanner.GetPlayerProfessions and ns.Scanner.GetPlayerProfessions()) or {}
    local idx, y, gIdx, hIdx = 0, -6, 0, 0
    local showAll = ns.db and ns.db.showAllProfRecipes == true
    local collapsedMap = (ns.db and type(ns.db.collapsedProfs) == "table") and ns.db.collapsedProfs or {}

    if #profs == 0 then
        HideGoButtons(1)
        HideHeaderButtons(1)
        idx, y = AddLine(idx, y, "No professions or secondary skills learned yet.", 0.72, 0.72, 0.72, 11)
        HideRows(idx + 1)
        scrollChild:SetHeight(280)
        return
    end

    for i = 1, #profs do
        local p = profs[i]
        local isCollapsed = collapsedMap[p.name] == true
        local prefix = isCollapsed and "[+] " or "[-] "
        local headerY = y
        idx, y = AddLine(idx, y, string_format("%s%s  (%d / %d)", prefix, p.name, p.rank, p.maxRank), 0.45, 0.85, 1.0, 12)
        hIdx = hIdx + 1
        local hb = GetHeaderButton(hIdx)
        hb.profName = p.name
        hb:ClearAllPoints()
        hb:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, headerY)
        hb:Show()

        local nearest = ns.GetNearestTrainer and ns.GetNearestTrainer(p.name)
        if nearest then
            gIdx = gIdx + 1
            local gb = GetGoButton(gIdx)
            gb.trainer = nearest
            gb:ClearAllPoints()
            gb:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", -4, headerY)
            gb:Show()
            if not isCollapsed then
                idx, y = AddLine(idx, y, string_format("  Trainer: %s (%s %.1f, %.1f)", nearest.name, nearest.zone, nearest.x, nearest.y), 0.62, 0.78, 0.86, 10)
            end
        end

        if not isCollapsed then
            local tiers = ns.PROFESSION_TIERS or {}
            for ti = 1, #tiers do
                local t = tiers[ti]
                if p.maxRank <= t.cap and p.rank >= t.req then
                    idx, y = AddLine(idx, y, string_format("  -> Eligible for %s (%d max) at trainer!", t.next, t.nextCap), 0.35, 0.95, 0.50, 11)
                end
            end

            local cached = ns.db and ns.db.professions and ns.db.professions[p.name]
            if cached and #cached > 0 then
                local shown = 0
                local hiddenCount = 0
                for ci = 1, #cached do
                    local r = cached[ci]
                    local inRange = showAll or (r.status == "available") or ((r.reqSkill or 0) <= ((p.rank or 0) + 25))
                    if inRange then
                        local color = (r.status == "available") and { 0.95, 0.95, 0.95 } or { 0.68, 0.68, 0.68 }
                        local tag = (r.status == "available") and " [Ready]" or ""
                        local costStr = (r.cost and r.cost > 0) and ("  " .. ns.FormatMoney(r.cost)) or ""
                        idx, y = AddLine(idx, y, string_format("  [%d] %s%s%s", r.reqSkill or 0, r.name, tag, costStr), color[1], color[2], color[3], 11)
                        shown = shown + 1
                    else
                        hiddenCount = hiddenCount + 1
                    end
                end
                if shown == 0 and hiddenCount > 0 then
                    idx, y = AddLine(idx, y, string_format("  %d cached beyond +25 skill. Check Show all above.", hiddenCount), 0.62, 0.62, 0.62, 10)
                elseif hiddenCount > 0 then
                    idx, y = AddLine(idx, y, string_format("  ...and %d more beyond +25 skill (check Show all above).", hiddenCount), 0.56, 0.56, 0.56, 10)
                end
            else
                idx, y = AddLine(idx, y, "  Visit a " .. p.name .. " trainer to cache available recipes.", 0.62, 0.62, 0.62, 10)
            end
        end
        y = y - 6
    end

    HideRows(idx + 1)
    HideGoButtons(gIdx + 1)
    HideHeaderButtons(hIdx + 1)
    scrollChild:SetHeight(math_max(280, -y + 12))
end

function Window.Refresh()
    if not frame or not frame:IsShown() then return end
    local tab = (ns.db and ns.db.activeTab) or "spells"
    if tab == "profs" then
        spellsTab:SetAlpha(0.65)
        profsTab:SetAlpha(1.0)
        if showAllCheck then
            showAllCheck:SetChecked(ns.db and ns.db.showAllProfRecipes == true)
            showAllCheck:Show()
        end
        BuildProfsView()
    else
        spellsTab:SetAlpha(1.0)
        profsTab:SetAlpha(0.65)
        if showAllCheck then showAllCheck:Hide() end
        BuildSpellsView()
    end
end

function Window.Show()
    if not frame then Window.Init() end
    frame:Show()
    Window.Refresh()
end

function Window.Toggle()
    if not frame then Window.Init() end
    if frame:IsShown() then
        frame:Hide()
    else
        frame:Show()
        Window.Refresh()
    end
end

function Window.ResetPosition()
    if not frame or not ns.db then return end
    ns.db.point = "CENTER"
    ns.db.relPoint = "CENTER"
    ns.db.x = 0
    ns.db.y = 40
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
end

function Window.Init()
    if frame or not UIParent then return end
    local db = ns.db or ns.DEFAULTS

    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    frame = CreateFrame("Frame", "WoWTrainerListFrame", UIParent, template)
    frame:SetSize(400, 380)
    frame:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "CENTER", db.x or 0, db.y or 40)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint(1)
        if p and rp and ns.db then
            ns.db.point = p
            ns.db.relPoint = rp
            ns.db.x = x
            ns.db.y = y
        end
    end)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
        frame:SetBackdropColor(0.05, 0.06, 0.08, 0.90)
        frame:SetBackdropBorderColor(0.28, 0.34, 0.42, 0.95)
    end
    frame:Hide()

    titleText = frame:CreateFontString(nil, "OVERLAY")
    titleText:SetFont("Fonts\\FRIZQT__.TTF", 13, "OUTLINE")
    titleText:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -10)
    titleText:SetTextColor(0.42, 0.85, 1.0, 1)
    titleText:SetText("RG's Simple Trainer List")

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)

    spellsTab = CreateFrame("Button", nil, frame, template)
    spellsTab:SetSize(110, 22)
    spellsTab:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -32)
    if spellsTab.SetBackdrop then
        spellsTab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        spellsTab:SetBackdropColor(0.12, 0.16, 0.22, 0.95)
        spellsTab:SetBackdropBorderColor(0.32, 0.45, 0.58, 0.9)
    end
    local sLabel = spellsTab:CreateFontString(nil, "OVERLAY")
    sLabel:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    sLabel:SetPoint("CENTER")
    sLabel:SetText("Class Spells")
    spellsTab:SetScript("OnClick", function()
        if ns.db then ns.db.activeTab = "spells" end
        Window.Refresh()
    end)

    profsTab = CreateFrame("Button", nil, frame, template)
    profsTab:SetSize(110, 22)
    profsTab:SetPoint("LEFT", spellsTab, "RIGHT", 6, 0)
    if profsTab.SetBackdrop then
        profsTab:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        profsTab:SetBackdropColor(0.12, 0.16, 0.22, 0.95)
        profsTab:SetBackdropBorderColor(0.32, 0.45, 0.58, 0.9)
    end
    local pLabel = profsTab:CreateFontString(nil, "OVERLAY")
    pLabel:SetFont("Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    pLabel:SetPoint("CENTER")
    pLabel:SetText("Professions")

    showAllCheck = CreateFrame("CheckButton", "WoWTrainerListShowAllCheck", frame, "UICheckButtonTemplate")
    showAllCheck:SetSize(22, 22)
    showAllCheck:SetPoint("LEFT", profsTab, "RIGHT", 10, 0)
    local chkLbl = showAllCheck:CreateFontString(nil, "OVERLAY")
    chkLbl:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    chkLbl:SetPoint("LEFT", showAllCheck, "RIGHT", 1, 0)
    chkLbl:SetTextColor(0.85, 0.85, 0.85, 1)
    chkLbl:SetText("Show all (+25)")
    showAllCheck:SetChecked(db.showAllProfRecipes == true)
    showAllCheck:SetScript("OnClick", function(self)
        if ns.db then
            ns.db.showAllProfRecipes = self:GetChecked() and true or false
        end
        Window.Refresh()
    end)
    showAllCheck:Hide()
    profsTab:SetScript("OnClick", function()
        if ns.db then ns.db.activeTab = "profs" end
        Window.Refresh()
    end)

    local scrollFrame = CreateFrame("ScrollFrame", "WoWTrainerListScroll", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, -60)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 10)

    scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(362, 300)
    scrollFrame:SetScrollChild(scrollChild)
end
