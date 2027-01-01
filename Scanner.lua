local _, ns = ...

local pcall = pcall
local type = type
local pairs = pairs
local string_lower = string.lower
local string_format = string.format
local table_sort = table.sort

local IsTradeskillTrainer = IsTradeskillTrainer
local GetNumTrainerServices = GetNumTrainerServices
local GetTrainerServiceInfo = GetTrainerServiceInfo
local GetTrainerServiceCost = GetTrainerServiceCost
local GetTrainerServiceLevelReq = GetTrainerServiceLevelReq
local GetTrainerServiceSkillReq = GetTrainerServiceSkillReq
local GetTrainerServiceSkillLine = GetTrainerServiceSkillLine
local UnitName = UnitName
local tostring = tostring

local Scanner = {}
ns.Scanner = Scanner

local KNOWN_PROFS = {
    ["alchemy"] = "Alchemy",
    ["blacksmithing"] = "Blacksmithing",
    ["cooking"] = "Cooking",
    ["enchanting"] = "Enchanting",
    ["engineering"] = "Engineering",
    ["first aid"] = "First Aid",
    ["fishing"] = "Fishing",
    ["herbalism"] = "Herbalism",
    ["leatherworking"] = "Leatherworking",
    ["mining"] = "Mining",
    ["skinning"] = "Skinning",
    ["tailoring"] = "Tailoring",
}

local function BuildKnownProfMap()
    local map = {}
    for k, v in pairs(KNOWN_PROFS) do
        map[k] = v
    end
    local playerProfs = Scanner.GetPlayerProfessions()
    for i = 1, #playerProfs do
        local name = playerProfs[i].name
        if name and name ~= "" then
            map[string_lower(name)] = name
        end
    end
    return map
end

local function FindProfByNpcName(profMap)
    if not UnitName or not ns.TRAINERS then return nil end
    local okN, npcName = pcall(UnitName, "npc")
    npcName = okN and ns.SafeString(npcName) or nil
    if not npcName or npcName == "" then return nil end
    local lowNpc = string_lower(npcName)
    for profKey, list in pairs(ns.TRAINERS) do
        local canonical = profMap[string_lower(profKey)]
        if canonical and type(list) == "table" then
            for i = 1, #list do
                local t = list[i]
                if t and t.name and string_lower(t.name) == lowNpc then
                    return canonical
                end
            end
        end
    end
    return nil
end

local lastProfCacheSig = {}

function Scanner.ScanTrainer()
    if not ns.db or not GetNumTrainerServices or not GetTrainerServiceInfo then
        return
    end
    local okCount, num = pcall(GetNumTrainerServices)
    if not okCount then return end
    num = ns.SafeNumber(num) or 0
    if num <= 0 then return end

    local isTrade = false
    if IsTradeskillTrainer then
        local okT, t = pcall(IsTradeskillTrainer)
        if okT and not ns.IsSecret(t) then
            isTrade = t and true or false
        end
    end

    local profMap = BuildKnownProfMap()
    local npcProf = FindProfByNpcName(profMap)
    local curCat = nil
    local classEntries = {}
    local profBuckets = {}
    local sawAnyProf = isTrade or (npcProf ~= nil)

    for i = 1, num do
        local okI, name, r2, r3 = pcall(GetTrainerServiceInfo, i)
        if okI then
            name = ns.SafeString(name)
            local s2 = ns.SafeString(r2) or ""
            local s3 = ns.SafeString(r3) or ""
            local rank, category = "", ""
            -- WoW 12.x returns (name, category, iconFileID); older Classic returns (name, rank, category).
            if s2 == "available" or s2 == "unavailable" or s2 == "used" or s2 == "header" then
                category = s2
                rank = ""
            else
                rank = s2
                category = s3
            end
            if category == "header" then
                if name and name ~= "" then
                    curCat = name
                end
            elseif name and (category == "available" or category == "unavailable") then
                local cost = 0
                if GetTrainerServiceCost then
                    local okC, c = pcall(GetTrainerServiceCost, i)
                    if okC then cost = ns.SafeNumber(c) or 0 end
                end

                local skillName, skillReq = nil, 0
                if GetTrainerServiceSkillReq then
                    local okS, sn, sr = pcall(GetTrainerServiceSkillReq, i)
                    if okS then
                        skillName = ns.SafeString(sn)
                        skillReq = ns.SafeNumber(sr) or 0
                    end
                end
                if (not skillName or skillName == "") and GetTrainerServiceSkillLine then
                    local okSL, sl = pcall(GetTrainerServiceSkillLine, i)
                    if okSL then
                        local safeSL = ns.SafeString(sl)
                        if safeSL and safeSL ~= "" then
                            skillName = safeSL
                        end
                    end
                end

                local canonicalProf = nil
                if skillName and skillName ~= "" then
                    canonicalProf = profMap[string_lower(skillName)]
                    if not canonicalProf and isTrade then
                        canonicalProf = skillName
                    end
                end
                if not canonicalProf and isTrade and curCat and profMap[string_lower(curCat)] then
                    canonicalProf = profMap[string_lower(curCat)]
                end
                if not canonicalProf and npcProf then
                    canonicalProf = npcProf
                end

                if canonicalProf then
                    sawAnyProf = true
                    local list = profBuckets[canonicalProf]
                    if not list then
                        list = {}
                        profBuckets[canonicalProf] = list
                    end
                    list[#list + 1] = {
                        name = name,
                        rank = rank,
                        reqSkill = skillReq,
                        cost = cost,
                        status = category,
                    }
                elseif not isTrade then
                    local lvlReq = 0
                    if GetTrainerServiceLevelReq then
                        local okL, l = pcall(GetTrainerServiceLevelReq, i)
                        if okL then lvlReq = ns.SafeNumber(l) or 0 end
                    end
                    classEntries[#classEntries + 1] = {
                        level = lvlReq,
                        name = name,
                        rank = rank,
                        cost = cost,
                        status = category,
                    }
                end
            end
        end
    end

    if sawAnyProf then
        for profName, entries in pairs(profBuckets) do
            table_sort(entries, function(a, b)
                if a.reqSkill ~= b.reqSkill then return a.reqSkill < b.reqSkill end
                return a.name < b.name
            end)
            ns.db.professions[profName] = entries
            local sig = profName .. ":" .. #entries
            if lastProfCacheSig[profName] ~= sig then
                lastProfCacheSig[profName] = sig
                if ns.Print then
                    ns.Print(string_format("Cached %d %s recipe(s).", #entries, profName))
                end
            end
        end
    end

    if (not sawAnyProf) and #classEntries > 0 then
        local classFile = ns.GetPlayerClassAndLevel()
        table_sort(classEntries, function(a, b)
            if a.level ~= b.level then return a.level < b.level end
            return a.name < b.name
        end)
        ns.db.trainedClassSpells[classFile] = classEntries
    end
end

-- Reads current player professions & secondary skills safely on Classic / 12.x.
function Scanner.PrintDebug()
    local okT, isT = false, nil
    if IsTradeskillTrainer then okT, isT = pcall(IsTradeskillTrainer) end
    local okN, num = false, 0
    if GetNumTrainerServices then okN, num = pcall(GetNumTrainerServices) end
    local okU, npc = false, nil
    if UnitName then okU, npc = pcall(UnitName, "npc") end
    ns.Print(string_format("Trainer debug: npc=%s isTrade=%s num=%s", tostring(npc), tostring(isT), tostring(num)))
    local limit = (okN and ns.SafeNumber(num) or 0)
    if limit > 5 then limit = 5 end
    for i = 1, limit do
        local _, n, r, c = pcall(GetTrainerServiceInfo, i)
        local _, sn, sr = false, nil, nil
        if GetTrainerServiceSkillReq then _, sn, sr = pcall(GetTrainerServiceSkillReq, i) end
        ns.Print(string_format("  #%d: name=%s sub=%s cat=%s req=%s(%s)", i, tostring(n), tostring(r), tostring(c), tostring(sn), tostring(sr)))
    end
    local keys = {}
    if ns.db and ns.db.professions then
        for k, v in pairs(ns.db.professions) do
            keys[#keys + 1] = string_format("%s=%d", tostring(k), type(v) == "table" and #v or 0)
        end
    end
    ns.Print("Cached profs: " .. (#keys > 0 and table.concat(keys, ", ") or "(none)"))
end

function Scanner.GetPlayerProfessions()
    local profs = {}
    if GetNumSkillLines and GetSkillLineInfo then
        local okN, num = pcall(GetNumSkillLines)
        if okN then
            num = ns.SafeNumber(num) or 0
            local section = ""
            for i = 1, num do
                local okI, name, isHeader, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
                if okI then
                    name = ns.SafeString(name)
                    if isHeader then
                        section = name or ""
                    elseif name and (section == "Professions" or section == "Secondary Skills") then
                        rank = ns.SafeNumber(rank) or 0
                        maxRank = ns.SafeNumber(maxRank) or 0
                        if maxRank > 0 then
                            profs[#profs + 1] = {
                                name = name,
                                section = section,
                                rank = rank,
                                maxRank = maxRank,
                            }
                        end
                    end
                end
            end
        end
    elseif GetProfessions and GetProfessionInfo then
        local ok, p1, p2, arch, fish, cook, fa = pcall(GetProfessions)
        if ok then
            local ids = { p1, p2, cook, fish, fa, arch }
            for i = 1, #ids do
                local id = ids[i]
                if id then
                    local okI, name, _, rank, maxRank = pcall(GetProfessionInfo, id)
                    if okI and ns.SafeString(name) then
                        profs[#profs + 1] = {
                            name = ns.SafeString(name),
                            section = "Professions",
                            rank = ns.SafeNumber(rank) or 0,
                            maxRank = ns.SafeNumber(maxRank) or 0,
                        }
                    end
                end
            end
        end
    end
    return profs
end
