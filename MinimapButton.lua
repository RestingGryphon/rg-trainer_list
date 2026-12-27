local _, ns = ...

local pcall = pcall
local math_atan2 = math.atan2
local math_cos = math.cos
local math_deg = math.deg
local math_rad = math.rad
local math_sin = math.sin
local string_format = string.format

local CreateFrame = CreateFrame
local Minimap = Minimap
local GetCursorPosition = GetCursorPosition
local GameTooltip = GameTooltip

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local button = nil
local dragging = false

local function UpdatePosition()
    if not button or not Minimap then return end
    local angle = (ns.db and ns.db.minimapAngle) or 220
    local rad = math_rad(angle)
    local radius = ((Minimap:GetWidth() or 140) * 0.5) + 6
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math_cos(rad) * radius, math_sin(rad) * radius)
end

local function OnDragUpdate()
    if not dragging or not Minimap then return end
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale() or 1
    cx = cx / scale
    cy = cy / scale
    local mx, my = Minimap:GetCenter()
    if not mx or not my then return end
    local angle = math_deg(math_atan2(cy - my, cx - mx))
    if ns.db then
        ns.db.minimapAngle = angle
    end
    UpdatePosition()
end

local function CountAvailableSpells()
    local classFile, _, lvl = ns.GetPlayerClassAndLevel()
    local trained = ns.db and ns.db.trainedClassSpells and ns.db.trainedClassSpells[classFile]
    local list = (trained and #trained > 0) and trained or (ns.CLASS_SPELLS and ns.CLASS_SPELLS[classFile]) or {}
    local knownMap = ns.BuildKnownSpellMap and ns.BuildKnownSpellMap() or nil
    local count = 0
    for i = 1, #list do
        local e = list[i]
        local reqLvl = e.level or e[1] or 999
        local sName = e.name or e[2]
        local sRank = e.rank or e[3] or ""
        if reqLvl <= lvl and not (knownMap and ns.IsSpellKnownInMap(knownMap, sName, sRank)) then
            count = count + 1
        end
    end
    return count
end

function MinimapButton.Init()
    if button or not Minimap then return end

    button = CreateFrame("Button", "WoWTrainerListMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("CENTER", button, "CENTER", 0, 1)
    bg:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    bg:SetVertexColor(0.08, 0.10, 0.14, 0.95)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(19, 19)
    icon:SetPoint("CENTER", button, "CENTER", 0, 1)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Book_11")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    local hl = button:CreateTexture(nil, "HIGHLIGHT")
    hl:SetSize(24, 24)
    hl:SetPoint("CENTER", button, "CENTER", 0, 1)
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")

    button:SetScript("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            local classFile = ns.GetPlayerClassAndLevel()
            local nearest = ns.GetNearestTrainer and ns.GetNearestTrainer(classFile)
            if nearest and ns.SetTrainerWaypoint then
                ns.SetTrainerWaypoint(nearest)
            end
        else
            if ns.Window and ns.Window.Toggle then
                ns.Window.Toggle()
            end
        end
    end)

    button:SetScript("OnDragStart", function(self)
        dragging = true
        self:SetScript("OnUpdate", OnDragUpdate)
    end)
    button:SetScript("OnDragStop", function(self)
        dragging = false
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("RG's Simple Trainer List", 0.42, 0.85, 1.0)
        local n = CountAvailableSpells()
        GameTooltip:AddDoubleLine("Class Spells (<= cur lvl)", string_format("%d", n), 0.78, 0.78, 0.78, 1, 1, 1)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: Toggle Trainer List", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Right-click: Waypoint to nearest class trainer", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Drag: Move around minimap", 0.65, 0.65, 0.65)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    UpdatePosition()
    button:Show()
end
