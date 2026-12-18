local _, ns = ...
local L = ns.L

-- Tameable beasts on the zone maps, from the list in data/hunter_pets.lua: one dot per
-- beast in the middle of where it is found, or one dot per spawn. A button on the map
-- opens a menu with the choices, and the same choices are on the settings page.
local DOT_SIZE = { approximate = 12, all = 8 }
ns.DOT_SIZE = DOT_SIZE
local DOT_BORDER = 1.5
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local ICON = "Interface\\Icons\\Ability_Hunter_BeastTaming"
-- The most a submenu of families or beasts grows before it scrolls.
local MENU_HEIGHT = 400

local MODES = {
    { value = "off", label = L["Off"] },
    { value = "approximate", label = L["One per beast"] },
    { value = "all", label = L["All spawns"] },
}
local RARITIES = {
    { value = "all", label = L["All"] },
    { value = "rare", label = L["Rares only"] },
    { value = "notRare", label = L["Not rares"] },
}

local provider

local function FormatLevels(minLevel, maxLevel)
    return ("%d-%d"):format(minLevel, maxLevel)
end

local function ColorText(text, color)
    return CreateColor(color[1], color[2], color[3]):WrapTextInColorCode(text)
end

local function FindChoice(choices, value)
    for _, choice in ipairs(choices) do
        if choice.value == value then
            return choice
        end
    end
    return choices[1]
end

-- Families and beasts unticked in the map button's menu, kept by family key and beast name.
local function GetHidden(kind)
    local key = kind == "family" and "hiddenFamilies" or "hiddenBeasts"
    PetMapDB[key] = PetMapDB[key] or {}
    return PetMapDB[key]
end

function ns.IsShown(beast)
    if GetHidden("family")[beast.family] or GetHidden("beast")[beast.name] then
        return false
    end
    local rarity = PetMapDB.rarity
    if rarity == "rare" then
        return beast.rare
    elseif rarity == "notRare" then
        return not beast.rare
    end
    return true
end

-- The dots on the map.

function ns.CreateRoundTexture(frame, sublevel, inset)
    local texture = frame:CreateTexture(nil, "ARTWORK", nil, sublevel)
    texture:SetPoint("TOPLEFT", inset, -inset)
    texture:SetPoint("BOTTOMRIGHT", -inset, inset)
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    return texture
end

PetMapPinMixin = CreateFromMixins(MapCanvasPinMixin)

function PetMapPinMixin:OnLoad()
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    ns.SetupDot(self)
end

-- The black ring and the coloured dot inside it, used by the dots on both maps.
function ns.SetupDot(frame)
    frame.Border = ns.CreateRoundTexture(frame, 0, 0)
    frame.Border:SetColorTexture(0, 0, 0, 0.9)
    frame.Dot = ns.CreateRoundTexture(frame, 1, DOT_BORDER)
end

function ns.SetDotColor(frame, beast)
    local family = ns.HUNTER_PET_FAMILIES[beast.family]
    local color = family and family.color or { 1, 1, 1 }
    frame.Dot:SetColorTexture(color[1], color[2], color[3])
end

function PetMapPinMixin:OnAcquired(beast, x, y, size)
    self.beast = beast
    self:SetSize(size, size)
    ns.SetDotColor(self, beast)
    self:SetPosition(x, y)
end

-- The beast's name, levels, family and whether it is rare or elite.
function ns.ShowBeastTooltip(owner, beast)
    local family = ns.HUNTER_PET_FAMILIES[beast.family]
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(beast.name)
    if beast.levels then
        GameTooltip:AddLine(LEVEL .. " " .. FormatLevels(beast.levels[1], beast.levels[2]), 1, 1, 1)
    end
    if family then
        GameTooltip:AddLine(L[family.name], family.color[1], family.color[2], family.color[3])
    end
    if beast.rare and beast.elite then
        GameTooltip:AddLine(L["Rare elite"], 1, 0.82, 0)
    elseif beast.rare then
        GameTooltip:AddLine(L["Rare"], 1, 0.82, 0)
    elseif beast.elite then
        GameTooltip:AddLine(L["Elite"], 1, 0.82, 0)
    end
    GameTooltip:Show()
end

function PetMapPinMixin:OnMouseEnter()
    ns.ShowBeastTooltip(self, self.beast)
end

function PetMapPinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- In combat the game blocks two calls an addon's map pins make when they are acquired
-- (SetPassThroughButtons and SetPropagateMouseClicks), which gives "Interface action failed
-- because of an AddOn". The pins are therefore made when the fight is over.
local combatEvents = CreateFrame("Frame")
combatEvents:SetScript("OnEvent", function()
    combatEvents:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if provider and provider:GetMap() then
        provider:RefreshAllData()
    end
end)

local function SetupProvider()
    provider = CreateFromMixins(MapCanvasDataProviderMixin)

    function provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate("PetMapPinTemplate")
    end

    function provider:RefreshAllData()
        self:RemoveAllData()
        if InCombatLockdown() then
            combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        local mode = PetMapDB.show
        local size = DOT_SIZE[mode]
        if not size then
            return
        end
        local map = self:GetMap()
        local mapID = map:GetMapID()
        local zone = mapID and ns.EnglishZoneName(mapID)
        for _, beast in ipairs(zone and ns.HUNTER_PETS[zone] or {}) do
            if not ns.IsShown(beast) then
                -- Left out by the choices in the menu.
            elseif mode == "all" then
                local points = beast.points
                for i = 1, #points, 2 do
                    map:AcquirePin("PetMapPinTemplate", beast, points[i], points[i + 1], size)
                end
            else
                map:AcquirePin("PetMapPinTemplate", beast, beast.x, beast.y, size)
            end
        end
    end

    WorldMapFrame:AddDataProvider(provider)
end

-- The button on the map and its menu.

local function Update()
    -- The button on the world map is grey while Show is Off.
    if ForeverMapButton then
        ForeverMapButton.Update()
    end
    if provider and provider:GetMap() then
        provider:RefreshAllData()
    end
    if ns.UpdateMinimap then
        ns.UpdateMinimap()
    end
end

local function AddButtonTooltip(tooltip)
    tooltip:AddLine("Pet Map")
    tooltip:AddDoubleLine(L["Show"], FindChoice(MODES, PetMapDB.show).label, 1, 1, 1, 1, 1, 1)
    tooltip:AddDoubleLine(L["Which"], FindChoice(RARITIES, PetMapDB.rarity).label, 1, 1, 1, 1, 1, 1)
    tooltip:AddDoubleLine(L["Minimap"], PetMapDB.minimap and L["On"] or L["Off"], 1, 1, 1, 1, 1, 1)
    if next(GetHidden("family")) or next(GetHidden("beast")) then
        tooltip:AddLine(L["Some families or beasts are hidden."], 1, 0.82, 0)
    end
    tooltip:AddLine(L["Click to choose."], 1, 1, 1)
end

-- Changes the value through the setting itself, so the settings page follows.
local function SetOption(key, value)
    local setting = Settings.GetSetting and Settings.GetSetting("PetMap_" .. key)
    if setting then
        setting:SetValue(value)
    else
        PetMapDB[key] = value
        Update()
    end
end

-- One section of the menu: a title and a choice for each value, the current one marked.
local function AddMenuSection(root, title, key, choices)
    root:CreateTitle(title)
    for _, choice in ipairs(choices) do
        root:CreateRadio(choice.label, function(value)
            return FindChoice(choices, PetMapDB[key]).value == value
        end, function(value)
            SetOption(key, value)
            -- Keeps the menu open, so several choices can be made in one go.
            return MenuResponse and MenuResponse.Refresh
        end, choice.value)
    end
end

-- A submenu with a tick for each family or beast, and Show all and Hide all at the top.
-- items holds { key, label } for each line; kind says which hidden list the keys belong to.
local function AddTickSubmenu(root, title, kind, items)
    local submenu = root:CreateButton(title)
    if submenu.SetScrollMode then
        submenu:SetScrollMode(MENU_HEIGHT)
    end
    local function SetAll(hidden)
        local hiddenList = GetHidden(kind)
        for _, item in ipairs(items) do
            hiddenList[item.key] = hidden or nil
        end
        Update()
        return MenuResponse and MenuResponse.Refresh
    end
    submenu:CreateButton(L["Show all"], function()
        return SetAll(false)
    end)
    submenu:CreateButton(L["Hide all"], function()
        return SetAll(true)
    end)
    submenu:CreateDivider()
    for _, item in ipairs(items) do
        submenu:CreateCheckbox(item.label, function(key)
            return not GetHidden(kind)[key]
        end, function(key)
            local hiddenList = GetHidden(kind)
            hiddenList[key] = not hiddenList[key] or nil
            Update()
            return MenuResponse and MenuResponse.Refresh
        end, item.key)
    end
end

local function GetFamilyItems()
    local items = {}
    for key, family in pairs(ns.HUNTER_PET_FAMILIES) do
        table.insert(items, { key = key, name = L[family.name], label = ColorText(L[family.name], family.color) })
    end
    table.sort(items, function(a, b)
        return a.name < b.name
    end)
    return items
end

-- The beasts on the zone map, lowest level first, each name once and in its family's colour.
local function GetBeastItems(beasts)
    local sorted, seen = {}, {}
    for _, beast in ipairs(beasts) do
        if not seen[beast.name] then
            seen[beast.name] = true
            table.insert(sorted, beast)
        end
    end
    table.sort(sorted, function(a, b)
        local levelA, levelB = a.levels and a.levels[1] or 0, b.levels and b.levels[1] or 0
        if levelA ~= levelB then
            return levelA < levelB
        end
        return a.name < b.name
    end)
    local items = {}
    for _, beast in ipairs(sorted) do
        local family = ns.HUNTER_PET_FAMILIES[beast.family]
        local label = family and ColorText(beast.name, family.color) or beast.name
        if beast.levels then
            label = label .. " " .. FormatLevels(beast.levels[1], beast.levels[2])
        end
        if beast.rare then
            label = label .. " (" .. L["Rare"] .. ")"
        end
        table.insert(items, { key = beast.name, label = label })
    end
    return items
end

-- The choices in the menu of the round button on the world map, which Pet Map shares with
-- Mini Tweaker and Flight Hub (map_button.lua).
local function BuildMapMenu(root)
    AddMenuSection(root, L["Show"], "show", MODES)
    root:CreateCheckbox(L["Show on minimap"], function()
        return PetMapDB.minimap
    end, function()
        SetOption("minimap", not PetMapDB.minimap)
        return MenuResponse and MenuResponse.Refresh
    end)
    root:CreateDivider()
    AddMenuSection(root, L["Which"], "rarity", RARITIES)
    root:CreateDivider()
    AddTickSubmenu(root, L["Families"], "family", GetFamilyItems())
    local mapID = WorldMapFrame:GetMapID()
    local mapInfo = mapID and C_Map.GetMapInfo(mapID)
    local beasts = mapInfo and ns.HUNTER_PETS[ns.EnglishZoneName(mapID)]
    if beasts then
        AddTickSubmenu(root, L["Beasts in %s"]:format(mapInfo.name), "beast", GetBeastItems(beasts))
    end
end

local function RegisterMapButton()
    ForeverMapButton:Register({
        name = "Pet Map",
        order = 2,
        icon = ICON,
        buildMenu = BuildMapMenu,
        addTooltip = AddButtonTooltip,
        isActive = function()
            return FindChoice(MODES, PetMapDB.show).value ~= "off"
        end,
        getPlace = function()
            return PetMapDB.mapButtonPlace
        end,
        setPlace = function(place)
            PetMapDB.mapButtonPlace = place
        end,
    })
end

local function SetupMap()
    SetupProvider()
    RegisterMapButton()
end

-- The settings page: the choices, and a line about the button on the map.

local function AddDropdown(category, key, label, tooltip, default, choices)
    local setting = Settings.RegisterAddOnSetting(category, "PetMap_" .. key, key, PetMapDB,
        type(default), label, default)
    -- Older clients name it CreateDropDown.
    local createDropdown = Settings.CreateDropdown or Settings.CreateDropDown
    createDropdown(category, setting, function()
        local container = Settings.CreateControlTextContainer()
        for _, choice in ipairs(choices) do
            container:Add(choice.value, choice.label)
        end
        return container:GetData()
    end, tooltip)
    setting:SetValueChangedCallback(Update)
end

local function RegisterSettings()
    local category, layout = Settings.RegisterVerticalLayoutCategory("Pet Map")

    AddDropdown(category, "show", L["Show hunter pets"],
        L["Shows the beasts a hunter can tame on the zone maps. Point at one to see the beast, its levels and its family."]
            .. "\n" .. L["One per beast: one dot in the middle of where the beast is found."]
            .. "\n" .. L["All spawns: a dot for every place the beast can be found."],
        "off", MODES)
    local minimapSetting = Settings.RegisterAddOnSetting(category, "PetMap_minimap", "minimap", PetMapDB,
        "boolean", L["Show on minimap"], false)
    -- Older clients name it CreateCheckBox.
    local createCheckbox = Settings.CreateCheckbox or Settings.CreateCheckBox
    createCheckbox(category, minimapSetting,
        L["Shows the hunter pets near you on the minimap, also when they are off on the world map. With the world map's Show set to Off, the minimap shows one dot per beast."])
    minimapSetting:SetValueChangedCallback(Update)
    AddDropdown(category, "rarity", L["Which hunter pets"],
        L["Shows all hunter pets, only the rare ones or only those that are not rare."],
        "all", RARITIES)

    local note = Settings.CreateElementInitializer("PetMapSettingsLineTemplate", {})
    hooksecurefunc(note, "InitFrame", function(_, frame)
        frame.Text:SetText(L["You can also change these with the button in the top right corner of the world map."])
    end)
    layout:AddInitializer(note)

    Settings.RegisterAddOnCategory(category)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    PetMapDB = PetMapDB or {}
    -- Registering a setting also fills in its default value in PetMapDB.
    RegisterSettings()
    -- The world map is loaded on demand in some game versions.
    if WorldMapFrame then
        SetupMap()
    else
        EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", SetupMap)
    end
end)
