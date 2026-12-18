-- Client compatibility for World of Warcraft: Forever (wowf, Interface 16001).
-- This file intentionally does nothing on Classic/Titan/Mists clients.

local _, WA = ...

local _, _, _, interfaceVersion = GetBuildInfo()
interfaceVersion = tonumber(interfaceVersion) or 0
WA.ClientInterface = interfaceVersion
WA.IsTitan = interfaceVersion >= 38000 and interfaceVersion < 40000
WA.IsForever = interfaceVersion >= 16000 and interfaceVersion < 20000
WA.IsRetail = interfaceVersion >= 110000
WA.IsModernClient = WA.IsForever or WA.IsRetail

if not WA.IsModernClient then
    return
end

local function AliasGlobal(name, replacement)
    if type(replacement) == "function" and type(_G[name]) ~= "function" then
        _G[name] = replacement
    end
end

local function AuraToLegacy(aura)
    if not aura then return nil end
    return aura.name,
        aura.icon,
        aura.applications,
        aura.dispelName,
        aura.duration,
        aura.expirationTime,
        aura.sourceUnit,
        aura.isStealable,
        aura.nameplateShowPersonal,
        aura.spellId,
        aura.canApplyAura,
        aura.isBossAura,
        aura.isFromPlayerOrPlayerPet,
        aura.nameplateShowAll,
        aura.timeMod
end

local function GetAuraByIndex(unit, index, filter)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
    return ok and aura or nil
end

if not UnitBuff then
    UnitBuff = function(unit, index)
        return AuraToLegacy(GetAuraByIndex(unit, index, "HELPFUL"))
    end
end

if not UnitDebuff then
    UnitDebuff = function(unit, index)
        return AuraToLegacy(GetAuraByIndex(unit, index, "HARMFUL"))
    end
end

if not UnitAura then
    UnitAura = function(unit, index, filter)
        return AuraToLegacy(GetAuraByIndex(unit, index, filter or "HELPFUL"))
    end
end

if not GetSpellInfo then
    GetSpellInfo = function(spellID)
        if not (C_Spell and C_Spell.GetSpellInfo) then return nil end
        local ok, info = pcall(C_Spell.GetSpellInfo, spellID)
        if not ok or type(info) ~= "table" then return nil end
        return info.name, info.iconID, info.castTime, info.minRange, info.maxRange,
            info.spellID, info.originalIconID
    end
end

if not GetSpellTexture then
    GetSpellTexture = function(spellID)
        if not (C_Spell and C_Spell.GetSpellTexture) then return nil end
        local ok, texture = pcall(C_Spell.GetSpellTexture, spellID)
        return ok and texture or nil
    end
end

if not GetSpellLink then
    GetSpellLink = function(spellID)
        if not (C_Spell and C_Spell.GetSpellLink) then return nil end
        local ok, link = pcall(C_Spell.GetSpellLink, spellID)
        return ok and link or nil
    end
end

if not GetSpellCooldown then
    GetSpellCooldown = function(spellID)
        if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
        local ok, startTime, duration, isEnabled, modRate = pcall(C_Spell.GetSpellCooldown, spellID)
        if not ok then return nil end
        return startTime, duration, isEnabled, modRate
    end
end

if not GetClassColor and C_ClassColor and C_ClassColor.GetClassColor then
    GetClassColor = function(classFile)
        local ok, color = pcall(C_ClassColor.GetClassColor, classFile)
        if not ok or not color then return nil end
        local r, g, b = color.r, color.g, color.b
        if (not r or not g or not b) and color.GetRGB then
            r, g, b = color:GetRGB()
        end
        if not r or not g or not b then return nil end
        local hex
        if color.GenerateHexColor then
            local hexOK, value = pcall(color.GenerateHexColor, color)
            if hexOK then hex = value end
        end
        hex = hex or string.format("ff%02x%02x%02x",
            math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
        return r, g, b, hex
    end
end

if C_Item then
    AliasGlobal("GetItemInfo", C_Item.GetItemInfo)
    AliasGlobal("GetItemInfoInstant", C_Item.GetItemInfoInstant)
    AliasGlobal("GetItemQualityColor", C_Item.GetItemQualityColor)
    AliasGlobal("GetItemCount", C_Item.GetItemCount)
    AliasGlobal("GetItemSetInfo", C_Item.GetItemSetInfo)
    AliasGlobal("GetItemStats", C_Item.GetItemStats)
end

if C_AddOns then
    AliasGlobal("GetAddOnMetadata", C_AddOns.GetAddOnMetadata)
    AliasGlobal("IsAddOnLoaded", C_AddOns.IsAddOnLoaded)
    AliasGlobal("LoadAddOn", C_AddOns.LoadAddOn)
    AliasGlobal("DisableAddOn", C_AddOns.DisableAddOn)
    AliasGlobal("GetNumAddOns", C_AddOns.GetNumAddOns)
    AliasGlobal("GetAddOnInfo", C_AddOns.GetAddOnInfo)
end

if not GetCurrentMapAreaID and C_Map and C_Map.GetBestMapForUnit then
    GetCurrentMapAreaID = function()
        local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        return ok and mapID or nil
    end
end

if not GetMapInfo and C_Map and C_Map.GetMapInfo then
    GetMapInfo = function(mapID)
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        return ok and info or nil
    end
end

-- Forever removed the legacy world-coordinate helper. C_Map returns normalized
-- map coordinates; convert them through the map rectangle when available.
if not UnitPosition then
    UnitPosition = function(unit)
        if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
        local mapID = C_Map.GetBestMapForUnit(unit)
        if not mapID then return nil end
        local ok, position = pcall(C_Map.GetPlayerMapPosition, mapID, unit)
        if not ok or not position then return nil end
        local x, y
        if position.GetXY then
            x, y = position:GetXY()
        else
            x, y = position.x, position.y
        end
        if not x or not y then return nil end
        local left, right, top, bottom
        if C_Map.GetMapRectOnMap then
            local rectOK, l, r, t, b = pcall(C_Map.GetMapRectOnMap, mapID, mapID)
            if rectOK then left, right, top, bottom = l, r, t, b end
        end
        if left and right and top and bottom then
            x = left + (right - left) * x
            y = top - (top - bottom) * y
        end
        return x, y, 0, mapID
    end
end
