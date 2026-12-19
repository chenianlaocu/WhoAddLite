-- 卡拉赞国际象棋开怪特调
-- 国际象棋没有常规首领本体，以全团成员身上的控制增益 30019 作为开怪依据。
-- 仅在虚空幽龙已击杀且当前位于守护者的图书馆/象棋大厅时检测；
-- 当前副本 CD 的国际象棋击杀后永久停用检测。

local _, WA = ...
local WhoAdd = WA and WA.WhoAdd
local api = WA and WA.Runtime

if not WhoAdd or not api then
    print("|cffff4444[WhoAdd]|r 卡拉赞国际象棋组件未加载：核心接口不可用")
    return
end

local KC = WhoAdd.KarazhanChess or {}
KC.reported = false
KC.reporting = false
KC.resetAt = nil
KC.lastScanAt = 0
KC.nextProgressPollAt = 0
KC.nextAttemptAt = 0
KC.ownerName = nil
KC.ownerGUID = nil

KC.progressKey = nil
KC.liveNetherspiteKilled = false
KC.liveChessKilled = false
KC.netherspiteKilled = false
KC.chessKilled = false
KC.lockoutCheckedKey = nil
KC.lockoutFlags = nil
KC.awaitingLockoutUpdate = false
KC.lastLockoutReadAt = nil
KC.resetGeneration = 0
KC.pollingActive = false

local CHESS_BUFF_ID = 30019
local SCAN_INTERVAL = 0.5
local RESET_GRACE = 3
local RETRY_INTERVAL = 2
local AURA_FILTERS = { "HELPFUL", "HARMFUL" }
local NETHERSPITE_NPC_IDS = { [15689] = true }

local KARAZHAN_TERMS = { "卡拉赞", "卡拉贊", "karazhan" }
local CHESS_ZONE_TERMS = {
    "守护者的图书馆", "守護者的圖書館", "guardian's library", "guardians' library",
    "象棋大厅", "象棋大廳", "游戏大厅", "遊戲大廳", "chess hall", "chessboard", "the chessboard",
    "gamesman's hall", "gamesmans hall", "守护者", "圖書館", "图书馆", "象棋", "chess",
}
local NETHERSPITE_TERMS = { "虚空幽龙", "虛空幽龍", "netherspite" }
local CHESS_TERMS = { "国际象棋", "國際象棋", "象棋", "chess event", "chess" }
local LIBRARY_MAP_IDS = { [359] = true }
local CHESS_HALL_MAP_IDS = { [363] = true }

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

local function GetDifficultyID()
    if not GetInstanceInfo then return nil end
    local ok, _, _, difficultyID = pcall(GetInstanceInfo)
    return ok and tonumber(difficultyID) or nil
end

local function GetSceneLocation()
    return table.concat({
        GetRealZoneText and GetRealZoneText() or "",
        GetZoneText and GetZoneText() or "",
        GetSubZoneText and GetSubZoneText() or "",
        GetMinimapZoneText and GetMinimapZoneText() or "",
    }, " ")
end

local function IsSecretValue(value)
    return type(issecretvalue) == "function" and issecretvalue(value) or false
end

local function ResolveMapAreaID()
    local areaID
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, value = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and not IsSecretValue(value) then areaID = tonumber(value) end
    end
    local knownArea = areaID and (LIBRARY_MAP_IDS[areaID] or CHESS_HALL_MAP_IDS[areaID])
    if not knownArea and GetCurrentMapAreaID then
        local ok, value = pcall(GetCurrentMapAreaID)
        if ok and not IsSecretValue(value) then
            local fallback = tonumber(value)
            if fallback and (not areaID or LIBRARY_MAP_IDS[fallback] or CHESS_HALL_MAP_IDS[fallback]) then
                areaID = fallback
            end
        end
    end
    return areaID
end

local function IsKarazhan()
    return ContainsAny(GetSceneLocation(), KARAZHAN_TERMS)
end

local function IsChessZone()
    if not IsKarazhan() then return false end
    if ContainsAny(GetSceneLocation(), CHESS_ZONE_TERMS) then return true end
    local areaID = ResolveMapAreaID()
    return areaID and (LIBRARY_MAP_IDS[areaID] or CHESS_HALL_MAP_IDS[areaID]) or false
end

local function IsNetherspiteEncounter(encounterId, encounterName)
    return ContainsAny(encounterName, NETHERSPITE_TERMS)
end

local function IsChessEncounter(encounterId, encounterName)
    return ContainsAny(encounterName, CHESS_TERMS)
end

local function GetProgressKey()
    return tostring(GetInstanceID() or (GetRealZoneText and GetRealZoneText() or "unknown"))
        .. ":" .. tostring(GetDifficultyID() or 0)
end

local UpdatePolling, CanScan, Scan

local function ResetReport()
    KC.resetGeneration = (KC.resetGeneration or 0) + 1
    KC.reported = false
    KC.reporting = false
    KC.resetAt = nil
    KC.nextAttemptAt = 0
    KC.ownerName = nil
    KC.ownerGUID = nil
end

local function EnsureProgressKey()
    local progressKey = GetProgressKey()
    if KC.progressKey ~= progressKey then
        KC.progressKey = progressKey
        KC.liveNetherspiteKilled = false
        KC.liveChessKilled = false
        KC.netherspiteKilled = false
        KC.chessKilled = false
        KC.lockoutCheckedKey = nil
        KC.lockoutFlags = nil
        KC.awaitingLockoutUpdate = false
        KC.lastLockoutReadAt = nil
        ResetReport()
    end
    return progressKey
end

local function ApplyProgressFlags()
    local flags = KC.lockoutFlags or {}
    KC.netherspiteKilled = KC.liveNetherspiteKilled or flags.netherspite == true
    KC.chessKilled = KC.liveChessKilled or flags.chess == true
    if KC.chessKilled then
        ResetReport()
    end
    if UpdatePolling then UpdatePolling() end
end

local function ReadKarazhanLockout()
    if not (GetNumSavedInstances and GetSavedInstanceInfo and GetSavedInstanceEncounterInfo) then
        return nil
    end
    local result = { netherspite = false, chess = false }
    local found = false
    for savedIndex = 1, (tonumber(GetNumSavedInstances()) or 0) do
        local values = { GetSavedInstanceInfo(savedIndex) }
        local savedName = values[1]
        local encounterCount = tonumber(values[11]) or 0
        if ContainsAny(savedName, KARAZHAN_TERMS) then
            if encounterCount > 0 then found = true end
            for encounterIndex = 1, encounterCount do
                local ok, encounterName, _, killed =
                    pcall(GetSavedInstanceEncounterInfo, savedIndex, encounterIndex)
                if ok and killed then
                    if IsNetherspiteEncounter(nil, encounterName) then result.netherspite = true end
                    if IsChessEncounter(nil, encounterName) then result.chess = true end
                end
            end
        end
    end
    return found and result or nil
end

function KC.SyncInstanceProgress(forceLockoutRead)
    EnsureProgressKey()
    if not IsKarazhan() then
        ApplyProgressFlags()
        return false
    end

    local progressKey = KC.progressKey
    local now = GetTime()
    local retryUnresolved = not KC.netherspiteKilled and not KC.chessKilled
        and (not KC.lastLockoutReadAt or now - KC.lastLockoutReadAt >= 3)
    local canRead = KC.lockoutCheckedKey ~= progressKey
        or forceLockoutRead or KC.awaitingLockoutUpdate or retryUnresolved
    if canRead then
        local shouldRequest = not forceLockoutRead
            and (KC.lockoutCheckedKey ~= progressKey or KC.awaitingLockoutUpdate or retryUnresolved)
        if shouldRequest and RequestRaidInfo then pcall(RequestRaidInfo) end
        local result = ReadKarazhanLockout()
        KC.lockoutCheckedKey = progressKey
        KC.lastLockoutReadAt = now
        if result then
            KC.lockoutFlags = result
            KC.awaitingLockoutUpdate = shouldRequest and not result.netherspite and not result.chess
        elseif shouldRequest then
            KC.awaitingLockoutUpdate = true
        end
    end

    ApplyProgressFlags()
    UpdatePolling()
    if KC.chessKilled then
        api.DebugPrint("卡拉赞象棋检测已停用：当前 CD 国际象棋已击杀")
    elseif KC.netherspiteKilled then
        api.DebugPrint("卡拉赞象棋检测已解锁：虚空幽龙已击杀")
    end
    return KC.netherspiteKilled and not KC.chessKilled
end

function KC.ObserveEncounterEnd(encounterId, encounterName, success)
    if not (success == true or success == 1) or not IsKarazhan() then return end
    EnsureProgressKey()
    if IsNetherspiteEncounter(encounterId, encounterName) then
        KC.liveNetherspiteKilled = true
    end
    if IsChessEncounter(encounterId, encounterName) then
        KC.liveChessKilled = true
        KC.chessKilled = true
        KC.lastScanAt = 0
        ResetReport()
    end
    ApplyProgressFlags()
    UpdatePolling()
    KC.awaitingLockoutUpdate = true
    if RequestRaidInfo then pcall(RequestRaidInfo) end
end

function KC.ObserveNpcDeath(guid, name)
    if not IsKarazhan() then return end
    EnsureProgressKey()
    local npcId = api.NpcIDFromGUID(guid) or 0
    if NETHERSPITE_NPC_IDS[npcId] or ContainsAny(name, NETHERSPITE_TERMS) then
        KC.liveNetherspiteKilled = true
    end
    ApplyProgressFlags()
    UpdatePolling()
end

local function ReadChessBuffLegacy(unit)
    local readAura = UnitAura
    local useFilter = true
    if not readAura then
        readAura = UnitBuff
        useFilter = false
    end
    if not readAura then return nil end
    for _, filter in ipairs(AURA_FILTERS) do
        for index = 1, 60 do
            local results = { pcall(readAura, unit, index, useFilter and filter or nil) }
            local ok = results[1]
            if not ok then return nil end
            local name = results[2]
            if IsSecretValue(name) then return nil end
            if not name then break end
            -- 3.80+ removed the old rank return, so spellId is usually the
            -- 10th return value; older clients expose it as the 11th.
            local modernID = results[11]
            local legacyID = results[12]
            if (not IsSecretValue(modernID) and tonumber(modernID) == CHESS_BUFF_ID)
                or (not IsSecretValue(legacyID) and tonumber(legacyID) == CHESS_BUFF_ID) then
                return true
            end
        end
    end
    return false
end

local function ReadChessBuffModern(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for _, filter in ipairs(AURA_FILTERS) do
        for index = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
            if not ok then return nil end
            if IsSecretValue(aura) then return nil end
            if not aura then break end
            local spellID = aura.spellId or aura.spellID
            if not IsSecretValue(spellID) and tonumber(spellID) == CHESS_BUFF_ID then
                return true
            end
        end
    end
    return false
end

local function UnitHasChessBuff(unit)
    if not unit or not UnitExists(unit) then return false end
    if not WA.IsRetail then
        local legacy = ReadChessBuffLegacy(unit)
        if legacy ~= nil then return legacy end
        return ReadChessBuffModern(unit) == true
    end
    local modern = ReadChessBuffModern(unit)
    if modern ~= nil then return modern end
    return ReadChessBuffLegacy(unit) == true
end

local function FindBuffOwner()
    api.BuildRosterCache()
    for _, unit in ipairs(api.GetGroupUnits()) do
        if UnitExists(unit) and UnitHasChessBuff(unit) then
            local name, guid = api.ResolveOwner(unit)
            if name then return name, guid, unit end
        end
    end
    return nil
end

local function ReportChessPull(name, guid, unit)
    if KC.reporting or KC.chessKilled or not KC.netherspiteKilled
        or not IsChessZone() then return nil end
    local boss = api.GetBossByName("国际象棋")
    if not boss then
        KC.nextAttemptAt = GetTime() + RETRY_INTERVAL
        return nil
    end
    local syntheticGUID = "KarazhanChess-" .. tostring(math.floor(GetTime() * 1000))
    KC.reporting = true
    local ok, record = pcall(function()
        api.AllowCurrentCombatReport()
        api.EnsureCombatStarted()
        return api.ReportPull({
            guid = syntheticGUID,
            mobName = boss.name,
            unit = nil,
            boss = boss,
            role = "boss",
            puller = name,
            pullerGUID = guid,
            source = "KARAZHAN_CHESS",
            action = "获得了国际象棋控制增益",
            evidence = "KARAZHAN_CHESS_BUFF_30019",
            snapshot = api.CaptureSnapshot(syntheticGUID, boss.name, nil),
        })
    end)
    KC.reporting = false
    if ok and record then
        KC.reported = true
        KC.resetAt = nil
        KC.ownerName = name
        KC.ownerGUID = guid
        if UpdatePolling then UpdatePolling() end
        api.DebugPrint("国际象棋开怪者: " .. tostring(name) .. " / " .. tostring(unit or ""))
    else
        if not ok then
            api.DebugPrint("国际象棋通报失败: " .. tostring(record))
        end
        KC.nextAttemptAt = GetTime() + RETRY_INTERVAL
    end
    return record
end

CanScan = function()
    if KC.reported or KC.reporting or KC.chessKilled then return false end
    if not KC.netherspiteKilled then return false end
    return IsChessZone()
end

Scan = function()
    EnsureProgressKey()
    local now = GetTime()
    if IsKarazhan() and not KC.chessKilled and not KC.netherspiteKilled
        and now >= (KC.nextProgressPollAt or 0) then
        KC.nextProgressPollAt = now + 3
        KC.SyncInstanceProgress(false)
    end
    if not CanScan() then
        if UpdatePolling then UpdatePolling() end
        return
    end

    local name, guid, unit = FindBuffOwner()
    if name and now >= KC.nextAttemptAt then
        ReportChessPull(name, guid, unit)
    end
    if UpdatePolling then UpdatePolling() end
end

local function ScheduleReportReset()
    if not KC.reported or KC.chessKilled then
        if UpdatePolling then UpdatePolling() end
        return
    end
    KC.resetGeneration = (KC.resetGeneration or 0) + 1
    local generation = KC.resetGeneration
    local function Finish()
        if generation ~= KC.resetGeneration or not KC.reported then return end
        if KC.resetAt and (GetTime() < KC.resetAt
                or (InCombatLockdown and InCombatLockdown())
                or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))) then
            if C_Timer and C_Timer.After then C_Timer.After(1, Finish) end
            return
        end
        ResetReport()
        if UpdatePolling then UpdatePolling() end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(RESET_GRACE + 0.05, Finish)
    else
        Finish()
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
frame:RegisterEvent("ZONE_CHANGED_INDOORS")
frame:RegisterEvent("ZONE_CHANGED")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("ENCOUNTER_END")
frame:RegisterEvent("RAID_INFO_UPDATE")
frame:RegisterEvent("UNIT_AURA")
local function PollUpdate(_, elapsed)
    KC.lastScanAt = KC.lastScanAt + elapsed
    if KC.lastScanAt >= SCAN_INTERVAL then
        KC.lastScanAt = 0
        Scan()
    end
end
UpdatePolling = function()
    local waitingForNetherspite = IsKarazhan() and not KC.netherspiteKilled and not KC.chessKilled
    if CanScan() or waitingForNetherspite then
        if not KC.pollingActive then
            KC.pollingActive = true
            KC.lastScanAt = 0
            frame:SetScript("OnUpdate", PollUpdate)
        end
    elseif KC.pollingActive then
        KC.pollingActive = false
        KC.lastScanAt = 0
        frame:SetScript("OnUpdate", nil)
    end
end
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "RAID_INFO_UPDATE" then
        KC.SyncInstanceProgress(true)
        return
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA"
        or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED" then
        EnsureProgressKey()
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            ResetReport()
        end
        if IsKarazhan() and not KC.netherspiteKilled and not KC.chessKilled then
            KC.awaitingLockoutUpdate = true
        end
        KC.SyncInstanceProgress(false)
        KC.lastScanAt = 0
    elseif event == "GROUP_ROSTER_UPDATE" then
        if IsKarazhan() and not KC.netherspiteKilled and not KC.chessKilled then
            KC.awaitingLockoutUpdate = true
            KC.SyncInstanceProgress(false)
        end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "ENCOUNTER_END" then
        KC.resetAt = GetTime() + RESET_GRACE
        KC.lastScanAt = 0
        if event == "PLAYER_REGEN_ENABLED" and IsKarazhan() and not KC.chessKilled then
            KC.awaitingLockoutUpdate = true
            KC.SyncInstanceProgress(false)
        end
        ScheduleReportReset()
    elseif event == "UNIT_AURA" then
        local unit = ...
        if not unit or not CanScan() then return end
        local isGroupPlayer = UnitIsPlayer(unit)
            and (UnitIsUnit(unit, "player")
                or (UnitPlayerOrPetInRaid and UnitPlayerOrPetInRaid(unit))
                or (UnitPlayerOrPetInParty and UnitPlayerOrPetInParty(unit)))
        if not isGroupPlayer or GetTime() < KC.nextAttemptAt then return end
        if UnitHasChessBuff(unit) then
            local name, guid = api.ResolveOwner(unit)
            if name then
                api.BuildRosterCache()
                ReportChessPull(name, guid, unit)
                return
            end
        end
    end
    UpdatePolling()
    if CanScan() then Scan() end
end)
UpdatePolling()
if IsKarazhan() then
    KC.nextProgressPollAt = GetTime() + 3
    KC.SyncInstanceProgress(false)
end

WhoAdd.KarazhanChess = KC
WA.KarazhanChess = KC
