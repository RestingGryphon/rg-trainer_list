local ADDON_NAME, ns = ...

local pcall = pcall
local pairs = pairs
local ipairs = ipairs
local tonumber = tonumber
local tostring = tostring
local type = type
local math_floor = math.floor
local string_format = string.format
local string_lower = string.lower
local string_match = string.match

local CreateFrame = CreateFrame
local UnitLevel = UnitLevel
local UnitClass = UnitClass
local UnitFactionGroup = UnitFactionGroup
local C_Map = C_Map
local GetRealZoneText = GetRealZoneText
local GetZoneText = GetZoneText
local DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME
local issecretvalue = issecretvalue

ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "0.2.12"
ns.PRINT_PREFIX = "|cff6bd9ff[RG's Simple Trainer List]|r "

ns.DEFAULTS = {
    point = "CENTER",
    relPoint = "CENTER",
    x = 0,
    y = 40,
    activeTab = "spells",
    showUpcoming = 4,
    minimapAngle = 220, -- show spells up to +N levels ahead
}

function ns.IsSecret(value)
    return value ~= nil and issecretvalue and issecretvalue(value) or false
end

function ns.SafeString(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "string" then return nil end
    return v
end

function ns.SafeNumber(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end

function ns.Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(ns.PRINT_PREFIX .. tostring(msg))
    end
end

-- Approximate Classic Era spell training cost when a trainer hasn't been visited yet.
function ns.EstimateSpellCost(level)
    level = ns.SafeNumber(level) or 1
    if level <= 2 then return 10
    elseif level <= 6 then return 100
    elseif level <= 10 then return 200
    elseif level <= 14 then return 600
    elseif level <= 18 then return 1200
    elseif level <= 22 then return 2500
    elseif level <= 28 then return 4500
    elseif level <= 34 then return 8000
    elseif level <= 40 then return 14000
    elseif level <= 48 then return 22000
    elseif level <= 54 then return 30000
    else return 40000
    end
end

function ns.FindZoneMapID(zoneName)
    if not zoneName or not C_Map or not C_Map.GetMapChildrenInfo then return nil end
    local target = string_lower(zoneName)
    for _, root in ipairs({ 947, 1414, 1415 }) do
        local ok, kids = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
        if ok and type(kids) == "table" then
            for i = 1, #kids do
                local info = kids[i]
                if type(info) == "table" then
                    local nm = ns.SafeString(info.name)
                    if nm and string_lower(nm) == target then
                        return ns.SafeNumber(info.mapID)
                    end
                end
            end
        end
    end
    return nil
end

function ns.GetNearestTrainer(key)
    local list = ns.TRAINERS and ns.TRAINERS[key]
    if not list or #list == 0 then return nil end
    local faction = "A"
    if UnitFactionGroup then
        local ok, f = pcall(UnitFactionGroup, "player")
        if ok and ns.SafeString(f) == "Horde" then faction = "H" end
    end
    local curZone = ""
    if GetRealZoneText then
        local ok, z = pcall(GetRealZoneText)
        if ok then curZone = string_lower(ns.SafeString(z) or "") end
    end
    if curZone == "" and GetZoneText then
        local ok, z = pcall(GetZoneText)
        if ok then curZone = string_lower(ns.SafeString(z) or "") end
    end

    -- Get player's current map coords (0..100 scale) so we pick the physically closest trainer in-zone.
    local px, py = nil, nil
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        mapID = okM and ns.SafeNumber(mapID) or nil
        if mapID and mapID > 0 then
            local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okP and pos then
                local okXY, x, y = pcall(function() return pos.x, pos.y end)
                if okXY then
                    local sx, sy = ns.SafeNumber(x), ns.SafeNumber(y)
                    if sx and sy and (sx ~= 0 or sy ~= 0) then
                        px = sx * 100
                        py = sy * 100
                    end
                end
            end
        end
    end

    local firstForFaction = nil
    local bestInZone = nil
    local bestDistSq = nil
    for i = 1, #list do
        local t = list[i]
        if t[1] == faction then
            if not firstForFaction then firstForFaction = t end
            if curZone ~= "" and string_lower(t[2]) == curZone then
                if px and py then
                    local dx = t[4] - px
                    local dy = t[5] - py
                    local dSq = dx * dx + dy * dy
                    if not bestDistSq or dSq < bestDistSq then
                        bestDistSq = dSq
                        bestInZone = t
                    end
                elseif not bestInZone then
                    bestInZone = t
                end
            end
        end
    end
    local chosen = bestInZone or firstForFaction
    if chosen then
        return { zone = chosen[2], name = chosen[3], x = chosen[4], y = chosen[5] }
    end
    return nil
end

function ns.SetTrainerWaypoint(trainer)
    if not trainer then return end
    local api = _G.WoWWaypointsAPI
    if type(api) ~= "table" or type(api.SetWaypoint) ~= "function" then
        ns.Print(string_format("Trainer: %s — %s (%.1f, %.1f) (install wow-waypoints for arrow)", trainer.name, trainer.zone, trainer.x, trainer.y))
        return
    end
    local mapID = ns.FindZoneMapID(trainer.zone)
    if not mapID then
        ns.Print("Could not resolve map for zone: " .. tostring(trainer.zone))
        return
    end
    api.SetWaypoint(mapID, trainer.x, trainer.y, trainer.name, 0.42, 0.85, 1.0)
end

local function ParseRankNumber(rankStr)
    if not rankStr or rankStr == "" then return nil end
    local n = string_match(string_lower(rankStr), "rank%s*(%d+)")
    return n and tonumber(n) or nil
end

-- Scans player's spellbook (12.x C_SpellBook with Classic fallback) and returns
-- a table: [lowerSpellName] = { maxRank = number, exact = { [lowerRank] = true }, any = true }
function ns.BuildKnownSpellMap()
    local known = {}
    local totalFound = 0
    local function add(name, subName)
        name = ns.SafeString(name)
        if not name or name == "" then return end
        local key = string_lower(name)
        local entry = known[key]
        if not entry then
            entry = { maxRank = 0, exact = {}, any = true }
            known[key] = entry
            totalFound = totalFound + 1
        end
        local sub = ns.SafeString(subName) or ""
        local subKey = string_lower(sub)
        if subKey ~= "" then
            entry.exact[subKey] = true
            local rn = ParseRankNumber(subKey)
            if rn and rn > entry.maxRank then
                entry.maxRank = rn
            end
        end
    end

    local function addFlyout(flyoutID)
        if not flyoutID or not GetFlyoutInfo or not GetFlyoutSlotInfo then return end
        local okF, flyoutName, _, numSlots = pcall(GetFlyoutInfo, flyoutID)
        if not okF then return end
        if flyoutName then add(flyoutName, "") end
        numSlots = ns.SafeNumber(numSlots) or 0
        for s = 1, numSlots do
            local okS, spellID, _, isKnown, slotName = pcall(GetFlyoutSlotInfo, flyoutID, s)
            if okS and isKnown then
                add(slotName, "")
                if spellID and C_Spell and C_Spell.GetSpellName then
                    local okN, nm = pcall(C_Spell.GetSpellName, spellID)
                    if okN then add(nm, "") end
                end
            end
        end
    end

    -- 1. Modern 12.x C_SpellBook API (reads name, subName, itemType, AND flyouts).
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
        local okN, numLines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        if okN then
            numLines = ns.SafeNumber(numLines) or 0
            for i = 1, numLines do
                local okL, info = pcall(C_SpellBook.GetSpellBookSkillLineInfo, i)
                if okL and type(info) == "table" and not info.isGuild then
                    local offset = ns.SafeNumber(info.itemIndexOffset) or 0
                    local count = ns.SafeNumber(info.numSpellBookItems) or 0
                    for slot = offset + 1, offset + count do
                        local name, subName = nil, nil
                        if C_SpellBook.GetSpellBookItemName then
                            local okS, n, sn = pcall(C_SpellBook.GetSpellBookItemName, slot, bank)
                            if okS then name, subName = n, sn end
                        end
                        if C_SpellBook.GetSpellBookItemInfo then
                            local okI, itemInfo = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                            if okI and type(itemInfo) == "table" then
                                if not name then name = itemInfo.name end
                                if not subName then subName = itemInfo.subName end
                                -- Handle Flyouts (e.g. Call Pet!)
                                local flyoutEnum = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout
                                if (flyoutEnum and itemInfo.itemType == flyoutEnum) or itemInfo.actionID then
                                    if flyoutEnum and itemInfo.itemType == flyoutEnum and itemInfo.actionID then
                                        addFlyout(itemInfo.actionID)
                                    end
                                end
                            end
                        end
                        if name then
                            add(name, subName)
                        end
                    end
                end
            end
        end
    end

    -- 2. Classic fallback if C_SpellBook returned 0 spells!
    if totalFound == 0 and GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        local bookType = BOOKTYPE_SPELL or "spell"
        local okT, numTabs = pcall(GetNumSpellTabs)
        if okT then
            numTabs = ns.SafeNumber(numTabs) or 0
            for i = 1, numTabs do
                local okI, _, _, offset, numSlots = pcall(GetSpellTabInfo, i)
                if okI then
                    offset = ns.SafeNumber(offset) or 0
                    numSlots = ns.SafeNumber(numSlots) or 0
                    for slot = offset + 1, offset + numSlots do
                        local okS, name, subName = pcall(GetSpellBookItemName, slot, bookType)
                        if okS then
                            add(name, subName)
                        end
                    end
                end
            end
        end
    end
    return known
end

function ns.IsSpellKnownInMap(knownMap, spellName, rankStr)
    if not spellName then return false end
    local entry = knownMap and knownMap[string_lower(spellName)]
    if entry then
        local reqRank = ParseRankNumber(rankStr)
        if reqRank then
            -- Already know this rank or a higher rank, OR classic client flattened ranks with no subName!
            if entry.maxRank >= reqRank then
                return true
            end
            if entry.exact[string_lower(rankStr)] == true then
                return true
            end
            -- On 12.x Classic Forever, some ranked spells appear in the spellbook with blank subName once learned.
            if entry.maxRank == 0 and reqRank == 1 then
                return true
            end
        else
            return entry.any == true
        end
    end
    -- Live fallback for utility/pet spells (e.g. Call Pet, Aspect of the Cheetah, Flare).
    if not rankStr or rankStr == "" then
        local getID = C_Spell and C_Spell.GetSpellIDForSpellIdentifier
        local isKnownFn = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsSpellKnown or IsPlayerSpell
        if getID and isKnownFn then
            local okID, spellID = pcall(getID, spellName)
            spellID = okID and ns.SafeNumber(spellID) or nil
            if spellID then
                local okK, known = pcall(isKnownFn, spellID)
                if okK and not ns.IsSecret(known) and known == true then
                    return true
                end
            end
        end
    end
    return false
end

function ns.GetAvailableSpellsSummary()
    local classFile, _, playerLvl = ns.GetPlayerClassAndLevel()
    local trained = ns.db and ns.db.trainedClassSpells and ns.db.trainedClassSpells[classFile]
    local fromLive = (trained and #trained > 0) and true or false
    local knownMap = ns.BuildKnownSpellMap and ns.BuildKnownSpellMap() or nil
    local count = 0
    local totalCopper = 0
    local hasEstimated = false

    if fromLive then
        for i = 1, #trained do
            local e = trained[i]
            if e and (e.level or 999) <= playerLvl then
                local alreadyKnown = knownMap and ns.IsSpellKnownInMap(knownMap, e.name, e.rank or "")
                if not alreadyKnown then
                    count = count + 1
                    local c = e.cost or 0
                    if c > 0 then
                        totalCopper = totalCopper + c
                    else
                        totalCopper = totalCopper + ns.EstimateSpellCost(e.level)
                        hasEstimated = true
                    end
                end
            end
        end
    else
        local base = ns.CLASS_SPELLS and ns.CLASS_SPELLS[classFile] or {}
        for i = 1, #base do
            local e = base[i]
            if e and (e[1] or 999) <= playerLvl then
                local alreadyKnown = knownMap and ns.IsSpellKnownInMap(knownMap, e[2], e[3] or "")
                if not alreadyKnown then
                    count = count + 1
                    totalCopper = totalCopper + ns.EstimateSpellCost(e[1])
                    hasEstimated = true
                end
            end
        end
    end
    return count, totalCopper, hasEstimated, fromLive
end

_G.RGTrainerListAPI = {
    GetAvailableSummary = ns.GetAvailableSpellsSummary,
    FormatMoney = function(c) return ns.FormatMoney(c) end,
}

function ns.FormatMoney(copper)
    copper = ns.SafeNumber(copper)
    if not copper or copper <= 0 then
        return ""
    end
    local g = math_floor(copper / 10000)
    local s = math_floor((copper % 10000) / 100)
    local c = math_floor(copper % 100)
    if g > 0 then
        return string_format("|cffffd700%dg|r |cffc7c7cf%ds|r", g, s)
    elseif s > 0 then
        return string_format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c)
    end
    return string_format("|cffeda55f%dc|r", c)
end

function ns.GetPlayerClassAndLevel()
    local lvl = 1
    if UnitLevel then
        local ok, v = pcall(UnitLevel, "player")
        if ok then lvl = ns.SafeNumber(v) or 1 end
    end
    local classFile, className = "WARRIOR", "Warrior"
    if UnitClass then
        local ok, cn, cf = pcall(UnitClass, "player")
        if ok then
            className = ns.SafeString(cn) or className
            classFile = ns.SafeString(cf) or classFile
        end
    end
    return classFile, className, lvl
end

function ns.InitDB()
    if type(WoWTrainerListDB) ~= "table" then
        WoWTrainerListDB = {}
    end
    local db = WoWTrainerListDB
    for k, v in pairs(ns.DEFAULTS) do
        if db[k] == nil then
            db[k] = v
        end
    end
    if type(db.trainedClassSpells) ~= "table" then
        db.trainedClassSpells = {} -- [classFile] = { { level, name, rank, cost, status }, ... }
    end
    if type(db.professions) ~= "table" then
        db.professions = {} -- [profName] = { { name, reqSkill, cost, status, category }, ... }
    end
    if type(db.collapsedProfs) ~= "table" then
        db.collapsedProfs = {}
    end
    if db.showAllProfRecipes == nil then
        db.showAllProfRecipes = false
    end
    ns.db = db
end

local function CountNewAtLevel(level)
    local classFile = ns.GetPlayerClassAndLevel()
    local list = ns.CLASS_SPELLS and ns.CLASS_SPELLS[classFile] or {}
    local count = 0
    for i = 1, #list do
        if list[i][1] == level then
            count = count + 1
        end
    end
    return count
end

SLASH_WOWTRAINERLIST1 = "/wt"
SLASH_WOWTRAINERLIST2 = "/trainerlist"
SlashCmdList["WOWTRAINERLIST"] = function(msg)
    if not ns.db then ns.InitDB() end
    local cmd = string_lower(string_match(msg or "", "^%s*(%S*)") or "")
    if cmd == "spells" then
        ns.db.activeTab = "spells"
        if ns.Window and ns.Window.Show then ns.Window.Show() end
    elseif cmd == "debug" then
        if ns.Scanner and ns.Scanner.PrintDebug then
            ns.Scanner.PrintDebug()
        end
        return
    elseif cmd == "profs" or cmd == "prof" or cmd == "professions" then
        ns.db.activeTab = "profs"
        if ns.Window and ns.Window.Show then ns.Window.Show() end
    elseif cmd == "reset" then
        if ns.Window and ns.Window.ResetPosition then ns.Window.ResetPosition() end
        ns.Print("Window position reset.")
    elseif cmd == "debug" then
        local km = ns.BuildKnownSpellMap()
        local cnt = 0
        for _ in pairs(km) do cnt = cnt + 1 end
        local cp = km["call pet"]
        local wc = km["wing clip"]
        ns.Print(string_format("v%s | knownSpells=%d | callPet=%s | wingClip=%s", ns.VERSION, cnt, tostring(cp ~= nil), tostring(wc and wc.maxRank or "nil")))
    elseif cmd == "help" then
        ns.Print("Commands: /wt (toggle), /wt spells, /wt profs, /wt reset, /wt debug")
    else
        if ns.Window and ns.Window.Toggle then ns.Window.Toggle() end
    end
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_LEVEL_UP")
evFrame:RegisterEvent("SKILL_LINES_CHANGED")
evFrame:RegisterEvent("SPELLS_CHANGED")
evFrame:RegisterEvent("TRAINER_SHOW")
evFrame:RegisterEvent("TRAINER_UPDATE")
evFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if ns.SafeString(arg1) == ADDON_NAME then
            ns.InitDB()
        end
    elseif event == "PLAYER_LOGIN" then
        if not ns.db then ns.InitDB() end
        if ns.Window and ns.Window.Init then
            ns.Window.Init()
        end
        if ns.MinimapButton and ns.MinimapButton.Init then
            ns.MinimapButton.Init()
        end
    elseif event == "PLAYER_LEVEL_UP" then
        local newLvl = ns.SafeNumber(arg1) or 0
        if newLvl > 0 then
            local n = CountNewAtLevel(newLvl)
            if n > 0 then
                ns.Print(string_format("Level %d! %d new class spell upgrade(s) available — type /wt to view.", newLvl, n))
            end
        end
        if ns.Window and ns.Window.Refresh then
            ns.Window.Refresh()
        end
    elseif event == "SKILL_LINES_CHANGED" or event == "SPELLS_CHANGED" then
        if ns.Window and ns.Window.Refresh then
            ns.Window.Refresh()
        end
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        local function doScan()
            if ns.Scanner and ns.Scanner.ScanTrainer then
                ns.Scanner.ScanTrainer()
            end
            if ns.Window and ns.Window.Refresh then
                ns.Window.Refresh()
            end
        end
        doScan()
        if event == "TRAINER_SHOW" and C_Timer and C_Timer.After then
            C_Timer.After(0.20, doScan)
            C_Timer.After(0.60, doScan)
        end
    end
end)
