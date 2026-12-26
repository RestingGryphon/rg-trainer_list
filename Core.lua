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
local DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME
local issecretvalue = issecretvalue

ns.ADDON_NAME = ADDON_NAME
ns.VERSION = "0.1.0"
ns.PRINT_PREFIX = "|cff6bd9ff[WoW Trainer List]|r "

ns.DEFAULTS = {
    point = "CENTER",
    relPoint = "CENTER",
    x = 0,
    y = 40,
    activeTab = "spells",
    showUpcoming = 4, -- show spells up to +N levels ahead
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
    elseif cmd == "profs" or cmd == "prof" or cmd == "professions" then
        ns.db.activeTab = "profs"
        if ns.Window and ns.Window.Show then ns.Window.Show() end
    elseif cmd == "reset" then
        if ns.Window and ns.Window.ResetPosition then ns.Window.ResetPosition() end
        ns.Print("Window position reset.")
    elseif cmd == "help" then
        ns.Print("Commands: /wt (toggle), /wt spells, /wt profs, /wt reset")
    else
        if ns.Window and ns.Window.Toggle then ns.Window.Toggle() end
    end
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_LEVEL_UP")
evFrame:RegisterEvent("SKILL_LINES_CHANGED")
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
    elseif event == "SKILL_LINES_CHANGED" then
        if ns.Window and ns.Window.Refresh then
            ns.Window.Refresh()
        end
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        if ns.Scanner and ns.Scanner.ScanTrainer then
            ns.Scanner.ScanTrainer()
        end
        if ns.Window and ns.Window.Refresh then
            ns.Window.Refresh()
        end
    end
end)
