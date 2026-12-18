-- 尤格-萨隆监狱场景特调
-- 在 BOSS 本体出现前，以第一个进入战斗的团队成员作为开怪者。

local _, WA = ...
local WhoAdd = WA and WA.WhoAdd
local api = WA and WA.Runtime

if not WhoAdd or not api then
    print("|cffff4444[WhoAdd]|r 尤格监狱组件未加载：核心接口不可用")
    return
end

local YP = WhoAdd.YoggPrison or {}
YP.reported = false
YP.ticker = nil
YP.watchStartedAt = nil
YP.sceneSeen = false
YP.firstCombatant = nil
YP.generalKilled = false
YP.waitForCombatEnd = false
YP.lockoutCheckedKey = nil
YP.lockoutGeneralKilled = false
YP.lastLockoutReadAt = nil
YP.awaitingLockoutUpdate = false

local ULDUAR_AREA_ID = 603
local GENERAL_ENCOUNTER_IDS = {
    [755] = true,
    [1134] = true,
}
local GENERAL_NPC_IDS = {
    [33271] = true, -- 维扎克斯将军
}
local GENERAL_TERMS = {
    "维扎克斯将军", "维扎克斯", "general vezax", "vezax",
}
local YOGG_IDS = {
    [33134] = true, -- 萨拉
    [33136] = true, -- 尤格萨隆的守护者
    [33288] = true, -- 尤格-萨隆
    [33890] = true, -- 尤格-萨隆（遭遇单位）
    [33966] = true, -- 碾压触须
    [33983] = true, -- 腐蚀触须
    [33985] = true, -- 缠绕触须
    [33988] = true, -- 不朽守护者
}
local YOGG_TERMS = {
    "尤格-萨隆的监狱", "尤格萨隆的监狱",
    "yogg-saron's prison", "yogg-saron prison", "yogg prison",
    "尤格", "yogg", "疯狂阶梯", "descent into madness",
}
local PRISON_TERMS = { "监狱", "prison" }
local ULDUAR_TERMS = {
    "奥杜尔", "奧杜爾", "奥杜亚", "奧杜亞", "ulduar",
}
local PROGRESS_MAX_AGE = 7 * 24 * 60 * 60

local function ContainsAny(text, terms)
    if type(text) ~= "string" or text == "" then return false end
    local lower = string.lower(text)
    for _, term in ipairs(terms) do
        if lower:find(term, 1, true) then return true end
    end
    return false
end

local function GetInstanceID()
    if not GetInstanceInfo then return nil end
    local ok, instanceID = pcall(function()
        return select(8, GetInstanceInfo())
    end)
    return ok and instanceID or nil
end

local function PersistProgress()
    if type(C_AddOns) == "table" and type(C_AddOns.SaveAddOns) == "function" then
        pcall(C_AddOns.SaveAddOns)
    elseif type(SaveVariables) == "function" then
        pcall(SaveVariables, "WhoAddDB")
    end
end

local function StoreGeneralProgress()
    local db = _G.WhoAddDB
    if type(db) ~= "table" then return end
    db.yoggGeneralKilled = {
        instanceID = GetInstanceID(),
        zone = GetRealZoneText and GetRealZoneText() or "",
        at = time(),
    }
    PersistProgress()
end

local function IsGeneralEncounter(encounterId, encounterName)
    return GENERAL_ENCOUNTER_IDS[tonumber(encounterId) or 0]
        or ContainsAny(encounterName, GENERAL_TERMS)
end

local function GetProgressKey()
    local instanceID = GetInstanceID()
    local difficultyID
    if GetInstanceInfo then
        local ok, _, _, currentDifficulty = pcall(GetInstanceInfo)
        if ok then difficultyID = tonumber(currentDifficulty) end
    end
    return tostring(instanceID or (GetRealZoneText and GetRealZoneText() or "unknown"))
        .. ":" .. tostring(difficultyID or 0)
end

local function GetSceneLocation()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local generalZone = GetZoneText and GetZoneText() or ""
    local subzone = GetSubZoneText and GetSubZoneText() or ""
    local minimap = GetMinimapZoneText and GetMinimapZoneText() or ""
    return zone .. " " .. generalZone .. " " .. subzone .. " " .. minimap
end

local function IsPrisonLocation()
    local location = GetSceneLocation()
    if ContainsAny(location, YOGG_TERMS) then return true end
    if not ContainsAny(location, PRISON_TERMS) then return false end
    if ContainsAny(location, ULDUAR_TERMS) then return true end
    if GetCurrentMapAreaID then
        local ok, areaId = pcall(GetCurrentMapAreaID)
        return ok and tonumber(areaId) == ULDUAR_AREA_ID
    end
    return false
end

local function HasGeneralKillInLockout(requestInfo)
    if not (GetNumSavedInstances and GetSavedInstanceInfo and GetSavedInstanceEncounterInfo) then
        return false
    end
    if requestInfo and RequestRaidInfo then pcall(RequestRaidInfo) end

    local currentInstanceID = GetInstanceID()
    local currentDifficulty
    if GetInstanceInfo then
        local ok, _, _, difficultyID = pcall(GetInstanceInfo)
        if ok then currentDifficulty = tonumber(difficultyID) end
    end

    for savedIndex = 1, (tonumber(GetNumSavedInstances()) or 0) do
        local values = { GetSavedInstanceInfo(savedIndex) }
        local savedName = values[1]
        local savedDifficulty = tonumber(values[4])
        local isRaid = values[8]
        local encounterCount = tonumber(values[11]) or 0
        local savedInstanceID = tonumber(values[14])
        local sameDifficulty = not currentDifficulty or not savedDifficulty
            or currentDifficulty == savedDifficulty
        local sameInstance = not currentInstanceID or not savedInstanceID
            or currentInstanceID == savedInstanceID

        if isRaid ~= false and sameDifficulty and sameInstance
            and (savedInstanceID == ULDUAR_AREA_ID or ContainsAny(savedName, ULDUAR_TERMS)) then
            for encounterIndex = 1, encounterCount do
                local ok, encounterName, encounterId, killed =
                    pcall(GetSavedInstanceEncounterInfo, savedIndex, encounterIndex)
                if ok and killed and IsGeneralEncounter(encounterId, encounterName) then
                    return true
                end
            end
        end
    end
    return false
end

function YP.SyncInstanceProgress(forceLockoutRead)
    local db = _G.WhoAddDB
    local saved = db and db.yoggGeneralKilled
    local instanceID = GetInstanceID()
    local fresh = type(saved) == "table" and tonumber(saved.at)
        and time() - tonumber(saved.at) <= PROGRESS_MAX_AGE
    local sameInstance = fresh and (
        (instanceID and saved.instanceID == instanceID)
        or (not instanceID and saved.zone == (GetRealZoneText and GetRealZoneText() or ""))
    )
    local progressKey = GetProgressKey()
    if YP.lockoutCheckedKey and YP.lockoutCheckedKey ~= progressKey then
        YP.lockoutCheckedKey = nil
        YP.lockoutGeneralKilled = false
        YP.lastLockoutReadAt = nil
        YP.awaitingLockoutUpdate = false
    end

    local savedLockoutKilled = not sameInstance and YP.lockoutCheckedKey == progressKey
        and YP.lockoutGeneralKilled
    if not sameInstance and not savedLockoutKilled and IsPrisonLocation() then
        local canRead = not YP.lockoutCheckedKey
            or (forceLockoutRead
                and (YP.awaitingLockoutUpdate
                    or not YP.lastLockoutReadAt
                    or time() - YP.lastLockoutReadAt >= 1))
        if canRead then
            local requestInfo = not forceLockoutRead
            YP.lockoutCheckedKey = progressKey
            YP.lastLockoutReadAt = time()
            YP.lockoutGeneralKilled = HasGeneralKillInLockout(requestInfo)
            if forceLockoutRead or YP.lockoutGeneralKilled then
                YP.awaitingLockoutUpdate = false
            elseif requestInfo then
                YP.awaitingLockoutUpdate = true
            end
            savedLockoutKilled = YP.lockoutGeneralKilled
        end
    end

    local stillWaiting = sameInstance and YP.waitForCombatEnd == true
    YP.generalKilled = sameInstance or savedLockoutKilled
    YP.waitForCombatEnd = stillWaiting
    if savedLockoutKilled then
        StoreGeneralProgress()
    elseif type(saved) == "table" and not sameInstance and db then
        db.yoggGeneralKilled = nil
    end
    if YP.generalKilled then
        api.DebugPrint("尤格组件已解锁：维扎克斯将军已击杀")
    end
    return YP.generalKilled
end

local function IsUlduar()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if ContainsAny(zone, ULDUAR_TERMS) then return true end
    if GetCurrentMapAreaID then
        local ok, areaId = pcall(GetCurrentMapAreaID)
        if ok and tonumber(areaId) == ULDUAR_AREA_ID then return true end
    end
    return false
end

local function IsUlduarContext()
    return YP.generalKilled and (IsUlduar() or YP.IsScene())
end

local function HasYoggUnit()
    local units = {}
    for index = 1, 5 do units[#units + 1] = "boss" .. index end
    for index = 1, 40 do units[#units + 1] = "nameplate" .. index end
    units[#units + 1] = "target"
    units[#units + 1] = "focus"
    units[#units + 1] = "mouseover"
    for _, unit in ipairs(api.GetGroupUnits()) do
        units[#units + 1] = api.UnitTargetToken(unit)
    end
    for _, unit in ipairs(units) do
        if unit and UnitExists(unit) and YOGG_IDS[api.NpcIDFromGUID(UnitGUID(unit)) or 0] then
            return true
        end
    end
    return false
end

function YP.IsScene()
    if not YP.generalKilled or YP.waitForCombatEnd then return false end
    if YP.sceneSeen then return true end

    local location = GetSceneLocation()
    if ContainsAny(location, YOGG_TERMS) then
        YP.sceneSeen = true
        api.DebugPrint("尤格监狱场景已识别: " .. location)
        return true
    end
    if not IsUlduar() then return false end
    if HasYoggUnit() or ContainsAny(location, PRISON_TERMS) then
        YP.sceneSeen = true
        api.DebugPrint("尤格监狱单位已识别: " .. location)
        return true
    end
    return false
end

local function ResolveGroupOwner(unit)
    if not unit or not UnitExists(unit) then return nil end
    local ownerUnit = unit
    if not UnitIsPlayer(unit) then
        local inGroupPet = (UnitPlayerOrPetInRaid and UnitPlayerOrPetInRaid(unit))
            or (UnitPlayerOrPetInParty and UnitPlayerOrPetInParty(unit))
        if not inGroupPet then return nil end
        ownerUnit = unit == "pet" and "player" or unit:gsub("pet", "")
    end
    local name, guid = api.ResolveOwner(ownerUnit)
    if not name then return nil end
    return name, guid, ownerUnit
end

local function FindFirstCombatPlayer()
    api.BuildRosterCache()
    for _, unit in ipairs(api.GetGroupUnits()) do
        if UnitExists(unit) and UnitAffectingCombat(unit) then
            local name, guid = api.ResolveOwner(unit)
            if name then return name, guid, unit end
        end
    end
    return nil
end

local function ClearFirstCombatant()
    YP.firstCombatant = nil
    WhoAdd.firstCombatPlayer = nil
    WhoAdd.firstCombatGUID = nil
    WhoAdd.firstCombatUnit = nil
    WhoAdd.firstCombatAt = nil
end

-- MRT WhoPulled 只关心团队实例内首个进入战斗的成员。这里先缓存下来，
-- 等“尤格-萨隆的监狱”子区域文本刷新后再立即生成通报。
local function RememberFirstCombatant(name, guid, unit, mobGUID, mobName)
    if YP.reported or not name or YP.firstCombatant then return end
    YP.firstCombatant = {
        name = name,
        guid = guid,
        unit = unit,
        mobGUID = mobGUID,
        mobName = mobName,
        at = GetTime(),
    }
    WhoAdd.firstCombatPlayer = name
    WhoAdd.firstCombatGUID = guid
    WhoAdd.firstCombatUnit = unit
    WhoAdd.firstCombatAt = YP.firstCombatant.at
    api.DebugPrint("尤格监狱候选首战: " .. tostring(name))
end

local function StopWatcher()
    if YP.frame then YP.frame:Hide() end
    YP.watchStartedAt = nil
end

function YP.MarkGeneralKilled(reason)
    if YP.generalKilled then return end
    YP.generalKilled = true
    YP.waitForCombatEnd = true
    YP.sceneSeen = false
    YP.lockoutCheckedKey = GetProgressKey()
    YP.lockoutGeneralKilled = true
    YP.lastLockoutReadAt = time()
    YP.awaitingLockoutUpdate = false
    ClearFirstCombatant()
    StopWatcher()
    StoreGeneralProgress()
    api.DebugPrint("维扎克斯将军已击杀，等待脱战后启用尤格组件: " .. tostring(reason or ""))
    if not (InCombatLockdown and InCombatLockdown())
        and not FindFirstCombatPlayer()
        and C_Timer and C_Timer.After then
        C_Timer.After(0, function() YP.ArmAfterGeneralCombat() end)
    end
end

function YP.ArmAfterGeneralCombat()
    if not YP.generalKilled or not YP.waitForCombatEnd then return end
    YP.waitForCombatEnd = false
    YP.sceneSeen = false
    ClearFirstCombatant()
    api.DebugPrint("尤格组件已启用：将军战斗已结束")
    YP.StartWatcher()
end

function YP.ObserveEncounterEnd(encounterId, encounterName, success)
    if (success == true or success == 1) and IsGeneralEncounter(encounterId, encounterName) then
        YP.MarkGeneralKilled("ENCOUNTER_END")
    end
end

function YP.ObserveNpcDeath(guid, name)
    local npcId = api.NpcIDFromGUID(guid)
    if GENERAL_NPC_IDS[npcId or 0] or ContainsAny(name, GENERAL_TERMS) then
        YP.MarkGeneralKilled("UNIT_DIED")
    end
end

function YP.Report(puller, pullerGUID, pullerUnit, mobGUID, mobName)
    if YP.reported or not puller or not YP.IsScene() then return nil end
    local boss = api.GetBossByName("尤格-萨隆")
    if not boss then return nil end

    api.BuildRosterCache()
    api.BuildPetMap()

    local syntheticGUID = "YoggPrison-" .. tostring(math.floor(GetTime() * 1000))
    local snapshotGUID = mobGUID or syntheticGUID
    local snapshotName = mobName or boss.name
    local snapshotUnit = mobGUID and api.FindUnitForGUID(mobGUID) or nil
    local targetUnit = api.UnitTargetToken(pullerUnit)
    if not mobGUID and targetUnit and UnitExists(targetUnit)
        and not UnitIsPlayer(targetUnit)
        and (not UnitCanAttack or UnitCanAttack("player", targetUnit)) then
        snapshotGUID = UnitGUID(targetUnit) or snapshotGUID
        snapshotName = UnitName(targetUnit) or snapshotName
        snapshotUnit = targetUnit
    end

    YP.reported = true
    api.AllowCurrentCombatReport()
    api.EnsureCombatStarted()
    local record = api.ReportPull({
        guid = syntheticGUID,
        mobName = boss.name,
        boss = boss,
        role = "boss",
        puller = puller,
        pullerGUID = pullerGUID,
        source = "YOGG_PRISON",
        action = "在监狱场景首先进入战斗",
        evidence = "YOGG_PRISON_FIRST_COMBAT",
        snapshot = api.CaptureSnapshot(snapshotGUID, snapshotName, snapshotUnit),
    })
    if not record then
        YP.reported = false
        return nil
    end

    ClearFirstCombatant()
    api.DebugPrint("尤格监狱首战记录: " .. tostring(puller))
    StopWatcher()
    return record
end

function YP.ObserveUnit(unit)
    if YP.reported or YP.waitForCombatEnd or not YP.generalKilled or not unit then return end
    local name, guid, ownerUnit = ResolveGroupOwner(unit)
    if not name or not UnitAffectingCombat(unit) then return end

    if IsUlduarContext() then RememberFirstCombatant(name, guid, ownerUnit) end
    if YP.IsScene() then YP.Report(name, guid, ownerUnit) end
end

function YP.ObserveCombatLog(sourceName, sourceGUID, sourceIsGroup, mobGUID, mobName)
    if YP.reported or YP.waitForCombatEnd or not YP.generalKilled
        or not sourceIsGroup or not sourceName or not IsUlduarContext() then return end
    local ownerName, ownerGUID = api.ResolveOwnerByGUID(sourceGUID, sourceName)
    if not ownerName then return end

    RememberFirstCombatant(ownerName, ownerGUID, nil, mobGUID, mobName)
    if YP.IsScene() then YP.Report(ownerName, ownerGUID, nil, mobGUID, mobName) end
end

function YP.Scan()
    if YP.reported or YP.waitForCombatEnd or not YP.generalKilled then return end
    local inUlduar = IsUlduarContext()
    local scene = YP.IsScene()
    if not inUlduar and not scene then return end

    if not YP.firstCombatant then
        local name, guid, unit = FindFirstCombatPlayer()
        if name then RememberFirstCombatant(name, guid, unit) end
    end
    if not scene or not YP.firstCombatant then return end

    local first = YP.firstCombatant
    YP.Report(first.name, first.guid, first.unit, first.mobGUID, first.mobName)
end

function YP.StartWatcher()
    if YP.reported or YP.waitForCombatEnd or not YP.generalKilled then
        StopWatcher()
        return
    end
    local ulduar = IsUlduar()
    if not ulduar and not YP.IsScene() then return end
    if YP.frame then
        YP.watchStartedAt = YP.watchStartedAt or GetTime()
        YP.frame:Show()
        YP.Scan()
        return
    end

    local frame = CreateFrame("Frame")
    local elapsed = 0
    frame:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.1 then return end
        elapsed = 0
        YP.Scan()
    end)
    YP.frame = frame
    YP.watchStartedAt = GetTime()
    frame:Show()
    YP.Scan()
end

function YP.Reset()
    YP.reported = false
    YP.sceneSeen = false
    ClearFirstCombatant()
    StopWatcher()
    YP.StartWatcher()
end

function YP.InvalidateScene()
    YP.sceneSeen = false
end

WhoAdd.YoggPrison = YP
WA.YoggPrison = YP
