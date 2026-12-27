-- WhoAdd.lua
-- 首拉通报、开怪快照与首领数据
-- 兼容 _classic_titan_ / WotLK 3.3.5 风格 API

local WA = select(2, ...)
WA.addonName = ...

local WhoAdd = CreateFrame("Frame")
local WhoAddVersion = "5.1.1-distribution"
_G.WhoAddLiteVersion = WhoAddVersion

pcall(WhoAdd.RegisterEvent, WhoAdd, "ADDON_LOADED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_LOGIN")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_ENTERING_WORLD")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_LOGOUT")
pcall(WhoAdd.RegisterEvent, WhoAdd, "GROUP_ROSTER_UPDATE")
pcall(WhoAdd.RegisterEvent, WhoAdd, "UNIT_PET")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_REGEN_ENABLED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_REGEN_DISABLED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "UNIT_FLAGS")
pcall(WhoAdd.RegisterEvent, WhoAdd, "UNIT_TARGET")
pcall(WhoAdd.RegisterEvent, WhoAdd, "PLAYER_TARGET_CHANGED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "UPDATE_MOUSEOVER_UNIT")
pcall(WhoAdd.RegisterEvent, WhoAdd, "GOSSIP_SHOW")
pcall(WhoAdd.RegisterEvent, WhoAdd, "NAME_PLATE_UNIT_ADDED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "INSTANCE_ENCOUNTER_ENGAGE_UNIT")
pcall(WhoAdd.RegisterEvent, WhoAdd, "ENCOUNTER_START")
pcall(WhoAdd.RegisterEvent, WhoAdd, "ENCOUNTER_END")
pcall(WhoAdd.RegisterEvent, WhoAdd, "ZONE_CHANGED")
pcall(WhoAdd.RegisterEvent, WhoAdd, "ZONE_CHANGED_INDOORS")
pcall(WhoAdd.RegisterEvent, WhoAdd, "ZONE_CHANGED_NEW_AREA")
-- Forever restricts combat-log event registration to Blizzard UI. Its scanner
-- and unit events provide the pull path without registering this protected event.
if not WA.IsForever then
    pcall(WhoAdd.RegisterEvent, WhoAdd, "COMBAT_LOG_EVENT_UNFILTERED")
end
pcall(WhoAdd.RegisterEvent, WhoAdd, "RAID_INFO_UPDATE")
pcall(WhoAdd.RegisterEvent, WhoAdd, "START_PLAYER_COUNTDOWN")
pcall(WhoAdd.RegisterEvent, WhoAdd, "CANCEL_PLAYER_COUNTDOWN")

-- ============================================================
-- 基础常量
-- ============================================================

local OBJ_AFFILIATION_MINE = COMBATLOG_OBJECT_AFFILIATION_MINE or 0x00000001
local OBJ_AFFILIATION_PARTY = COMBATLOG_OBJECT_AFFILIATION_PARTY or 0x00000002
local OBJ_AFFILIATION_RAID = COMBATLOG_OBJECT_AFFILIATION_RAID or 0x00000004
local OBJ_TYPE_NPC = COMBATLOG_OBJECT_TYPE_NPC or 0x00000800
local OBJ_REACTION_HOSTILE = COMBATLOG_OBJECT_REACTION_HOSTILE or 0x00000040
local AFFILIATION_GROUP_MASK = OBJ_AFFILIATION_MINE + OBJ_AFFILIATION_PARTY + OBJ_AFFILIATION_RAID

local ROLE_LABELS = {
    TANK    = "坦克",
    HEALER  = "治疗",
    DAMAGER = "输出",
    DPS     = "输出",
    NONE    = "未分配",
}

local TYPE_LABELS = {
    boss     = "首领",
    add      = "关联小怪",
    opening  = "开怪NPC",
    dialogue = "对话开怪",
    trash    = "普通怪物",
}

local PULL_TYPE_LABELS = {
    walk = "走近引怪",
    melee = "近战",
    spell = "技能",
    pet = "宠物",
    vehicle = "载具",
    environment = "环境伤害",
}
local ROCKET_BOOTS_BUFF_ID = 54681
-- Wrath of the Lich King 80-level spell IDs named Food / Drink.
-- These are the temporary "currently eating/drinking" auras; persistent
-- bonuses such as Well Fed are intentionally excluded.
local EATING_AURA_IDS = {
    [433] = true, [434] = true, [435] = true, [1127] = true, [1129] = true,
    [1131] = true, [2639] = true, [5004] = true, [5005] = true, [5006] = true,
    [5007] = true, [6410] = true, [7737] = true, [10256] = true, [10257] = true,
    [18229] = true, [18230] = true, [18231] = true, [18232] = true, [18233] = true,
    [18234] = true, [22731] = true, [24005] = true, [24707] = true, [24800] = true,
    [24869] = true, [25660] = true, [25695] = true, [25700] = true, [25702] = true,
    [25886] = true, [25888] = true, [26260] = true, [26401] = true, [26472] = true,
    [26474] = true, [27094] = true, [28616] = true, [29008] = true, [29073] = true,
    [32112] = true, [33253] = true, [33255] = true, [33258] = true, [33260] = true,
    [33262] = true, [33264] = true, [33266] = true, [33269] = true, [33725] = true,
    [33773] = true, [35270] = true, [35271] = true, [40543] = true, [40745] = true,
    [40768] = true, [41030] = true, [42311] = true, [43180] = true, [43763] = true,
    [45548] = true, [45618] = true, [46683] = true, [46812] = true, [46898] = true,
    [48720] = true, [53283] = true, [57649] = true, [58886] = true, [61874] = true,
    [64056] = true, [64345] = true, [64355] = true, [65418] = true, [65419] = true,
    [65420] = true, [65421] = true, [65422] = true, [66478] = true, [71068] = true,
    [71071] = true, [71073] = true, [71074] = true,
}
local DRINKING_AURA_IDS = {
    [430] = true, [432] = true, [1133] = true, [1135] = true, [1137] = true,
    [10250] = true, [22734] = true, [24355] = true, [25696] = true, [26261] = true,
    [26402] = true, [26473] = true, [26475] = true, [27089] = true, [29007] = true,
    [30024] = true, [34291] = true, [43154] = true, [43155] = true, [43182] = true,
    [43183] = true, [43706] = true, [46755] = true, [52911] = true, [57073] = true,
    [61830] = true, [64356] = true, [66041] = true, [72623] = true,
}

local SOURCE_LABELS = {
    SCAN       = "目标扫描",
    TARGET     = "目标切换",
    LOG_FWD    = "战斗日志",
    LOG_REV    = "战斗日志·反击",
    LOG_CAST   = "施法复核",
    SPECIAL    = "对话NPC",
    OPENING    = "开怪NPC",
    ENCOUNTER  = "首领开始",
    YOGG_PRISON = "尤格监狱首战",
    KARAZHAN_CHESS = "国际象棋",
}

local ATTACK_EVENTS = {
    SWING_DAMAGE            = true,
    RANGE_DAMAGE            = true,
    SPELL_DAMAGE            = true,
    SPELL_PERIODIC_DAMAGE   = true,
}

local NON_ENGAGING_SPELL_IDS = WA.Catalog.nonEngagingSpellIds or {}
local NON_ENGAGING_SPELL_NAMES = WA.Catalog.nonEngagingSpellNames or {}

local function IsNonEngagingSpell(spellId, spellName)
    if NON_ENGAGING_SPELL_IDS[tonumber(spellId) or 0] then return true end
    return spellName and NON_ENGAGING_SPELL_NAMES[spellName] == true or false
end

local IGNORED_ADD_NPCS = WA.Catalog.ignoredAddNpcs or {}
local PULL_EVIDENCE_ADD_NPCS = WA.Catalog.pullEvidenceAddNpcs or {}
local NPC_DAMAGE_EVENTS = WA.Catalog.npcDamageEvents or {}

local ACTION_LOOKUP_WINDOW = 1.8
local SPECIAL_TARGET_WINDOW = 60
local SCAN_INTERVAL = 0.2
local RECORDS_PER_PAGE = 50
local HISTORY_KEY = "pullHistory"
local RETENTION_SECONDS = 3 * 24 * 60 * 60

-- ============================================================
-- Boss 数据
-- ============================================================

local TOC_DIALOGUE_BOSS_NAMES = WA.Catalog.tocDialogueBossNames or {}

local function IsTocDialogueBoss(boss)
    return type(boss) == "table" and TOC_DIALOGUE_BOSS_NAMES[boss.name] == true
end

local DIALOGUE_NPCS = WA.Catalog.dialogueNpcs or {}
local ADD_NAME_OVERRIDES = WA.Catalog.addNameOverrides or {}
local OPENING_NAME_OVERRIDES = WA.Catalog.openingNameOverrides or {}
local RAID_ORDER = WA.Catalog.raidOrder or {}

local BOSS_LIST = {}
local BOSS_BY_ID = {}
local BOSS_BY_NAME = {}
local OPENING_BY_ID = {}

local function AddBoss(raid, name, ids, adds, openings)
    local boss = {
        name = name,
        raid = raid,
        ids = {},
        idSet = {},
        roleById = {},
        adds = {},
        openings = {},
    }

    for _, npcId in ipairs(ids or {}) do
        npcId = tonumber(npcId)
        if npcId then
            boss.ids[#boss.ids + 1] = npcId
            boss.idSet[npcId] = true
            boss.roleById[npcId] = "boss"
            BOSS_BY_ID[npcId] = boss
        end
    end

    for _, npcId in ipairs(adds or {}) do
        npcId = tonumber(npcId)
        if npcId then
            boss.adds[#boss.adds + 1] = npcId
            boss.roleById[npcId] = "add"
            BOSS_BY_ID[npcId] = boss
        end
    end

    for _, npcId in ipairs(openings or {}) do
        npcId = tonumber(npcId)
        if npcId then
            local dialogue = DIALOGUE_NPCS[npcId]
            boss.openings[#boss.openings + 1] = npcId
            boss.roleById[npcId] = dialogue and dialogue.role ~= "opening" and "dialogue" or "opening"
            BOSS_BY_ID[npcId] = boss
            OPENING_BY_ID[npcId] = {
                boss = boss,
                role = boss.roleById[npcId],
            }
        end
    end

    BOSS_BY_NAME[name] = boss
    BOSS_LIST[#BOSS_LIST + 1] = boss
    return boss
end

local function AliasBoss(alias, bossName)
    local boss = BOSS_BY_NAME[bossName]
    if boss then
        BOSS_BY_NAME[alias] = boss
    end
end

for _, definition in ipairs(WA.Catalog.bossDefinitions or {}) do
    AddBoss(definition[1], definition[2], definition[3], definition[4], definition[5])
end

for _, alias in ipairs(WA.Catalog.bossAliases or {}) do
    AliasBoss(alias[1], alias[2])
end

local function NpcIDFromGUID(guid)
    if type(guid) ~= "string" then return nil end
    if type(strsplit) == "function" then
        local value = select(6, strsplit("-", guid))
        local npcId = tonumber(value)
        if npcId then return npcId end
    end
    local npcId = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if npcId then return tonumber(npcId) end
    return nil
end

local function GetPullInfo(guid, name)
    local npcId = NpcIDFromGUID(guid)
    local boss = npcId and BOSS_BY_ID[npcId]
    local role = boss and npcId and boss.roleById[npcId]

    if not boss and name then
        boss = BOSS_BY_NAME[name]
    end
    if boss and not role then
        role = "boss"
    end
    local dialogue = npcId and DIALOGUE_NPCS[npcId]
    if dialogue then
        role = dialogue.role or "dialogue"
    end
    return boss, role, npcId
end

local function GetOrCreateEncounterBoss(encounterName)
    if not encounterName or encounterName == "" then return nil end
    local boss = BOSS_BY_NAME[encounterName]
    if boss then return boss end

    local zoneName = GetRealZoneText and GetRealZoneText() or "未知区域"
    boss = {
        name = encounterName,
        raid = zoneName,
        ids = {},
        idSet = {},
        roleById = {},
        adds = {},
        openings = {},
        dynamic = true,
    }
    BOSS_BY_NAME[encounterName] = boss
    BOSS_LIST[#BOSS_LIST + 1] = boss
    return boss
end

local function RegisterEncounterBoss(encounterName)
    local boss = GetOrCreateEncounterBoss(encounterName)
    if not boss then return nil end

    for i = 1, 5 do
        local unit = "boss" .. i
        if UnitExists(unit) and not UnitIsPlayer(unit) then
            local guid = UnitGUID(unit)
            local npcId = NpcIDFromGUID(guid)
            if npcId then
                if not BOSS_BY_ID[npcId] or BOSS_BY_ID[npcId].dynamic then
                    BOSS_BY_ID[npcId] = boss
                end
                if not boss.idSet[npcId] then
                    boss.ids[#boss.ids + 1] = npcId
                    boss.idSet[npcId] = true
                end
                boss.roleById[npcId] = "boss"
            end
            local unitName = UnitName(unit)
            if unitName and not BOSS_BY_NAME[unitName] then
                BOSS_BY_NAME[unitName] = boss
            end
        end
    end
    return boss
end

-- ============================================================
-- 设置与状态
-- ============================================================

local DEFAULT_SOUND_KIT = (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPEN)
    or (SOUNDKIT and SOUNDKIT.RAID_WARNING)
    or 8960

local DEFAULT_TEMPLATE_LEAD = "[首拉] "
local DEFAULT_TEMPLATE = DEFAULT_TEMPLATE_LEAD .. "{puller} {type} {mob} {npc} {distance}"
local DEFAULT_TEMPLATE_TOKENS = { "puller", "type", "mob", "npc", "distance" }
local TEMPLATE_TOKEN_DEFS = {
    { key = "puller", label = "开怪者" },
    { key = "npc", label = "对话人" },
    { key = "mob", label = "开怪目标" },
    { key = "type", label = "动作" },
    { key = "distance", label = "距离" },
    { key = "boss", label = "所属首领" },
    { key = "raid", label = "副本" },
    { key = "time", label = "时间" },
    { key = "source", label = "检测来源" },
    { key = "npcid", label = "NPC ID" },
    { key = "count", label = "团队人数" },
    { key = "countdown", label = "倒数状态" },
}
local TEMPLATE_TOKEN_ALIASES = {
    dialogue = "npc",
}
local TEMPLATE_TOKEN_LABELS = {}
local TEMPLATE_TOKEN_SET = {}
for _, definition in ipairs(TEMPLATE_TOKEN_DEFS) do
    TEMPLATE_TOKEN_LABELS[definition.key] = definition.label
    TEMPLATE_TOKEN_SET[definition.key] = true
end

local function NormalizeTemplateTokens(tokens)
    local result = {}
    local seen = {}
    if type(tokens) ~= "table" then return result end
    for _, key in ipairs(tokens) do
        key = TEMPLATE_TOKEN_ALIASES[key] or key
        if TEMPLATE_TOKEN_SET[key] and not seen[key] then
            seen[key] = true
            result[#result + 1] = key
        end
    end
    return result
end

local function ParseTemplateDefinition(template)
    template = type(template) == "string" and template or ""
    local tokens = {}
    local separators = {}
    local seen = {}
    local firstStart
    local lastEnd
    local previousTokenEnd
    local searchAt = 1

    while true do
        local tokenStart, tokenEnd = template:find("{%w+}", searchAt)
        if not tokenStart then break end
        local key = template:sub(tokenStart + 1, tokenEnd - 1)
        key = TEMPLATE_TOKEN_ALIASES[key] or key
        if TEMPLATE_TOKEN_SET[key] then
            if not seen[key] then
                seen[key] = true
                tokens[#tokens + 1] = key
                separators[#tokens] = previousTokenEnd
                    and template:sub(previousTokenEnd + 1, tokenStart - 1) or ""
                firstStart = firstStart or tokenStart
            end
            lastEnd = tokenEnd
            previousTokenEnd = tokenEnd
        end
        searchAt = tokenEnd + 1
    end

    local lead = firstStart and template:sub(1, firstStart - 1) or template
    local suffix = lastEnd and template:sub(lastEnd + 1) or ""
    return tokens, lead, suffix, separators
end

local function BuildTemplateFromTokens(tokens, lead, suffix, separators)
    tokens = NormalizeTemplateTokens(tokens)
    lead = type(lead) == "string" and lead or ""
    suffix = type(suffix) == "string" and suffix or ""

    local output = lead
    local previousKey
    for index, key in ipairs(tokens) do
        local token = "{" .. key .. "}"
        if index == 1 then
            output = output .. token
        else
            local separator = type(separators) == "table" and separators[index] or nil
            if type(separator) ~= "string" then
                separator = (key == "distance" and previousKey == "mob") and "" or " "
            end
            output = output .. separator .. token
        end
        previousKey = key
    end
    return output .. suffix
end

local function CopyTemplateTokens(tokens)
    local result = {}
    for _, key in ipairs(tokens or DEFAULT_TEMPLATE_TOKENS) do
        result[#result + 1] = key
    end
    return result
end

local function CopyTemplateSeparators(separators)
    if type(separators) ~= "table" then return nil end
    local result = {}
    for index = 1, #separators do result[index] = separators[index] end
    return result
end

local settings = {
    reportMode = "boss",
    template = DEFAULT_TEMPLATE,
    templateLead = DEFAULT_TEMPLATE_LEAD,
    templateSuffix = "",
    templateTokens = CopyTemplateTokens(DEFAULT_TEMPLATE_TOKENS),
    templateSeparators = { "", " ", " ", "" },
    delayOutOfCombat = false,
    delaySeconds = 3,
    textEnabled = true,
    soundEnabled = true,
    soundKit = DEFAULT_SOUND_KIT,
    popupEnabled = true,
    popupScale = 1,
    uiScale = 1,
    includeDistance = true,
    theme = "classic",
    selectedTab = 1,
    ignoredPlayers = {},
}

local pullLog = {}
local selectedRecord
local nextPullID = 1
local reportedMobs = {}
local deadMobs = {}
local petOwnerMap = {}
local summonMap = {}
local dynamicAddBoss = {}
local groupUnits = {}
local groupGUIDs = {}
local groupNameByGUID = {}
local groupNameSet = {}
local lastUnitByGUID = {}
local lastTargets = {}
local recentCastByDest = {}
local npcInteractions = {}
local lastFriendlyNpcTargetByUnit = {}
local reportedEncounterBosses = {}
local pendingCasts = {}
local pendingAnnouncements = {
    items = {},
    readyAt = 0,
    nextSendAt = 0,
    waitingCombat = false,
}
local activeEncounter
local activeBossGUID
local bossReported = false
local bossEngagedAt
local initialAddReports = 0
local dialogueFallbackGeneration = 0
local combatStartedAt
local firstPullReported = false
local lastZoneName
local scanTicker
local historyTicker
local scanScheduled = false
local scanRound = 0
local resetGeneration = 0
local debugEnabled = false
local nextHistoryPruneAt = 0
local suppressCurrentCombat = false

local settingsStatus
local listFrame
local delayEdit
local reportModeLabels
local modeButton
local SetReportMode
local SyncTemplateBuilderUI
local OpenTemplateEditor
local settingsControlsReady = false
local selectedTab = 1
local recordRows = {}
local lastPopupRecord
local currentRecordPage = 1
WhoAdd.WindowLayout = {
    defaultWidth = 900,
    defaultHeight = 600,
    minWidth = 900,
    minHeight = 600,
    screenMargin = 40,
}

local RefreshRecordList
local RefreshBossList
local SyncSettingsUI
local SelectTab
local SelectRecord
local ShowRecordDetail
local UpdateRecordSelection
local ClearRecords
local UpdateWindowPosition

local function DebugPrint(message)
    if debugEnabled then
        print("|cff66ccff[WhoAdd Lite]|r " .. tostring(message))
    end
end

local function After(delay, callback)
    if C_Timer and C_Timer.After then
        C_Timer.After(delay, callback)
    else
        callback()
    end
end

local function SetSolidColor(texture, r, g, b, a)
    if texture.SetColorTexture then
        texture:SetColorTexture(r, g, b, a)
    else
        texture:SetTexture(r, g, b, a)
    end
end

local function CopyTable(source)
    if type(source) ~= "table" then return source end
    local result = {}
    for key, value in pairs(source) do
        result[key] = CopyTable(value)
    end
    return result
end

local function SanitizeStoredRecord(record)
    if type(record) ~= "table" then return nil end
    -- 清理旧版本对黄名（不可走近引怪）首领产生的错误“走近引怪/目标锁定”记录：
    -- 例如午夜先手未命中坦克时，旧逻辑会抢在猎人的爆炸射击伤害前把坦克记为开怪者。
    local catalog = WA.Catalog or {}
    local npcId = tonumber(record.npcID)
    if not npcId and record.mobGUID then
        npcId = tonumber(tostring(record.mobGUID):match("Creature%-%d+%-%d+%-%d+%-%d+%-?(%d+)"))
    end
    local noWalk = (npcId and catalog.noWalkPullBossIds and catalog.noWalkPullBossIds[npcId])
        or (record.mobName and catalog.noWalkPullBossNames and catalog.noWalkPullBossNames[record.mobName])
    if noWalk then
        local action = tostring(record.action or "")
        local label = tostring(record.pullTypeLabel or "")
        if label == "走近引怪" or record.pullType == "walk" or action == "锁定了"
            or (action:find("被", 1, true) and action:find("走近引怪", 1, true)) then
            return nil
        end
    end
    local actionText = tostring(record.action or "")
    local evidence = tostring(record.evidence or "")
    if evidence == "DAMAGE_SHIELD" or evidence == "DAMAGE_SPLIT"
        or actionText:find("熔岩护甲", 1, true)
        or actionText:find("闪电之盾", 1, true)
        or actionText:find("荆棘术", 1, true)
        or actionText:find("惩戒光环", 1, true) then
        -- 受击反伤/分摊伤害不能作为主动开怪记录，清理旧版本产生的错误记录。
        return nil
    end
    record.boss = nil
    record.id = tonumber(record.id) or 0
    record.epoch = tonumber(record.epoch)
    record.snapshot = type(record.snapshot) == "table" and record.snapshot or {
        players = {},
        mob = {},
    }
    if type(record.snapshot.players) ~= "table" then record.snapshot.players = {} end
    if type(record.snapshot.mob) ~= "table" then record.snapshot.mob = {} end
    if type(record.encounter) ~= "table" then record.encounter = nil end
    return record
end

local function SaveHistory()
    if type(WhoAddDB) ~= "table" then return end
    WhoAddDB[HISTORY_KEY] = pullLog
end

local function LoadHistory()
    pullLog = {}
    if type(WhoAddDB) ~= "table" or type(WhoAddDB[HISTORY_KEY]) ~= "table" then
        nextPullID = 1
        return
    end

    local now = time()
    local maxId = 0
    for _, stored in ipairs(WhoAddDB[HISTORY_KEY]) do
        local record = SanitizeStoredRecord(stored)
        if record then
            record.epoch = record.epoch or now
            if now - record.epoch <= RETENTION_SECONDS then
                if record.id <= 0 then
                    record.id = maxId + 1
                end
                maxId = math.max(maxId, record.id)
                pullLog[#pullLog + 1] = record
            end
        end
    end

    table.sort(pullLog, function(left, right)
        if left.id == right.id then
            return (left.epoch or 0) > (right.epoch or 0)
        end
        return left.id > right.id
    end)
    nextPullID = math.max(1, maxId + 1)
    SaveHistory()
end

local function PersistToDisk()
    if type(WhoAddDB) == "table" then
        WhoAddDB.savedAt = time()
    end
    if C_AddOns and type(C_AddOns.SaveAddOns) == "function" then
        pcall(C_AddOns.SaveAddOns)
    elseif type(SaveVariables) == "function" then
        pcall(SaveVariables, "WhoAddDB")
    end
end

local function PruneExpiredHistory()
    local now = time()
    local changed = false

    for index = #pullLog, 1, -1 do
        local record = pullLog[index]
        local epoch = record and tonumber(record.epoch)
        if not epoch or now - epoch > RETENTION_SECONDS then
            local removed = table.remove(pullLog, index)
            changed = true
            if selectedRecord == removed then selectedRecord = nil end
        end
    end

    if not changed then return 0 end
    SaveHistory()
    PersistToDisk()
    if listFrame and listFrame:IsShown() and selectedTab == 1 and RefreshRecordList then
        RefreshRecordList()
    end
    return 1
end

local function StartHistoryMaintenance()
    if historyTicker or not C_Timer or not C_Timer.NewTicker then return end
    historyTicker = C_Timer.NewTicker(300, function()
        PruneExpiredHistory()
    end)
end

local UI

local function LoadSettings()
    if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
    local oldSchema = tonumber(WhoAddDB.schema) or 0

    local reportMode = WhoAddDB.reportMode
    if reportMode ~= "all" and reportMode ~= "boss" and reportMode ~= "none" then
        reportMode = "boss"
    end
    settings.reportMode = reportMode

    local storedTemplate = type(WhoAddDB.template) == "string" and WhoAddDB.template or ""
    if storedTemplate == "" then storedTemplate = DEFAULT_TEMPLATE end
    local parsedTokens, parsedLead, parsedSuffix, parsedSeparators =
        ParseTemplateDefinition(storedTemplate)
    if type(WhoAddDB.templateTokens) == "table" then
        settings.templateTokens = NormalizeTemplateTokens(WhoAddDB.templateTokens)
    else
        settings.templateTokens = parsedTokens
    end
    settings.templateLead = type(WhoAddDB.templateLead) == "string"
        and WhoAddDB.templateLead or parsedLead
    settings.templateSuffix = type(WhoAddDB.templateSuffix) == "string"
        and WhoAddDB.templateSuffix or parsedSuffix
    if type(WhoAddDB.templateSeparators) == "table" then
        settings.templateSeparators = CopyTemplateSeparators(WhoAddDB.templateSeparators)
    elseif type(WhoAddDB.templateTokens) ~= "table" then
        settings.templateSeparators = CopyTemplateSeparators(parsedSeparators)
    else
        settings.templateSeparators = nil
    end
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix, settings.templateSeparators)

    settings.delayOutOfCombat = WhoAddDB.delayOutOfCombat == true
    settings.delaySeconds = math.max(1, math.min(30, tonumber(WhoAddDB.delaySeconds) or 3))
    settings.textEnabled = oldSchema < 3 and true or WhoAddDB.textEnabled ~= false
    settings.soundEnabled = WhoAddDB.soundEnabled ~= false
    settings.soundKit = tonumber(WhoAddDB.soundKit) or DEFAULT_SOUND_KIT
    settings.popupEnabled = oldSchema < 3 and true or WhoAddDB.popupEnabled ~= false
    settings.popupScale = math.max(0.7, math.min(1.5, tonumber(WhoAddDB.popupScale) or 1))
    local uiScale = tonumber(WhoAddDB.uiScale) or 1
    settings.uiScale = math.max(0.85, math.min(1.15, uiScale))
    settings.includeDistance = WhoAddDB.includeDistance ~= false
    settings.theme = type(WhoAddDB.theme) == "string" and WhoAddDB.theme or "classic"
    if not UI.themes[settings.theme] then settings.theme = "classic" end
    UI.ApplyTheme(settings.theme, true, false)
    local minimapDB = type(WhoAddDB.minimap) == "table" and WhoAddDB.minimap or {}
    minimapDB.minimapPos = tonumber(minimapDB.minimapPos)
        or tonumber(WhoAddDB.minimapAngle) or 225
    if minimapDB.minimapPos < 0 or minimapDB.minimapPos >= 360 then
        minimapDB.minimapPos = 225
    end
    -- 本项目没有隐藏入口；恢复旧配置时也始终把 WhoAdd 图标显示出来。
    minimapDB.hide = false
    WhoAddDB.minimap = minimapDB
    WhoAddDB.minimapAngle = nil
    settings.ignoredPlayers = {}
    if type(WhoAddDB.ignoredPlayers) == "table" then
        for key, value in pairs(WhoAddDB.ignoredPlayers) do
            if type(key) == "string" and key ~= "" and value then
                local display = type(value) == "string" and value or key
                settings.ignoredPlayers[string.lower(key)] = display
            end
        end
    end
    settings.selectedTab = math.max(1, math.min(WhoAdd.LiteTabCount or 3, tonumber(WhoAddDB.selectedTab) or 1))
    selectedTab = settings.selectedTab
    debugEnabled = WhoAddDB.debug == true
end

local function SaveSettings(silent)
    if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
    if settingsControlsReady and delayEdit then
        settings.delaySeconds = math.max(1, math.min(30, tonumber(delayEdit:GetText()) or settings.delaySeconds or 3))
    end
    settings.templateTokens = NormalizeTemplateTokens(settings.templateTokens)
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix, settings.templateSeparators)
    WhoAddDB.schema = 5
    WhoAddDB.reportMode = settings.reportMode
    WhoAddDB.template = settings.template
    WhoAddDB.templateLead = settings.templateLead
    WhoAddDB.templateSuffix = settings.templateSuffix
    WhoAddDB.templateTokens = CopyTemplateTokens(settings.templateTokens)
    WhoAddDB.templateSeparators = CopyTemplateSeparators(settings.templateSeparators)
    WhoAddDB.delayOutOfCombat = settings.delayOutOfCombat and true or false
    WhoAddDB.delaySeconds = tonumber(settings.delaySeconds) or 3
    WhoAddDB.textEnabled = settings.textEnabled and true or false
    WhoAddDB.soundEnabled = settings.soundEnabled and true or false
    WhoAddDB.soundKit = tonumber(settings.soundKit) or DEFAULT_SOUND_KIT
    WhoAddDB.soundFile = nil
    WhoAddDB.popupEnabled = settings.popupEnabled and true or false
    WhoAddDB.popupScale = math.max(0.7, math.min(1.5, tonumber(settings.popupScale) or 1))
    WhoAddDB.uiScale = math.max(0.85, math.min(1.15, tonumber(settings.uiScale) or 1))
    WhoAddDB.includeDistance = settings.includeDistance and true or false
    WhoAddDB.theme = UI.themes[settings.theme] and settings.theme or "classic"
    WhoAddDB.selectedTab = selectedTab
    WhoAddDB.ignoredPlayers = {}
    for key, value in pairs(settings.ignoredPlayers or {}) do
        WhoAddDB.ignoredPlayers[key] = value
    end
    WhoAddDB.debug = debugEnabled and true or false

    PersistToDisk()
    if not silent and settingsStatus then
            settingsStatus:SetText("|cff4caf50设置已保存|r  |cff9eacbb" .. date("%H:%M:%S") .. "|r")
    end
end

local function InitDatabase()
    LoadSettings()
    if listFrame then listFrame:SetScale(tonumber(settings.uiScale) or 1) end
    if WhoAdd.SyncPopupPosition then WhoAdd.SyncPopupPosition() end
    LoadHistory()
    StartHistoryMaintenance()
    if SyncSettingsUI then SyncSettingsUI() end
    settingsControlsReady = true
    SaveSettings(true)
    if UpdateWindowPosition then UpdateWindowPosition() end
    if WhoAdd.SetupMinimapIcon then
        local ok, err = pcall(WhoAdd.SetupMinimapIcon)
        if not ok then
            print("|cffff4444[WhoAdd Lite]|r 小地图图标初始化失败：" .. tostring(err))
        end
    end
end

-- ============================================================
-- 通用工具
-- ============================================================

local function TrimMessage(message)
    message = tostring(message or "")
    if #message > 250 then
        message = message:sub(1, 247) .. "..."
    end
    return message
end

local function IsGroupType()
    if IsInRaid() then return true end
    if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return true end
    return IsInGroup() and true or false
end

local function BuildRosterCache()
    groupUnits = {}
    groupGUIDs = {}
    groupNameByGUID = {}
    groupNameSet = {}

    local function AddUnit(unit)
        if not UnitExists(unit) then return end
        local name = UnitName(unit)
        local guid = UnitGUID(unit)
        if name then
            groupUnits[#groupUnits + 1] = unit
            groupNameSet[name] = true
            if guid then
                groupGUIDs[guid] = true
                groupNameByGUID[guid] = name
            end
        end
    end

    if IsInRaid() then
        for i = 1, 40 do AddUnit("raid" .. i) end
    elseif IsInGroup() then
        AddUnit("player")
        for i = 1, 4 do AddUnit("party" .. i) end
    else
        AddUnit("player")
    end
end

local function BuildPetMap()
    petOwnerMap = {}

    local function AddPet(ownerToken, petToken)
        local petGUID = UnitGUID(petToken)
        local ownerName = UnitName(ownerToken)
        if petGUID and ownerName then
            petOwnerMap[petGUID] = ownerName
        end
    end

    AddPet("player", "pet")
    if IsInRaid() then
        for i = 1, 40 do
            AddPet("raid" .. i, "raidpet" .. i)
            AddPet("raid" .. i, "raid" .. i .. "pet")
        end
    elseif IsInGroup() then
        for i = 1, 4 do
            AddPet("party" .. i, "partypet" .. i)
        end
    end
end

local function IsGroupGUID(guid)
    if not guid then return false end
    return groupGUIDs[guid] == true
        or petOwnerMap[guid] ~= nil
        or summonMap[guid] ~= nil
end

local function IsGroupActor(guid, name, flags)
    if flags and bit.band(flags, AFFILIATION_GROUP_MASK) > 0 then return true end
    if IsGroupGUID(guid) then return true end
    return name and groupNameSet[name] == true
end

local function IsGroupUnit(unit)
    if not unit or not UnitExists(unit) then return false end
    if UnitIsUnit(unit, "player") or UnitIsUnit(unit, "pet") then return true end
    if UnitPlayerOrPetInRaid and UnitPlayerOrPetInRaid(unit) then return true end
    if UnitPlayerOrPetInParty and UnitPlayerOrPetInParty(unit) then return true end
    return IsGroupGUID(UnitGUID(unit))
end

local function IsGroupTargetUnit(unit)
    if not unit or not UnitExists(unit) then return false end
    if UnitIsUnit(unit, "player") or UnitIsUnit(unit, "pet") then return true end
    if UnitPlayerOrPetInRaid and UnitPlayerOrPetInRaid(unit) then return true end
    if UnitPlayerOrPetInParty and UnitPlayerOrPetInParty(unit) then return true end
    return IsGroupGUID(UnitGUID(unit))
end

local function UnitTargetToken(unit)
    if unit == "player" then return "target" end
    if unit == "pet" then return "pettarget" end
    if not unit then return nil end
    return unit .. "target"
end

local function ResolveOwner(unit)
    if not unit or not UnitExists(unit) then return nil, nil end
    local guid = UnitGUID(unit)
    if UnitIsPlayer(unit) then
        return UnitName(unit), guid
    end
    if guid and petOwnerMap[guid] then
        for ownerGUID, ownerName in pairs(groupNameByGUID) do
            if ownerName == petOwnerMap[guid] then
                return ownerName, ownerGUID
            end
        end
        return petOwnerMap[guid], nil
    end
    if guid and summonMap[guid] then
        for ownerGUID, ownerName in pairs(groupNameByGUID) do
            if ownerName == summonMap[guid] then
                return ownerName, ownerGUID
            end
        end
        return summonMap[guid], nil
    end
    return UnitName(unit), guid
end

local function ResolveOwnerByGUID(guid, fallbackName)
    if guid and groupNameByGUID[guid] then return groupNameByGUID[guid], guid end
    local ownerName = guid and (petOwnerMap[guid] or summonMap[guid])
    if ownerName then
        for ownerGUID, name in pairs(groupNameByGUID) do
            if name == ownerName then return ownerName, ownerGUID end
        end
        return ownerName, nil
    end
    return fallbackName, guid
end

local function IsNpcInteractionTarget(targetUnit)
    if not targetUnit or not UnitExists(targetUnit) then return false end
    if UnitIsPlayer(targetUnit) then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(targetUnit) then return false end
    local guid = UnitGUID(targetUnit)
    local npcId = guid and NpcIDFromGUID(guid)
    return npcId ~= nil and DIALOGUE_NPCS[npcId] ~= nil
end

local function TrackNpcInteraction(unit, forceClick)
    if not unit or not UnitExists(unit) then return end
    local targetUnit = UnitTargetToken(unit)
    if not IsNpcInteractionTarget(targetUnit) then
        lastFriendlyNpcTargetByUnit[unit] = nil
        return
    end

    local targetGUID = UnitGUID(targetUnit)
    local targetName = UnitName(targetUnit) or "未知NPC"
    local ownerName, ownerGUID
    if UnitIsPlayer(unit) then
        ownerName = UnitName(unit)
        ownerGUID = UnitGUID(unit)
    else
        ownerName, ownerGUID = ResolveOwnerByGUID(UnitGUID(unit), UnitName(unit))
    end
    if not ownerName then return end

    local key = ownerGUID or ownerName
    local previousTarget = lastFriendlyNpcTargetByUnit[unit]
    local entry = npcInteractions[key]
    if not entry and previousTarget == targetGUID and not forceClick then
        return
    end

    local now = GetTime()
    if not entry then
        entry = {
            name = ownerName,
            guid = ownerGUID,
            firstAt = now,
            firstClock = date("%H:%M:%S"),
            lastSeenAt = now,
            clicks = 0,
            npcs = {},
        }
        npcInteractions[key] = entry
    end

    entry.lastSeenAt = now
    if forceClick or previousTarget ~= targetGUID then
        entry.clicks = entry.clicks + 1
        entry.lastClickAt = now
        entry.lastClickClock = date("%H:%M:%S")
    end
    local npc = entry.npcs[targetGUID]
    if not npc then
        npc = { name = targetName, firstAt = now, lastSeenAt = now }
        entry.npcs[targetGUID] = npc
    else
        npc.lastSeenAt = now
    end
    lastFriendlyNpcTargetByUnit[unit] = targetGUID
end

local function CleanupNpcInteractions(now)
    now = now or GetTime()
    for key, entry in pairs(npcInteractions) do
        if now - entry.lastSeenAt > 600 then
            npcInteractions[key] = nil
        end
    end
end

local function GetNpcInteractionSummary(expectedEncounterName)
    CleanupNpcInteractions()
    local expectedBoss = expectedEncounterName and BOSS_BY_NAME[expectedEncounterName] or nil
    local expectedRaid = expectedBoss and expectedBoss.raid or nil
    local rows = {}
    for _, entry in pairs(npcInteractions) do
        local interactionRole
        local interactionNpcGUID
        local interactionNpcName
        if expectedEncounterName then
            for npcGUID, npc in pairs(entry.npcs or {}) do
                local npcId = NpcIDFromGUID(npcGUID)
                local dialogue = npcId and DIALOGUE_NPCS[npcId] or nil
                local opening = npcId and OPENING_BY_ID[npcId] or nil
                local mappedBoss = opening and opening.boss or nil
                if dialogue and mappedBoss and (
                    mappedBoss == expectedBoss
                    or (dialogue.raidWide and expectedRaid and mappedBoss.raid == expectedRaid)
                ) then
                    interactionRole = dialogue.role or "dialogue"
                    interactionNpcGUID = npcGUID
                    interactionNpcName = dialogue.name or npc.name
                    break
                end
            end
        else
            interactionRole = "dialogue"
        end

        if not expectedEncounterName or interactionRole then
            rows[#rows + 1] = {
                name = entry.name,
                guid = entry.guid,
                firstAt = entry.firstAt,
                firstClock = entry.firstClock,
                lastClickAt = entry.lastClickAt,
                lastClickClock = entry.lastClickClock,
                lastSeenAt = entry.lastSeenAt,
                clicks = entry.clicks,
                duration = math.max(0, entry.lastSeenAt - entry.firstAt),
                interactionRole = interactionRole,
                npcGUID = interactionNpcGUID,
                npcName = interactionNpcName,
            }
        end
    end
    table.sort(rows, function(left, right)
        if left.firstAt == right.firstAt then
            return (left.guid or left.name) < (right.guid or right.name)
        end
        return left.firstAt < right.firstAt
    end)

    local fullParts = {}
    local chatParts = {}
    for index, row in ipairs(rows) do
        row.order = index
        local duration = row.duration >= 1 and string.format("%.1f秒", row.duration) or "<1秒"
        local firstClock = row.firstClock or "时间未知"
        local lastClick = ""
        if row.lastClickClock and row.lastClickClock ~= firstClock then
            lastClick = "，最后点击" .. row.lastClickClock
        end
        fullParts[#fullParts + 1] = string.format("%d.%s（首次点击%s，点击%d次%s，持续%s）",
            index, row.name or "未知", firstClock, row.clicks or 0, lastClick, duration)
        local chatPart = string.format("%d.%s@%s/%s", index, row.name or "未知", firstClock, duration)
        local candidate = table.concat(chatParts, "、") .. (index > 1 and "、" or "") .. chatPart
        if #candidate > 160 then
            chatParts[#chatParts + 1] = string.format("等%d人", #rows - index + 1)
            break
        end
        chatParts[#chatParts + 1] = chatPart
    end

    return rows, table.concat(fullParts, "\n"), table.concat(chatParts, "、")
end

local function ClearNpcInteractions()
    npcInteractions = {}
end

local function AnyoneInCombat()
    if UnitAffectingCombat("player") then return true end
    for _, unit in ipairs(groupUnits) do
        if UnitAffectingCombat(unit) then return true end
    end
    return false
end

local function IsHostileUnit(unit)
    if not unit or not UnitExists(unit) then return false end
    if UnitCanAttack and UnitCanAttack("player", unit) then return true end
    if UnitIsFriend and UnitIsFriend("player", unit) then return false end
    local reaction = UnitReaction and UnitReaction("player", unit)
    return reaction and reaction <= 4 and true or false
end

-- 黄名（中立）BOSS：不会走近引怪，只能由技能/伤害事件开怪。
local NO_WALK_PULL_BOSS_IDS = WA.Catalog.noWalkPullBossIds or {}
local NO_WALK_PULL_BOSS_NAMES = WA.Catalog.noWalkPullBossNames or {}
local observedNeutralBoss = {}

local function IsNoWalkPullBoss(boss, npcId, name)
    if npcId and NO_WALK_PULL_BOSS_IDS[tonumber(npcId) or 0] then return true end
    local bossName = boss and boss.name or name
    if bossName and NO_WALK_PULL_BOSS_NAMES[bossName] then return true end
    if name and NO_WALK_PULL_BOSS_NAMES[name] then return true end
    return false
end

-- 观察到的中立（黄名）单位：用于兜底识别数据库里没有收录的同类 BOSS。
local function RememberNeutralBoss(guid, unit)
    if not guid or not unit or not UnitReaction then return observedNeutralBoss[guid] == true end
    local ok, reaction = pcall(UnitReaction, "player", unit)
    if ok and tonumber(reaction) == 4 then observedNeutralBoss[guid] = true end
    return observedNeutralBoss[guid] == true
end

local function FindUnitForGUID(guid)
    if not guid then return nil end

    local cached = lastUnitByGUID[guid]
    if cached and UnitExists(cached) and UnitGUID(cached) == guid then
        return cached
    end

    local fixed = { "target", "focus", "mouseover", "targettarget" }
    for _, unit in ipairs(fixed) do
        if UnitExists(unit) and UnitGUID(unit) == guid then
            lastUnitByGUID[guid] = unit
            return unit
        end
    end

    for i = 1, 5 do
        local unit = "boss" .. i
        if UnitExists(unit) and UnitGUID(unit) == guid then
            lastUnitByGUID[guid] = unit
            return unit
        end
    end

    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) and UnitGUID(unit) == guid then
            lastUnitByGUID[guid] = unit
            return unit
        end
    end

    for _, unit in ipairs(groupUnits) do
        local targetUnit = UnitTargetToken(unit)
        if UnitExists(targetUnit) and UnitGUID(targetUnit) == guid then
            lastUnitByGUID[guid] = targetUnit
            return targetUnit
        end
    end

    return nil
end

local function DistanceBetweenUnits(unitA, unitB)
    if not unitA or not unitB or not UnitExists(unitA) or not UnitExists(unitB) then
        return nil
    end

    local x1, y1, _, map1 = UnitPosition(unitA)
    local x2, y2, _, map2 = UnitPosition(unitB)
    if x1 and y1 and x2 and y2 and (not map1 or not map2 or map1 == map2) then
        local dx = x1 - x2
        local dy = y1 - y2
        return math.sqrt(dx * dx + dy * dy)
    end

    if UnitIsUnit(unitA, "player") and type(UnitDistanceSquared) == "function" then
        local ok, squared, valid = pcall(UnitDistanceSquared, unitB)
        if ok and type(squared) == "number" and squared >= 0 and valid ~= false then
            return math.sqrt(squared)
        end
    end
    return nil
end

local function ReadCast(unit)
    local cast
    local ok, name, _, _, startMS, endMS, _, _, notInterruptible = pcall(UnitCastingInfo, unit)
    if ok and name then
        local nowMS = GetTime() * 1000
        cast = {
            name = name,
            kind = "施法",
            remaining = math.max(0, ((tonumber(endMS) or nowMS) - nowMS) / 1000),
            duration = math.max(0, ((tonumber(endMS) or nowMS) - (tonumber(startMS) or nowMS)) / 1000),
            notInterruptible = notInterruptible and true or false,
        }
    end

    if not cast then
        ok, name, _, _, startMS, endMS, _, notInterruptible = pcall(UnitChannelInfo, unit)
        if ok and name then
            local nowMS = GetTime() * 1000
            cast = {
                name = name,
                kind = "引导",
                remaining = math.max(0, ((tonumber(endMS) or nowMS) - nowMS) / 1000),
                duration = math.max(0, ((tonumber(endMS) or nowMS) - (tonumber(startMS) or nowMS)) / 1000),
                notInterruptible = notInterruptible and true or false,
            }
        end
    end
    return cast
end

local function ClassColor(classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x",
        math.floor((color.r or 1) * 255),
        math.floor((color.g or 1) * 255),
        math.floor((color.b or 1) * 255))
end

local function ReadSnapshotAuras(unit)
    local ids, names = {}, {}
    local function Collect(name, spellID)
        spellID = tonumber(spellID)
        if spellID then ids[#ids + 1] = spellID end
        if type(name) == "string" and name ~= "" then names[#names + 1] = name end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for index = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
            if not ok or type(aura) ~= "table" then break end
            Collect(aura.name, aura.spellId or aura.spellID)
        end
    elseif UnitAura then
        for index = 1, 60 do
            local ok, result = pcall(function()
                return { UnitAura(unit, index, "HELPFUL") }
            end)
            if not ok or type(result) ~= "table" or not result[1] then break end
            local spellID = tonumber(result[10]) or tonumber(result[11])
            Collect(result[1], spellID)
        end
    end
    local rocketBootsName = GetSpellInfo and GetSpellInfo(ROCKET_BOOTS_BUFF_ID) or nil
    local recipe = { eating = false, drinking = false, rocketBoots = false }
    for _, id in ipairs(ids) do
        if id == ROCKET_BOOTS_BUFF_ID then recipe.rocketBoots = true end
        if EATING_AURA_IDS[id] then recipe.eating = true end
        if DRINKING_AURA_IDS[id] then recipe.drinking = true end
    end
    for _, name in ipairs(names) do
        local lower = string.lower(name)
        if lower:find("rocket boots", 1, true) or name:find("火箭靴", 1, true) then
            recipe.rocketBoots = true
        end
    end
    local buffs = {}
    if recipe.rocketBoots then
        buffs[#buffs + 1] = {
            id = ROCKET_BOOTS_BUFF_ID,
            name = rocketBootsName or "火箭靴",
        }
    end
    return recipe, buffs
end

local function SnapshotPlayer(unit, mobUnit)
    local name = UnitName(unit)
    local guid = UnitGUID(unit)
    local classFile, classLocal = UnitClass(unit)
    local role = "NONE"
    if UnitGroupRolesAssigned then
        local ok, value = pcall(UnitGroupRolesAssigned, unit)
        if ok and value then role = value end
    end

    local health, healthMax = 0, 0
    if UnitHealth and UnitHealthMax then
        health = tonumber(UnitHealth(unit)) or 0
        healthMax = tonumber(UnitHealthMax(unit)) or 0
    end
    local healthPct = healthMax > 0 and (health / healthMax * 100) or 0

    local targetName, targetGUID, targetType
    local targetUnit = UnitTargetToken(unit)
    if UnitExists(targetUnit) then
        targetName = UnitName(targetUnit)
        targetGUID = UnitGUID(targetUnit)
        local targetBoss, targetRole = GetPullInfo(targetGUID, targetName)
        targetType = targetBoss and TYPE_LABELS[targetRole or "boss"] or nil
    end

    local cast = ReadCast(unit)
    local states, buffs = ReadSnapshotAuras(unit)
    local x, y, z, mapId = UnitPosition(unit)
    local distance = mobUnit and DistanceBetweenUnits(unit, mobUnit) or nil

    return {
        name = name or "未知",
        guid = guid,
        unit = unit,
        classFile = classFile,
        classLocal = classLocal,
        role = role,
        health = health,
        healthMax = healthMax,
        healthPct = healthPct,
        connected = UnitIsConnected and UnitIsConnected(unit) and true or false,
        dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) and true or false,
        targetName = targetName,
        targetGUID = targetGUID,
        targetType = targetType,
        cast = cast,
        states = states,
        buffs = buffs,
        position = x and y and {
            x = x,
            y = y,
            z = z,
            mapId = mapId,
        } or nil,
        distance = distance,
    }
end

-- ============================================================
-- 开怪倒数状态：MRT / DBM / 暴雪自带倒数
-- ============================================================

do
    local blizzardCountdownUntil = 0
    local combatCountdown
    local combatCountdownAt = 0
    local recentCountdown
    local recentCountdownAt = 0
    local RECENT_COUNTDOWN_GRACE = 2.5

    local DBM_PULL_NAMES = {
        ["开怪倒计时"] = true,
        ["Pull in"] = true,
        ["戰鬥準備"] = true,
        ["Puxando em"] = true,
        ["Pull dans"] = true,
        ["Iniciando en"] = true,
        ["Ingaggio"] = true,
        ["풀링"] = true,
        ["Атака"] = true,
    }

    local function GetBlizzardCountdown()
        local now = GetTime()
        if blizzardCountdownUntil > now then
            return blizzardCountdownUntil - now
        end
        local tracker = _G.TimerTrackerTimer1
        local remaining = tracker and tonumber(tracker.time)
        if remaining and remaining > 0 then
            return remaining
        end
        return nil
    end

    local function GetDBMCountdown()
        local DBT = _G.DBT
        if not DBT or type(DBT.GetBarIterator) ~= "function" then return nil end
        local names = DBM_PULL_NAMES
        local coreL = _G.DBM_CORE_L
        if type(coreL) == "table" and type(coreL.TIMER_PULL) == "string" then
            names = {}
            for key in pairs(DBM_PULL_NAMES) do names[key] = true end
            names[coreL.TIMER_PULL] = true
        end
        local best
        pcall(function()
            for bar in DBT:GetBarIterator() do
                if bar and names[bar.id] then
                    local remaining = tonumber(bar.timer)
                    if remaining and remaining > 0 and (not best or remaining > best) then
                        best = remaining
                    end
                end
            end
        end)
        return best
    end

    local function GetMRTCountdown()
        local VMRT = _G.VMRT
        local timers = VMRT and VMRT.Timers
        local db = timers and timers.db
        local remaining = db and tonumber(db.timertopull)
        if remaining and remaining > 0 then
            return remaining
        end
        return nil
    end

    local function BuildState(entries)
        local sources = {}
        local bestSeconds
        for _, entry in ipairs(entries) do
            local seconds = tonumber(entry.seconds)
            if seconds and seconds > 0 then
                sources[#sources + 1] = entry.source
                if not bestSeconds or seconds > bestSeconds then bestSeconds = seconds end
            end
        end
        if not bestSeconds then
            return { active = false }
        end
        return {
            active = true,
            seconds = math.floor(bestSeconds * 10 + 0.5) / 10,
            source = table.concat(sources, "/"),
        }
    end

    local API = {}
    WhoAdd.PullCountdown = API

    local function RawState()
        return BuildState({
            { source = "暴雪", seconds = GetBlizzardCountdown() },
            { source = "DBM", seconds = GetDBMCountdown() },
            { source = "MRT", seconds = GetMRTCountdown() },
        })
    end

    function API.GetState()
        return RawState()
    end

    function API.Tick()
        local state = RawState()
        if state.active then
            recentCountdown = state
            recentCountdownAt = GetTime()
        end
    end

    function API.OnEvent(event, ...)
        if event == "START_PLAYER_COUNTDOWN" then
            local _, timeRemaining = ...
            timeRemaining = tonumber(timeRemaining)
            if timeRemaining and timeRemaining > 0 then
                blizzardCountdownUntil = GetTime() + timeRemaining
            end
            return true
        elseif event == "CANCEL_PLAYER_COUNTDOWN" then
            blizzardCountdownUntil = 0
            return true
        end
    end

    function API.CaptureCombatStart()
        if combatCountdownAt == 0 then
            combatCountdown = API.GetState()
            combatCountdownAt = GetTime()
        end
    end

    function API.ResetCombatStart()
        combatCountdown = nil
        combatCountdownAt = 0
        recentCountdown = nil
        recentCountdownAt = 0
    end

    function API.GetStateForSnapshot()
        local state = RawState()
        if state.active then
            recentCountdown = state
            recentCountdownAt = GetTime()
            return state
        end
        if recentCountdown and (GetTime() - recentCountdownAt) <= RECENT_COUNTDOWN_GRACE then
            return {
                active = true,
                seconds = 0,
                source = recentCountdown.source,
                ended = true,
            }
        end
        if combatCountdown and combatCountdown.active
            and (GetTime() - combatCountdownAt) <= 15
            and combatStartedAt and (GetTime() - combatStartedAt) <= 15 then
            return combatCountdown
        end
        return state
    end

    function API.Format(state)
        if type(state) ~= "table" then return "未知" end
        if not state.active then return "未在倒数" end
        local text = string.format("倒数 %.1f 秒", tonumber(state.seconds) or 0)
        if state.source and state.source ~= "" then
            text = text .. "（" .. state.source .. "）"
        end
        return text
    end
end

local function CaptureSnapshot(mobGUID, mobName, mobUnit)
    if mobUnit and (not UnitExists(mobUnit) or UnitGUID(mobUnit) ~= mobGUID) then
        mobUnit = nil
    end
    if not mobUnit then
        mobUnit = FindUnitForGUID(mobGUID)
    end

    local snapshot = {
        capturedAt = GetTime(),
        players = {},
        mob = {
            name = mobName,
            guid = mobGUID,
            npcId = NpcIDFromGUID(mobGUID),
            position = nil,
        },
        zone = GetRealZoneText and GetRealZoneText() or nil,
        instance = select(1, GetInstanceInfo()),
        difficulty = select(4, GetInstanceInfo()),
    }

    if mobUnit and UnitExists(mobUnit) then
        lastUnitByGUID[mobGUID] = mobUnit
        local x, y, z, mapId = UnitPosition(mobUnit)
        if x and y then
            snapshot.mob.position = { x = x, y = y, z = z, mapId = mapId }
        end
    end

    for _, unit in ipairs(groupUnits) do
        if UnitExists(unit) then
            local player = SnapshotPlayer(unit, mobUnit)
            snapshot.players[#snapshot.players + 1] = player
        end
    end
    snapshot.clues = { eating = {}, drinking = {}, rocketBoots = {} }
    if WhoAdd.PullCountdown then
        snapshot.countdown = WhoAdd.PullCountdown.GetStateForSnapshot()
    end
    for _, player in ipairs(snapshot.players) do
        local states = player.states or {}
        if states.eating then snapshot.clues.eating[#snapshot.clues.eating + 1] = player.name end
        if states.drinking then snapshot.clues.drinking[#snapshot.clues.drinking + 1] = player.name end
        if states.rocketBoots then snapshot.clues.rocketBoots[#snapshot.clues.rocketBoots + 1] = player.name end
    end

    return snapshot
end

-- ============================================================
-- 现代蓝灰界面组件
-- 参考 qwen-image-studio 的平静蓝色、卡片布局与清晰层级。
-- ============================================================

UI = {}
WhoAdd.UI = UI
UI.themeOrder = { "classic", "mist", "dusk", "forest", "sand", "crimson", "violet", "ice" }
UI.themes = {
    classic = {
        label = "经典蓝灰",
        colors = {
            bg = { 0.102, 0.165, 0.239, 0.940 },
            panel = { 0.118, 0.176, 0.251, 0.970 },
            panelAlt = { 0.153, 0.216, 0.298, 0.960 },
            panelHover = { 0.184, 0.255, 0.345, 0.980 },
            border = { 0.200, 0.267, 0.333, 0.960 },
            accent = { 0.259, 0.647, 0.961, 1.000 },
            accentHover = { 0.365, 0.706, 0.980, 1.000 },
            accentActive = { 0.176, 0.510, 0.820, 1.000 },
            accentSoft = { 0.259, 0.647, 0.961, 0.180 },
            ghost = { 0.153, 0.216, 0.298, 0.180 },
            ghostBorder = { 0.200, 0.267, 0.333, 0.450 },
            text = { 0.878, 0.878, 0.878, 1.000 },
            textDim = { 0.667, 0.667, 0.667, 1.000 },
            success = { 0.298, 0.686, 0.314, 1.000 },
            danger = { 0.957, 0.263, 0.212, 1.000 },
            dangerHover = { 0.980, 0.350, 0.300, 1.000 },
            warning = { 1.000, 0.596, 0.000, 1.000 },
        },
        hex = {
            accent = "|cff42a5f5",
            text = "|cffe0e0e0",
            dim = "|cffaaaaaa",
            success = "|cff4caf50",
            danger = "|cfff44336",
            warning = "|cffff9800",
            neutral = "|r",
        },
    },
    mist = {
        label = "雾海青蓝",
        colors = {
            bg = { 0.055, 0.082, 0.102, 0.955 },
            panel = { 0.082, 0.118, 0.145, 0.975 },
            panelAlt = { 0.112, 0.155, 0.188, 0.965 },
            panelHover = { 0.145, 0.196, 0.235, 0.985 },
            border = { 0.208, 0.275, 0.322, 0.920 },
            accent = { 0.388, 0.647, 0.690, 1.000 },
            accentHover = { 0.475, 0.725, 0.758, 1.000 },
            accentActive = { 0.314, 0.553, 0.596, 1.000 },
            accentSoft = { 0.388, 0.647, 0.690, 0.170 },
            ghost = { 0.112, 0.155, 0.188, 0.200 },
            ghostBorder = { 0.260, 0.340, 0.390, 0.480 },
            text = { 0.890, 0.918, 0.925, 1.000 },
            textDim = { 0.596, 0.671, 0.690, 1.000 },
            success = { 0.443, 0.690, 0.580, 1.000 },
            danger = { 0.820, 0.455, 0.447, 1.000 },
            dangerHover = { 0.890, 0.545, 0.530, 1.000 },
            warning = { 0.867, 0.678, 0.404, 1.000 },
        },
        hex = {
            accent = "|cff63a5b0",
            text = "|cffe3eaec",
            dim = "|cff98abae",
            success = "|cff71b094",
            danger = "|cffd17472",
            warning = "|cffddad67",
            neutral = "|r",
        },
    },
    dusk = {
        label = "暮光暖紫",
        colors = {
            bg = { 0.075, 0.070, 0.100, 0.955 },
            panel = { 0.105, 0.098, 0.140, 0.975 },
            panelAlt = { 0.145, 0.137, 0.190, 0.965 },
            panelHover = { 0.185, 0.175, 0.240, 0.985 },
            border = { 0.280, 0.265, 0.350, 0.920 },
            accent = { 0.600, 0.545, 0.800, 1.000 },
            accentHover = { 0.684, 0.635, 0.863, 1.000 },
            accentActive = { 0.500, 0.450, 0.690, 1.000 },
            accentSoft = { 0.600, 0.545, 0.800, 0.175 },
            ghost = { 0.145, 0.137, 0.190, 0.200 },
            ghostBorder = { 0.330, 0.310, 0.410, 0.480 },
            text = { 0.914, 0.902, 0.941, 1.000 },
            textDim = { 0.682, 0.655, 0.733, 1.000 },
            success = { 0.478, 0.690, 0.612, 1.000 },
            danger = { 0.847, 0.463, 0.502, 1.000 },
            dangerHover = { 0.914, 0.557, 0.584, 1.000 },
            warning = { 0.875, 0.682, 0.451, 1.000 },
        },
        hex = {
            accent = "|cff998bcc",
            text = "|cffe9e6f0",
            dim = "|cffaea7bb",
            success = "|cff7ab09c",
            danger = "|cffd87680",
            warning = "|cffdfae73",
            neutral = "|r",
        },
    },
    forest = {
        label = "松石森绿",
        colors = {
            bg = { 0.060, 0.082, 0.075, 0.955 },
            panel = { 0.088, 0.118, 0.106, 0.975 },
            panelAlt = { 0.122, 0.158, 0.142, 0.965 },
            panelHover = { 0.158, 0.204, 0.183, 0.985 },
            border = { 0.220, 0.286, 0.258, 0.920 },
            accent = { 0.396, 0.671, 0.569, 1.000 },
            accentHover = { 0.490, 0.757, 0.655, 1.000 },
            accentActive = { 0.322, 0.573, 0.478, 1.000 },
            accentSoft = { 0.396, 0.671, 0.569, 0.175 },
            ghost = { 0.122, 0.158, 0.142, 0.200 },
            ghostBorder = { 0.270, 0.350, 0.315, 0.480 },
            text = { 0.890, 0.922, 0.902, 1.000 },
            textDim = { 0.604, 0.682, 0.647, 1.000 },
            success = { 0.435, 0.706, 0.545, 1.000 },
            danger = { 0.812, 0.463, 0.435, 1.000 },
            dangerHover = { 0.882, 0.553, 0.514, 1.000 },
            warning = { 0.847, 0.675, 0.408, 1.000 },
        },
        hex = {
            accent = "|cff65ab91",
            text = "|cffe3ebe6",
            dim = "|cff9aaea5",
            success = "|cff6fb48b",
            danger = "|cffcf766f",
            warning = "|cffd8ac68",
            neutral = "|r",
        },
    },
    sand = {
        label = "暖砂琥珀",
        colors = {
            bg = { 0.086, 0.078, 0.070, 0.955 },
            panel = { 0.120, 0.108, 0.098, 0.975 },
            panelAlt = { 0.160, 0.145, 0.130, 0.965 },
            panelHover = { 0.205, 0.186, 0.166, 0.985 },
            border = { 0.300, 0.270, 0.236, 0.920 },
            accent = { 0.788, 0.612, 0.408, 1.000 },
            accentHover = { 0.863, 0.690, 0.490, 1.000 },
            accentActive = { 0.667, 0.510, 0.338, 1.000 },
            accentSoft = { 0.788, 0.612, 0.408, 0.170 },
            ghost = { 0.160, 0.145, 0.130, 0.200 },
            ghostBorder = { 0.360, 0.320, 0.280, 0.480 },
            text = { 0.925, 0.902, 0.871, 1.000 },
            textDim = { 0.690, 0.655, 0.612, 1.000 },
            success = { 0.525, 0.686, 0.510, 1.000 },
            danger = { 0.824, 0.459, 0.431, 1.000 },
            dangerHover = { 0.894, 0.553, 0.514, 1.000 },
            warning = { 0.871, 0.667, 0.365, 1.000 },
        },
        hex = {
            accent = "|cffc99c68",
            text = "|cffece6de",
            dim = "|cffb0a79c",
            success = "|cff86af82",
            danger = "|cffd2756e",
            warning = "|cffdeaa5d",
            neutral = "|r",
        },
    },
    crimson = {
        label = "绯红警报",
        colors = {
            bg = { 0.070, 0.040, 0.045, 0.955 },
            panel = { 0.105, 0.058, 0.064, 0.975 },
            panelAlt = { 0.145, 0.078, 0.086, 0.965 },
            panelHover = { 0.190, 0.102, 0.110, 0.985 },
            border = { 0.310, 0.185, 0.190, 0.920 },
            accent = { 0.865, 0.235, 0.220, 1.000 },
            accentHover = { 0.945, 0.365, 0.290, 1.000 },
            accentActive = { 0.710, 0.155, 0.150, 1.000 },
            accentSoft = { 0.865, 0.235, 0.220, 0.175 },
            ghost = { 0.145, 0.078, 0.086, 0.200 },
            ghostBorder = { 0.360, 0.220, 0.220, 0.480 },
            text = { 0.955, 0.902, 0.880, 1.000 },
            textDim = { 0.714, 0.624, 0.600, 1.000 },
            success = { 0.510, 0.720, 0.505, 1.000 },
            danger = { 0.945, 0.300, 0.250, 1.000 },
            dangerHover = { 1.000, 0.470, 0.360, 1.000 },
            warning = { 0.965, 0.650, 0.245, 1.000 },
        },
        hex = {
            accent = "|cffd93c38",
            text = "|cfff4e6e0",
            dim = "|cffb69f99",
            success = "|cff82b881",
            danger = "|cfff14c40",
            warning = "|cfff6a63e",
            neutral = "|r",
        },
    },
    violet = {
        label = "紫电霓虹",
        colors = {
            bg = { 0.060, 0.045, 0.090, 0.955 },
            panel = { 0.092, 0.072, 0.135, 0.975 },
            panelAlt = { 0.128, 0.100, 0.185, 0.965 },
            panelHover = { 0.170, 0.132, 0.245, 0.985 },
            border = { 0.280, 0.235, 0.385, 0.920 },
            accent = { 0.610, 0.360, 0.900, 1.000 },
            accentHover = { 0.720, 0.480, 0.965, 1.000 },
            accentActive = { 0.500, 0.270, 0.770, 1.000 },
            accentSoft = { 0.610, 0.360, 0.900, 0.175 },
            ghost = { 0.128, 0.100, 0.185, 0.200 },
            ghostBorder = { 0.320, 0.270, 0.440, 0.480 },
            text = { 0.932, 0.902, 0.985, 1.000 },
            textDim = { 0.690, 0.640, 0.785, 1.000 },
            success = { 0.455, 0.780, 0.390, 1.000 },
            danger = { 0.910, 0.270, 0.450, 1.000 },
            dangerHover = { 0.980, 0.380, 0.550, 1.000 },
            warning = { 0.990, 0.770, 0.270, 1.000 },
        },
        hex = {
            accent = "|cff9c5ce6",
            text = "|cffede6fb",
            dim = "|cffb0a3c8",
            success = "|cff74c763",
            danger = "|cffe84573",
            warning = "|cfffcc445",
            neutral = "|r",
        },
    },
    ice = {
        label = "蔚蓝机库",
        colors = {
            bg = { 0.060, 0.078, 0.105, 0.955 },
            panel = { 0.090, 0.120, 0.158, 0.975 },
            panelAlt = { 0.125, 0.165, 0.212, 0.965 },
            panelHover = { 0.165, 0.218, 0.278, 0.985 },
            border = { 0.270, 0.350, 0.440, 0.920 },
            accent = { 0.690, 0.825, 0.935, 1.000 },
            accentHover = { 0.790, 0.895, 0.975, 1.000 },
            accentActive = { 0.560, 0.710, 0.840, 1.000 },
            accentSoft = { 0.690, 0.825, 0.935, 0.170 },
            ghost = { 0.125, 0.165, 0.212, 0.200 },
            ghostBorder = { 0.330, 0.420, 0.520, 0.480 },
            text = { 0.925, 0.950, 0.985, 1.000 },
            textDim = { 0.650, 0.735, 0.815, 1.000 },
            success = { 0.510, 0.800, 0.600, 1.000 },
            danger = { 0.900, 0.350, 0.330, 1.000 },
            dangerHover = { 0.970, 0.460, 0.420, 1.000 },
            warning = { 0.955, 0.760, 0.300, 1.000 },
        },
        hex = {
            accent = "|cffb0d2ee",
            text = "|cffecf2fb",
            dim = "|cffa6bbcf",
            success = "|cff82cc99",
            danger = "|cffe65954",
            warning = "|cfff4c24d",
            neutral = "|r",
        },
    },
}
UI.colors = {}
UI.hex = {}
UI.themeColorKeys = {}
UI.themeColorByTable = {}
UI.themeFrames = setmetatable({}, { __mode = "k" })
UI.themeLabels = setmetatable({}, { __mode = "k" })
UI.themeRegions = setmetatable({}, { __mode = "k" })
UI.currentTheme = nil
for key in pairs(UI.themes.classic.colors) do
    UI.themeColorKeys[key] = true
    local color = { 0, 0, 0, 1 }
    UI.colors[key] = color
    UI.themeColorByTable[color] = key
end

function UI.LoadThemeColors(themeKey)
    if not UI.themes[themeKey] then themeKey = "classic" end
    local theme = UI.themes[themeKey]
    local fallback = UI.themes.classic
    for key in pairs(UI.themeColorKeys) do
        local target = UI.colors[key]
        local source = theme.colors[key] or fallback.colors[key]
        target[1], target[2], target[3], target[4] =
            source[1], source[2], source[3], source[4]
    end
    for key in pairs(fallback.hex) do
        UI.hex[key] = theme.hex[key] or fallback.hex[key]
    end
    UI.currentTheme = themeKey
    return themeKey
end

function UI.RegisterThemeRegion(region, colorKey, mode, alpha)
    if not region or not colorKey or not UI.colors[colorKey] then return end
    UI.themeRegions[region] = {
        key = colorKey,
        mode = mode or "vertex",
        alpha = alpha,
    }
end

function UI.ApplyTheme(themeKey, refreshExisting, refreshViews)
    themeKey = UI.LoadThemeColors(themeKey)
    if refreshExisting == false then return themeKey end

    for label, colorKey in pairs(UI.themeLabels) do
        local color = UI.colors[colorKey]
        if color and label.SetTextColor then
            UI.textAnimations[label] = nil
            label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        end
    end
    for region, info in pairs(UI.themeRegions) do
        local color = UI.colors[info.key]
        if color then
            local alpha = info.alpha or color[4] or 1
            if info.mode == "solid" then
                SetSolidColor(region, color[1], color[2], color[3], alpha)
            elseif region.SetVertexColor then
                region:SetVertexColor(color[1], color[2], color[3], alpha)
            end
        end
    end
    for frame in pairs(UI.themeFrames) do
        if frame.RefreshVisual then
            pcall(frame.RefreshVisual, frame, 0)
        elseif frame._roundedBorder then
            local bg = frame._themeBgKey and UI.colors[frame._themeBgKey] or frame._currentBg
            local border = frame._themeBorderKey and UI.colors[frame._themeBorderKey]
                or frame._currentBorder
            if bg and border then
                UI.animations[frame] = nil
                UI.SetRoundedLayerColor(frame._roundedFill, bg)
                UI.SetRoundedLayerColor(frame._roundedBorder, border)
                frame._currentBg = bg
                frame._currentBorder = border
                frame._targetBg = bg
                frame._targetBorder = border
            end
        end
    end

    if refreshViews then
        if SelectTab and selectedTab then SelectTab(selectedTab) end
        if ShowRecordDetail then pcall(ShowRecordDetail, selectedRecord) end
    end
    return themeKey
end

UI.LoadThemeColors("classic")

function WhoAdd.SetTheme(themeKey)
    settings.theme = UI.ApplyTheme(themeKey, true, true)
    SaveSettings()
    return settings.theme
end
UI.ROUNDED_TEXTURE = "Interface\\AddOns\\WhoAddLite\\Media\\RoundedRect"
UI.ROUNDED_BORDER_TEXTURE = "Interface\\AddOns\\WhoAddLite\\Media\\RoundedRectBorder"
UI.ROUNDED_CORNER_RATIO = 0.25
UI.animations = {}
UI.motions = {}
UI.animationDriver = CreateFrame("Frame")
UI.animationDriver:Hide()

function UI.CopyColor(color)
    local red = color and color[1]
    local green = color and color[2]
    local blue = color and color[3]
    local alpha = color and color[4]
    return { red ~= nil and red or 1, green ~= nil and green or 1,
        blue ~= nil and blue or 1, alpha ~= nil and alpha or 1 }
end

function UI.ColorsEqual(left, right)
    if not left or not right then return false end
    return left[1] == right[1] and left[2] == right[2]
        and left[3] == right[3] and (left[4] or 1) == (right[4] or 1)
end

function UI.CreateRoundedLayer(frame, radius, level, sublevel, inset, texturePath)
    local layer = {
        frame = frame,
        pieces = {},
        radius = radius or 8,
        inset = inset or 0,
    }
    local corner = UI.ROUNDED_CORNER_RATIO
    local definitions = {
        { key = "TL", coords = { 0, corner, 0, corner } },
        { key = "T",  coords = { corner, 1 - corner, 0, corner } },
        { key = "TR", coords = { 1 - corner, 1, 0, corner } },
        { key = "L",  coords = { 0, corner, corner, 1 - corner } },
        { key = "C",  coords = { corner, 1 - corner, corner, 1 - corner } },
        { key = "R",  coords = { 1 - corner, 1, corner, 1 - corner } },
        { key = "BL", coords = { 0, corner, 1 - corner, 1 } },
        { key = "B",  coords = { corner, 1 - corner, 1 - corner, 1 } },
        { key = "BR", coords = { 1 - corner, 1, 1 - corner, 1 } },
    }
    for _, definition in ipairs(definitions) do
        local texture = frame:CreateTexture(nil, level or "BACKGROUND", nil, sublevel)
        texture:SetTexture(texturePath or UI.ROUNDED_TEXTURE)
        texture:SetTexCoord(definition.coords[1], definition.coords[2],
            definition.coords[3], definition.coords[4])
        texture:SetBlendMode("BLEND")
        layer.pieces[definition.key] = texture
    end
    return layer
end

function UI.LayoutRoundedLayer(layer)
    if not layer or not layer.frame then return end
    local frame = layer.frame
    local pixels = layer.pieces
    local width = frame:GetWidth() or 0
    local height = frame:GetHeight() or 0
    local inset = layer.inset or 0
    local innerWidth = math.max(0, width - inset * 2)
    local innerHeight = math.max(0, height - inset * 2)
    local radius = math.max(0, math.min(layer.radius or 0, innerWidth / 2, innerHeight / 2))

    if innerWidth <= 0 or innerHeight <= 0 then
        for _, texture in pairs(pixels) do texture:Hide() end
        return
    end
    for _, texture in pairs(pixels) do texture:Show() end

    pixels.TL:ClearAllPoints()
    pixels.TL:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    pixels.TL:SetSize(radius, radius)

    pixels.TR:ClearAllPoints()
    pixels.TR:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -inset)
    pixels.TR:SetSize(radius, radius)

    pixels.BL:ClearAllPoints()
    pixels.BL:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset)
    pixels.BL:SetSize(radius, radius)

    pixels.BR:ClearAllPoints()
    pixels.BR:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    pixels.BR:SetSize(radius, radius)

    pixels.T:ClearAllPoints()
    pixels.T:SetPoint("TOPLEFT", frame, "TOPLEFT", inset + radius, -inset)
    pixels.T:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(inset + radius), -inset)
    pixels.T:SetHeight(radius)

    pixels.B:ClearAllPoints()
    pixels.B:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset + radius, inset)
    pixels.B:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(inset + radius), inset)
    pixels.B:SetHeight(radius)

    pixels.L:ClearAllPoints()
    pixels.L:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -(inset + radius))
    pixels.L:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset + radius)
    pixels.L:SetWidth(radius)

    pixels.R:ClearAllPoints()
    pixels.R:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -(inset + radius))
    pixels.R:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset + radius)
    pixels.R:SetWidth(radius)

    pixels.C:ClearAllPoints()
    pixels.C:SetPoint("TOPLEFT", frame, "TOPLEFT", inset + radius, -(inset + radius))
    pixels.C:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(inset + radius), inset + radius)
end

function UI.SetRoundedLayerColor(layer, color)
    if not layer or not color then return end
    local red, green, blue = color[1] or 1, color[2] or 1, color[3] or 1
    local alpha = color[4] or 1
    for _, texture in pairs(layer.pieces) do
        texture:SetVertexColor(red, green, blue, alpha)
    end
end

function UI.LayoutRounded(frame)
    if not frame then return end
    UI.LayoutRoundedLayer(frame._roundedBorder)
    UI.LayoutRoundedLayer(frame._roundedFill)
end

function UI.SetRoundedColors(frame, bg, border)
    frame._currentBg = UI.CopyColor(bg)
    frame._currentBorder = UI.CopyColor(border)
    UI.SetRoundedLayerColor(frame._roundedBorder, frame._currentBorder)
    UI.SetRoundedLayerColor(frame._roundedFill, frame._currentBg)
end

function UI.LerpColor(from, to, progress)
    return {
        (from[1] or 1) + ((to[1] or 1) - (from[1] or 1)) * progress,
        (from[2] or 1) + ((to[2] or 1) - (from[2] or 1)) * progress,
        (from[3] or 1) + ((to[3] or 1) - (from[3] or 1)) * progress,
        (from[4] or 1) + ((to[4] or 1) - (from[4] or 1)) * progress,
    }
end

UI.motion = {
    hover = 0.16,
    focus = 0.18,
    quick = 0.14,
    page = 0.26,
    panel = 0.28,
    press = { response = 0.16, damping = 1.0 },
    release = { response = 0.26, damping = 1.0 },
    present = { response = 0.32, damping = 1.0 },
    dismiss = { response = 0.24, damping = 1.0 },
    islandOpen = { response = 0.34, damping = 0.90 },
    islandClose = { response = 0.26, damping = 1.0 },
}

function UI.EaseOut(progress)
    progress = math.max(0, math.min(1, tonumber(progress) or 0))
    return 1 - (1 - progress) ^ 5
end

function UI.SpringStep(current, target, velocity, elapsed, response, damping)
    current = tonumber(current) or 0
    target = tonumber(target) or 0
    velocity = tonumber(velocity) or 0
    local dt = math.max(0, math.min(0.1, tonumber(elapsed) or (1 / 60)))
    response = math.max(0.05, tonumber(response) or UI.motion.present.response)
    damping = math.max(0.1, tonumber(damping) or UI.motion.present.damping)
    if dt <= 0 then return current, velocity end

    local omega = (2 * math.pi) / response
    local stiffness = omega * omega
    local dampingCoefficient = 2 * damping * omega
    local steps = math.max(1, math.ceil(dt / 0.008))
    local step = dt / steps
    for _ = 1, steps do
        local acceleration = stiffness * (target - current) - dampingCoefficient * velocity
        velocity = velocity + acceleration * step
        current = current + velocity * step
    end
    if math.abs(current - target) < 0.001 and math.abs(velocity) < 0.01 then
        return target, 0
    end
    return current, velocity
end

do
UI.textAnimations = {}
UI.motions = {}
local completedMotions = {}

local function showAnimationDriver()
    if not UI.animationDriver:IsShown() then
        UI.animationDriver:Show()
    end
end

local function ensureMotion(frame)
    local motion = UI.motions[frame]
    if not motion then
        motion = {}
        UI.motions[frame] = motion
    end
    return motion
end

local function finishMotionIfIdle(frame, motion)
    if motion.alpha or motion.scale then return end
    UI.motions[frame] = nil
    local callback = motion.onComplete
    if callback then pcall(callback) end
end

function UI.AnimateVisual(frame, bg, border, duration)
    if not frame or not frame._roundedBorder then return end
    bg = bg or UI.colors.panel
    border = border or UI.colors.border
    frame._themeBgKey = UI.themeColorByTable[bg]
    frame._themeBorderKey = UI.themeColorByTable[border]
    duration = tonumber(duration) or UI.motion.hover

    if duration <= 0 or not frame:IsShown() then
        UI.animations[frame] = nil
        UI.SetRoundedLayerColor(frame._roundedFill, bg)
        UI.SetRoundedLayerColor(frame._roundedBorder, border)
        frame._currentBg = bg
        frame._currentBorder = border
        frame._targetBg = bg
        frame._targetBorder = border
        return
    end
    if frame._targetBg and frame._targetBorder
        and UI.ColorsEqual(frame._targetBg, bg) and UI.ColorsEqual(frame._targetBorder, border) then
        return
    end

    UI.animations[frame] = {
        elapsed = 0,
        duration = duration,
        fromBg = UI.CopyColor(frame._currentBg or bg),
        fromBorder = UI.CopyColor(frame._currentBorder or border),
        toBg = UI.CopyColor(bg),
        toBorder = UI.CopyColor(border),
    }
    frame._targetBg = UI.CopyColor(bg)
    frame._targetBorder = UI.CopyColor(border)
    showAnimationDriver()
end

function UI.AnimateTextColor(region, color, duration)
    if not region or not region.SetTextColor then return end
    color = color or UI.colors.text
    duration = tonumber(duration) or UI.motion.hover
    local toR = color[1] or 1
    local toG = color[2] or 1
    local toB = color[3] or 1
    local toA = color[4] or 1
    if duration <= 0 then
        UI.textAnimations[region] = nil
        region:SetTextColor(toR, toG, toB, toA)
        return
    end
    if not region.GetTextColor then
        UI.textAnimations[region] = nil
        region:SetTextColor(toR, toG, toB, toA)
        return
    end
    local fromR, fromG, fromB, fromA = region:GetTextColor()
    fromR = tonumber(fromR)
    if not fromR then
        UI.textAnimations[region] = nil
        region:SetTextColor(toR, toG, toB, toA)
        return
    end
    fromG = tonumber(fromG) or fromR
    fromB = tonumber(fromB) or fromR
    fromA = tonumber(fromA) or 1
    if math.abs(fromR - toR) < 0.001 and math.abs(fromG - toG) < 0.001
        and math.abs(fromB - toB) < 0.001 and math.abs(fromA - toA) < 0.001 then
        if not UI.textAnimations[region] then return end
    end
    UI.textAnimations[region] = {
        elapsed = 0,
        duration = duration,
        fromR = fromR,
        fromG = fromG,
        fromB = fromB,
        fromA = fromA,
        toR = toR,
        toG = toG,
        toB = toB,
        toA = toA,
    }
    showAnimationDriver()
end

function UI.AnimateAlpha(region, target, options)
    if not region or not region.SetAlpha then return end
    target = math.max(0, math.min(1, tonumber(target) or 1))
    if type(options) == "number" then options = { duration = options } end
    options = options or {}
    local duration = tonumber(options.duration) or UI.motion.hover
    if not UI.motions[region] and (options.instant or duration <= 0) then
        region:SetAlpha(target)
        if options.onComplete then pcall(options.onComplete) end
        return
    end
    local motion = ensureMotion(region)
    local current = motion.alpha and motion.alpha.value
        or (region.GetAlpha and tonumber(region:GetAlpha())) or 1
    motion.onComplete = options.onComplete

    if motion.alpha and math.abs(motion.alpha.to - target) < 0.0001 then
        return
    end
    local delta = math.abs(target - current)
    if options.instant or duration <= 0 or delta < 0.001 then
        motion.alpha = nil
        region:SetAlpha(target)
        finishMotionIfIdle(region, motion)
        return
    end
    motion.alpha = {
        value = current,
        from = current,
        to = target,
        elapsed = 0,
        duration = math.max(0.06, duration * math.min(1, delta)),
    }
    showAnimationDriver()
end

function UI.AnimateScale(frame, target, options)
    if not frame or not frame.SetScale then return end
    target = tonumber(target) or 1
    if type(options) == "number" then options = { response = options } end
    options = options or {}
    local motion = ensureMotion(frame)
    local current = motion.scale and motion.scale.value
        or (frame.GetScale and tonumber(frame:GetScale())) or 1
    local velocity = motion.scale and motion.scale.velocity or 0
    if options.onComplete ~= nil then motion.onComplete = options.onComplete end
    if math.abs(target - current) < 0.0001 and math.abs(velocity) < 0.001 then
        motion.scale = nil
        frame:SetScale(target)
        finishMotionIfIdle(frame, motion)
        return
    end
    local preset = options.preset or UI.motion.release
    local response = tonumber(options.response) or preset.response
    local damping = tonumber(options.damping) or preset.damping
    local tweenDuration = tonumber(options.duration)
    if options.instant or response <= 0 then
        motion.scale = nil
        frame:SetScale(target)
        finishMotionIfIdle(frame, motion)
        return
    end
    if tweenDuration and tweenDuration > 0 then
        motion.scale = {
            value = current,
            from = current,
            target = target,
            elapsed = 0,
            duration = tweenDuration,
            easing = options.easing or UI.EaseOut,
        }
        showAnimationDriver()
        return
    end
    motion.scale = {
        value = current,
        velocity = velocity,
        target = target,
        response = response,
        damping = damping,
    }
    showAnimationDriver()
end

function UI.CancelMotion(frame)
    if not frame then return end
    UI.motions[frame] = nil
    if not next(UI.motions) and not next(UI.animations) and not next(UI.textAnimations) then
        UI.animationDriver:Hide()
    end
end

function UI.PlayMotion(frame, alphaFrom, alphaTo, scaleFrom, scaleTo, duration, options)
    if not frame then return end
    options = options or {}
    duration = tonumber(duration) or UI.motion.panel
    local motion = UI.motions[frame]
    local wasAnimating = motion and (motion.alpha or motion.scale)
    if not wasAnimating then
        local initialAlpha = alphaFrom == nil and 0 or alphaFrom
        frame:SetAlpha(initialAlpha)
        frame:SetScale(tonumber(scaleFrom) or 1)
    end
    local liveAlpha = frame.GetAlpha and tonumber(frame:GetAlpha()) or tonumber(alphaFrom) or 0
    local liveScale = frame.GetScale and tonumber(frame:GetScale()) or tonumber(scaleFrom) or 1
    local targetAlpha = alphaTo == nil and liveAlpha or (tonumber(alphaTo) or 1)
    local targetScale = scaleTo == nil and liveScale or (tonumber(scaleTo) or 1)
    local preset = options.preset or UI.motion.present
    local response = tonumber(options.response) or math.max(preset.response, duration * 1.18)
    local damping = tonumber(options.damping) or preset.damping

    UI.AnimateScale(frame, targetScale, {
        response = response,
        damping = damping,
    })
    UI.AnimateAlpha(frame, targetAlpha, {
        duration = tonumber(options.alphaDuration) or math.max(0.14, duration * 0.82),
        onComplete = options.onComplete,
    })
end

function UI.Present(frame, options)
    if not frame then return end
    options = options or {}
    local baseScale = tonumber(options.baseScale) or 1
    local fromScale = baseScale * (tonumber(options.scaleFrom) or 0.96)
    local alphaFrom = tonumber(options.alphaFrom) or 0.12
    local existing = UI.motions[frame]
    if not existing or (not existing.alpha and not existing.scale) then
        frame:SetAlpha(alphaFrom)
        frame:SetScale(fromScale)
    end
    local duration = tonumber(options.duration) or UI.motion.panel
    UI.PlayMotion(frame, alphaFrom, 1, fromScale, baseScale, duration, {
        response = options.response or UI.motion.present.response,
        damping = options.damping or UI.motion.present.damping,
        alphaDuration = options.alphaDuration or math.min(0.24, math.max(0.14, duration * 0.82)),
        onComplete = options.onComplete,
    })
end

function UI.Dismiss(frame, options)
    if not frame then return end
    options = options or {}
    local baseScale = tonumber(options.baseScale) or 1
    local toScale = baseScale * (tonumber(options.scaleTo) or 0.96)
    local duration = tonumber(options.duration) or 0.18
    UI.AnimateScale(frame, toScale, {
        duration = duration,
        easing = UI.EaseOut,
    })
    UI.AnimateAlpha(frame, 0, {
        duration = tonumber(options.alphaDuration) or duration,
        onComplete = function()
            frame:Hide()
            if options.onComplete then options.onComplete() end
        end,
    })
end

function UI.DriveAnimations(_, elapsed)
    elapsed = math.max(0, math.min(0.1, tonumber(elapsed) or (1 / 60)))
    local active = false

    for frame, animation in pairs(UI.animations) do
        animation.elapsed = animation.elapsed + elapsed
        local progress = math.min(1, animation.elapsed / animation.duration)
        local eased = UI.EaseOut(progress)
        if progress >= 1 then
            UI.animations[frame] = nil
            UI.SetRoundedColors(frame, animation.toBg, animation.toBorder)
        else
            UI.SetRoundedColors(frame,
                UI.LerpColor(animation.fromBg, animation.toBg, eased),
                UI.LerpColor(animation.fromBorder, animation.toBorder, eased))
            active = true
        end
    end

    for region, animation in pairs(UI.textAnimations) do
        animation.elapsed = animation.elapsed + elapsed
        local progress = math.min(1, animation.elapsed / animation.duration)
        local eased = UI.EaseOut(progress)
        region:SetTextColor(
            animation.fromR + (animation.toR - animation.fromR) * eased,
            animation.fromG + (animation.toG - animation.fromG) * eased,
            animation.fromB + (animation.toB - animation.fromB) * eased,
            animation.fromA + (animation.toA - animation.fromA) * eased)
        if progress >= 1 then
            UI.textAnimations[region] = nil
        else
            active = true
        end
    end

    for region, motion in pairs(UI.motions) do
        local moving = false
        if motion.alpha then
            local alpha = motion.alpha
            alpha.elapsed = alpha.elapsed + elapsed
            local progress = math.min(1, alpha.elapsed / alpha.duration)
            local eased = UI.EaseOut(progress)
            alpha.value = alpha.from + (alpha.to - alpha.from) * eased
            region:SetAlpha(alpha.value)
            if progress >= 1 then
                region:SetAlpha(alpha.to)
                motion.alpha = nil
            else
                moving = true
            end
        end
        if motion.scale then
            local scale = motion.scale
            if scale.duration then
                scale.elapsed = scale.elapsed + elapsed
                local progress = math.min(1, scale.elapsed / scale.duration)
                local eased = (scale.easing or UI.EaseOut)(progress)
                scale.value = scale.from + (scale.target - scale.from) * eased
                region:SetScale(scale.value)
                if progress >= 1 then
                    region:SetScale(scale.target)
                    motion.scale = nil
                else
                    moving = true
                end
            else
                local value, velocity = UI.SpringStep(scale.value, scale.target,
                    scale.velocity, elapsed, scale.response, scale.damping)
                scale.value = value
                scale.velocity = velocity
                region:SetScale(value)
                if value == scale.target and velocity == 0 then
                    motion.scale = nil
                else
                    moving = true
                end
            end
        end
        if moving then
            active = true
        elseif motion.alpha == nil and motion.scale == nil then
            completedMotions[#completedMotions + 1] = region
        end
    end
    for index = 1, #completedMotions do
        local region = completedMotions[index]
        completedMotions[index] = nil
        local motion = UI.motions[region]
        if motion and not motion.alpha and not motion.scale then
            UI.motions[region] = nil
            if motion.onComplete then pcall(motion.onComplete) end
        end
    end

    if not active and not next(UI.animations) and not next(UI.textAnimations)
        and not next(UI.motions) then
        UI.animationDriver:Hide()
    end
end

UI.animationDriver:SetScript("OnUpdate", UI.DriveAnimations)
end

function UI.ApplyCard(frame, bg, border, radius)
    if not frame or not frame.CreateTexture then return false end
    bg = bg or UI.colors.panel
    border = border or UI.colors.border
    radius = radius or 8
    frame._themeBgKey = UI.themeColorByTable[bg]
    frame._themeBorderKey = UI.themeColorByTable[border]
    UI.themeFrames[frame] = true

    local ok, err = pcall(function()
        if not frame._roundedBorder then
            frame._roundedFill = UI.CreateRoundedLayer(frame, radius, "BACKGROUND", -8, 0,
                UI.ROUNDED_TEXTURE)
            frame._roundedBorder = UI.CreateRoundedLayer(frame, radius, "BACKGROUND", -7, 0,
                UI.ROUNDED_BORDER_TEXTURE)
            if frame.HookScript and not frame._roundedSizeHooked then
                frame._roundedSizeHooked = true
                frame:HookScript("OnSizeChanged", function(self) UI.LayoutRounded(self) end)
            end
        end

        frame._roundedRadius = radius
        frame._roundedBorder.radius = radius
        frame._roundedBorder.inset = 0
        frame._roundedFill.radius = radius
        frame._roundedFill.inset = 0
        UI.LayoutRounded(frame)

        frame._targetBg = UI.CopyColor(bg)
        frame._targetBorder = UI.CopyColor(border)
        UI.SetRoundedColors(frame, bg, border)
    end)
    if not ok then
        frame._roundedBuildError = tostring(err)
        return false
    end
    return true
end

function UI.CreateCard(parent, bg, border, radius)
    local card = CreateFrame("Frame", nil, parent)
    UI.ApplyCard(card, bg, border, radius or 8)
    return card
end

function UI.Label(parent, text, font, color, width)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    label:SetText(text or "")
    color = color or UI.colors.text
    local colorKey = UI.themeColorByTable[color]
    if colorKey then UI.themeLabels[label] = colorKey end
    label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    if width then label:SetWidth(width) end
    label:SetJustifyH("LEFT")
    return label
end

function UI.Divider(parent)
    local line = parent:CreateTexture(nil, "ARTWORK")
    SetSolidColor(line, UI.colors.border[1], UI.colors.border[2], UI.colors.border[3], 0.72)
    line:SetHeight(1)
    return line
end

function UI.Button(parent, text, width, height, kind)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 96, height or 32)
    button.kind = kind or "secondary"
    button.isSelected = false
    button.isHovered = false
    button.isPressed = false
    UI.ApplyCard(button, UI.colors.panelAlt, UI.colors.border, 4)

    local label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("CENTER", 0, 0)
    label:SetText(text or "")
    button.Text = label

    function button:SetText(value)
        self.Text:SetText(value or "")
    end
    function button:GetText()
        return self.Text:GetText()
    end
    function button:SetSelected(value)
        self.isSelected = value and true or false
        self:RefreshVisual()
    end
    function button:RefreshVisual(duration)
        local enabled = self:IsEnabled()
        local primary = self.kind == "primary"
        local danger = self.kind == "danger"
        local ghost = self.kind == "ghost"
        local bg, border, textColor

        if primary then
            bg = self.isPressed and UI.colors.accentActive
                or (self.isHovered and UI.colors.accentHover or UI.colors.accent)
            border = bg
            textColor = { 1, 1, 1, 1 }
        elseif danger then
            bg = self.isPressed and UI.colors.danger
                or (self.isHovered and UI.colors.dangerHover or UI.colors.danger)
            border = bg
            textColor = { 1, 1, 1, 1 }
        elseif ghost then
            bg = self.isHovered and UI.colors.panelAlt or UI.colors.ghost
            border = self.isHovered and UI.colors.accent or UI.colors.ghostBorder
            textColor = self.isHovered and UI.colors.accent or UI.colors.text
        elseif self.isSelected then
            bg = self.isHovered and UI.colors.panelHover or UI.colors.accentSoft
            border = UI.colors.accent
            textColor = UI.colors.accent
        else
            bg = self.isHovered and UI.colors.panelHover or UI.colors.panelAlt
            border = self.isHovered and UI.colors.accent or UI.colors.border
            textColor = self.isHovered and UI.colors.accent or UI.colors.text
        end

        duration = duration or UI.motion.hover
        UI.AnimateVisual(self, bg, border, duration)
        UI.AnimateTextColor(self.Text,
            { textColor[1], textColor[2], textColor[3], enabled and 1 or 0.42 }, duration)
        UI.AnimateAlpha(self, enabled and 1 or 0.46, { duration = duration })
    end

    button:SetScript("OnEnter", function(self)
        self.isHovered = true
        self:RefreshVisual()
    end)
    button:SetScript("OnLeave", function(self)
        self.isHovered = false
        self.isPressed = false
        UI.AnimateScale(self, 1, UI.motion.release)
        self:RefreshVisual()
    end)
    button:SetScript("OnMouseDown", function(self)
        if not self:IsEnabled() then return end
        self.isPressed = true
        UI.AnimateScale(self, 0.97, UI.motion.press)
        self:RefreshVisual(0.12)
    end)
    button:SetScript("OnMouseUp", function(self)
        self.isPressed = false
        UI.AnimateScale(self, 1, UI.motion.release)
        self:RefreshVisual(0.18)
    end)
    button:SetScript("OnEnable", function(self) self:RefreshVisual() end)
    button:SetScript("OnDisable", function(self) self:RefreshVisual() end)
    button:RefreshVisual(0)
    return button
end

function UI.Checkbox(parent, text, width, onClick)
    local check = CreateFrame("CheckButton", nil, parent)
    UI.themeFrames[check] = true
    check:SetSize(width or 230, 28)
    check.isHovered = false

    local box = CreateFrame("Frame", nil, check)
    box:SetSize(18, 18)
    box:SetPoint("LEFT", 0, 0)
    UI.ApplyCard(box, UI.colors.panelAlt, UI.colors.border, 4)
    check.Box = box

    local mark = box:CreateTexture(nil, "OVERLAY")
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetSize(14, 14)
    mark:SetPoint("CENTER", 0, 0)
    mark:SetVertexColor(1, 1, 1, 1)
    check.Mark = mark

    local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 9, 0)
    label:SetText(text or "")
    label:SetTextColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3], 1)
    check.Text = label

    function check:RefreshVisual(duration)
        local checked = self:GetChecked() and true or false
        local enabled = self:IsEnabled()
        local bg = checked and UI.colors.accent
            or (self.isHovered and UI.colors.panelHover or UI.colors.panelAlt)
        local border = (self.isHovered or checked) and UI.colors.accent or UI.colors.border
        duration = duration or UI.motion.hover
        UI.AnimateVisual(self.Box, bg, border, duration)
        if duration <= 0 then
            if self.Mark.SetShown then
                self.Mark:SetShown(checked)
            elseif checked then
                self.Mark:Show()
            else
                self.Mark:Hide()
            end
            self.Mark:SetAlpha(checked and 1 or 0)
            self.Mark:SetScale(checked and 1 or 0.72)
        elseif checked then
            self.Mark:Show()
            UI.AnimateScale(self.Mark, 1, {
                response = 0.24,
                damping = 0.88,
            })
            UI.AnimateAlpha(self.Mark, 1, { duration = 0.16 })
        else
            UI.AnimateScale(self.Mark, 0.72, {
                response = 0.20,
                damping = 1.0,
            })
            UI.AnimateAlpha(self.Mark, 0, {
                duration = 0.12,
                onComplete = function()
                    if not self:GetChecked() then self.Mark:Hide() end
                end,
            })
        end
        local color = (self.isHovered or checked) and UI.colors.accent or UI.colors.text
        UI.AnimateTextColor(self.Text, { color[1], color[2], color[3], enabled and 1 or 0.45 }, duration)
        UI.AnimateAlpha(self, enabled and 1 or 0.55, { duration = duration })
    end

    local nativeSetChecked = check.SetChecked
    function check:SetChecked(value)
        nativeSetChecked(self, value and true or false)
        self:RefreshVisual()
    end

    check:SetScript("OnEnter", function(self)
        self.isHovered = true
        self:RefreshVisual()
    end)
    check:SetScript("OnLeave", function(self)
        self.isHovered = false
        UI.AnimateScale(self.Box, 1, UI.motion.release)
        self:RefreshVisual()
    end)
    check:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then UI.AnimateScale(self.Box, 0.90, UI.motion.press) end
    end)
    check:SetScript("OnMouseUp", function(self)
        UI.AnimateScale(self.Box, 1, UI.motion.release)
    end)
    check:SetScript("OnClick", function(self)
        self:RefreshVisual()
        if onClick then onClick(self, self:GetChecked() and true or false) end
    end)
    check:SetScript("OnEnable", function(self) self:RefreshVisual() end)
    check:SetScript("OnDisable", function(self) self:RefreshVisual() end)
    check:RefreshVisual(0)
    return check
end

function UI.EditBox(parent, name, width, height, multiline)
    local edit = CreateFrame("EditBox", name, parent)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    edit._focused = false
    edit:SetSize(width or 220, height or 32)
    edit:SetAutoFocus(false)
    edit:SetFontObject("ChatFontNormal")
    edit:SetTextColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3], 1)
    edit:SetTextInsets(12, 12, 8, 8)
    edit:SetMultiLine(multiline and true or false)
    if edit.SetJustifyH then edit:SetJustifyH("LEFT") end
    if multiline then
        if edit.SetJustifyV then edit:SetJustifyV("TOP") end
    else
        edit:SetMaxLetters(80)
    end
    UI.ApplyCard(edit, UI.colors.panelAlt, UI.colors.border, 4)
    function edit:RefreshVisual(duration)
        local bg = self._focused and UI.colors.panelHover or UI.colors.panelAlt
        local border = self._focused and UI.colors.accent or UI.colors.border
        UI.AnimateVisual(self, bg, border, duration or 0)
    end
    if edit.HookScript then
        edit:HookScript("OnEditFocusGained", function(self)
            self._focused = true
            self:RefreshVisual(UI.motion.focus)
        end)
        edit:HookScript("OnEditFocusLost", function(self)
            self._focused = false
            self:RefreshVisual(UI.motion.hover)
        end)
    else
        edit:SetScript("OnEditFocusGained", function(self)
            self._focused = true
            self:RefreshVisual(UI.motion.focus)
        end)
        edit:SetScript("OnEditFocusLost", function(self)
            self._focused = false
            self:RefreshVisual(UI.motion.hover)
        end)
    end
    return edit
end

function UI.CreateScroll(parent, name)
    local scroll = CreateFrame("ScrollFrame", name, parent)
    scroll:EnableMouseWheel(true)
    scroll:EnableMouse(true)

    local track = CreateFrame("Frame", nil, parent)
    track:SetWidth(4)
    track:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 7, 0)
    track:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 7, 0)
    UI.ApplyCard(track, UI.colors.bg, UI.colors.bg, 2)

    local slider = CreateFrame("Slider", nil, parent)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(12)
    slider:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 4, 0)
    slider:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 4, 0)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    slider:SetThumbTexture(UI.ROUNDED_TEXTURE)
    scroll.track = track
    scroll.slider = slider
    function scroll:RaiseControls(level)
        local frameLevel = math.max(1, tonumber(level) or 1)
        track:SetFrameStrata(self:GetFrameStrata())
        slider:SetFrameStrata(self:GetFrameStrata())
        track:SetFrameLevel(frameLevel)
        slider:SetFrameLevel(frameLevel + 1)
    end
    local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
    if thumb then
        thumb:SetSize(7, 28)
        thumb:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.9)
        UI.RegisterThemeRegion(thumb, "accent", "vertex", 0.9)
    end

    local updatingScrollRange = false
    local function UpdateScrollRange()
        if updatingScrollRange then return end
        updatingScrollRange = true
        local content = scroll:GetScrollChild()
        local viewHeight = scroll:GetHeight() or 0
        local contentHeight = content and content:GetHeight() or 0
        local maximum = math.max(0, contentHeight - viewHeight)
        slider:SetMinMaxValues(0, maximum)
        if slider:GetValue() > maximum then slider:SetValue(maximum) end
        if thumb then
            local ratio = contentHeight > 0 and math.min(1, viewHeight / contentHeight) or 1
            local trackHeight = math.max(28, viewHeight - 8)
            thumb:SetHeight(math.max(28, math.floor(trackHeight * ratio + 0.5)))
        end
        track:SetShown(maximum > 0.5)
        slider:SetShown(maximum > 0.5)
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
        updatingScrollRange = false
    end

    slider:SetScript("OnValueChanged", function(self, value)
        scroll:SetVerticalScroll(value or 0)
    end)
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        slider:SetValue(offset or 0)
    end)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        local minimum, maximum = slider:GetMinMaxValues()
        local value = slider:GetValue() - ((delta or 0) * 46)
        slider:SetValue(math.max(minimum or 0, math.min(maximum or 0, value)))
        UpdateScrollRange()
    end)
    scroll:SetScript("OnSizeChanged", UpdateScrollRange)
    scroll:HookScript("OnScrollRangeChanged", function()
        if scroll.UpdateScrollRange then scroll.UpdateScrollRange() end
    end)
    scroll.UpdateScrollRange = UpdateScrollRange
    return scroll, slider
end

do
    local dialog = CreateFrame("Frame", "WhoAddLiteConfirmDialog", UIParent)
    dialog:SetAllPoints(UIParent)
    dialog:SetFrameStrata("FULLSCREEN_DIALOG")
    dialog:EnableMouse(true)
    dialog:EnableMouseWheel(true)
    dialog:Hide()

    local shade = dialog:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    SetSolidColor(shade, 0.015, 0.025, 0.040, 0.62)
    shade:SetAlpha(0)

    local card = UI.CreateCard(dialog, UI.colors.panel, UI.colors.border, 8)
    card:SetSize(440, 190)
    card:SetPoint("CENTER")

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\WhoAddLite\\Media\\WhoAddIcon")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", 18, -16)

    local title = UI.Label(card, "", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("LEFT", icon, "RIGHT", 10, 0)

    local message = UI.Label(card, "", "GameFontHighlightSmall", UI.colors.text, 396)
    message:SetPoint("TOPLEFT", 18, -58)
    message:SetJustifyH("LEFT")
    message:SetWordWrap(true)

    local cancel = UI.Button(card, "取消", 96, 32, "secondary")
    cancel:SetPoint("BOTTOMRIGHT", -18, 16)

    local accept = UI.Button(card, "确定", 96, 32, "primary")
    accept:SetPoint("RIGHT", cancel, "LEFT", -8, 0)

    local function HideConfirm(runCallback)
        if not dialog:IsShown() or dialog._isClosing then return end
        local acceptCallback = UI.confirmAccept
        local cancelCallback = UI.confirmCancel
        UI.confirmAccept = nil
        UI.confirmCancel = nil
        dialog._isClosing = true
        dialog:EnableKeyboard(false)
        UI.AnimateAlpha(shade, 0, { duration = 0.16 })
        UI.Dismiss(card, {
            duration = 0.20,
            scaleTo = 0.96,
            onComplete = function()
                dialog:Hide()
                dialog._isClosing = false
                if runCallback then
                    if acceptCallback then acceptCallback() end
                elseif cancelCallback then
                    cancelCallback()
                end
            end,
        })
    end

    cancel:SetScript("OnClick", function() HideConfirm(false) end)
    accept:SetScript("OnClick", function() HideConfirm(true) end)
    dialog:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then HideConfirm(false) end
    end)

    UI.confirmDialog = dialog
    UI.confirmCard = card
    UI.ShowConfirm = function(titleText, messageText, acceptText, callback, danger, cancelCallback, cancelText)
        title:SetText(titleText or "请确认")
        message:SetText(messageText or "")
        accept:SetText(acceptText or "确定")
        cancel:SetText(cancelText or "取消")
        accept.kind = danger and "danger" or "primary"
        accept:RefreshVisual(0)
        UI.confirmAccept = callback
        UI.confirmCancel = cancelCallback
        dialog._isClosing = false
        dialog:Show()
        card:Show()
        dialog:Raise()
        dialog:EnableKeyboard(true)
        UI.AnimateAlpha(shade, 1, { duration = 0.20 })
        UI.Present(card, {
            duration = 0.28,
            response = 0.32,
            scaleFrom = 0.94,
            alphaFrom = 0,
        })
    end
end

-- ============================================================
-- 通报、弹窗和声音
-- ============================================================

local function PlayAlertSound(force)
    if not force and not settings.soundEnabled then return end
    local soundKit = tonumber(settings.soundKit) or DEFAULT_SOUND_KIT
    if type(PlaySound) == "function" then
        local ok = pcall(PlaySound, soundKit, "Master")
        if ok then return end
    end
    if type(PlaySoundFile) == "function" then
        pcall(PlaySoundFile, "Sound\\Interface\\RaidWarning.wav", "Master")
    end
end

local popup = CreateFrame("Frame", "WhoAddLitePullPopup", UIParent)
popup.hideToken = 0
popup:SetSize(500, 126)
popup:SetPoint("TOP", UIParent, "TOP", 0, -150)
popup:SetFrameStrata("FULLSCREEN_DIALOG")
popup:SetToplevel(true)
popup:EnableMouse(true)
popup:SetMovable(true)
popup:RegisterForDrag("LeftButton")
UI.ApplyCard(popup, UI.colors.panel, UI.colors.border, 8)
popup:Hide()

local function SavePopupPosition()
    if type(WhoAddDB) ~= "table" then return end
    local point, _, relativePoint, x, y = popup:GetPoint(1)
    WhoAddDB.popupPosition = {
        point = point or "TOP",
        relativePoint = relativePoint or point or "TOP",
        x = tonumber(x) or 0,
        y = tonumber(y) or -150,
    }
    PersistToDisk()
end

WhoAdd.SyncPopupPosition = function()
    popup:StopMovingOrSizing()
    popup:ClearAllPoints()
    local saved = type(WhoAddDB) == "table" and type(WhoAddDB.popupPosition) == "table"
        and WhoAddDB.popupPosition or nil
    if saved and tonumber(saved.x) and tonumber(saved.y) then
        local point = saved.point or "TOP"
        local relativePoint = saved.relativePoint or point
        popup:SetPoint(point, UIParent, relativePoint, tonumber(saved.x) or 0, tonumber(saved.y) or -150)
    else
        popup:SetPoint("TOP", UIParent, "TOP", 0, -150)
    end
end

popup:SetScript("OnDragStart", function(self)
    self._dragging = true
    self.hideToken = self.hideToken + 1
    self:StartMoving()
end)
popup:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    self._dragging = false
    self._suppressClick = true
    SavePopupPosition()
    if C_Timer and C_Timer.After then
        C_Timer.After(0.18, function() self._suppressClick = false end)
    else
        self._suppressClick = false
    end
end)

local popupIcon = popup:CreateTexture(nil, "ARTWORK")
popupIcon:SetTexture("Interface\\AddOns\\WhoAddLite\\Media\\WhoAddIcon")
popupIcon:SetSize(26, 26)
popupIcon:SetPoint("TOPLEFT", 18, -14)

local popupTitle = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
popupTitle:SetPoint("LEFT", popupIcon, "RIGHT", 10, 0)
popupTitle:SetText(UI.hex.accent .. "WHOADD|r  " .. UI.hex.dim .. "开怪提醒|r")

local popupMain = popup:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
popupMain:SetPoint("TOPLEFT", 54, -44)
popupMain:SetWidth(424)
popupMain:SetJustifyH("LEFT")
popupMain:SetWordWrap(true)

local popupSub = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
popupSub:SetPoint("TOPLEFT", 54, -72)
popupSub:SetWidth(424)
popupSub:SetJustifyH("LEFT")
popupSub:SetWordWrap(true)

local popupNpc = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
popupNpc:SetPoint("TOPLEFT", 54, -100)
popupNpc:SetWidth(424)
popupNpc:SetJustifyH("LEFT")
popupNpc:SetWordWrap(true)
popupNpc:Hide()

local popupFooter = popup:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
popupFooter:SetPoint("BOTTOMLEFT", 18, 11)
popupFooter:SetText(UI.hex.dim .. "拖动可移动 · 点击查看对应开怪快照|r")

popup:SetScript("OnMouseUp", function()
    if popup._dragging or popup._suppressClick then return end
    popup.hideToken = popup.hideToken + 1
    UI.Dismiss(popup, {
        baseScale = tonumber(settings.popupScale) or 1,
        duration = 0.16,
        scaleTo = 0.97,
    })
    if lastPopupRecord and SelectRecord then
        SelectRecord(lastPopupRecord)
        if SelectTab then SelectTab(1) end
        if WhoAdd.EnsureMainFrameOnScreen then
            WhoAdd.EnsureMainFrameOnScreen()
        elseif listFrame then
            listFrame:Show()
        end
    end
end)

local function ShowPullPopup(record, force)
    if (not force and not settings.popupEnabled) or not record then return false end
    lastPopupRecord = record

    local popupType = record.bossRelated and TYPE_LABELS.boss
        or TYPE_LABELS[record.role or "trash"] or "开怪"
    local distance = record.distance and string.format(" · %.1f码", record.distance) or ""
    popupMain:SetText(string.format("%s%s|r  %s  %s%s|r%s",
        UI.hex.accent, record.puller or "未知", record.action or "触发了",
        UI.hex.text, record.mobDisplayName or record.mobName or "未知", distance))

    local target = record.bossName and ("首领: " .. record.bossName) or ("类型: " .. popupType)
    local countdownSuffix = ""
    if record.countdownActive and record.countdownText then
        countdownSuffix = " · " .. record.countdownText
    end
    popupSub:SetText(string.format("%s%s · 开怪类型：%s · %s%s|r", UI.hex.dim,
        target, record.pullTypeLabel or PULL_TYPE_LABELS.walk,
        record.sourceLabel or record.source or "未知来源", countdownSuffix))

    if record.npcClickerText and record.npcClickerText ~= "" then
        popupNpc:SetText(UI.hex.accent .. "对话开怪者|r\n" ..
            UI.hex.dim .. string.gsub(record.npcClickerText, "、", "\n") .. "|r")
        popupNpc:Show()
        popup:SetHeight(math.min(390, math.max(132, 116 + popupNpc:GetStringHeight())))
    else
        popupNpc:Hide()
        popup:SetHeight(126)
    end

    local baseScale = tonumber(settings.popupScale) or 1
    popup.hideToken = popup.hideToken + 1
    local token = popup.hideToken
    popup:Show()
    popup:Raise()
    UI.Present(popup, {
        baseScale = baseScale,
        duration = 0.30,
        response = 0.34,
        scaleFrom = 0.92,
        alphaFrom = 0,
    })
    C_Timer.After(5, function()
        if token ~= popup.hideToken or not popup:IsShown() then return end
        popup.hideToken = popup.hideToken + 1
        UI.Dismiss(popup, {
            baseScale = tonumber(settings.popupScale) or baseScale,
            duration = 0.28,
            scaleTo = 0.97,
        })
    end)
    return true
end

local function SendMessage(message)
    message = TrimMessage(message)
    if IsInRaid() then
        SendChatMessage(message, "RAID")
    elseif IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
        SendChatMessage(message, "INSTANCE_CHAT")
    elseif IsInGroup() then
        SendChatMessage(message, "PARTY")
    else
        print("|cff66ccff[WhoAdd Lite]|r " .. message)
    end
end

local function RenderTemplate(record, templateOverride)
    local template = templateOverride or settings.template
    if type(template) ~= "string" or template == "" then
        template = DEFAULT_TEMPLATE
    end

    local distance = ""
    if settings.includeDistance and record.distance then
        distance = string.format("（距怪 %.1f 码）", record.distance)
    end

    local values = {
        puller = record.puller or "未知",
        mob = record.mobDisplayName or record.mobName or "未知",
        boss = record.bossName or record.mobDisplayName or record.mobName or "未知",
        raid = record.raid or "",
        type = record.action or "触发了",
        kind = record.pullTypeLabel or "",
        pulltype = record.pullTypeLabel or "",
        time = record.timeText or "",
        distance = distance,
        source = record.sourceLabel or record.source or "",
        npcid = record.npcID and tostring(record.npcID) or "",
        count = record.snapshot and tostring(#record.snapshot.players) or "0",
        countdown = record.countdownText or "",
        npc = record.npcClickerChat and ("对话人：" .. record.npcClickerChat) or "",
        -- 兼容 4.6.9 及更早模板；构建器和新存档统一使用 {npc}。
        dialogue = record.npcClickerChat and ("对话人：" .. record.npcClickerChat) or "",
    }

    local message = template:gsub("{(%w+)}", function(key)
        return values[key] or ""
    end)
    message = message:gsub("[ \t]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    local pullTypeLabel = record.pullTypeLabel
    if pullTypeLabel and pullTypeLabel ~= "" and not message:find(pullTypeLabel, 1, true) then
        message = message .. "（" .. pullTypeLabel .. "）"
    end
    return TrimMessage(message)
end

local function QueueAnnouncement(message)
    if not settings.textEnabled then return end
    local items = pendingAnnouncements.items
    items[#items + 1] = message
    if #items > 20 then table.remove(items, 1) end
    if not AnyoneInCombat() then
        pendingAnnouncements.readyAt = math.max(
            pendingAnnouncements.readyAt,
            GetTime() + (tonumber(settings.delaySeconds) or 3))
    end
end

local function FlushPendingAnnouncements()
    if not settings.textEnabled then
        pendingAnnouncements.items = {}
        pendingAnnouncements.readyAt = 0
        pendingAnnouncements.waitingCombat = false
        return
    end
    local items = pendingAnnouncements.items
    if #items == 0 then return end
    local now = GetTime()
    if now < pendingAnnouncements.readyAt then return end
    if now < pendingAnnouncements.nextSendAt then return end
    if AnyoneInCombat() then return end

    local message = table.remove(items, 1)
    if message then
        SendMessage(message)
        pendingAnnouncements.nextSendAt = now + 0.35
    end
    if #items == 0 then
        pendingAnnouncements.readyAt = 0
        pendingAnnouncements.waitingCombat = false
    end
end

local function NotifyAllowed(record)
    if record.userTest then return true end
    local puller = string.lower(tostring(record.puller or ""))
    if puller ~= "" and settings.ignoredPlayers and settings.ignoredPlayers[puller] then
        return false
    end
    if settings.reportMode == "all" then return true end
    if settings.reportMode == "boss" then return record.bossRelated == true end
    return false
end

local function CanAddBePullEvidence(npcId, boss)
    npcId = tonumber(npcId)
    if not npcId or IGNORED_ADD_NPCS[npcId] then return false end
    local bodyOnly = WA.Catalog.bossBodyOnly
    if bodyOnly and boss and bodyOnly[boss.name] then return false end
    local knownBoss = boss or BOSS_BY_ID[npcId]
    local isBossAdd = boss ~= nil or (knownBoss and knownBoss.roleById[npcId] == "add")
    if not PULL_EVIDENCE_ADD_NPCS[npcId] and not isBossAdd then return false end
    if bossReported or initialAddReports >= 1 then return false end
    return true
end

local function ClassifyPullType(info)
    if info and PULL_TYPE_LABELS[info.pullType] then return info.pullType end
    info = info or {}
    local source = tostring(info.source or ""):upper()
    local evidence = tostring(info.evidence or ""):upper()
    local action = tostring(info.action or "")
    local function contains(text, needle) return text:find(needle, 1, true) ~= nil end
    if contains(action, "走近") or contains(action, "靠近") or contains(action, "走进")
        or contains(action, "walk") then
        return "walk"
    end
    if contains(action, "环境") or contains(action, "坠落") or contains(action, "溺水")
        or contains(action, "熔岩") or evidence:find("ENVIRONMENT", 1, true)
        or evidence:find("FALLING", 1, true) or evidence:find("DROWN", 1, true) then
        return "environment"
    end
    if contains(action, "载具") or evidence:find("VEHICLE", 1, true) then return "vehicle" end
    if contains(action, "宠物") or evidence:find("PET", 1, true)
        or evidence:find("GUARDIAN", 1, true) then
        return "pet"
    end
    if source == "LOG_CAST" or contains(action, "施放") or contains(action, "用 ")
        or evidence:find("SPELL", 1, true) or evidence:find("RANGE", 1, true)
        or evidence:find("CAST", 1, true) then
        return "spell"
    end
    if contains(action, "近战") or contains(action, "攻击")
        or evidence:find("SWING", 1, true) or evidence:find("MELEE", 1, true)
        or source == "LOG_FWD" then
        return "melee"
    end
    return "walk"
end

local function BuildRecord(info, snapshot)
    local now = GetTime()
    local mobName = info.mobName or "未知NPC"
    local npcId = NpcIDFromGUID(info.guid)
    local role = info.role or "trash"
    local boss = info.boss
    local displayName = info.displayName or ADD_NAME_OVERRIDES[npcId] or mobName
    local isBossEvidence = role == "add" or role == "opening" or role == "dialogue"
    if isBossEvidence and boss then displayName = boss.name end
    local typeLabel = TYPE_LABELS[role] or TYPE_LABELS.trash
    if boss and isBossEvidence then
        typeLabel = "首领开怪"
    end
    local encounter = activeEncounter and CopyTable(activeEncounter) or nil
    local pullType = ClassifyPullType(info)

    local record = {
        id = nextPullID,
        at = now,
        epoch = time(),
        timeText = date("%H:%M:%S"),
        dateText = date("%Y-%m-%d %H:%M:%S"),
        puller = info.puller or "未知",
        pullerGUID = info.pullerGUID,
        mobName = mobName,
        mobDisplayName = displayName,
        triggerMobName = isBossEvidence and mobName ~= displayName and mobName or nil,
        pullType = pullType,
        pullTypeLabel = PULL_TYPE_LABELS[pullType] or PULL_TYPE_LABELS.walk,
        mobGUID = info.guid,
        npcID = npcId,
        role = role,
        typeLabel = typeLabel,
        bossName = boss and boss.name or nil,
        bossRelated = boss ~= nil,
        raid = boss and boss.raid or snapshot.zone or (GetRealZoneText and GetRealZoneText()) or nil,
        source = info.source or "SCAN",
        sourceLabel = SOURCE_LABELS[info.source] or info.source,
        action = info.action or "触发了",
        evidence = info.evidence,
        encounter = encounter,
        npcClickers = info.npcClickers,
        npcClickerText = info.npcClickerText,
        npcClickerChat = info.npcClickerChat,
        snapshot = snapshot,
        test = info.test == true,
        userTest = info.userTest == true,
    }

    local pullerDistance, pullerClass
    for _, player in ipairs(snapshot.players or {}) do
        if (record.pullerGUID and player.guid == record.pullerGUID)
            or (not record.pullerGUID and player.name == record.puller) then
            pullerDistance = player.distance
            pullerClass = player.classFile
            break
        end
    end
    record.distance = pullerDistance or snapshot.localDistance
    record.pullerClass = pullerClass
    record.countdown = snapshot.countdown
    record.countdownActive = type(snapshot.countdown) == "table" and snapshot.countdown.active == true or false
    record.countdownSeconds = type(snapshot.countdown) == "table" and snapshot.countdown.seconds or nil
    record.countdownSource = type(snapshot.countdown) == "table" and snapshot.countdown.source or nil
    record.countdownText = WhoAdd.PullCountdown and WhoAdd.PullCountdown.Format(snapshot.countdown) or nil

    nextPullID = nextPullID + 1
    return record
end

local function ReportPull(info)
    if not info or not info.guid then return nil end
    if suppressCurrentCombat then return nil end
    if reportedMobs[info.guid] or deadMobs[info.guid] then return nil end
    DebugPrint(string.format("尝试记录 %s (%s)", tostring(info.mobName), tostring(info.guid)))

    local npcId = NpcIDFromGUID(info.guid)
    local linked = WhoAdd.LinkedPulls
    if linked and linked.PreprocessPull then
        local linkedResult = linked.PreprocessPull(info, npcId)
        if linkedResult == false then return nil end
        if type(linkedResult) == "table" then info = linkedResult end
    end

    local role = info.role or "trash"
    local bossKey = info.boss and info.boss.name
        and ("boss:" .. tostring(info.boss.raid or "") .. ":" .. info.boss.name) or nil
    if bossKey and reportedMobs[bossKey] then return nil end
    local encounterId = activeEncounter and activeEncounter.id
    if npcId and IGNORED_ADD_NPCS[npcId] then return nil end
    if role == "add" and not CanAddBePullEvidence(npcId, info.boss) then return nil end
    if role == "boss" and encounterId and reportedEncounterBosses[encounterId] then
        return nil
    end
    if activeEncounter and activeEncounter.startedAt and role ~= "boss"
        and role ~= "opening" and role ~= "dialogue"
        and (role ~= "add" or not CanAddBePullEvidence(npcId, info.boss)) then
        return nil
    end
    if not info.boss and activeEncounter and bossReported and bossEngagedAt
        and GetTime() - bossEngagedAt > 12 then
        return nil
    end

    local attachDialogue = role == "boss"
        or (role == "add" and IsTocDialogueBoss(info.boss))
    if attachDialogue and not info.npcClickers then
        local clickerEncounter = info.bossName
            or (activeEncounter and activeEncounter.name)
            or (info.boss and info.boss.name)
        local clickers, fullText, chatText = GetNpcInteractionSummary(clickerEncounter)
        if #clickers > 0 then
            info.npcClickers = clickers
            info.npcClickerText = fullText
            info.npcClickerChat = chatText
        end
    end

    reportedMobs[info.guid] = GetTime()
    if bossKey then reportedMobs[bossKey] = GetTime() end

    local mobUnit = info.unit
    if mobUnit and UnitGUID(mobUnit) == info.guid then
        lastUnitByGUID[info.guid] = mobUnit
    else
        mobUnit = FindUnitForGUID(info.guid)
    end

    local snapshot = info.snapshot
    if type(snapshot) ~= "table" then
        local ok
        ok, snapshot = pcall(CaptureSnapshot, info.guid, info.mobName, mobUnit)
        if not ok or type(snapshot) ~= "table" then
            DebugPrint("快照失败: " .. tostring(snapshot))
            snapshot = { players = {}, mob = { name = info.mobName, guid = info.guid } }
        end
    end

    local localDistance
    for _, player in ipairs(snapshot.players or {}) do
        if UnitIsUnit(player.unit, "player") then
            localDistance = player.distance
            break
        end
    end
    snapshot.localDistance = localDistance

    local record = BuildRecord(info, snapshot)
    table.insert(pullLog, 1, record)
    SaveHistory()

    firstPullReported = true
    if role == "boss" then
        activeBossGUID = info.guid
        bossReported = true
        bossEngagedAt = record.at
        if encounterId then
            reportedEncounterBosses[encounterId] = true
        end
    elseif role == "opening" or role == "dialogue" then
        bossReported = true
        bossEngagedAt = record.at
    elseif role == "add" then
        initialAddReports = initialAddReports + 1
        if info.boss then
            bossReported = true
            bossEngagedAt = record.at
        end
    end

    if not selectedRecord then selectedRecord = record end

    if listFrame and listFrame:IsShown() then
        if selectedTab == 1 then RefreshRecordList() end
    end

    if NotifyAllowed(record) then
        if settings.popupEnabled then ShowPullPopup(record) end
        if settings.soundEnabled then PlayAlertSound() end

        local message = RenderTemplate(record)
        if record.npcClickerChat and record.npcClickerChat ~= ""
            and not message:find(record.npcClickerChat, 1, true) then
            message = TrimMessage(message .. " 对话人：" .. record.npcClickerChat)
        end
        record.message = message
        if settings.textEnabled then
            if settings.delayOutOfCombat then
                QueueAnnouncement(message)
            else
                SendMessage(message)
            end
        end
    end

    if info.npcClickers and #info.npcClickers > 0 then
        dialogueFallbackGeneration = dialogueFallbackGeneration + 1
        ClearNpcInteractions()
    end

    return record
end

local function FindEncounterBossUnit()
    for index = 1, 5 do
        local unit = "boss" .. index
        if UnitExists(unit) and not UnitIsPlayer(unit) then
            local guid = UnitGUID(unit)
            if guid then return guid, unit end
        end
    end
    return nil, nil
end

local function ReportDialogueEncounter(encounterName)
    local clickers, fullText, chatText = GetNpcInteractionSummary(encounterName)
    if #clickers == 0 then return nil end

    local boss = BOSS_BY_NAME[encounterName] or RegisterEncounterBoss(encounterName)
    local firstClicker = clickers[1]
    local bossGUID, bossUnit = FindEncounterBossUnit()
    if not bossGUID and firstClicker.npcGUID then
        bossGUID = firstClicker.npcGUID
        bossUnit = FindUnitForGUID(bossGUID)
    end
    if not bossGUID then
        local encounterId = activeEncounter and activeEncounter.id or encounterName or "encounter"
        bossGUID = "Encounter-" .. tostring(encounterId) .. "-" .. tostring(math.floor(time()))
    end

    return ReportPull({
        guid = bossGUID,
        mobName = firstClicker.npcName or encounterName or (boss and boss.name) or "未知首领",
        unit = bossUnit,
        boss = boss,
        role = firstClicker.interactionRole or "dialogue",
        puller = firstClicker.name or "对话触发",
        pullerGUID = firstClicker.guid,
        source = firstClicker.interactionRole == "opening" and "OPENING" or "ENCOUNTER",
        action = firstClicker.interactionRole == "opening" and "选中了开怪NPC" or "触发了对话开怪",
        evidence = "NPC_INTERACTION",
        npcClickers = clickers,
        npcClickerText = fullText,
        npcClickerChat = chatText,
        snapshot = CaptureSnapshot(bossGUID, firstClicker.npcName or encounterName, bossUnit),
    })
end

local function ScheduleDialogueFallback(boss, delay)
    if not boss or not IsTocDialogueBoss(boss) then return end
    dialogueFallbackGeneration = dialogueFallbackGeneration + 1
    local generation = dialogueFallbackGeneration
    After(delay or 0.8, function()
        if generation ~= dialogueFallbackGeneration or bossReported then return end
        local bossKey = "boss:" .. tostring(boss.raid or "") .. ":" .. tostring(boss.name)
        if reportedMobs[bossKey] then return end
        local record = ReportDialogueEncounter(boss.name)
        if record then ClearNpcInteractions() end
    end)
end

-- ============================================================
-- 开怪检测
-- ============================================================

local function CheckSpecialTargetForUnit(unit)
    TrackNpcInteraction(unit)
end

local function EvaluateNpcTarget(unit, source)
    if not unit or not UnitExists(unit) then return end
    if UnitIsPlayer(unit) or IsGroupUnit(unit) then return end

    local guid = UnitGUID(unit)
    if not guid or reportedMobs[guid] or deadMobs[guid] then return end

    local name = UnitName(unit)
    local boss, role, npcId = GetPullInfo(guid, name)
    if role == "opening" or role == "dialogue" then return end

    local hostile = IsHostileUnit(unit)
    if not hostile and not boss then return end
    if role == "add" and not CanAddBePullEvidence(npcId, boss) then return end

    local noWalkPull = IsNoWalkPullBoss(boss, npcId, name)
    if not noWalkPull and boss then noWalkPull = RememberNeutralBoss(guid, unit) end

        local targetUnit = UnitTargetToken(unit)
    local targetGUID = UnitExists(targetUnit) and UnitGUID(targetUnit) or nil
    local previous = lastTargets[guid]
    lastTargets[guid] = {
        targetGUID = targetGUID,
        at = GetTime(),
    }
    if not targetGUID or not IsGroupTargetUnit(targetUnit) then return end

    if not UnitAffectingCombat(unit) and not AnyoneInCombat() then return end

    local pullerName, pullerGUID = ResolveOwner(targetUnit)
    local action = "锁定了"
    local evidence = source or "SCAN"
    local cast = recentCastByDest[guid]
    local castMatched = cast and cast.puller
        and GetTime() - (tonumber(cast.at) or 0) <= ACTION_LOOKUP_WINDOW
    if not castMatched and noWalkPull then
        -- 黄名（中立）BOSS 不会走近引怪：没有玩家施法线索时，不按“目标锁定”判定。
        return
    end
    if castMatched then
        -- 怪物被玩家技能打中后可能先打坦克，不能再用怪物当前目标覆盖刚刚的施法者。
        pullerName = cast.puller
        pullerGUID = cast.pullerGUID or pullerGUID
        action = "用 " .. (cast.spell or "未知技能") .. " 攻击了"
        evidence = "LOG_CAST"
        recentCastByDest[guid] = nil
    elseif previous and previous.targetGUID == targetGUID then
        evidence = source or "SCAN"
    end

    ReportPull({
        guid = guid,
        mobName = name,
        unit = unit,
        boss = boss,
        role = role or "trash",
        puller = pullerName,
        pullerGUID = pullerGUID,
        source = evidence,
        action = action,
        evidence = source or "SCAN",
        pullType = castMatched and cast.isPet and "pet" or nil,
    })
end

local function VerifyCastPull(pending)
    if not pending or reportedMobs[pending.guid] or deadMobs[pending.guid] then return end

    local opening = pending.npcId and OPENING_BY_ID[pending.npcId]
    if opening then
        return
    end

    local unit = pending.unit
    if not unit or not UnitExists(unit) or UnitGUID(unit) ~= pending.guid then
        unit = FindUnitForGUID(pending.guid)
    end
    if not unit then return end

    local targetUnit = unit .. "target"
    local targetIsGroup = UnitExists(targetUnit) and IsGroupTargetUnit(targetUnit)
    if not UnitAffectingCombat(unit) and not targetIsGroup then return end

    ReportPull({
        guid = pending.guid,
        mobName = pending.mobName,
        unit = unit,
        boss = pending.boss,
        role = pending.role,
        puller = pending.puller,
        pullerGUID = pending.pullerGUID,
        source = "LOG_CAST",
        action = (pending.evidence == "SPELL_AURA_APPLIED"
            or pending.evidence == "SPELL_AURA_APPLIED_DOSE")
            and ("用 " .. pending.spell .. " 触发了") or ("用 " .. pending.spell .. " 攻击了"),
        evidence = pending.evidence or "SPELL_CAST_SUCCESS",
        pullType = pending.pullType,
    })
end

local function ScanForPulls()
    if not IsGroupType() then
        TrackNpcInteraction("player")
        return
    end
    scanRound = scanRound + 1
    local now = GetTime()

    for i = 1, 40 do
        local unit = "nameplate" .. i
        if UnitExists(unit) then
            local ok, err = pcall(EvaluateNpcTarget, unit, "SCAN")
            if not ok then DebugPrint("nameplate 扫描失败: " .. tostring(err)) end
        end
    end

    pcall(EvaluateNpcTarget, "target", "SCAN")
    pcall(EvaluateNpcTarget, "focus", "SCAN")
    pcall(EvaluateNpcTarget, "mouseover", "SCAN")

    if scanRound % 2 == 0 then
        for _, unit in ipairs(groupUnits) do
            pcall(CheckSpecialTargetForUnit, unit)
            pcall(EvaluateNpcTarget, UnitTargetToken(unit), "SCAN")
        end
    else
        for _, unit in ipairs(groupUnits) do
            pcall(CheckSpecialTargetForUnit, unit)
        end
    end

    if scanRound % 4 == 0 then
        for i = 1, 5 do
            pcall(EvaluateNpcTarget, "boss" .. i, "SCAN")
        end
    end

    if scanRound % 25 == 0 then
        for guid, row in pairs(lastTargets) do
            if now - row.at > 120 then lastTargets[guid] = nil end
        end
        for guid, row in pairs(recentCastByDest) do
            if now - row.at > 3 then recentCastByDest[guid] = nil end
        end
        for guid, at in pairs(deadMobs) do
            if now - at > 900 then deadMobs[guid] = nil end
        end
        CleanupNpcInteractions(now)
    end
end

local function ScheduleScan(delay)
    if scanScheduled then return end
    scanScheduled = true
    After(delay or 0.05, function()
        scanScheduled = false
        ScanForPulls()
    end)
end

local function StartScan()
    if scanTicker then return end
    if C_Timer and C_Timer.NewTicker then
        scanTicker = C_Timer.NewTicker(SCAN_INTERVAL, function()
            ScanForPulls()
        end)
    end
end

local function UpdateScanState()
    StartScan()
end

local function ResetCombatState(reason)
    suppressCurrentCombat = false
    reportedMobs = {}
    dynamicAddBoss = {}
    observedNeutralBoss = {}
    lastTargets = {}
    recentCastByDest = {}
    npcInteractions = {}
    lastFriendlyNpcTargetByUnit = {}
    reportedEncounterBosses = {}
    pendingCasts = {}
    petOwnerMap = {}
    summonMap = {}
    activeBossGUID = nil
    bossReported = false
    bossEngagedAt = nil
    initialAddReports = 0
    dialogueFallbackGeneration = dialogueFallbackGeneration + 1
    combatStartedAt = nil
    if WhoAdd.PullCountdown then WhoAdd.PullCountdown.ResetCombatStart() end
    firstPullReported = false
    activeEncounter = nil
    WhoAdd.firstCombatPlayer = nil
    WhoAdd.firstCombatGUID = nil
    WhoAdd.firstCombatUnit = nil
    WhoAdd.firstCombatAt = nil
    local yogg = WhoAdd.YoggPrison
    if yogg and yogg.Reset then yogg.Reset() end
    local linked = WhoAdd.LinkedPulls
    if linked and linked.Reset then linked.Reset() end
    BuildPetMap()
    DebugPrint("战斗状态重置: " .. tostring(reason))
end

local function ScheduleCombatReset()
    resetGeneration = resetGeneration + 1
    local generation = resetGeneration
    local function TryReset()
        if generation ~= resetGeneration then return end
        if AnyoneInCombat() then
            After(2, TryReset)
            return
        end
        ResetCombatState("out_of_combat")
    end
    After(2, TryReset)
end

local function HandleUnitTarget(unit)
    if not unit then return end
    if IsGroupUnit(unit) then
        CheckSpecialTargetForUnit(unit)
        EvaluateNpcTarget(UnitTargetToken(unit), "TARGET")
    else
        EvaluateNpcTarget(unit, "TARGET")
    end
end

local function HandleCombatLog()
    if not IsGroupType() then return end

    local timestamp, subevent, hideCaster,
        sourceGUID, sourceName, sourceFlags, sourceRaidFlags,
        destGUID, destName, destFlags, destRaidFlags,
        spellId, spellName = CombatLogGetCurrentEventInfo()

    if not subevent then return end
    if subevent == "UNIT_DIED" then
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.ObserveNpcDeath and destGUID then
            yogg.ObserveNpcDeath(destGUID, destName)
        end
        local chess = WhoAdd.KarazhanChess
        if chess and chess.ObserveNpcDeath and destGUID then
            chess.ObserveNpcDeath(destGUID, destName)
        end
        if destGUID and destFlags and bit.band(destFlags, OBJ_TYPE_NPC) > 0 then
            deadMobs[destGUID] = GetTime()
            dynamicAddBoss[destGUID] = nil
            if destGUID == activeBossGUID then
                activeBossGUID = nil
            end
        end
        return
    end

    if subevent == "SPELL_SUMMON" then
        if sourceGUID and destGUID then
            if IsGroupActor(sourceGUID, sourceName, sourceFlags) then
                local ownerName = ResolveOwnerByGUID(sourceGUID, sourceName)
                if ownerName then summonMap[destGUID] = ownerName end
            elseif sourceFlags and bit.band(sourceFlags, OBJ_TYPE_NPC) > 0 then
                local sourceBoss = GetPullInfo(sourceGUID, sourceName)
                if sourceBoss then dynamicAddBoss[destGUID] = sourceBoss end
            end
        end
        return
    end

    if not sourceFlags or not destFlags then return end

    local sourceIsNPC = bit.band(sourceFlags, OBJ_TYPE_NPC) > 0
    local sourceIsHostile = bit.band(sourceFlags, OBJ_REACTION_HOSTILE) > 0
    local destIsNPC = bit.band(destFlags, OBJ_TYPE_NPC) > 0
    local destIsGroup = IsGroupActor(destGUID, destName, destFlags)
    local sourceIsGroup = IsGroupActor(sourceGUID, sourceName, sourceFlags)

    -- 尤格监狱场景：首个有效伤害事件立即归给攻击者，不等待首领单位出现。
    local yogg = WhoAdd.YoggPrison
    if yogg and yogg.ObserveCombatLog and sourceIsGroup
        and bit.band(destFlags, OBJ_REACTION_HOSTILE) > 0
        and ATTACK_EVENTS[subevent]
        and not IsNonEngagingSpell(spellId, spellName) then
        yogg.ObserveCombatLog(sourceName, sourceGUID, true, destGUID, destName)
    end

    -- 团队成员攻击 NPC
    if sourceIsGroup and destIsNPC then
        local boss, role, npcId = GetPullInfo(destGUID, destName)
        local dynamicBoss = not boss and dynamicAddBoss[destGUID] or nil
        if dynamicBoss then
            boss = dynamicBoss
            role = "add"
        end

        -- 宠物/守护者（猎人宠物、术士恶魔、DK 亡者大军等）开怪：归属到主人并标记为“宠物”开怪类型。
        local sourceIsPet = petOwnerMap[sourceGUID] ~= nil or summonMap[sourceGUID] ~= nil
            or (sourceFlags and bit.band(sourceFlags, (COMBATLOG_OBJECT_TYPE_PET or 0x00001000) + (COMBATLOG_OBJECT_TYPE_GUARDIAN or 0x00002000)) > 0) or false

        local puller, pullerGUID = ResolveOwnerByGUID(sourceGUID, sourceName)
        if role == "opening" or role == "dialogue" then
            return
        end

        if IsNonEngagingSpell(spellId, spellName) then return end

        local destIsHostile = bit.band(destFlags, OBJ_REACTION_HOSTILE) > 0
        if boss or destIsHostile then
            if ATTACK_EVENTS[subevent] then
                local action
                if subevent == "SWING_DAMAGE" then
                    action = "用普通攻击攻击了"
                elseif spellName and spellName ~= "" then
                    action = "用 " .. spellName .. " 攻击了"
                else
                    action = "攻击了"
                end
                ReportPull({
                    guid = destGUID,
                    mobName = destName,
                    unit = FindUnitForGUID(destGUID),
                    boss = boss,
                    role = role or "trash",
                    puller = puller,
                    pullerGUID = pullerGUID,
                    source = "LOG_FWD",
                    action = action,
                    evidence = subevent,
                    pullType = sourceIsPet and "pet" or nil,
                })
            elseif subevent == "SPELL_CAST_START" or subevent == "SPELL_CAST_SUCCESS"
                or subevent == "SPELL_AURA_APPLIED" or subevent == "SPELL_AURA_APPLIED_DOSE" then
                if spellName then
                    recentCastByDest[destGUID] = {
                        spell = spellName,
                        puller = puller,
                        pullerGUID = pullerGUID,
                        at = GetTime(),
                        isPet = sourceIsPet,
                    }
                end
                if subevent ~= "SPELL_CAST_START" then
                    local pending = {
                        guid = destGUID,
                        mobName = destName,
                        unit = FindUnitForGUID(destGUID),
                        boss = boss,
                        role = role or "trash",
                        puller = puller,
                        pullerGUID = pullerGUID,
                        spell = spellName or "未知技能",
                        npcId = npcId,
                        evidence = subevent,
                        pullType = sourceIsPet and "pet" or nil,
                    }
                    pendingCasts[#pendingCasts + 1] = pending
                    if #pendingCasts > 80 then table.remove(pendingCasts, 1) end
                    After(0.45, function()
                        VerifyCastPull(pending)
                    end)
                end
            end
        end
        return
    end

    -- NPC 反击团队成员
    if sourceIsNPC and sourceIsHostile and destIsGroup and NPC_DAMAGE_EVENTS[subevent] then
        local boss, role = GetPullInfo(sourceGUID, sourceName)
        if not boss then boss = dynamicAddBoss[sourceGUID] end
        local recentCast = recentCastByDest[sourceGUID]
        local castCausedCombat = recentCast and recentCast.puller
            and GetTime() - (tonumber(recentCast.at) or 0) <= ACTION_LOOKUP_WINDOW
        local noWalkPull = boss and (IsNoWalkPullBoss(boss, NpcIDFromGUID(sourceGUID), sourceName)
            or observedNeutralBoss[sourceGUID])
        if noWalkPull and not castCausedCombat then
            -- 黄名（中立）BOSS 只能由技能/伤害事件开怪，不按“怪先动手=走近引怪”记录。
            return
        end
        local puller, pullerGUID
        local action
        if castCausedCombat then
            -- 玩家技能生效后，首领可能先打坦克；此时按最近的玩家施法归属，而不是首领当前目标。
            puller = recentCast.puller
            pullerGUID = recentCast.pullerGUID
            action = "用 " .. (recentCast.spell or "未知技能") .. " 攻击了"
            recentCastByDest[sourceGUID] = nil
        else
            puller, pullerGUID = ResolveOwnerByGUID(destGUID, destName)
            if sourceName then
                action = "被 " .. sourceName .. " 攻击（走近引怪）"
            else
                action = "被怪物攻击（走近引怪）"
            end
        end
        ReportPull({
            guid = sourceGUID,
            mobName = sourceName,
            unit = FindUnitForGUID(sourceGUID),
            boss = boss,
            role = boss and (role or "boss") or "trash",
            puller = puller,
            pullerGUID = pullerGUID,
            source = castCausedCombat and "LOG_CAST" or "LOG_REV",
            action = action,
            evidence = subevent,
            pullType = castCausedCombat and recentCast.isPet and "pet" or nil,
        })
    end
end

-- ============================================================
-- 主界面
-- ============================================================

local function BuildMainUI()
listFrame = CreateFrame("Frame", "WhoAddLiteListFrame", UIParent)
listFrame:SetSize(WhoAdd.WindowLayout.defaultWidth, WhoAdd.WindowLayout.defaultHeight)
listFrame:SetPoint("CENTER")
listFrame:SetFrameStrata("DIALOG")
listFrame:SetMovable(true)
listFrame:SetResizable(true)
listFrame:EnableMouse(true)
listFrame:SetClampedToScreen(true)
UI.ApplyCard(listFrame, UI.colors.bg, UI.colors.border, 8)

local function GetWindowResizeLimits()
    local screenWidth = UIParent:GetWidth() or 1920
    local screenHeight = UIParent:GetHeight() or 1080
    return WhoAdd.WindowLayout.minWidth, WhoAdd.WindowLayout.minHeight,
        math.max(WhoAdd.WindowLayout.minWidth, screenWidth - WhoAdd.WindowLayout.screenMargin),
        math.max(WhoAdd.WindowLayout.minHeight, screenHeight - WhoAdd.WindowLayout.screenMargin)
end

local function ApplyWindowResizeLimits()
    local minWidth, minHeight, maxWidth, maxHeight = GetWindowResizeLimits()
    if listFrame.SetResizeBounds then
        pcall(listFrame.SetResizeBounds, listFrame, minWidth, minHeight, maxWidth, maxHeight)
    else
        if listFrame.SetMinResize then
            pcall(listFrame.SetMinResize, listFrame, minWidth, minHeight)
        end
        if listFrame.SetMaxResize then
            pcall(listFrame.SetMaxResize, listFrame, maxWidth, maxHeight)
        end
    end
end
ApplyWindowResizeLimits()

local function SaveWindowGeometry()
    if type(WhoAddDB) ~= "table" then return end
    local point, _, relativePoint, xOfs, yOfs = listFrame:GetPoint(1)
    local previous = type(WhoAddDB.window) == "table" and WhoAddDB.window or {}
    WhoAddDB.window = {
        point = point or previous.point or "CENTER",
        relativePoint = relativePoint or previous.relativePoint or point or "CENTER",
        x = xOfs or previous.x or 0,
        y = yOfs or previous.y or 0,
        width = math.max(WhoAdd.WindowLayout.minWidth, tonumber(listFrame:GetWidth()) or previous.width
            or WhoAdd.WindowLayout.defaultWidth),
        height = math.max(WhoAdd.WindowLayout.minHeight, tonumber(listFrame:GetHeight()) or previous.height
            or WhoAdd.WindowLayout.defaultHeight),
    }
    PersistToDisk()
end

local resizeDefinitions = {
    { point = "TOPLEFT", x = 3, y = -3, textureX = 1, textureY = 1 },
    { point = "TOPRIGHT", x = -3, y = -3, textureX = 0, textureY = 1 },
    { point = "BOTTOMLEFT", x = 3, y = 3, textureX = 1, textureY = 0 },
    { point = "BOTTOMRIGHT", x = -3, y = 3, textureX = 0, textureY = 0 },
}
for _, definition in ipairs(resizeDefinitions) do
    local handle = CreateFrame("Button", nil, listFrame)
    handle:SetSize(14, 14)
    handle:SetPoint(definition.point, definition.x, definition.y)
    handle:SetFrameLevel(listFrame:GetFrameLevel() + 1000)
    handle:RegisterForDrag("LeftButton")

    local grip = handle:CreateTexture(nil, "OVERLAY")
    grip:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetSize(12, 12)
    grip:SetPoint("CENTER")
    grip:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.58)
    UI.RegisterThemeRegion(grip, "accent", "vertex", 0.58)
    grip:SetTexCoord(definition.textureX, 1 - definition.textureX,
        definition.textureY, 1 - definition.textureY)

    handle:SetScript("OnEnter", function()
        grip:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 1)
    end)
    handle:SetScript("OnLeave", function()
        grip:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 0.58)
    end)
    handle:SetScript("OnDragStart", function()
        listFrame:Raise()
        listFrame:StartSizing(definition.point)
    end)
    handle:SetScript("OnDragStop", function()
        listFrame:StopMovingOrSizing()
        SaveWindowGeometry()
    end)
end

listFrame:RegisterForDrag("LeftButton")
listFrame:SetScript("OnDragStart", listFrame.StartMoving)
listFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SaveWindowGeometry()
end)
if UISpecialFrames then
    tinsert(UISpecialFrames, "WhoAddLiteListFrame")
end
listFrame:SetScript("OnSizeChanged", function()
    ApplyWindowResizeLimits()
end)
listFrame:Hide()

do
    local brandMark = listFrame:CreateTexture(nil, "ARTWORK")
    brandMark:SetTexture("Interface\\AddOns\\WhoAddLite\\Media\\WhoAddIcon")
    brandMark:SetSize(26, 26)
    brandMark:SetPoint("TOPLEFT", 22, -15)

    local title = UI.Label(listFrame, "WhoAdd Lite", "GameFontNormalLarge", UI.colors.text)
    title:SetPoint("LEFT", brandMark, "RIGHT", 8, 0)

    local versionLabel = UI.Label(listFrame, "v" .. WhoAddVersion, "GameFontNormalSmall", UI.colors.textDim)
    versionLabel:SetPoint("LEFT", title, "RIGHT", 8, 0)

    local subtitleText = "开怪取证 · 全团快照 · 最近 3 天记录"
    local subtitle = UI.Label(listFrame, subtitleText,
        "GameFontNormalSmall", UI.colors.textDim)
    subtitle:SetPoint("TOPLEFT", 22, -45)

    local closeButton = UI.Button(listFrame, "×", 32, 30, "ghost")
    closeButton:SetPoint("TOPRIGHT", -16, -14)
    closeButton:SetScript("OnClick", function()
        if WhoAdd.DismissMainFrame then WhoAdd.DismissMainFrame() else listFrame:Hide() end
    end)

    local headerDivider = UI.Divider(listFrame)
    headerDivider:SetPoint("TOPLEFT", 18, -66)
    headerDivider:SetPoint("TOPRIGHT", -18, -66)
end

local tabButtons = {}
local tabUnderlines = {}
local pages = {}
local tabDefs = {
    { text = "引怪记录" },
    { text = "设置" },
    { text = "Boss 资料" },
}
local previousVisibleButton
for index, tabDef in ipairs(tabDefs) do
    local button = UI.Button(listFrame, tabDef.text, 126, 32, "secondary")
    if not previousVisibleButton then
        button:SetPoint("TOPLEFT", 20, -79)
    else
        button:SetPoint("LEFT", previousVisibleButton, "RIGHT", 6, 0)
    end
    button:SetScript("OnClick", function()
        SelectTab(index)
    end)
    tabButtons[index] = button
    previousVisibleButton = button

    local underline = button:CreateTexture(nil, "OVERLAY")
    underline:SetPoint("BOTTOM", 0, 2)
    underline:SetWidth(18)
    underline:SetHeight(2)
    underline:SetTexture(UI.ROUNDED_TEXTURE)
    underline:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 1)
    UI.RegisterThemeRegion(underline, "accent", "vertex", 1)
    underline:SetAlpha(0)
    tabUnderlines[index] = underline

    local page = CreateFrame("Frame", nil, listFrame)
    page:SetPoint("TOPLEFT", 20, -122)
    page:SetPoint("BOTTOMRIGHT", -20, 20)
    page:Hide()
    pages[index] = page
end

WhoAdd.LiteTabCount = #tabDefs

-- Lite 专属扩展页：供 Lite 组件在加载时追加页签。
function WhoAdd.AddLiteTab(text, builder)
    local index = #tabDefs + 1
    tabDefs[index] = { text = text }
    local button = UI.Button(listFrame, text, 126, 32, "secondary")
    if tabButtons[index - 1] then
        button:SetPoint("LEFT", tabButtons[index - 1], "RIGHT", 6, 0)
    else
        button:SetPoint("TOPLEFT", 20, -79)
    end
    button:SetScript("OnClick", function() SelectTab(index) end)
    tabButtons[index] = button

    local underline = button:CreateTexture(nil, "OVERLAY")
    underline:SetPoint("BOTTOM", 0, 2)
    underline:SetWidth(18)
    underline:SetHeight(2)
    underline:SetTexture(UI.ROUNDED_TEXTURE)
    underline:SetVertexColor(UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 1)
    UI.RegisterThemeRegion(underline, "accent", "vertex", 1)
    underline:SetAlpha(0)
    tabUnderlines[index] = underline

    local page = CreateFrame("Frame", nil, listFrame)
    page:SetPoint("TOPLEFT", 20, -122)
    page:SetPoint("BOTTOMRIGHT", -20, 20)
    page:Hide()
    pages[index] = page

    if builder then builder(page) end
    WhoAdd.LiteTabCount = #tabDefs
    return index
end

-- 记录页
do
local recordsPage = pages[1]

local recordsHint = UI.Label(recordsPage, "记录保留最近 3 天，点击任意记录查看对应开怪快照",
    "GameFontNormalSmall", UI.colors.textDim)
recordsHint:SetPoint("TOPLEFT", 2, -4)

local recordBossOnly = false
local recordPullerFilter = ""
local recordTypeFilter = ""
local recordCountdownFilter = ""
local recordBossFilter = ""
local recordSearch = ""
local recordSearchBox
local recordBossOnlyCheck
local recordFilterButtons = {}
local UpdateRecordFilterButtons

local function GetFilteredRecords()
    local filtered = {}
    local keyword = recordSearch:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    for _, record in ipairs(pullLog) do
        local include = true
        if recordBossOnly and not record.bossRelated then include = false end
        if include and recordPullerFilter ~= "" and record.puller ~= recordPullerFilter then include = false end
        if include and recordTypeFilter ~= ""
            and (record.pullTypeLabel or PULL_TYPE_LABELS.walk) ~= recordTypeFilter then include = false end
        if include and recordCountdownFilter ~= "" then
            local countdown = record.countdown
            local countdownActive = type(countdown) == "table" and countdown.active == true
            local countdownSeconds = countdownActive and (tonumber(countdown.seconds) or 0) or nil
            local countdownEnded = countdownActive and countdownSeconds <= 0
            if recordCountdownFilter == "ended" and not countdownEnded then include = false end
            if recordCountdownFilter == "exclude_under3" and countdownActive
                and countdownSeconds < 3 then
                include = false
            end
            if recordCountdownFilter == "not_ended" and countdownEnded then include = false end
        end
        if include and recordBossFilter ~= "" then
            local bossName = record.bossName or ""
            if recordBossFilter == "__none" then
                include = bossName == ""
            else
                include = bossName == recordBossFilter
            end
        end
        if include and keyword ~= "" then
            local snap = record.snapshot or {}
            local clues = snap.clues or {}
            local haystack = table.concat({
                record.puller or "", record.mobDisplayName or record.mobName or "",
                record.triggerMobName or "", record.bossName or "", record.countdownText or "",
                record.pullTypeLabel or PULL_TYPE_LABELS.walk or "",
                record.npcClickerText or "", record.npcClickerChat or "",
                table.concat(clues.drinking or {}, " "), table.concat(clues.eating or {}, " "),
                table.concat(clues.rocketBoots or {}, " "),
                record.countdownText or "",
            }, " "):lower()
            include = haystack:find(keyword, 1, true) ~= nil
        end
        if include then filtered[#filtered + 1] = record end
    end
    return filtered
end

local function ResetRecordFilters()
    recordBossOnly = false
    if recordBossOnlyCheck and recordBossOnlyCheck.SetChecked then
        recordBossOnlyCheck:SetChecked(false)
    end
    recordPullerFilter = ""
    recordTypeFilter = ""
    recordCountdownFilter = ""
    recordBossFilter = ""
    if recordSearchBox then
        recordSearchBox._suppress = true
        recordSearchBox:SetText("")
        recordSearchBox._suppress = false
    end
    recordSearch = ""
    currentRecordPage = 1
    selectedRecord = nil
    if UpdateRecordFilterButtons then UpdateRecordFilterButtons() end
    if RefreshRecordList then RefreshRecordList() end
end

local clearBtn = UI.Button(recordsPage, "清空记录", 82, 28, "danger")
clearBtn:SetPoint("TOPRIGHT", 0, 0)
clearBtn:SetText("清空记录")
clearBtn:SetScript("OnClick", function()
    if UI.ShowConfirm then
        UI.ShowConfirm("清空引怪记录",
            "确定清空全部 WhoAdd 引怪记录与快照吗？此操作不可恢复。",
            "清空", function()
                if ClearRecords then ClearRecords() end
            end, true)
    elseif StaticPopup_Show then
        StaticPopup_Show("WHOADDLITE_CLEAR_RECORDS")
    elseif ClearRecords then
        ClearRecords()
    end
end)

local nextPageBtn = UI.Button(recordsPage, ">", 30, 28, "secondary")
nextPageBtn:SetPoint("TOPRIGHT", clearBtn, "TOPLEFT", -6, 0)

local recordPageLabel = UI.Label(recordsPage, "第 1 / 1 页 · 0 条", "GameFontNormalSmall", UI.colors.textDim, 140)
recordPageLabel:SetPoint("RIGHT", nextPageBtn, "LEFT", -8, 0)
recordPageLabel:SetJustifyH("RIGHT")
recordPageLabel:SetText("第 1 / 1 页 · 0 条")

local prevPageBtn = UI.Button(recordsPage, "<", 30, 28, "secondary")
prevPageBtn:SetPoint("RIGHT", recordPageLabel, "LEFT", -8, 0)

local function GoRecordPage(delta)
    local filtered = GetFilteredRecords()
    local totalPages = math.max(1, math.ceil(#filtered / RECORDS_PER_PAGE))
    currentRecordPage = math.max(1, math.min(totalPages, currentRecordPage + (delta or 0)))
    local firstIndex = (currentRecordPage - 1) * RECORDS_PER_PAGE + 1
    selectedRecord = filtered[firstIndex]
    if RefreshRecordList then RefreshRecordList() end
end

prevPageBtn:SetScript("OnClick", function()
    GoRecordPage(-1)
end)

nextPageBtn:SetScript("OnClick", function()
    GoRecordPage(1)
end)

local listCard = UI.CreateCard(recordsPage, UI.colors.panel, UI.colors.border)
listCard:SetPoint("TOPLEFT", 0, -38)
listCard:SetPoint("BOTTOMLEFT", 0, 0)
listCard:SetWidth(330)

do
    local title = UI.Label(listCard, "引怪记录", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 14, -10)
    local subtitle = UI.Label(listCard, "PULL TIMELINE", "GameFontNormalSmall", UI.colors.textDim)
    subtitle:SetPoint("TOPLEFT", 14, -29)

    recordSearchBox = UI.EditBox(listCard, "WhoAddLiteRecordSearchBox", 184, 27)
    recordSearchBox:SetPoint("TOPLEFT", 12, -45)
    if recordSearchBox.SetMaxLetters then recordSearchBox:SetMaxLetters(80) end
    recordSearchBox:SetText(recordSearch)
    recordSearchBox:HookScript("OnTextChanged", function(self)
        if self._suppress then return end
        recordSearch = tostring(self:GetText() or "")
        currentRecordPage = 1
        selectedRecord = nil
        if RefreshRecordList then RefreshRecordList() end
    end)
    recordSearchBox:HookScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    recordSearchBox:HookScript("OnEnterPressed", function(self)
        currentRecordPage = 1
        selectedRecord = nil
        self:ClearFocus()
        if RefreshRecordList then RefreshRecordList() end
    end)
    recordSearchBox:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("搜索记录", 1, 1, 1)
        GameTooltip:AddLine("可搜索开怪者、怪物、首领、类型、对话人或快照线索。", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    recordSearchBox:SetScript("OnLeave", GameTooltip_Hide)

    local clearSearchBtn = UI.Button(listCard, "清除", 56, 27, "ghost")
    clearSearchBtn:SetPoint("LEFT", recordSearchBox, "RIGHT", 6, 0)
    clearSearchBtn:SetScript("OnClick", function()
        recordSearchBox:SetText("")
        recordSearchBox:ClearFocus()
    end)

    recordBossOnlyCheck = UI.Checkbox(listCard, "仅首领", 92, function(_, checked)
        recordBossOnly = checked and true or false
        currentRecordPage = 1
        selectedRecord = nil
        if RefreshRecordList then RefreshRecordList() end
    end)
    recordBossOnlyCheck:SetPoint("TOPLEFT", 12, -76)
    recordBossOnlyCheck:SetChecked(recordBossOnly)

    local resetFiltersBtn = UI.Button(listCard, "重置筛选", 78, 24, "secondary")
    resetFiltersBtn:SetPoint("TOPRIGHT", -10, -76)
    resetFiltersBtn:SetScript("OnClick", ResetRecordFilters)

    local filterMenu = CreateFrame("Frame", nil, listFrame)
    filterMenu:SetFrameLevel(listFrame:GetFrameLevel() + 120)
    filterMenu:SetFrameStrata("DIALOG")
    filterMenu:EnableMouse(true)
    UI.ApplyCard(filterMenu, UI.colors.panel, UI.colors.accent, 6)
    filterMenu:Hide()
    local filterMenuShade = CreateFrame("Button", nil, listFrame)
    filterMenuShade:SetAllPoints()
    filterMenuShade:SetFrameLevel(listFrame:GetFrameLevel() + 110)
    filterMenuShade:EnableMouse(true)
    filterMenuShade:Hide()
    filterMenuShade:SetScript("OnMouseDown", function() filterMenuShade:Hide(); filterMenu:Hide() end)
    filterMenu:HookScript("OnHide", function() filterMenuShade:Hide() end)

    local filterMenuOptions, filterMenuRawOptions = {}, {}
    local filterMenuKind, filterMenuTrigger, filterMenuOffset = nil, nil, 0
    local filterMenuWidth = 106
    local filterMenuButtons = {}
    local filterMenuPrev, filterMenuNext
    local RefreshFilterMenu
    local filterMenuSearch = UI.EditBox(filterMenu, "WhoAddFilterSearchBox", 98, 23)
    filterMenuSearch:SetPoint("TOPLEFT", 4, -4)
    if filterMenuSearch.SetMaxLetters then filterMenuSearch:SetMaxLetters(40) end
    filterMenuSearch:SetAutoFocus(false)
    for index = 1, 7 do
        local option = UI.Button(filterMenu, "", 98, 24, "ghost")
        option:SetScript("OnClick", function(self)
            local item = filterMenuOptions[filterMenuOffset + index]
            if not item then return end
            if filterMenuKind == "puller" then recordPullerFilter = item.value
            elseif filterMenuKind == "type" then recordTypeFilter = item.value
            elseif filterMenuKind == "countdown" then recordCountdownFilter = item.value
            else recordBossFilter = item.value end
            currentRecordPage = 1
            selectedRecord = nil
            filterMenu:Hide(); filterMenuShade:Hide()
            UpdateRecordFilterButtons()
            if RefreshRecordList then RefreshRecordList() end
        end)
        filterMenuButtons[index] = option
    end
    filterMenuPrev = UI.Button(filterMenu, "▲", 46, 22, "secondary")
    filterMenuNext = UI.Button(filterMenu, "▼", 46, 22, "secondary")

    RefreshFilterMenu = function()
        local total = #filterMenuOptions
        local visible = math.min(7, total - filterMenuOffset)
        for index = 1, 7 do
            local button = filterMenuButtons[index]
            local item = index <= visible and filterMenuOptions[filterMenuOffset + index] or nil
            button:SetWidth(filterMenuWidth - 8)
            if item then
                button:SetText(item.label)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", 3, -31 - (index - 1) * 26)
                button:Show()
            else
                button:Hide()
            end
        end
        local more = total > 7
        local height = 8 + 27 + math.max(visible, 1) * 26 + (more and 26 or 0)
        filterMenu:SetSize(filterMenuWidth, height)
        if more then
            filterMenuPrev:ClearAllPoints(); filterMenuPrev:SetPoint("BOTTOMLEFT", 5, 4)
            filterMenuNext:ClearAllPoints(); filterMenuNext:SetPoint("BOTTOMRIGHT", -5, 4)
            filterMenuPrev:SetEnabled(filterMenuOffset > 0)
            filterMenuNext:SetEnabled(filterMenuOffset + 7 < total)
            filterMenuPrev:SetAlpha(filterMenuOffset > 0 and 1 or 0.4)
            filterMenuNext:SetAlpha(filterMenuOffset + 7 < total and 1 or 0.4)
            filterMenuPrev:Show(); filterMenuNext:Show()
        else
            filterMenuPrev:Hide(); filterMenuNext:Hide()
        end
    end
    filterMenuPrev:SetScript("OnClick", function()
        filterMenuOffset = math.max(0, filterMenuOffset - 7)
        RefreshFilterMenu()
    end)
    filterMenuNext:SetScript("OnClick", function()
        filterMenuOffset = filterMenuOffset + 7
        RefreshFilterMenu()
    end)

    filterMenuSearch:HookScript("OnTextChanged", function(self)
        if self._suppress then return end
        local query = tostring(self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
        local filtered = {}
        for _, item in ipairs(filterMenuRawOptions or {}) do
            if query == "" or tostring(item.label):lower():find(query, 1, true) then
                filtered[#filtered + 1] = item
            end
        end
        filterMenuOptions = filtered
        filterMenuOffset = 0
        RefreshFilterMenu()
    end)
    filterMenuSearch:HookScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    filterMenuSearch:HookScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)

    local function BuildFilterOptions(kind)
        if kind == "countdown" then
            return {
                { value = "", label = "全部" },
                { value = "ended", label = "倒数结束" },
                { value = "exclude_under3", label = "倒数<3秒不显示" },
                { value = "not_ended", label = "非倒数结束" },
            }
        end
        local options = { { value = "", label = "全部" } }
        local values, seen = {}, {}
        if kind == "type" then
            for _, label in pairs(PULL_TYPE_LABELS) do
                if not seen[label] then seen[label] = true; values[#values + 1] = label end
            end
        elseif kind == "puller" then
            for _, record in ipairs(pullLog) do
                if record.puller and record.puller ~= "" and not seen[record.puller] then
                    seen[record.puller] = true; values[#values + 1] = record.puller
                end
            end
        else
            for _, record in ipairs(pullLog) do
                local bossName = record.bossName or ""
                if bossName == "" then bossName = "__none" end
                if not seen[bossName] then seen[bossName] = true; values[#values + 1] = bossName end
            end
        end
        table.sort(values)
        for _, value in ipairs(values) do
            options[#options + 1] = {
                value = value,
                label = value == "__none" and "无首领" or value,
            }
        end
        return options
    end

    local function OpenFilterMenu(kind, button)
        if filterMenu:IsShown() and filterMenuKind == kind and filterMenuTrigger == button then
            filterMenu:Hide(); filterMenuShade:Hide(); return
        end
        filterMenuKind, filterMenuTrigger, filterMenuOffset = kind, button, 0
        filterMenuWidth = kind == "countdown" and 132 or 106
        filterMenuSearch:SetWidth(filterMenuWidth - 8)
        filterMenuRawOptions = BuildFilterOptions(kind)
        filterMenuOptions = filterMenuRawOptions
        filterMenuSearch._suppress = true
        filterMenuSearch:SetText("")
        filterMenuSearch._suppress = false
        filterMenu:ClearAllPoints()
        filterMenu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -4)
        filterMenuShade:Show()
        filterMenu:Show()
        filterMenu:Raise()
        RefreshFilterMenu()
        if filterMenuSearch.SetFocus then filterMenuSearch:SetFocus() end
    end

    local filterDefs = {
        { key = "puller", label = "开怪者", x = 12 },
        { key = "type", label = "类型", x = 114 },
        { key = "boss", label = "首领", x = 216 },
        { key = "countdown", label = "倒数", x = 108, y = -76, width = 126 },
    }
    for _, def in ipairs(filterDefs) do
        local button = UI.Button(listCard, "", def.width or 98, 24, "secondary")
        button:SetPoint("TOPLEFT", def.x, def.y or -106)
        button:SetScript("OnClick", function() OpenFilterMenu(def.key, button) end)
        recordFilterButtons[def.key] = { button = button, label = def.label }
    end

    UpdateRecordFilterButtons = function()
        local function text(prefix, value)
            if value == "" then return prefix .. ": 全部" end
            if value == "__none" then return prefix .. ": 无首领" end
            return prefix .. ":" .. value
        end
        if recordFilterButtons.puller then
            recordFilterButtons.puller.button:SetText(text("开怪者", recordPullerFilter))
        end
        if recordFilterButtons.type then
            recordFilterButtons.type.button:SetText(text("类型", recordTypeFilter))
        end
        if recordFilterButtons.boss then
            recordFilterButtons.boss.button:SetText(text("首领", recordBossFilter))
        end
        if recordFilterButtons.countdown then
            local countdownText = "倒数:全部"
            if recordCountdownFilter == "ended" then countdownText = "倒数:结束"
            elseif recordCountdownFilter == "exclude_under3" then countdownText = "倒数:隐藏<3秒"
            elseif recordCountdownFilter == "not_ended" then countdownText = "倒数:非结束" end
            recordFilterButtons.countdown.button:SetText(countdownText)
        end
    end
    UpdateRecordFilterButtons()
end

local recordScroll = UI.CreateScroll(listCard, "WhoAddLiteRecordScroll")
recordScroll:SetPoint("TOPLEFT", 10, -136)
recordScroll:SetPoint("BOTTOMRIGHT", -16, -10)

local recordContent = CreateFrame("Frame", nil, recordScroll)
recordContent:SetSize(294, 1)
recordScroll:SetScrollChild(recordContent)

local recordEmpty = UI.Label(recordContent, "暂无引怪记录\n开怪后，全团快照会显示在这里",
    "GameFontNormalSmall", UI.colors.textDim, 260)
recordEmpty:SetPoint("TOP", 0, -36)
recordEmpty:SetJustifyH("CENTER")

local detailFrame = UI.CreateCard(recordsPage, UI.colors.panel, UI.colors.border)
detailFrame:SetPoint("TOPLEFT", listCard, "TOPRIGHT", 12, 0)
detailFrame:SetPoint("BOTTOMRIGHT", 0, 0)

do
    local title = UI.Label(detailFrame, "快照详情", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 14, -13)

    local subtitle = UI.Label(detailFrame, "职责、位置、目标、施法与距怪信息", "GameFontNormalSmall", UI.colors.textDim)
    subtitle:SetPoint("TOPLEFT", 14, -34)
end

local detailScroll = UI.CreateScroll(detailFrame, "WhoAddLiteDetailScroll")
detailScroll:SetPoint("TOPLEFT", 14, -50)
detailScroll:SetPoint("BOTTOMRIGHT", -18, -10)

local detailContent = CreateFrame("Frame", nil, detailScroll)
detailContent:SetSize(500, 1)
detailScroll:SetScrollChild(detailContent)

local detailText = UI.Label(detailContent, "选择左侧记录查看快照。", "ChatFontNormal", UI.colors.text)
detailText:SetPoint("TOPLEFT", 4, -4)
detailText:SetWidth(500)
detailText:SetJustifyH("LEFT")
detailText:SetWordWrap(true)
detailText:SetText(UI.hex.dim .. "选择左侧记录查看快照。|r")

local function FormatPlayerLine(player)
    local role = ROLE_LABELS[player.role or "NONE"] or "未分配"
    local roleColor = player.role == "TANK" and "|cff42a5f5"
        or player.role == "HEALER" and "|cff4caf50"
        or (player.role == "DAMAGER" or player.role == "DPS") and "|cffff9800"
        or "|cff9eacbb"
    local nameColor = ClassColor(player.classFile)
    local healthColor = player.healthPct < 35 and "|cffff4444"
        or player.healthPct < 70 and "|cffffff66"
        or "|cff4caf50"
    local distance = player.distance and string.format("%.1f码", player.distance) or "?"
    local status
    if player.dead then
        status = "|cffff4444阵亡|r"
    elseif player.connected == false then
        status = "|cff888888离线|r"
    else
        status = "在线"
    end
    local states = player.states or {}
    if states.drinking then status = status .. "·喝水" end
    if states.eating then status = status .. "·进食" end
    if states.rocketBoots then status = status .. "·火箭靴" end

    local target = player.targetName or "无"
    if player.targetType then
        target = target .. "|cff888888[" .. player.targetType .. "]|r"
    end
    local cast = "无"
    if player.cast then
        cast = string.format("%s: %s %.1fs", player.cast.kind, player.cast.name, player.cast.remaining or 0)
    end
    local pos = player.position and string.format("%.1f, %.1f", player.position.x, player.position.y) or "未知"

    local line1 = string.format("%s[%s]|r %s%s|r  %s%s%%|r  |cff9eacbb%s|r  |cff9eacbb距怪 %s|r",
        roleColor, role, nameColor, player.name,
        healthColor, math.floor(player.healthPct + 0.5), status, distance)
    local line2 = string.format("      |cff718096目标:|r %s  |cff718096%s|r  |cff718096坐标:|r %s",
        target, cast, pos)
    return line1, line2
end

local function BuildRecordDetail(record)
    if not record then
        return UI.hex.dim .. "选择左侧记录查看快照。|r"
    end

    local lines = {}
    lines[#lines + 1] = string.format("%s#%d|r  %s%s|r  %s%s|r",
        UI.hex.accent, record.id, UI.hex.text,
        record.mobDisplayName or record.mobName or "未知",
        UI.hex.dim, record.dateText or record.timeText or "")
    lines[#lines + 1] = ""
    lines[#lines + 1] = string.format("%s引怪者|r  %s%s|r    %s类型|r  %s%s|r",
        UI.hex.accent, UI.hex.text, record.puller or "未知",
        UI.hex.accent, UI.hex.text, record.typeLabel or "未知")
    lines[#lines + 1] = string.format("%s开怪类型|r  %s%s|r",
        UI.hex.accent, UI.hex.text, record.pullTypeLabel or PULL_TYPE_LABELS.walk)
    lines[#lines + 1] = string.format("%s倒数状态|r  %s%s|r",
        UI.hex.accent, UI.hex.text, record.countdownText or "未知")
    if record.bossName then
        lines[#lines + 1] = string.format("%s首领|r  %s%s|r    %s副本|r  %s%s|r",
            UI.hex.accent, UI.hex.text, record.bossName,
            UI.hex.accent, UI.hex.text, record.raid or "未知")
    else
        lines[#lines + 1] = string.format("%s区域|r  %s%s|r",
            UI.hex.accent, UI.hex.text, record.raid or "未知")
    end
    lines[#lines + 1] = string.format("%s证据|r  %s%s|r    %s动作|r  %s%s|r",
        UI.hex.accent, UI.hex.text, record.sourceLabel or record.source or "未知",
        UI.hex.accent, UI.hex.text, record.action or "未知")
    if record.triggerMobName and record.triggerMobName ~= "" then
        lines[#lines + 1] = string.format("%s触发目标|r  %s%s|r",
            UI.hex.accent, UI.hex.text, record.triggerMobName)
    end
    if record.npcID then
        lines[#lines + 1] = string.format("%sNPC ID|r  %s%s|r",
            UI.hex.accent, UI.hex.text, tostring(record.npcID))
    end
    if record.encounter and record.encounter.name then
        lines[#lines + 1] = string.format("%s遭遇战|r  %s%s|r    %sEncounter ID|r  %s%s|r",
            UI.hex.accent, UI.hex.text, record.encounter.name,
            UI.hex.accent, UI.hex.text, tostring(record.encounter.id or "?"))
    end
    if record.distance then
        lines[#lines + 1] = string.format("%s引怪者距怪|r  %s%.1f 码|r",
            UI.hex.accent, UI.hex.text, record.distance)
    else
        lines[#lines + 1] = UI.hex.accent .. "引怪者距怪|r  " .. UI.hex.dim .. "未知|r"
    end
    if record.message then
        lines[#lines + 1] = UI.hex.accent .. "通报文本|r"
        lines[#lines + 1] = record.message
    end
    if record.npcClickerText and record.npcClickerText ~= "" then
        lines[#lines + 1] = UI.hex.accent .. "对话开怪者|r"
        lines[#lines + 1] = string.gsub(record.npcClickerText, "、", "\n")
    end
    lines[#lines + 1] = ""

    local snapshot = record.snapshot
    if not snapshot or not snapshot.players or #snapshot.players == 0 then
        lines[#lines + 1] = UI.hex.warning .. "快照采集失败或当时没有团队成员数据。|r"
        return table.concat(lines, "\n")
    end

    lines[#lines + 1] = string.format("%s全团快照|r  %s%d 人 · %s|r",
        UI.hex.accent, UI.hex.dim,
        #snapshot.players, snapshot.zone or record.raid or "未知区域")
    local clues = snapshot.clues
    if clues then
        local clueParts = {}
        if clues.drinking and #clues.drinking > 0 then
            clueParts[#clueParts + 1] = "喝水: " .. table.concat(clues.drinking, "、")
        end
        if clues.eating and #clues.eating > 0 then
            clueParts[#clueParts + 1] = "进食: " .. table.concat(clues.eating, "、")
        end
        if clues.rocketBoots and #clues.rocketBoots > 0 then
            clueParts[#clueParts + 1] = "火箭靴: " .. table.concat(clues.rocketBoots, "、")
        end
        if #clueParts > 0 then
            lines[#lines + 1] = UI.hex.warning .. "现场线索|r  " .. table.concat(clueParts, " · ")
        end
    end
    if snapshot.mob and snapshot.mob.position then
        lines[#lines + 1] = string.format("%s怪物坐标: %.1f, %.1f|r", UI.hex.dim,
            snapshot.mob.position.x, snapshot.mob.position.y)
    end
    lines[#lines + 1] = UI.hex.dim .. "职责 / 玩家 / 血量 / 状态 / 距怪；第二行为目标、施法/引导和坐标。|r"
    lines[#lines + 1] = ""

    for _, player in ipairs(snapshot.players) do
        local line1, line2 = FormatPlayerLine(player)
        lines[#lines + 1] = line1
        lines[#lines + 1] = line2
    end
    return table.concat(lines, "\n")
end

local reportTarget = ""
local reportPopup
local reportPreviewText, reportTargetBox, reportStatusText
local reportTeamBtn, reportWhisperBtn
local reportTokens = {}
local reportCheckboxes = {}
local reportChips = {}
local LayoutReportChips

local REPORT_TOKEN_ORDER = {}
for index, key in ipairs(DEFAULT_TEMPLATE_TOKENS) do
    REPORT_TOKEN_ORDER[key] = index
end
for index, definition in ipairs(TEMPLATE_TOKEN_DEFS) do
    if not REPORT_TOKEN_ORDER[definition.key] then
        REPORT_TOKEN_ORDER[definition.key] = 100 + index
    end
end
local REPORT_TOKEN_DEFS = {}
for _, definition in ipairs(TEMPLATE_TOKEN_DEFS) do
    REPORT_TOKEN_DEFS[#REPORT_TOKEN_DEFS + 1] = definition
end
table.sort(REPORT_TOKEN_DEFS, function(left, right)
    return (REPORT_TOKEN_ORDER[left.key] or 999) < (REPORT_TOKEN_ORDER[right.key] or 999)
end)

local function OrderReportTokens(tokens)
    table.sort(tokens, function(left, right)
        return (REPORT_TOKEN_ORDER[left] or 999) < (REPORT_TOKEN_ORDER[right] or 999)
    end)
    return NormalizeTemplateTokens(tokens)
end

local function GetReportMembers()
    BuildRosterCache()
    local members = {}
    local seen = {}
    for _, unit in ipairs(groupUnits or {}) do
        local name = UnitName(unit)
        if name and not seen[name] then
            seen[name] = true
            members[#members + 1] = {
                name = name,
                target = (GetUnitName and GetUnitName(unit, true)) or name,
                unit = unit,
            }
        end
    end
    return members
end

local function FindReportMember(value)
    value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return end
    for _, member in ipairs(GetReportMembers()) do
        if member.name == value or member.target == value then return member end
    end
end

local function PrepareReportMessage(record, templateOverride)
    local message
    if templateOverride ~= nil then
        message = RenderTemplate(record or {}, templateOverride)
    else
        message = record and record.message
        if type(message) ~= "string" or message == "" then
            message = RenderTemplate(record or {})
        end
    end
    message = tostring(message or "")
    message = message:gsub("|T.-|t", ""):gsub("|A:.-|a", "")
    message = message:gsub("[\r\n]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #message > 240 then
        local cut = 240
        while cut > 0 do
            local byte = message:byte(cut + 1)
            if not byte or byte < 128 or byte >= 192 then break end
            cut = cut - 1
        end
        message = message:sub(1, cut) .. "..."
    end
    return message
end

local function GetReportTemplate()
    return BuildTemplateFromTokens(reportTokens, settings.templateLead,
        settings.templateSuffix)
end

local function SyncReportTokenControls()
    for key, checkbox in pairs(reportCheckboxes) do
        local selected = false
        for _, tokenKey in ipairs(reportTokens) do
            if tokenKey == key then
                selected = true
                break
            end
        end
        checkbox:SetChecked(selected)
    end
    if LayoutReportChips then LayoutReportChips() end
end

local function RefreshReportTextPreview()
    if not reportPopup or not reportPreviewText or not reportPopup.record then return end
    if #reportTokens == 0 then
        reportPreviewText.generatedText = UI.hex.dim .. "（未勾选任何通报字段）|r"
        reportPreviewText:SetText(reportPreviewText.generatedText)
        return
    end
    local message = PrepareReportMessage(reportPopup.record, GetReportTemplate())
    if message == "" then
        reportPreviewText.generatedText = UI.hex.dim .. "（当前勾选的字段没有可输出文本）|r"
    else
        reportPreviewText.generatedText = message
    end
    reportPreviewText:SetText(reportPreviewText.generatedText)
end

local function SetReportToken(key, selected)
    local existing
    for index, tokenKey in ipairs(reportTokens) do
        if tokenKey == key then
            existing = index
            break
        end
    end
    if selected and not existing then
        reportTokens[#reportTokens + 1] = key
    elseif not selected and existing then
        table.remove(reportTokens, existing)
    else
        return
    end
    reportTokens = NormalizeTemplateTokens(reportTokens)
    SyncReportTokenControls()
    RefreshReportTextPreview()
end

local function SetReportStatus(text, tone)
    if not reportStatusText then return end
    reportStatusText:SetText(text or "")
    local colors = {
        ok = UI.colors.success,
        error = UI.colors.danger,
        info = UI.colors.textDim,
    }
    local color = colors[tone or "info"] or UI.colors.textDim
    reportStatusText:SetTextColor(color[1], color[2], color[3], 1)
end

local function HideReportPopup()
    if not reportPopup or not reportPopup:IsShown() or reportPopup._isClosing then return end
    reportPopup._isClosing = true
    reportPopup:EnableKeyboard(false)
    UI.Dismiss(reportPopup, {
        duration = 0.16,
        response = 0.24,
        scaleTo = 0.96,
        onComplete = function()
            reportPopup._isClosing = false
        end,
    })
end

local function ShowReportPopup(record)
    if not reportPopup or not record then return end
    reportPopup.record = record
    reportTokens = OrderReportTokens(CopyTemplateTokens(settings.templateTokens or {}))
    SyncReportTokenControls()
    RefreshReportTextPreview()

    local members = GetReportMembers()
    if reportTarget == "" then
        local myName = UnitName and UnitName("player")
        for _, member in ipairs(members) do
            if member.name ~= myName then
                reportTarget = member.name
                break
            end
        end
        if reportTarget == "" and members[1] then reportTarget = members[1].name end
    end
    reportTargetBox:SetText(reportTarget)

    local canRaid = IsInRaid() and true or false
    local canWhisper = (IsInGroup and IsInGroup()) and true or false
    reportTeamBtn:SetEnabled(canRaid)
    reportTeamBtn:SetAlpha(canRaid and 1 or 0.45)
    reportWhisperBtn:SetEnabled(canWhisper)
    reportWhisperBtn:SetAlpha(canWhisper and 1 or 0.45)
    if canRaid then
        SetReportStatus("可选择通报到团队，或密语给当前团队成员。", "info")
    elseif canWhisper then
        SetReportStatus("当前不在团队中；可密语给小队成员，加入团队后才能通报到团队。", "info")
    else
        SetReportStatus("当前不在团队或小队中，无法通报此记录。", "error")
    end

    reportPopup._isClosing = false
    reportPopup:Show()
    reportPopup:Raise()
    reportPopup:EnableKeyboard(true)
    UI.Present(reportPopup, {
        duration = 0.24,
        response = 0.32,
        scaleFrom = 0.94,
        alphaFrom = 0.18,
    })
end

local function CycleReportTarget()
    local members = GetReportMembers()
    if #members == 0 then
        SetReportStatus("当前没有可密语的团队成员。", "error")
        return
    end
    local current = FindReportMember(reportTarget)
    local nextIndex = 1
    if current then
        for index, member in ipairs(members) do
            if member.name == current.name then
                nextIndex = (index % #members) + 1
                break
            end
        end
    end
    reportTarget = members[nextIndex].name
    reportTargetBox:SetText(reportTarget)
    reportTargetBox:SetCursorPosition(0)
end

local reportBtn = UI.Button(detailFrame, "通报记录", 96, 26, "secondary")
reportBtn:SetPoint("TOPRIGHT", -12, -10)
reportBtn:SetEnabled(false)
reportBtn:SetAlpha(0.45)
reportBtn:SetScript("OnClick", function()
    ShowReportPopup(selectedRecord)
end)
reportBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("通报开怪记录", 1, 1, 1)
    GameTooltip:AddLine("把当前选中记录的通报文本发送到团队频道，或密语给指定团队成员。", 1, 0.82, 0, true)
    GameTooltip:Show()
end)
reportBtn:SetScript("OnLeave", GameTooltip_Hide)

reportPopup = CreateFrame("Frame", "WhoAddLiteReportPopup", listFrame)
reportPopup:SetSize(760, 474)
reportPopup:SetPoint("CENTER", listFrame, "CENTER", 0, 20)
reportPopup:SetFrameStrata("FULLSCREEN_DIALOG")
reportPopup:SetToplevel(true)
reportPopup:SetClampedToScreen(true)
reportPopup:EnableMouse(true)
reportPopup:Hide()
UI.ApplyCard(reportPopup, UI.colors.panel, UI.colors.border, 8)

local reportTitle = UI.Label(reportPopup, "通报开怪记录", "GameFontNormalLarge", UI.colors.accent)
reportTitle:SetPoint("TOPLEFT", 16, -14)
local reportClose = UI.Button(reportPopup, "×", 28, 26, "ghost")
reportClose:SetPoint("TOPRIGHT", -10, -10)
reportClose:SetScript("OnClick", HideReportPopup)

local reportSubtitle = UI.Label(reportPopup, "勾选并拖动排序通报字段；预览文本可直接选择复制，再通报到团队或密语给成员。",
    "GameFontNormalSmall", UI.colors.textDim, 720)
reportSubtitle:SetPoint("TOPLEFT", 16, -42)

local reportPreviewCard = UI.CreateCard(reportPopup,
    { UI.colors.panelAlt[1], UI.colors.panelAlt[2], UI.colors.panelAlt[3], 0.72 },
    UI.colors.border, 6)
reportPreviewCard:SetPoint("TOPLEFT", 16, -64)
reportPreviewCard:SetSize(728, 74)
reportPreviewText = UI.EditBox(reportPreviewCard, "WhoAddLiteReportPreviewBox", 708, 60, true)
reportPreviewText:SetPoint("TOPLEFT", 10, -7)
if reportPreviewText.SetMaxLetters then reportPreviewText:SetMaxLetters(2000) end
reportPreviewText:HookScript("OnEditFocusGained", function(self)
    if self.HighlightText then self:HighlightText() end
end)
reportPreviewText:HookScript("OnTextChanged", function(self, userInput)
    if userInput then self:SetText(self.generatedText or "") end
end)

local reportFieldsCard = UI.CreateCard(reportPopup, UI.colors.panelAlt, UI.colors.border, 6)
reportFieldsCard:SetPoint("TOPLEFT", 16, -146)
reportFieldsCard:SetSize(360, 228)
local reportFieldsTitle = UI.Label(reportFieldsCard, "可用字段（勾选，可复制预览文本）",
    "GameFontNormal", UI.colors.text, 336)
reportFieldsTitle:SetPoint("TOPLEFT", 12, -10)

for index, definition in ipairs(REPORT_TOKEN_DEFS) do
    local column = (index - 1) % 2
    local row = math.floor((index - 1) / 2)
    local checkbox = UI.Checkbox(reportFieldsCard,
        string.format("%s  {%s}", definition.label, definition.key), 170,
        function(self)
            SetReportToken(definition.key, self:GetChecked() and true or false)
        end)
    checkbox:SetPoint("TOPLEFT", 10 + column * 174, -38 - row * 31)
    reportCheckboxes[definition.key] = checkbox
end

local reportOrderCard = UI.CreateCard(reportPopup, UI.colors.panelAlt, UI.colors.border, 6)
reportOrderCard:SetPoint("TOPLEFT", 388, -146)
reportOrderCard:SetSize(356, 228)
local reportOrderTitle = UI.Label(reportOrderCard, "通报顺序（按住拖动调整）",
    "GameFontNormal", UI.colors.text, 330)
reportOrderTitle:SetPoint("TOPLEFT", 12, -10)

for _, definition in ipairs(REPORT_TOKEN_DEFS) do
    local chip = UI.Button(reportOrderCard, "", 160, 28, "secondary")
    chip.tokenKey = definition.key
    chip:SetMovable(true)
    chip:RegisterForDrag("LeftButton")
    chip:SetClampedToScreen(true)
    chip:SetScript("OnDragStart", function(self)
        self:SetAlpha(0.82)
        self:StartMoving()
    end)
    chip:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        UI.AnimateAlpha(self, 1, { duration = UI.motion.focus })
        local key = self.tokenKey
        local oldIndex
        for index, tokenKey in ipairs(reportTokens) do
            if tokenKey == key then
                oldIndex = index
                break
            end
        end
        if not oldIndex then
            if LayoutReportChips then LayoutReportChips() end
            return
        end
        local targetIndex = 0
        local left, top = reportOrderCard:GetLeft(), reportOrderCard:GetTop()
        if left and top then
            local centerX = (self:GetLeft() + self:GetRight()) / 2
            local centerY = (self:GetTop() + self:GetBottom()) / 2
            local bestDistance = math.huge
            for index = 1, #reportTokens do
                local column = (index - 1) % 2
                local row = math.floor((index - 1) / 2)
                local slotX = left + 10 + column * 172 + 80
                local slotY = top - 38 - row * 30 - 14
                local dx, dy = centerX - slotX, centerY - slotY
                local distance = dx * dx + dy * dy
                if distance < bestDistance then
                    bestDistance = distance
                    targetIndex = index - 1
                end
            end
        end
        table.remove(reportTokens, oldIndex)
        table.insert(reportTokens, math.min(#reportTokens + 1, targetIndex + 1), key)
        reportTokens = NormalizeTemplateTokens(reportTokens)
        if LayoutReportChips then LayoutReportChips() end
        RefreshReportTextPreview()
    end)
    chip:Hide()
    reportChips[definition.key] = chip
end

LayoutReportChips = function()
    for _, chip in pairs(reportChips) do chip:Hide() end
    for index, key in ipairs(reportTokens) do
        local chip = reportChips[key]
        if chip then
            local column = (index - 1) % 2
            local row = math.floor((index - 1) / 2)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", 10 + column * 172, -38 - row * 30)
            chip:SetText(string.format("%d  %s  {%s}", index,
                TEMPLATE_TOKEN_LABELS[key] or key, key))
            chip:Show()
        end
    end
end

reportTeamBtn = UI.Button(reportPopup, "通报到团队", 160, 34, "primary")
reportTeamBtn:SetPoint("TOPLEFT", 16, -386)
reportTeamBtn:SetScript("OnClick", function()
    local record = reportPopup.record
    if not record then return end
    if not IsInRaid() then
        SetReportStatus("需要加入团队才能通报到团队频道。", "error")
        return
    end
    if #reportTokens == 0 then
        SetReportStatus("请至少勾选一个通报字段。", "error")
        return
    end
    local message = PrepareReportMessage(record, GetReportTemplate())
    if message == "" then
        SetReportStatus("当前勾选的字段没有可发送文本。", "error")
        return
    end
    local ok, err = pcall(SendChatMessage, message, "RAID")
    if ok then
        SetReportStatus("已通报到团队频道。", "ok")
    else
        SetReportStatus("通报失败：" .. tostring(err), "error")
    end
end)

local reportTargetLabel = UI.Label(reportPopup, "密语给", "GameFontHighlightSmall", UI.colors.textDim)
reportTargetLabel:SetPoint("TOPLEFT", 192, -392)
reportTargetBox = UI.EditBox(reportPopup, "WhoAddLiteReportTargetBox", 140, 30)
reportTargetBox:SetPoint("TOPLEFT", 250, -386)
if reportTargetBox.SetMaxLetters then reportTargetBox:SetMaxLetters(80) end
reportTargetBox:SetText(reportTarget)
reportTargetBox:HookScript("OnTextChanged", function(self)
    if self._suppress then return end
    reportTarget = tostring(self:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
end)
reportTargetBox:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)

local reportUseTargetBtn = UI.Button(reportPopup, "改为目标", 76, 34, "secondary")
reportUseTargetBtn:SetPoint("TOPLEFT", 396, -386)
reportUseTargetBtn:SetScript("OnClick", function()
    local targetName = UnitName and UnitName("target")
    if not targetName or targetName == "" then
        SetReportStatus("请先选中一名团队成员作为目标。", "error")
        return
    end
    local member = FindReportMember(targetName)
    if not member then
        SetReportStatus("当前目标不在团队或小队中。", "error")
        return
    end
    if member.name == (UnitName and UnitName("player")) then
        SetReportStatus("不能把密语对象改为你自己。", "error")
        return
    end
    reportTarget = member.name
    reportTargetBox:SetText(reportTarget)
    reportTargetBox:SetCursorPosition(0)
    SetReportStatus("已把密语对象改为目标 " .. member.name .. "，尚未发送。", "info")
end)

local reportCycleBtn = UI.Button(reportPopup, "轮换团员", 94, 34, "secondary")
reportCycleBtn:SetPoint("TOPLEFT", 478, -386)
reportCycleBtn:SetScript("OnClick", CycleReportTarget)
reportWhisperBtn = UI.Button(reportPopup, "发送密语", 170, 34, "primary")
reportWhisperBtn:SetPoint("TOPLEFT", 16, -428)
reportWhisperBtn:SetScript("OnClick", function()
    local record = reportPopup.record
    if not record then return end
    if not (IsInGroup and IsInGroup()) then
        SetReportStatus("需要加入团队或小队才能密语成员。", "error")
        return
    end
    local member = FindReportMember(reportTarget)
    if not member then
        SetReportStatus("请从当前团队/小队中选择或填写成员名字。", "error")
        return
    end
    if #reportTokens == 0 then
        SetReportStatus("请至少勾选一个通报字段。", "error")
        return
    end
    local message = PrepareReportMessage(record, GetReportTemplate())
    if message == "" then
        SetReportStatus("当前勾选的字段没有可发送文本。", "error")
        return
    end
    local ok, err = pcall(SendChatMessage, message, "WHISPER", nil, member.target)
    if ok then
        SetReportStatus("已密语给 " .. member.name .. "。", "ok")
    else
        SetReportStatus("密语失败：" .. tostring(err), "error")
    end
end)

local reportCloseBtn = UI.Button(reportPopup, "关闭", 90, 32, "secondary")
reportCloseBtn:SetPoint("TOPLEFT", 196, -429)
reportCloseBtn:SetScript("OnClick", HideReportPopup)

reportStatusText = UI.Label(reportPopup, "", "GameFontHighlightSmall", UI.colors.textDim, 446)
reportStatusText:SetPoint("TOPLEFT", 300, -430)
reportStatusText:SetSize(446, 28)
reportStatusText:SetJustifyH("LEFT")
reportStatusText:SetWordWrap(true)

reportPopup:SetScript("OnKeyDown", function(_, key)
    if key == "ESCAPE" then HideReportPopup() end
end)
reportPopup:SetScript("OnHide", function(self)
    self:EnableKeyboard(false)
end)

ShowRecordDetail = function(record)
    detailText:SetText(BuildRecordDetail(record))
    local height = math.max(360, detailText:GetStringHeight() + 30)
    detailContent:SetHeight(height)
    detailScroll:SetVerticalScroll(0)
    if detailScroll.UpdateScrollRange then detailScroll.UpdateScrollRange() end
    reportBtn:SetEnabled(record ~= nil)
    reportBtn:SetAlpha(record and 1 or 0.45)
    if not record and reportPopup:IsShown() then HideReportPopup() end
end

UpdateRecordSelection = function()
    for _, row in ipairs(recordRows) do
        if row:IsShown() then
            local selected = row.record == selectedRecord
            row.accent:Show()
            UI.AnimateAlpha(row.accent, selected and 1 or 0, { duration = UI.motion.hover })
            UI.AnimateVisual(row,
                selected and UI.colors.panelHover or UI.colors.panelAlt,
                selected and UI.colors.accent or UI.colors.border, UI.motion.hover)
        end
    end
end

SelectRecord = function(record)
    selectedRecord = record
    ShowRecordDetail(record)
    UpdateRecordSelection()
    if reportPopup:IsShown() then HideReportPopup() end
end

RefreshRecordList = function()
    for _, row in ipairs(recordRows) do row:Hide() end
    local filteredRecords = GetFilteredRecords()
    local total = #filteredRecords
    local totalPages = math.max(1, math.ceil(total / RECORDS_PER_PAGE))
    currentRecordPage = math.max(1, math.min(totalPages, currentRecordPage))
    prevPageBtn:SetEnabled(currentRecordPage > 1)
    nextPageBtn:SetEnabled(currentRecordPage < totalPages)
    prevPageBtn:SetAlpha(currentRecordPage > 1 and 1 or 0.45)
    nextPageBtn:SetAlpha(currentRecordPage < totalPages and 1 or 0.45)
    recordPageLabel:SetText(string.format("第 %d / %d 页 · 共 %d 条",
        total > 0 and currentRecordPage or 0, total > 0 and totalPages or 0, total))
    if #pullLog == 0 then
        recordEmpty:SetText("暂无引怪记录\n开怪后，全团快照会显示在这里")
    else
        recordEmpty:SetText("没有符合条件的记录\n请调整搜索名字或取消『仅首领』")
    end
    recordEmpty:SetShown(total == 0)

    if total == 0 then
        selectedRecord = nil
        recordContent:SetHeight(150)
        ShowRecordDetail(nil)
        if recordScroll.UpdateScrollRange then recordScroll.UpdateScrollRange() end
        return
    end

    local startIndex = (currentRecordPage - 1) * RECORDS_PER_PAGE + 1
    local endIndex = math.min(total, startIndex + RECORDS_PER_PAGE - 1)
    local rowHeight = 68
    for recordIndex = startIndex, endIndex do
        local slot = recordIndex - startIndex + 1
        local record = filteredRecords[recordIndex]
        local row = recordRows[slot]
        if not row then
            row = CreateFrame("Button", nil, recordContent)
            row:SetSize(278, 62)
            row:SetPoint("TOPLEFT", 4, -((slot - 1) * rowHeight + 4))
            UI.ApplyCard(row, UI.colors.panelAlt, UI.colors.border, 8)

            row.accent = row:CreateTexture(nil, "ARTWORK")
            row.accent:SetPoint("TOPLEFT", 3, -5)
            row.accent:SetPoint("BOTTOMLEFT", 3, 5)
            row.accent:SetWidth(3)
            SetSolidColor(row.accent, UI.colors.accent[1], UI.colors.accent[2], UI.colors.accent[3], 1)
            UI.RegisterThemeRegion(row.accent, "accent", "solid", 1)
            row.accent:SetAlpha(0)

            row.label = row:CreateFontString(nil, "OVERLAY", "ChatFontNormal")
            row.label:SetPoint("TOPLEFT", 12, -6)
            row.label:SetWidth(254)
            row.label:SetJustifyH("LEFT")
            row.label:SetWordWrap(true)

            row:SetScript("OnEnter", function(self)
                if self.record ~= selectedRecord then
                    UI.AnimateVisual(self, UI.colors.panelHover, UI.colors.accent, UI.motion.hover)
                end
            end)
            row:SetScript("OnLeave", function(self)
                if self.record ~= selectedRecord then
                    UI.AnimateVisual(self, UI.colors.panelAlt, UI.colors.border, UI.motion.hover)
                end
            end)
            row:SetScript("OnMouseDown", function(self)
                UI.AnimateScale(self, 0.985, UI.motion.press)
            end)
            row:SetScript("OnMouseUp", function(self)
                UI.AnimateScale(self, 1, UI.motion.release)
            end)
            recordRows[slot] = row
        end

        row.record = record
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 4, -((slot - 1) * rowHeight + 4))
        local color = record.bossRelated and UI.hex.accent or UI.hex.warning
        row.label:SetText(string.format("%s%s|r  %s%s|r  %s%s|r\n%s%s|r → %s%s|r  %s%s|r",
            UI.hex.dim, record.timeText or "未知时间",
            ClassColor(record.pullerClass), tostring(record.puller or "未知"),
            UI.hex.accent, record.pullTypeLabel or PULL_TYPE_LABELS.walk,
            UI.hex.dim, record.action or record.typeLabel or "触发",
            UI.hex.text, record.mobDisplayName or record.mobName or "未知",
            color, record.typeLabel or "怪物"))
        row:SetScript("OnClick", function()
            SelectRecord(record)
        end)
        row:Show()
    end

    recordContent:SetHeight(math.max((endIndex - startIndex + 1) * rowHeight + 8, 30))
    if recordScroll.UpdateScrollRange then recordScroll.UpdateScrollRange() end
    local selectionVisible = false
    for _, record in ipairs(filteredRecords) do
        if record == selectedRecord then
            selectionVisible = true
            break
        end
    end
    if not selectionVisible then
        selectedRecord = filteredRecords[startIndex]
    end
    ShowRecordDetail(selectedRecord)
    UpdateRecordSelection()
end

function WhoAddLiteListFrame_Refresh()
    if RefreshRecordList then RefreshRecordList() end
end

ClearRecords = function()
    pullLog = {}
    selectedRecord = nil
    nextPullID = 1
    currentRecordPage = 1
    SaveHistory()
    PersistToDisk()
    pendingAnnouncements.items = {}
    pendingAnnouncements.readyAt = 0
    pendingAnnouncements.waitingCombat = false
    RefreshRecordList()
end
end

ResetWhoAddSettings = function()
    settings.reportMode = "boss"
    settings.templateLead = DEFAULT_TEMPLATE_LEAD
    settings.templateSuffix = ""
    settings.templateTokens = CopyTemplateTokens(DEFAULT_TEMPLATE_TOKENS)
    settings.templateSeparators = nil
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix)
    settings.delayOutOfCombat = false
    settings.delaySeconds = 3
    settings.textEnabled = true
    settings.soundEnabled = true
    settings.soundKit = DEFAULT_SOUND_KIT
    settings.popupEnabled = true
    settings.popupScale = 1
    settings.uiScale = 1
    settings.ignoredPlayers = {}
    settings.includeDistance = true
    settings.theme = UI.ApplyTheme("classic", true, true)
    if type(WhoAddDB.minimap) ~= "table" then WhoAddDB.minimap = {} end
    WhoAddDB.minimap.minimapPos = 225
    WhoAddDB.minimap.hide = false
    WhoAddDB.popupPosition = nil
    WhoAddDB.ignoredPlayers = {}
    if listFrame then listFrame:SetScale(1) end
    if WhoAdd.SyncPopupPosition then WhoAdd.SyncPopupPosition() end
    if WhoAdd.RefreshMinimapIcon then WhoAdd.RefreshMinimapIcon() end
    pendingAnnouncements.items = {}
    pendingAnnouncements.readyAt = 0
    pendingAnnouncements.waitingCombat = false
    if SyncSettingsUI then SyncSettingsUI() end
    SaveSettings()
end

if StaticPopupDialogs then
    StaticPopupDialogs["WHOADDLITE_CLEAR_RECORDS"] = {
        text = "确定清空全部 WhoAdd 引怪记录与快照吗？此操作不可恢复。",
        button1 = YES,
        button2 = NO,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnAccept = function()
            if ClearRecords then ClearRecords() end
        end,
    }
    StaticPopupDialogs["WHOADDLITE_RESET_SETTINGS"] = {
        text = "恢复 WhoAdd 的默认设置？",
        button1 = YES,
        button2 = NO,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        OnAccept = function()
            if ResetWhoAddSettings then ResetWhoAddSettings() end
        end,
    }
end

-- 设置页
do
local settingsPage = pages[2]

local settingsLeftCard = UI.CreateCard(settingsPage, UI.colors.panel, UI.colors.border)
settingsLeftCard:SetPoint("TOPLEFT", 0, 0)
settingsLeftCard:SetPoint("BOTTOMLEFT", 0, 0)
settingsLeftCard:SetWidth(480)

local settingsRightCard = UI.CreateCard(settingsPage, UI.colors.panel, UI.colors.border)
settingsRightCard:SetPoint("TOPLEFT", settingsLeftCard, "TOPRIGHT", 12, 0)
settingsRightCard:SetPoint("BOTTOMRIGHT", 0, 0)
local themeButton
local SyncThemeButton
local SyncThemeCharm
local mainScaleButton
local SyncMainScaleButton

local function CreateSettingLabel(parent, text, x, y, template)
    local label = UI.Label(parent, text, template or "GameFontNormal")
    label:SetPoint("TOPLEFT", x, y)
    return label
end

local function CreateSettingCheck(parent, text, x, y, onClick, width)
    local check = UI.Checkbox(parent, text, width or 360, function(_, checked)
        if onClick then onClick(checked) end
    end)
    check:SetPoint("TOPLEFT", x, y)
    return check
end

local ignoreListButton = UI.Button(settingsPage, "忽略名单", 116, 28, "secondary")
ignoreListButton:SetPoint("TOPRIGHT", -4, -2)
ignoreListButton:SetFrameLevel(settingsPage:GetFrameLevel() + 41)
local ignoreEditor = CreateFrame("Frame", "WhoAddIgnoreEditor", listFrame)
ignoreEditor:SetSize(480, 270)
ignoreEditor:SetPoint("CENTER", listFrame, "CENTER", 0, 20)
ignoreEditor:SetFrameStrata("DIALOG")
ignoreEditor:SetFrameLevel(listFrame:GetFrameLevel() + 60)
UI.ApplyCard(ignoreEditor, UI.colors.panel, UI.colors.border, 8)
ignoreEditor:EnableKeyboard(true)
ignoreEditor:Hide()
local ignoreTitle = UI.Label(ignoreEditor, "不通报名单", "GameFontNormalLarge", UI.colors.accent)
ignoreTitle:SetPoint("TOPLEFT", 18, -14)
local ignoreSubtitle = UI.Label(ignoreEditor,
    "每行一个角色名（支持逗号、分号分隔）。名单内的开怪者仍会写入本地记录，但不会自动通报、弹窗或播放声音。",
    "GameFontNormalSmall", UI.colors.textDim, 440)
ignoreSubtitle:SetPoint("TOPLEFT", 18, -38)
ignoreSubtitle:SetWordWrap(true)
local ignoreEdit = UI.EditBox(ignoreEditor, "WhoAddIgnoreNames", 440, 150, true)
ignoreEdit:SetPoint("TOPLEFT", 18, -82)
ignoreEdit:SetAutoFocus(false)
local ignoreCancel = UI.Button(ignoreEditor, "取消", 92, 30, "secondary")
ignoreCancel:SetPoint("BOTTOMRIGHT", -18, 14)
local ignoreSave = UI.Button(ignoreEditor, "保存名单", 100, 30, "primary")
ignoreSave:SetPoint("RIGHT", ignoreCancel, "LEFT", -8, 0)

local function BuildIgnoredPlayersText()
    local names = {}
    for _, display in pairs(settings.ignoredPlayers or {}) do names[#names + 1] = display end
    table.sort(names)
    return table.concat(names, "\n")
end

local function ParseIgnoredPlayers(text)
    local parsed = {}
    text = tostring(text or "")
    for token in text:gmatch("[^,，;；\r\n]+") do
        local name = token:gsub("^%s+", ""):gsub("%s+$", "")
        if name ~= "" then parsed[string.lower(name)] = name end
    end
    return parsed
end

local function HideIgnoreEditor()
    ignoreEditor:Hide()
    ignoreEditor:EnableKeyboard(false)
end

local function ShowIgnoreEditor()
    ignoreEdit:SetText(BuildIgnoredPlayersText())
    ignoreEditor:Show()
    ignoreEditor:Raise()
    ignoreEditor:EnableKeyboard(true)
    if ignoreEdit.SetFocus then ignoreEdit:SetFocus() end
end

ignoreListButton:SetScript("OnClick", ShowIgnoreEditor)
ignoreListButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine("不通报名单", 1, 1, 1)
    GameTooltip:AddLine("被忽略的开怪者只写本地记录，不触发自动通报、弹窗和声音。", 1, 0.82, 0, true)
    GameTooltip:Show()
end)
ignoreListButton:SetScript("OnLeave", GameTooltip_Hide)
ignoreCancel:SetScript("OnClick", HideIgnoreEditor)
ignoreSave:SetScript("OnClick", function()
    settings.ignoredPlayers = ParseIgnoredPlayers(ignoreEdit:GetText())
    SaveSettings()
    HideIgnoreEditor()
end)
ignoreEditor:SetScript("OnKeyDown", function(_, key)
    if key == "ESCAPE" then HideIgnoreEditor() end
end)

do
    local leftTitle = UI.Label(settingsLeftCard, "通报行为", "GameFontNormalLarge", UI.colors.accent)
    leftTitle:SetPoint("TOPLEFT", 16, -14)
    local leftSubtitle = UI.Label(settingsLeftCard, "范围、自定义文本与延迟规则", "GameFontNormalSmall", UI.colors.textDim)
    leftSubtitle:SetPoint("TOPLEFT", 16, -35)
    local leftDivider = UI.Divider(settingsLeftCard)
    leftDivider:SetPoint("TOPLEFT", 16, -56)
    leftDivider:SetPoint("TOPRIGHT", -16, -56)
end

CreateSettingLabel(settingsLeftCard, "通报范围", 16, -70)

reportModeLabels = {
    all = "通报所有",
    boss = "仅通报团队 Boss",
    none = "不通报",
}

SetReportMode = function(mode)
    if mode ~= "all" and mode ~= "boss" and mode ~= "none" then return end
    if mode ~= settings.reportMode then
        pendingAnnouncements.items = {}
        pendingAnnouncements.readyAt = 0
        pendingAnnouncements.waitingCombat = false
    end
    settings.reportMode = mode
    if modeButton then
        modeButton:SetText("当前：" .. reportModeLabels[mode] .. "（点击切换）")
        modeButton:SetSelected(true)
    end
    SaveSettings()
end

modeButton = UI.Button(settingsLeftCard, "", 448, 30, "secondary")
modeButton:SetPoint("TOPLEFT", 16, -90)
modeButton:SetText("当前：" .. (reportModeLabels[settings.reportMode] or "仅通报团队 Boss") .. "（点击切换）")
modeButton:SetSelected(true)
modeButton:SetScript("OnClick", function()
    if settings.reportMode == "all" then
        SetReportMode("boss")
    elseif settings.reportMode == "boss" then
        SetReportMode("none")
    else
        SetReportMode("all")
    end
end)

CreateSettingLabel(settingsLeftCard, "文字通报模板", 16, -136)

local templatePreviewCard = UI.CreateCard(settingsLeftCard, UI.colors.panelAlt, UI.colors.border, 4)
templatePreviewCard:SetPoint("TOPLEFT", 16, -158)
templatePreviewCard:SetSize(448, 86)

local templatePreviewText = UI.Label(templatePreviewCard, "", "ChatFontNormal", UI.colors.text, 424)
templatePreviewText:SetPoint("TOPLEFT", 12, -9)
templatePreviewText:SetJustifyH("LEFT")
templatePreviewText:SetWordWrap(true)

local templatePreviewHint = UI.Label(templatePreviewCard, "", "GameFontNormalSmall", UI.colors.textDim, 424)
templatePreviewHint:SetPoint("BOTTOMLEFT", 12, 7)
templatePreviewHint:SetJustifyH("LEFT")

local templateEditButton = UI.Button(settingsLeftCard, "勾选并拖动占位符", 272, 30, "primary")
templateEditButton:SetPoint("TOPLEFT", 16, -252)
templateEditButton:SetText("勾选并拖动占位符")
templateEditButton:SetScript("OnClick", function()
    if OpenTemplateEditor then OpenTemplateEditor() end
end)

local recommendedTemplateButton = UI.Button(settingsLeftCard, "恢复推荐模板", 168, 30, "secondary")
recommendedTemplateButton:SetPoint("LEFT", templateEditButton, "RIGHT", 8, 0)
recommendedTemplateButton:SetText("恢复推荐模板")
recommendedTemplateButton:SetScript("OnClick", function()
    settings.templateLead = DEFAULT_TEMPLATE_LEAD
    settings.templateSuffix = ""
    settings.templateTokens = CopyTemplateTokens(DEFAULT_TEMPLATE_TOKENS)
    settings.templateSeparators = nil
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix)
    if SyncTemplateBuilderUI then SyncTemplateBuilderUI() end
    SaveSettings()
end)

local templateSampleRecord = {
    puller = "示例开怪者",
    npcClickerChat = "示例对话者@21:03:12（3.5秒）",
    mobDisplayName = "血领主曼多基尔",
    mobName = "血领主曼多基尔",
    bossName = "血领主曼多基尔",
    raid = "祖尔格拉布",
    action = "用 英勇打击 攻击了",
    pullTypeLabel = "技能",
    timeText = "21:03:15",
    sourceLabel = "战斗日志",
    npcID = 14988,
    distance = 18.6,
    countdownActive = true,
    countdownSeconds = 3.2,
    countdownText = "倒数 3.2 秒（DBM）",
    snapshot = { players = {} },
}
for index = 1, 25 do templateSampleRecord.snapshot.players[index] = {} end

local templateCheckboxes = {}
local templateChips = {}
local templateEditor
local templateEditorCard
local templateEditorSampleText
local templateEditorStructureText
local templateEditorStatusText
local templateOrderCard
local SetTokenSelected
local LayoutSelectedChips
local RefreshTemplateEditor

local function RefreshTemplatePreview()
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix, settings.templateSeparators)
    if templatePreviewText then
        local rendered = RenderTemplate(templateSampleRecord, settings.template)
        if rendered == "" then rendered = "（当前模板不会输出文字）" end
        templatePreviewText:SetText(rendered)
    end
    if templatePreviewHint then
        templatePreviewHint:SetText(string.format("已选 %d 个占位符 · 点击上方按钮可视化编辑",
            #settings.templateTokens))
    end
    if templateEditorSampleText then
        local rendered = RenderTemplate(templateSampleRecord, settings.template)
        if rendered == "" then rendered = "（当前模板不会输出文字）" end
        templateEditorSampleText:SetText(rendered)
    end
    if templateEditorStructureText then
        local labels = {}
        if settings.templateLead and settings.templateLead ~= "" then
            labels[#labels + 1] = settings.templateLead:gsub("%s+$", "")
        end
        for index, key in ipairs(settings.templateTokens) do
            labels[#labels + 1] = string.format("%d.%s", index, TEMPLATE_TOKEN_LABELS[key] or key)
        end
        local structure = #labels > 0 and table.concat(labels, "  →  ")
            or "尚未选择占位符"
        templateEditorStructureText:SetText("当前结构：" .. structure)
    end
    if templateEditorStatusText then
        templateEditorStatusText:SetText(string.format(
            "已选 %d / %d · 勾选后会自动保存，按住已选标签拖动即可排序",
            #settings.templateTokens, #TEMPLATE_TOKEN_DEFS))
    end
end

templateEditor = CreateFrame("Frame", "WhoAddLiteTemplateEditor", UIParent)
templateEditor:SetAllPoints(UIParent)
templateEditor:SetFrameStrata("FULLSCREEN_DIALOG")
templateEditor:SetToplevel(true)
templateEditor:EnableMouse(true)
templateEditor:Hide()

local templateEditorShade = templateEditor:CreateTexture(nil, "BACKGROUND")
templateEditorShade:SetAllPoints()
SetSolidColor(templateEditorShade, 0.015, 0.025, 0.040, 0.68)
templateEditorShade:SetAlpha(0)

templateEditorCard = UI.CreateCard(templateEditor, UI.colors.panel, UI.colors.border, 8)
templateEditorCard:SetSize(780, 580)
templateEditorCard:SetPoint("CENTER")

local templateEditorIcon = templateEditorCard:CreateTexture(nil, "ARTWORK")
templateEditorIcon:SetTexture("Interface\\AddOns\\WhoAddLite\\Media\\WhoAddIcon")
templateEditorIcon:SetSize(24, 24)
templateEditorIcon:SetPoint("TOPLEFT", 18, -16)

local templateEditorTitle = UI.Label(templateEditorCard, "文字通报模板构建器",
    "GameFontNormalLarge", UI.colors.accent)
templateEditorTitle:SetPoint("LEFT", templateEditorIcon, "RIGHT", 10, 0)

local templateEditorSubtitle = UI.Label(templateEditorCard,
    "先勾选需要的占位符，再拖动已选标签调整通报顺序；示例会实时更新",
    "GameFontNormalSmall", UI.colors.textDim)
templateEditorSubtitle:SetPoint("TOPLEFT", 54, -45)

local templateEditorClose = UI.Button(templateEditorCard, "×", 32, 30, "ghost")
templateEditorClose:SetPoint("TOPRIGHT", -16, -14)

local templateEditorDivider = UI.Divider(templateEditorCard)
templateEditorDivider:SetPoint("TOPLEFT", 18, -66)
templateEditorDivider:SetPoint("TOPRIGHT", -18, -66)

local availableTokenCard = UI.CreateCard(templateEditorCard, UI.colors.panelAlt, UI.colors.border, 6)
availableTokenCard:SetPoint("TOPLEFT", 18, -80)
availableTokenCard:SetSize(374, 228)

local availableTokenTitle = UI.Label(availableTokenCard, "可用占位符",
    "GameFontNormal", UI.colors.text)
availableTokenTitle:SetPoint("TOPLEFT", 14, -12)
local availableTokenHint = UI.Label(availableTokenCard, "勾选后加入右侧顺序",
    "GameFontNormalSmall", UI.colors.textDim)
availableTokenHint:SetPoint("TOPRIGHT", -14, -13)

templateOrderCard = UI.CreateCard(templateEditorCard, UI.colors.panelAlt, UI.colors.border, 6)
templateOrderCard:SetPoint("TOPRIGHT", -18, -80)
templateOrderCard:SetSize(374, 228)

local orderTitle = UI.Label(templateOrderCard, "通报顺序", "GameFontNormal", UI.colors.text)
orderTitle:SetPoint("TOPLEFT", 14, -12)
local orderHint = UI.Label(templateOrderCard, "按住标签拖动排序",
    "GameFontNormalSmall", UI.colors.accent)
orderHint:SetPoint("TOPRIGHT", -14, -13)

local templateSampleCard = UI.CreateCard(templateEditorCard,
    UI.colors.panelAlt, UI.colors.border, 6)
templateSampleCard:SetPoint("TOPLEFT", 18, -318)
templateSampleCard:SetSize(744, 148)

local sampleTitle = UI.Label(templateSampleCard, "实时示例",
    "GameFontNormal", UI.colors.text)
sampleTitle:SetPoint("TOPLEFT", 14, -12)
local sampleHint = UI.Label(templateSampleCard, "使用当前勾选、顺序和距离开关模拟输出",
    "GameFontNormalSmall", UI.colors.textDim)
sampleHint:SetPoint("TOPRIGHT", -14, -13)

local sampleOutputCard = UI.CreateCard(templateSampleCard,
    UI.colors.panel, UI.colors.border, 4)
sampleOutputCard:SetPoint("TOPLEFT", 14, -36)
sampleOutputCard:SetSize(716, 68)

templateEditorSampleText = UI.Label(sampleOutputCard, "",
    "ChatFontNormal", UI.colors.text, 690)
templateEditorSampleText:SetPoint("TOPLEFT", 12, -10)
templateEditorSampleText:SetJustifyH("LEFT")
templateEditorSampleText:SetWordWrap(true)

templateEditorStructureText = UI.Label(templateSampleCard, "",
    "GameFontNormalSmall", UI.colors.textDim, 716)
templateEditorStructureText:SetPoint("TOPLEFT", 14, -112)
templateEditorStructureText:SetJustifyH("LEFT")

templateEditorStatusText = UI.Label(templateEditorCard, "",
    "GameFontNormalSmall", UI.colors.textDim, 470)
templateEditorStatusText:SetPoint("TOPLEFT", 18, -476)
templateEditorStatusText:SetJustifyH("LEFT")

local templateEditorFooterDivider = UI.Divider(templateEditorCard)
templateEditorFooterDivider:SetPoint("TOPLEFT", 18, -500)
templateEditorFooterDivider:SetPoint("TOPRIGHT", -18, -500)

local clearTemplateButton = UI.Button(templateEditorCard, "清空占位符", 108, 30, "secondary")
clearTemplateButton:SetPoint("BOTTOMLEFT", 18, 16)
clearTemplateButton:SetText("清空占位符")

local recommendTemplateButton = UI.Button(templateEditorCard, "推荐顺序", 108, 30, "secondary")
recommendTemplateButton:SetPoint("LEFT", clearTemplateButton, "RIGHT", 8, 0)
recommendTemplateButton:SetText("推荐顺序")

local doneTemplateButton = UI.Button(templateEditorCard, "完成", 96, 30, "primary")
doneTemplateButton:SetPoint("BOTTOMRIGHT", -18, 16)
doneTemplateButton:SetText("完成")

local function ApplyTemplateChange(animateKey)
    settings.templateTokens = NormalizeTemplateTokens(settings.templateTokens)
    settings.templateSeparators = nil
    settings.template = BuildTemplateFromTokens(settings.templateTokens,
        settings.templateLead, settings.templateSuffix)
    RefreshTemplateEditor(animateKey)
    SaveSettings()
end

SetTokenSelected = function(key, selected)
    local tokens = settings.templateTokens
    local existing
    for index, tokenKey in ipairs(tokens) do
        if tokenKey == key then existing = index break end
    end
    if selected and not existing then
        tokens[#tokens + 1] = key
    elseif not selected and existing then
        table.remove(tokens, existing)
    else
        return
    end
    ApplyTemplateChange(selected and key or nil)
end

local function FindNearestTokenSlot(frame)
    local left, top = templateOrderCard:GetLeft(), templateOrderCard:GetTop()
    if not left or not top then return 0 end
    local centerX = (frame:GetLeft() + frame:GetRight()) / 2
    local centerY = (frame:GetTop() + frame:GetBottom()) / 2
    local bestIndex = 0
    local bestDistance = math.huge
    for index = 1, #settings.templateTokens do
        local column = (index - 1) % 2
        local row = math.floor((index - 1) / 2)
        local slotCenterX = left + 14 + column * 184 + 86
        local slotCenterY = top - 42 - row * 31 - 14
        local dx, dy = centerX - slotCenterX, centerY - slotCenterY
        local distance = dx * dx + dy * dy
        if distance < bestDistance then
            bestDistance = distance
            bestIndex = index - 1
        end
    end
    return bestIndex
end

local function FinishChipDrag(chip)
    chip:StopMovingOrSizing()
    local key = chip.tokenKey
    local oldIndex
    local tokens = settings.templateTokens
    for index, tokenKey in ipairs(tokens) do
        if tokenKey == key then oldIndex = index break end
    end
    if not oldIndex then LayoutSelectedChips() return end

    local targetIndex = FindNearestTokenSlot(chip)
    table.remove(tokens, oldIndex)
    table.insert(tokens, math.min(#tokens + 1, targetIndex + 1), key)
    ApplyTemplateChange(key)
end

LayoutSelectedChips = function()
    for _, definition in ipairs(TEMPLATE_TOKEN_DEFS) do
        local chip = templateChips[definition.key]
        if chip then chip:Hide() end
    end
    for index, key in ipairs(settings.templateTokens) do
        local chip = templateChips[key]
        if chip then
            local column = (index - 1) % 2
            local row = math.floor((index - 1) / 2)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", 14 + column * 184, -42 - row * 31)
            chip:SetText(string.format("%d  %s  {%s}", index,
                TEMPLATE_TOKEN_LABELS[key] or key, key))
            chip:Show()
        end
    end
end

RefreshTemplateEditor = function(animateKey)
    for key, checkbox in pairs(templateCheckboxes) do
        local selected = false
        for _, tokenKey in ipairs(settings.templateTokens) do
            if tokenKey == key then selected = true break end
        end
        checkbox:SetChecked(selected)
    end
    LayoutSelectedChips()
    RefreshTemplatePreview()
    local chip = animateKey and templateChips[animateKey]
    if chip and chip:IsShown() then
        UI.PlayMotion(chip, 0.35, 1, 0.94, 1, 0.16)
    end
end

for index, definition in ipairs(TEMPLATE_TOKEN_DEFS) do
    local column = (index - 1) % 2
    local row = math.floor((index - 1) / 2)
    local checkbox = UI.Checkbox(availableTokenCard,
        string.format("%s  {%s}", definition.label, definition.key), 174,
        function(self)
            SetTokenSelected(definition.key, self:GetChecked() and true or false)
        end)
    checkbox:SetPoint("TOPLEFT", 14 + column * 184, -42 - row * 31)
    templateCheckboxes[definition.key] = checkbox

    local chip = UI.Button(templateOrderCard, "", 172, 28, "secondary")
    chip.tokenKey = definition.key
    chip:SetMovable(true)
    chip:RegisterForDrag("LeftButton")
    chip:SetClampedToScreen(true)
    chip:SetScript("OnDragStart", function(self)
        self:SetAlpha(0.82)
        self:StartMoving()
    end)
    chip:SetScript("OnDragStop", function(self)
        UI.AnimateAlpha(self, 1, { duration = UI.motion.focus })
        FinishChipDrag(self)
    end)
    chip:Hide()
    templateChips[definition.key] = chip
end

clearTemplateButton:SetScript("OnClick", function()
    settings.templateTokens = {}
    ApplyTemplateChange()
end)

recommendTemplateButton:SetScript("OnClick", function()
    settings.templateLead = DEFAULT_TEMPLATE_LEAD
    settings.templateSuffix = ""
    settings.templateTokens = CopyTemplateTokens(DEFAULT_TEMPLATE_TOKENS)
    ApplyTemplateChange("puller")
end)

local function HideTemplateEditor()
    if not templateEditor:IsShown() or templateEditor._isClosing then return end
    templateEditor._isClosing = true
    templateEditor:EnableKeyboard(false)
    UI.AnimateAlpha(templateEditorShade, 0, { duration = 0.16 })
    UI.Dismiss(templateEditorCard, {
        duration = 0.22,
        scaleTo = 0.95,
        onComplete = function()
            templateEditor:Hide()
            templateEditor._isClosing = false
        end,
    })
end

templateEditorClose:SetScript("OnClick", HideTemplateEditor)
doneTemplateButton:SetScript("OnClick", HideTemplateEditor)
templateEditor:SetScript("OnKeyDown", function(_, key)
    if key == "ESCAPE" then HideTemplateEditor() end
end)

OpenTemplateEditor = function()
    RefreshTemplateEditor()
    templateEditor._isClosing = false
    templateEditorCard:Show()
    templateEditor:Show()
    templateEditor:Raise()
    templateEditor:EnableKeyboard(true)
    UI.AnimateAlpha(templateEditorShade, 1, { duration = 0.20 })
    UI.Present(templateEditorCard, {
        duration = 0.30,
        response = 0.32,
        scaleFrom = 0.94,
        alphaFrom = 0,
    })
end

SyncTemplateBuilderUI = function()
    RefreshTemplatePreview()
    if templateEditor and templateEditor:IsShown() then
        RefreshTemplateEditor()
    end
end

local delayCheck = CreateSettingCheck(settingsLeftCard, "脱战后延迟通报", 16, -296, function(checked)
    settings.delayOutOfCombat = checked
    SaveSettings()
end, 260)
delayCheck:SetChecked(settings.delayOutOfCombat)

delayEdit = UI.EditBox(settingsLeftCard, "WhoAddLiteDelayEdit", 48, 28, false)
delayEdit:SetPoint("TOPLEFT", 300, -294)
delayEdit:SetAutoFocus(false)
delayEdit:SetMaxLetters(2)
delayEdit:SetText(tostring(settings.delaySeconds))
local function CommitDelaySeconds()
    local value = math.max(1, math.min(30, tonumber(delayEdit:GetText()) or 3))
    settings.delaySeconds = value
    delayEdit:SetText(tostring(value))
    SaveSettings()
end
delayEdit:SetScript("OnEnterPressed", function(self)
    CommitDelaySeconds()
    self:ClearFocus()
end)
delayEdit:SetScript("OnEditFocusLost", function()
    CommitDelaySeconds()
end)
delayEdit:SetScript("OnEscapePressed", function(self)
    self:SetText(tostring(settings.delaySeconds))
    self:ClearFocus()
end)
local delaySuffix = UI.Label(settingsLeftCard, "秒", "GameFontNormalSmall", UI.colors.textDim)
delaySuffix:SetPoint("LEFT", delayEdit, "RIGHT", 6, 0)

local distanceCheck = CreateSettingCheck(settingsLeftCard, "通报中附加与怪物距离", 16, -330, function(checked)
    settings.includeDistance = checked
    if SyncTemplateBuilderUI then SyncTemplateBuilderUI() end
    SaveSettings()
end)
distanceCheck:SetChecked(settings.includeDistance)

local UPDATE_RELEASE_URL = "https://github.com/chenianlaocu/WhoAddLite/releases"
local checkUpdateTitle = UI.Label(settingsLeftCard, "检查更新（GitHub Releases）", "GameFontNormalSmall", UI.colors.accent)
checkUpdateTitle:SetPoint("TOPLEFT", 16, -368)
local checkUpdateBox = UI.EditBox(settingsLeftCard, "WhoAddUpdateLink", 448, 28, false)
checkUpdateBox:SetPoint("TOPLEFT", 16, -388)
checkUpdateBox:SetMaxLetters(200)
checkUpdateBox:SetText(UPDATE_RELEASE_URL)
checkUpdateBox:SetCursorPosition(0)
checkUpdateBox:SetScript("OnTextChanged", function(self)
    if self:GetText() == UPDATE_RELEASE_URL or self._resettingUpdateLink then return end
    self._resettingUpdateLink = true
    self:SetText(UPDATE_RELEASE_URL)
    self:SetCursorPosition(0)
    self._resettingUpdateLink = false
end)
checkUpdateBox:HookScript("OnEditFocusGained", function(self)
    if self.HighlightText then self:HighlightText() end
end)
checkUpdateBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
end)

do
    local rightTitle = UI.Label(settingsRightCard, "提醒方式", "GameFontNormalLarge", UI.colors.accent)
    rightTitle:SetPoint("TOPLEFT", 16, -14)
    local rightSubtitle = UI.Label(settingsRightCard, "文字、弹窗与声音可独立启用", "GameFontNormalSmall", UI.colors.textDim)
    rightSubtitle:SetPoint("TOPLEFT", 16, -35)
    local rightDivider = UI.Divider(settingsRightCard)
    rightDivider:SetPoint("TOPLEFT", 16, -56)
    rightDivider:SetPoint("TOPRIGHT", -16, -56)

    local themeTooltipActive = false
    local themeMarqueeRunning = false
    local themeMarqueeOriginalTheme
    local themeMarquee
    local themeCancelSkull
    local themeWarningOpen = false
    local themeEggClicks = {}
    local themeCharmScale = 0.78

    local function RefreshThemeTooltip()
        if not themeTooltipActive or not themeButton then return end
        GameTooltip:SetOwner(themeButton, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        local themeKey = themeMarqueeRunning and UI.currentTheme or settings.theme
        local theme = UI.themes[themeKey] or UI.themes.classic
        GameTooltip:AddLine("界面配色方案", 1, 1, 1)
        GameTooltip:AddLine("当前：" .. theme.label, 1, 0.82, 0)
        GameTooltip:AddLine("左键下一套 / 右键上一套，立即保存。", 1, 0.82, 0, true)
        local names = {}
        for _, key in ipairs(UI.themeOrder) do
            names[#names + 1] = UI.themes[key].label
        end
        GameTooltip:AddLine("可选：" .. table.concat(names, " / "), 1, 0.82, 0, true)
        GameTooltip:Show()
    end

    themeButton = UI.Button(settingsLeftCard, "", 132, 24, "secondary")
    themeButton:SetPoint("TOPRIGHT", -16, -10)
    themeButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    SyncThemeButton = function()
        local themeKey = themeMarqueeRunning and UI.currentTheme or settings.theme
        local theme = UI.themes[themeKey] or UI.themes.classic
        themeButton:SetText("配色：" .. theme.label)
        if SyncThemeCharm then SyncThemeCharm(true) end
    end

    local function EnsureThemeMarquee()
        if themeMarquee then return themeMarquee end
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:SetSize(1000, 340)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        frame:EnableMouse(false)
        frame:Hide()

        local fontPath = GameFontNormalLarge and GameFontNormalLarge:GetFont()
        if type(fontPath) ~= "string" or fontPath == "" then
            fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
        end
        local neonColors = {
            { 1.00, 0.34, 0.82 }, { 0.30, 0.94, 1.00 },
            { 1.00, 0.78, 0.34 }, { 1.00, 0.26, 0.46 },
            { 0.42, 0.94, 1.00 }, { 1.00, 0.45, 0.34 },
            { 0.76, 0.58, 1.00 }, { 0.45, 1.00, 0.72 },
            { 0.58, 0.82, 1.00 }, { 1.00, 0.66, 0.84 },
        }
        local lines = {
            { "ＮＥＲＶ　／　人類補完計画　／　ＨＵＭＡＮ　ＩＮＳＴＲＵＭＥＮＴＡＬＩＴＹ", 30 },
            { "第壱話　使徒、襲来　／　ＡＮＧＥＬ　ＡＴＴＡＣＫ", 26 },
            { "残酷な天使のテーゼ　／　ＴＨＥ　ＴＨＥＳＩＳ", 28 },
            { "初号機、暴走　／　ＢＥＲＳＥＲＫ　ＭＯＤＥ", 32 },
            { "綾波レイ　／　ＡＹＡＮＡＭＩ　ＲＥＩ　／　零号機", 26 },
            { "惣流・アスカ・ラングレー　／　ＥＶＡＮＧＥＬＩＯＮ　ＵＮＩＴ－０２", 28 },
            { "渚カヲル　／　ＫＡＷＯＲＵ　ＮＡＧＩＳＡ", 28 },
            { "碇シンジ　／　ＥＮＴＲＹ　ＰＬＵＧ　ＳＹＮＣ　４００％", 28 },
            { "Ａ．Ｔ．フィールド全開　／　絶対領域　／　ＡＴ　ＦＩＥＬＤ", 30 },
            { "ＭＡＧＩ　ＳＹＳＴＥＭ　／　赤木リツコ　／　ＥＰＩＳＯＤＥ　０１", 26 },
            { "ＤＩＲＡＣ　ＳＥＡ　／　生命の樹　／　ＬＯＮＧＩＮＵＳ", 28 },
            { "第弐話　見知らぬ、天井　／　ＡＮＧＥＬ　ＡＴＴＡＣＫ　ＴＯＫＹＯ－３", 30 },
            { "屋島作戦　／　陽電子砲　／　ＰＯＳＩＴＲＯＮ　ＲＩＦＬＥ", 28 },
            { "第五使徒　ラミエル　／　ＲＡＭＩＥＬ　／　八面体", 30 },
            { "第六使徒　ガギエル　／　ＧＡＧＨＩＥＬ　／　魚型使徒", 26 },
            { "第十四使徒　ゼルエル　／　ＺＥＲＵＥＬ　／　最強の使徒", 30 },
            { "人類補完計画　／　ＴＨＩＲＤ　ＩＭＰＡＣＴ　／　ＬＣＬ", 28 },
            { "ネルフ本部　／　ＧＥＯＦＲＯＮＴ　／　ＮＥＲＶ　ＨＱ", 30 },
            { "第弐新東京市　／　ＴＯＫＹＯ－３　／　特務機関", 26 },
            { "朗基努斯の槍　／　ＳＰＥＡＲ　ＯＦ　ＬＯＮＧＩＮＵＳ", 30 },
            { "葛城ミサト　／　ＯＰＥＲＡＴＩＯＮ　ＹＡＳＨＩＭＡ", 28 },
            { "赤木リツコ　／　ＡＫＡＧＩ　ＲＩＴＳＵＫＯ　／　ＭＡＧＩ－０１", 26 },
            { "碇ゲンドウ　／　ＩＫＡＲＩ　ＧＥＮＤＯ　／　ＨＵＭＡＮ　ＰＲＯＪＥＣＴ", 28 },
            { "惣流・アスカ　／　ＴＨＥ　ＢＥＡＳＴ　／　ＥＶＡ－０２", 28 },
            { "第弐形態　／　ＥＶＡ－０１　／　暴走", 32 },
            { "フラクタル　／　ＦＲＡＣＴＡＬ　／　ＡＢＳＯＬＵＴＥ　ＴＥＲＲＯＲ　ＦＩＥＬＤ", 28 },
            { "魂の座　／　ＳＯＵＬ　ＣＨＡＭＢＥＲ　／　ＣＯＲＥ", 26 },
            { "使徒、来襲　／　ＡＮＧＥＬＳ　／　第三次接触", 30 },
        }
        local definitions = {}
        for index, entry in ipairs(lines) do
            definitions[index] = {
                text = entry[1],
                size = entry[2],
                speed = 190 + ((index * 37) % 125),
                color = neonColors[((index - 1) % #neonColors) + 1],
                wobble = 3 + (index % 3),
                wobbleSpeed = 2.1 + ((index % 5) * 0.23),
            }
        end
        local rows = {}
        for index = 1, 8 do
            local row = CreateFrame("Frame", nil, frame)
            row:SetSize(20, 20)
            row:SetFrameLevel(frame:GetFrameLevel() + 4)
            local cyan = row:CreateFontString(nil, "OVERLAY")
            local magenta = row:CreateFontString(nil, "OVERLAY")
            local main = row:CreateFontString(nil, "OVERLAY")
            for _, layer in ipairs({ cyan, magenta, main }) do
                layer:SetFont(fontPath, 28, "OUTLINE")
            end
            cyan:SetPoint("CENTER", -3, 0)
            magenta:SetPoint("CENTER", 3, 0)
            main:SetPoint("CENTER", 0, 0)
            cyan:SetTextColor(0.12, 0.92, 1.00, 0.78)
            magenta:SetTextColor(1.00, 0.12, 0.68, 0.78)
            rows[index] = {
                frame = row,
                cyan = cyan,
                magenta = magenta,
                main = main,
                fontPath = fontPath,
                width = 360,
                x = 0,
                y = 0,
            }
        end
        local characterCell = 3
        local pixelTokens = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

        WhoAdd.DrawPixelSprite = function(sprite, definition, cell)
            local palette = definition.palette or {}
            local tokenLookup = {}
            for index = 1, #pixelTokens do
                tokenLookup[pixelTokens:sub(index, index)] = palette[index]
            end
            for rowIndex, row in ipairs(definition.rows or {}) do
                local column = 1
                while column <= #row do
                    local token = row:sub(column, column)
                    local last = column
                    while last < #row and row:sub(last + 1, last + 1) == token do
                        last = last + 1
                    end
                    local color = token ~= "." and tokenLookup[token] or nil
                    if color then
                        local texture = sprite:CreateTexture(nil, "ARTWORK")
                        SetSolidColor(texture, color[1], color[2], color[3], color[4] or 1)
                        texture:SetPoint("TOPLEFT", (column - 1) * cell, -(rowIndex - 1) * cell)
                        texture:SetSize((last - column + 1) * cell, cell)
                    end
                    column = last + 1
                end
            end
        end

        WhoAdd.BuildPixelSprite = function(parent, definition, scale, point, relativePoint, x, y, levelOffset)
            local width = definition and tonumber(definition.width) or 54
            local height = definition and tonumber(definition.height) or 52
            local sprite = CreateFrame("Frame", nil, parent)
            sprite:SetSize(width * characterCell, height * characterCell)
            sprite:SetPoint(point or "CENTER", parent, relativePoint or point or "CENTER", x or 0, y or 0)
            sprite:SetFrameLevel(parent:GetFrameLevel() + (levelOffset or 20))
            sprite:EnableMouse(false)
            sprite:SetAlpha(0)
            sprite:SetScale(scale or 1)
            sprite:Hide()
            if definition then
                WhoAdd.DrawPixelSprite(sprite, definition, characterCell)
            end
            return sprite
        end

        local function BuildCharacterSprite(key, parent)
            local definition = type(WhoAddChibiSprites) == "table" and WhoAddChibiSprites[key] or nil
            return WhoAdd.BuildPixelSprite(parent or listFrame, definition, themeCharmScale,
                "BOTTOM", "TOPLEFT", 480, -14, 20)
        end

        local characters = {}
        for _, key in ipairs({ "crimson", "violet", "ice" }) do
            characters[key] = BuildCharacterSprite(key)
        end
        themeMarquee = {
            frame = frame,
            rows = rows,
            definitions = definitions,
            characters = characters,
            elapsed = 0,
            themeTimer = 0,
            themeInterval = 0.38,
            themeIndex = 1,
        }
        UI.themeMarquee = themeMarquee
        return themeMarquee
    end

    local function EnsureThemeCancelSkull()
        if themeCancelSkull then return themeCancelSkull end
        local cell = 10
        local rows = {
            "........#####........",
            "......#########......",
            "....#############....",
            "...###############...",
            "..#################..",
            ".###################.",
            ".###################.",
            "###OOOOOO###OOOOOO###",
            "##OOOOOOOO#OOOOOOOO##",
            "##OOCCOOOO#OOOOCCOO##",
            "##OOCCOOOO#OOOOCCOO##",
            "###OOOOOO###OOOOOO###",
            "##########O##########",
            "#########OOO#########",
            "#########O#O#########",
            "....#############....",
            "....###.#.#.#.###....",
        }
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetSize(#rows[1] * cell, #rows * cell)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        frame:SetFrameStrata("FULLSCREEN_DIALOG")
        frame:EnableMouse(false)
        frame:SetAlpha(0)
        frame:Hide()

        local palette = {
            ["#"] = { 0.98, 0.96, 0.90, 1.00 },
            O = { 0.025, 0.035, 0.055, 1.00 },
            C = { 0.28, 0.92, 1.00, 1.00 },
        }
        local function AddRun(character, firstColumn, count, rowIndex, shadow)
            local texture = frame:CreateTexture(nil, shadow and "BACKGROUND" or "ARTWORK")
            if shadow then
                SetSolidColor(texture, 0.015, 0.020, 0.035, 0.86)
            else
                local color = palette[character]
                SetSolidColor(texture, color[1], color[2], color[3], color[4])
            end
            local offset = shadow and 6 or 0
            texture:SetPoint("TOPLEFT", (firstColumn - 1) * cell + offset,
                -(rowIndex - 1) * cell - offset)
            texture:SetSize(count * cell + (shadow and 1 or 0), cell + (shadow and 1 or 0))
        end
        for rowIndex, row in ipairs(rows) do
            local column = 1
            while column <= #row do
                local character = row:sub(column, column)
                local last = column
                while last < #row and row:sub(last + 1, last + 1) == character do
                    last = last + 1
                end
                if character ~= "." then
                    local count = last - column + 1
                    AddRun(character, column, count, rowIndex, true)
                    AddRun(character, column, count, rowIndex, false)
                end
                column = last + 1
            end
        end
        themeCancelSkull = { frame = frame }
        UI.themeCancelSkull = themeCancelSkull
        return themeCancelSkull
    end

    local function HideThemeCancelSkull()
        if not themeCancelSkull or not themeCancelSkull.frame then return end
        themeCancelSkull.frame:SetScript("OnUpdate", nil)
        themeCancelSkull.frame:SetAlpha(0)
        themeCancelSkull.frame:SetScale(1)
        themeCancelSkull.frame:Hide()
    end

    local function ShowThemeCancelSkull()
        local skull = EnsureThemeCancelSkull()
        local frame = skull.frame
        frame:SetScript("OnUpdate", nil)
        frame.elapsed = 0
        frame:SetScale(1)
        frame:SetAlpha(1)
        frame:Show()
        frame:Raise()
        frame:SetScript("OnUpdate", function(self, elapsed)
            elapsed = math.max(0, math.min(0.1, tonumber(elapsed) or (1 / 60)))
            self.elapsed = (self.elapsed or 0) + elapsed
            if self.elapsed >= 3 then
                self:SetScript("OnUpdate", nil)
                self:SetAlpha(0)
                self:SetScale(1)
                self:Hide()
                return
            end
            local bright = math.floor(self.elapsed / 0.16) % 2 == 0
            self:SetAlpha(bright and 1 or 0.10)
            self:SetScale(bright and 1.025 or 0.985)
        end)
    end

    local function StopThemeMarquee()
        themeMarqueeRunning = false
        local state = themeMarquee
        if state and state.frame then
            state.frame:SetScript("OnUpdate", nil)
            state.frame:Hide()
        end
        local restoreTheme = themeMarqueeOriginalTheme or settings.theme
        themeMarqueeOriginalTheme = nil
        if UI.currentTheme ~= restoreTheme then
            UI.ApplyTheme(restoreTheme, true, false)
        end
        SyncThemeButton()
        RefreshThemeTooltip()
        ShowThemeCancelSkull()
    end

    local function SyncCharmSet(sprites, activeKey, animate, scale)
        if not sprites then return end
        for key, sprite in pairs(sprites) do
            if key == activeKey then
                if not sprite:IsShown() then
                    sprite:Show()
                    if animate and UI.PlayMotion then
                        UI.PlayMotion(sprite, 0, 1, scale * 0.80, scale, 0.24, {
                            response = UI.motion.present.response,
                            damping = UI.motion.present.damping,
                        })
                    else
                        sprite:SetAlpha(1)
                        sprite:SetScale(scale)
                    end
                end
            else
                if UI.CancelMotion then UI.CancelMotion(sprite) end
                sprite:Hide()
                sprite:SetAlpha(0)
                sprite:SetScale(scale)
            end
        end
    end

    SyncThemeCharm = function(animate)
        local allowed = type(WhoAddDB) == "table" and WhoAddDB.easterEggConsent == true
        local activeKey = allowed and UI.currentTheme or nil
        if activeKey ~= "crimson" and activeKey ~= "violet" and activeKey ~= "ice" then
            activeKey = nil
        end
        local state = themeMarquee
        if activeKey and not state and listFrame then
            state = EnsureThemeMarquee()
        end
        if state and state.characters then
            SyncCharmSet(state.characters, activeKey, animate, themeCharmScale)
        end
    end
    WhoAdd.SyncThemeCharm = SyncThemeCharm

    local function SyncThemeCharacters(state, animate)
        if not state or not state.characters then return end
        if SyncThemeCharm then SyncThemeCharm(animate) end
    end

    local function UpdateThemeMarquee(self, elapsed)
        local state = themeMarquee
        if not themeMarqueeRunning or not state then return end
        elapsed = math.max(0, math.min(0.1, tonumber(elapsed) or (1 / 60)))
        state.elapsed = state.elapsed + elapsed
        local now = state.elapsed
        local fadeIn = math.min(1, now / 0.18)
        self:SetAlpha(fadeIn)

        state.themeTimer = state.themeTimer + elapsed
        if state.themeTimer >= state.themeInterval then
            state.themeTimer = 0
            state.themeIndex = (state.themeIndex % #UI.themeOrder) + 1
            UI.ApplyTheme(UI.themeOrder[state.themeIndex], true, false)
            SyncThemeButton()
            RefreshThemeTooltip()
            SyncThemeCharacters(state, true)
        end

        local width = self:GetWidth() or 1000
        for index, row in ipairs(state.rows) do
            local definition = row.definition
            row.x = row.x - definition.speed * elapsed
            local outer = width / 2 + row.width / 2 + 70
            if row.x < -outer then row.x = outer end
            local wobble = math.sin(now * definition.wobbleSpeed + index * 1.37) * definition.wobble
            row.frame:SetPoint("CENTER", self, "CENTER", row.x, row.y + wobble)
            local jitter = math.sin(now * 20 + index * 2.1) * 1.8
            row.cyan:ClearAllPoints()
            row.cyan:SetPoint("CENTER", -3 + jitter, 0)
            row.magenta:ClearAllPoints()
            row.magenta:SetPoint("CENTER", 3 - jitter, 0)
        end
    end

    local function StartThemeMarquee()
        themeMarqueeOriginalTheme = settings.theme
        themeMarqueeRunning = true
        themeEggClicks = {}
        HideThemeCancelSkull()
        local state = EnsureThemeMarquee()
        local screenWidth = UIParent:GetWidth() or 1920
        local width = math.max(620, math.min(1200, screenWidth - 100))
        state.frame:SetSize(width, 460)
        state.frame:ClearAllPoints()
        state.frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        state.frame:SetAlpha(0)
        state.frame:Show()
        state.frame:Raise()
        state.elapsed = 0
        state.themeTimer = 0
        state.themeInterval = 0.38
        state.themeIndex = 1
        for index, key in ipairs(UI.themeOrder) do
            if key == UI.currentTheme then state.themeIndex = index break end
        end
        local drawOrder = {}
        for index = 1, #state.definitions do drawOrder[index] = index end
        for index = #drawOrder, 2, -1 do
            local swapIndex = math.random(index)
            drawOrder[index], drawOrder[swapIndex] = drawOrder[swapIndex], drawOrder[index]
        end
        for index, row in ipairs(state.rows) do
            local definition = state.definitions[drawOrder[index]]
            row.definition = definition
            for _, layer in ipairs({ row.cyan, row.magenta, row.main }) do
                layer:SetFont(row.fontPath, definition.size, "OUTLINE")
                layer:SetText(definition.text)
            end
            row.main:SetTextColor(definition.color[1], definition.color[2],
                definition.color[3], 1)
            local measured = row.main.GetStringWidth and row.main:GetStringWidth() or 360
            if type(measured) ~= "number" or measured <= 0 then measured = 360 end
            row.width = measured
            row.y = 180 - (index - 1) * 51 + math.random(-6, 6)
            row.x = width * 0.40 + 120 - (index - 1) * (width * 0.07)
                + math.random(-35, 35)
            row.frame:SetPoint("CENTER", state.frame, "CENTER", row.x, row.y)
        end
        SyncThemeCharacters(state, false)
        state.frame:SetScript("OnUpdate", UpdateThemeMarquee)
        SyncThemeButton()
        RefreshThemeTooltip()
        return true
    end

    local function RegisterThemeEggClick()
        local now = GetTime()
        for index = #themeEggClicks, 1, -1 do
            if now - themeEggClicks[index] > 2.2 then
                table.remove(themeEggClicks, index)
            end
        end
        themeEggClicks[#themeEggClicks + 1] = now
        if #themeEggClicks >= 6 then
            themeEggClicks = {}
            return true
        end
        return false
    end

    local function RequestThemeMarquee()
        local consent
        if type(WhoAddDB) == "table" then
            consent = WhoAddDB.easterEggConsent
        end
        if consent == true then
            StartThemeMarquee()
            return
        end
        if themeWarningOpen then return end
        local function SaveConsent(value)
            if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
            WhoAddDB.easterEggConsent = value == true and true or nil
            if WhoAdd.Runtime and WhoAdd.Runtime.SaveSettings then
                pcall(WhoAdd.Runtime.SaveSettings, true)
            end
        end
        themeWarningOpen = true
        UI.ShowConfirm(
            "光敏性癫痫警告",
            "接下来可能出现快速闪烁、颜色切换与滚动画面，可能诱发光敏性癫痫发作。如您或同看者曾有癫痫、光敏反应或类似病史，请选择“不要显示”。选择“不要显示”仅跳过本次，下次触发时仍会再次询问；只有选择“我已知情并继续”后才会永久记住授权。",
            "我已知情并继续",
            function()
                themeWarningOpen = false
                SaveConsent(true)
                StartThemeMarquee()
            end,
            false,
            function()
                themeWarningOpen = false
                SaveConsent(false)
            end,
            "不要显示")
    end

    themeButton:SetScript("OnClick", function(_, button)
        if themeMarqueeRunning then
            if RegisterThemeEggClick() then StopThemeMarquee() end
            return
        end
        local index = 1
        for i, key in ipairs(UI.themeOrder) do
            if key == settings.theme then index = i break end
        end
        local step = button == "RightButton" and -1 or 1
        local nextIndex = ((index - 1 + step) % #UI.themeOrder) + 1
        local nextKey = UI.themeOrder[nextIndex]
        if WhoAdd.SetTheme then
            WhoAdd.SetTheme(nextKey)
        else
            settings.theme = UI.ApplyTheme(nextKey, true, true)
            SaveSettings()
        end
        SyncThemeButton()
        RefreshThemeTooltip()
        if RegisterThemeEggClick() then RequestThemeMarquee() end
    end)
    themeButton:SetScript("OnEnter", function()
        themeTooltipActive = true
        RefreshThemeTooltip()
    end)
    themeButton:SetScript("OnLeave", function()
        themeTooltipActive = false
        GameTooltip_Hide()
    end)
    SyncThemeButton()
end

CreateSettingLabel(settingsRightCard, "通报方式（可多选）", 16, -70)
local textCheck = CreateSettingCheck(settingsRightCard, "文字通报", 16, -94, function(checked)
    settings.textEnabled = checked
    if not checked then
        pendingAnnouncements.items = {}
        pendingAnnouncements.readyAt = 0
        pendingAnnouncements.nextSendAt = 0
        pendingAnnouncements.waitingCombat = false
    end
    SaveSettings()
end)
textCheck:SetChecked(settings.textEnabled)

local popupCheck = CreateSettingCheck(settingsRightCard, "弹窗通报", 16, -126, function(checked)
    settings.popupEnabled = checked
    SaveSettings()
end)
popupCheck:SetChecked(settings.popupEnabled)

local popupScaleValue
local function ChangePopupScale(delta)
    local current = tonumber(settings.popupScale) or 1
    settings.popupScale = math.max(0.7, math.min(1.5, current + (tonumber(delta) or 0)))
    if popupScaleValue then
        popupScaleValue:SetText(string.format("%d%%", math.floor(settings.popupScale * 100 + 0.5)))
    end
    if popup and popup:IsShown() then
        popup:SetScale(settings.popupScale)
    end
    SaveSettings()
end

local popupScaleLabel = UI.Label(settingsRightCard, "弹窗缩放",
    "GameFontNormalSmall", UI.colors.textDim)
popupScaleLabel:SetPoint("TOPLEFT", 16, -158)
local popupScaleMinus = UI.Button(settingsRightCard, "−", 34, 28, "secondary")
popupScaleMinus:SetPoint("TOPLEFT", 124, -152)
popupScaleMinus:SetScript("OnClick", function() ChangePopupScale(-0.05) end)
popupScaleValue = UI.Label(settingsRightCard, "100%", "GameFontNormalSmall", UI.colors.text, 56)
popupScaleValue:SetPoint("LEFT", popupScaleMinus, "RIGHT", 8, 0)
popupScaleValue:SetJustifyH("CENTER")
popupScaleValue:SetText(string.format("%d%%",
    math.floor((tonumber(settings.popupScale) or 1) * 100 + 0.5)))
local popupScalePlus = UI.Button(settingsRightCard, "+", 34, 28, "secondary")
popupScalePlus:SetPoint("LEFT", popupScaleValue, "RIGHT", 8, 0)
popupScalePlus:SetScript("OnClick", function() ChangePopupScale(0.05) end)

local soundCheck = CreateSettingCheck(settingsRightCard, "开怪声音提醒", 16, -192, function(checked)
    settings.soundEnabled = checked
    SaveSettings()
end)
soundCheck:SetChecked(settings.soundEnabled)

do
    local soundInfo = UI.Label(settingsRightCard,
        "默认音效：SOUNDKIT.IG_MAINMENU_OPEN", "GameFontNormalSmall", UI.colors.textDim, 376)
    soundInfo:SetPoint("TOPLEFT", 16, -224)
    soundInfo:SetJustifyH("LEFT")
    soundInfo:SetWordWrap(true)

    local testSoundBtn = UI.Button(settingsRightCard, "测试声音", 116, 30, "secondary")
    testSoundBtn:SetPoint("TOPLEFT", 16, -248)
    testSoundBtn:SetText("测试声音")
    testSoundBtn:SetScript("OnClick", function()
        PlayAlertSound(true)
    end)

    local testPopupBtn = UI.Button(settingsRightCard, "测试弹窗", 116, 30, "secondary")
    testPopupBtn:SetPoint("LEFT", testSoundBtn, "RIGHT", 8, 0)
    testPopupBtn:SetText("测试弹窗")
    testPopupBtn:SetScript("OnClick", function()
        local testRecord = selectedRecord or {
            puller = UnitName("player") or "测试玩家",
            mobDisplayName = "测试首领",
            mobName = "测试首领",
            action = "触发了",
            bossName = "WhoAdd 测试",
            sourceLabel = "本地测试",
            role = "boss",
            distance = 18.6,
            timeText = date("%H:%M:%S"),
        }
        ShowPullPopup(testRecord, true)
        PlayAlertSound(true)
    end)

    mainScaleButton = UI.Button(settingsRightCard, "", 94, 30, "secondary")
    mainScaleButton:SetPoint("TOPLEFT", 264, -248)
    local function RefreshMainScaleButton()
        mainScaleButton:SetText(string.format("界面%d%%", math.floor((tonumber(settings.uiScale) or 1) * 100 + 0.5)))
    end
    mainScaleButton:SetScript("OnClick", function()
        local options = { 0.85, 0.90, 1.00, 1.10 }
        local current = tonumber(settings.uiScale) or 1
        local nextScale = options[1]
        for index = 1, #options do
            if math.abs(options[index] - current) < 0.001 then
                nextScale = options[(index % #options) + 1]
                break
            end
        end
        settings.uiScale = nextScale
        if listFrame then listFrame:SetScale(nextScale) end
        RefreshMainScaleButton()
        SaveSettings()
    end)
    SyncMainScaleButton = RefreshMainScaleButton
    RefreshMainScaleButton()
end

do
    local actionDivider = UI.Divider(settingsRightCard)
    actionDivider:SetPoint("TOPLEFT", 16, -290)
    actionDivider:SetPoint("TOPRIGHT", -16, -290)

    local saveBtn = UI.Button(settingsRightCard, "立即保存", 116, 32, "primary")
    saveBtn:SetPoint("TOPLEFT", 16, -304)
    saveBtn:SetText("立即保存")
    saveBtn:SetScript("OnClick", function()
        SaveSettings()
        print(UI.hex.accent .. "[WhoAdd Lite]|r 设置已写入 WhoAddDB")
    end)

    local resetBtn = UI.Button(settingsRightCard, "恢复默认", 106, 32, "secondary")
    resetBtn:SetPoint("LEFT", saveBtn, "RIGHT", 8, 0)
    resetBtn:SetText("恢复默认")
    resetBtn:SetScript("OnClick", function()
        if UI.ShowConfirm then
            UI.ShowConfirm("恢复默认设置",
                "将通报范围、模板、延迟、声音、弹窗与距离设置恢复为默认值。",
                "恢复", function()
                    if ResetWhoAddSettings then ResetWhoAddSettings() end
                end, false)
        elseif StaticPopup_Show then
            StaticPopup_Show("WHOADDLITE_RESET_SETTINGS")
        end
    end)
end

settingsStatus = UI.Label(settingsRightCard, "", "GameFontNormalSmall", UI.colors.success, 376)
settingsStatus:SetPoint("TOPLEFT", 16, -346)
settingsStatus:SetJustifyH("LEFT")
settingsStatus:SetText(UI.hex.success .. "所有设置修改后即时保存|r")

local settingsNote = UI.Label(settingsRightCard, "", "GameFontNormalSmall", UI.colors.textDim, 376)
settingsNote:SetPoint("TOPLEFT", 16, -372)
settingsNote:SetJustifyH("LEFT")
settingsNote:SetWordWrap(true)
settingsNote:SetText("说明：文字通报与弹窗通报可分别勾选；脱战延迟只影响文字通报，弹窗和声音会在确认开怪时立即触发。")

local creditsDivider = UI.Divider(settingsLeftCard)
creditsDivider:SetPoint("TOPLEFT", 16, -368)
creditsDivider:SetPoint("TOPRIGHT", -16, -368)

local creditsTitle = UI.Label(settingsLeftCard, "插件信息", "GameFontNormal", UI.colors.accent)
creditsTitle:SetPoint("TOPLEFT", 16, -386)

local creditsText = UI.Label(settingsLeftCard, "", "GameFontNormalSmall", UI.colors.textDim, 448)
creditsText:SetPoint("TOPLEFT", 16, -410)
creditsText:SetJustifyH("LEFT")
creditsText:SetWordWrap(true)
creditsText:SetText("原版插件 WhoAdd 首拉原版作者：甜甜哥不口胡-时光VI\n" ..
    "增强版作者：陳年老醋-时光VI <肯瑞托>公会")

SyncSettingsUI = function()
    if modeButton then
        modeButton:SetText("当前：" .. (reportModeLabels[settings.reportMode] or "仅通报团队 Boss") .. "（点击切换）")
        modeButton:SetSelected(true)
    end
    if SyncTemplateBuilderUI then SyncTemplateBuilderUI() end
    delayCheck:SetChecked(settings.delayOutOfCombat)
    delayEdit:SetText(tostring(settings.delaySeconds))
    distanceCheck:SetChecked(settings.includeDistance)
    textCheck:SetChecked(settings.textEnabled)
    popupCheck:SetChecked(settings.popupEnabled)
    if popupScaleValue then
        popupScaleValue:SetText(string.format("%d%%",
            math.floor((tonumber(settings.popupScale) or 1) * 100 + 0.5)))
    end
    if SyncMainScaleButton then SyncMainScaleButton() end
    if SyncThemeButton then SyncThemeButton() end
    soundCheck:SetChecked(settings.soundEnabled)
end
end

-- Boss 资料页
do
local bossesPage = pages[3]

local bossCard = UI.CreateCard(bossesPage, UI.colors.panel, UI.colors.border)
bossCard:SetAllPoints()

local bossTitle = UI.Label(bossCard, "Boss 资料库", "GameFontNormalLarge", UI.colors.accent)
bossTitle:SetPoint("TOPLEFT", 16, -14)

local bossSubtitle = UI.Label(bossCard, "首领本体、关联小怪、开怪 NPC 与动态遭遇规则",
    "GameFontNormalSmall", UI.colors.textDim)
bossSubtitle:SetPoint("TOPLEFT", 16, -35)

local bossBadge = UI.Label(bossCard, "WOTLK RAID DATA", "GameFontNormalSmall", UI.colors.accent)
bossBadge:SetPoint("TOPRIGHT", -16, -16)
bossBadge:SetJustifyH("RIGHT")
bossBadge:Hide()

local bossScroll = UI.CreateScroll(bossCard, "WhoAddLiteBossScroll")
bossScroll:SetPoint("TOPLEFT", 16, -92)
bossScroll:SetPoint("BOTTOMRIGHT", -18, -12)

local bossContent = CreateFrame("Frame", nil, bossScroll)
bossContent:SetSize(836, 400)
bossScroll:SetScrollChild(bossContent)

local bossSearch = ""
local bossSearchBox
local bossCollapsed = {}
local bossHeaderPool = {}
local bossLinePool = {}

local function FormatIdList(ids, limit)
    if not ids or #ids == 0 then return "无" end
    local parts = {}
    local count = math.min(#ids, limit or 8)
    for i = 1, count do parts[#parts + 1] = tostring(ids[i]) end
    if #ids > count then parts[#parts + 1] = "…" end
    return table.concat(parts, ", ")
end

bossSearchBox = UI.EditBox(bossCard, "WhoAddBossSearchBox", 190, 27)
bossSearchBox:SetPoint("TOPRIGHT", -76, -10)
if bossSearchBox.SetMaxLetters then bossSearchBox:SetMaxLetters(60) end
bossSearchBox:HookScript("OnTextChanged", function(self)
    bossSearch = tostring(self:GetText() or "")
    if RefreshBossList then RefreshBossList() end
end)
bossSearchBox:HookScript("OnEscapePressed", function(self)
    self:SetText("")
    self:ClearFocus()
end)
bossSearchBox:HookScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if RefreshBossList then RefreshBossList() end
end)
local bossClearSearch = UI.Button(bossCard, "清除", 56, 27, "ghost")
bossClearSearch:SetPoint("TOPRIGHT", -16, -10)
bossClearSearch:SetScript("OnClick", function()
    bossSearchBox:SetText("")
    bossSearchBox:ClearFocus()
end)

local function BossMatchesSearch(raid, boss, keyword)
    if keyword == "" then return true end
    local parts = { raid or "", boss.name or "", tostring(boss.raid or "") }
    for _, id in ipairs(boss.ids or {}) do parts[#parts + 1] = tostring(id) end
    for _, id in ipairs(boss.adds or {}) do parts[#parts + 1] = tostring(id) end
    for _, npcId in ipairs(boss.openings or {}) do
        parts[#parts + 1] = tostring(npcId)
        local dialogue = DIALOGUE_NPCS[npcId]
        if dialogue then parts[#parts + 1] = tostring(dialogue.name or "") end
        if OPENING_NAME_OVERRIDES[npcId] then
            parts[#parts + 1] = tostring(OPENING_NAME_OVERRIDES[npcId])
        end
    end
    if boss.dynamic then parts[#parts + 1] = "动态识别" end
    return table.concat(parts, " "):lower():find(keyword, 1, true) ~= nil
end

local function AcquireBossHeader(index)
    local header = bossHeaderPool[index]
    if not header then
        header = UI.Button(bossContent, "", 820, 26, "secondary")
        header:SetScript("OnClick", function(self)
            local raid = self.raidKey
            if not raid then return end
            bossCollapsed[raid] = not bossCollapsed[raid]
            if RefreshBossList then RefreshBossList() end
        end)
        bossHeaderPool[index] = header
    end
    return header
end

local function AcquireBossLine(index)
    local label = bossLinePool[index]
    if not label then
        label = UI.Label(bossContent, "", "ChatFontNormal", UI.colors.text, 816)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(true)
        bossLinePool[index] = label
    end
    return label
end

RefreshBossList = function()
    local keyword = bossSearch:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    local grouped = {}
    local raidOrder = {}
    for _, raid in ipairs(RAID_ORDER) do grouped[raid] = {}; raidOrder[#raidOrder + 1] = raid end
    for _, boss in ipairs(BOSS_LIST) do
        local raid = boss.raid or "其他"
        if not grouped[raid] then grouped[raid] = {}; raidOrder[#raidOrder + 1] = raid end
        grouped[raid][#grouped[raid] + 1] = boss
    end

    local headerIndex, lineIndex, y = 0, 0, 4
    for _, raid in ipairs(raidOrder) do
        local matches = {}
        for _, boss in ipairs(grouped[raid] or {}) do
            if BossMatchesSearch(raid, boss, keyword) then matches[#matches + 1] = boss end
        end
        if #matches > 0 then
            headerIndex = headerIndex + 1
            local header = AcquireBossHeader(headerIndex)
            header.raidKey = raid
            local collapsed = bossCollapsed[raid] and true or false
            header:SetText(string.format("%s %s (%d)", collapsed and "▶" or "▼", raid, #matches))
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", 4, -y)
            header:Show()
            y = y + 30
            if not collapsed then
                for _, boss in ipairs(matches) do
                    local lines = {}
                    local special = boss.dynamic and "  " .. UI.hex.dim .. "动态识别|r" or ""
                    lines[#lines + 1] = string.format("%s%s|r%s  %sNPC: %s|r",
                        UI.hex.text, boss.name, special, UI.hex.dim, FormatIdList(boss.ids, 8))
                    if boss.adds and #boss.adds > 0 then
                        lines[#lines + 1] = string.format("  %s关联小怪|r: %s%s|r",
                            UI.hex.warning, UI.hex.dim, FormatIdList(boss.adds, 10))
                    end
                    if boss.openings and #boss.openings > 0 then
                        local labels = {}
                        for _, npcId in ipairs(boss.openings) do
                            local dialogue = DIALOGUE_NPCS[npcId]
                            local npcName = dialogue and dialogue.name or OPENING_NAME_OVERRIDES[npcId]
                            if npcName then
                                local suffix = dialogue and ("·" .. (dialogue.label or "开怪")) or ""
                                labels[#labels + 1] = string.format("%s(%d%s)", npcName, npcId, suffix)
                            else
                                labels[#labels + 1] = tostring(npcId)
                            end
                        end
                        lines[#lines + 1] = "  " .. UI.hex.success .. "开怪NPC|r: " ..
                            UI.hex.dim .. table.concat(labels, ", ") .. "|r"
                    end
                    lineIndex = lineIndex + 1
                    local label = AcquireBossLine(lineIndex)
                    label:ClearAllPoints()
                    label:SetPoint("TOPLEFT", 12, -y)
                    label:SetWidth(808)
                    label:SetText(table.concat(lines, "\n"))
                    label:Show()
                    local measured = label.GetStringHeight and tonumber(label:GetStringHeight()) or nil
                    y = y + math.max(24, (measured or 22) + 6)
                end
            end
            y = y + 4
        end
    end

    if keyword == "" then
        lineIndex = lineIndex + 1
        local rules = AcquireBossLine(lineIndex)
        rules:ClearAllPoints()
        rules:SetPoint("TOPLEFT", 12, -y)
        rules:SetWidth(808)
        rules:SetText(table.concat({
            UI.hex.success .. "特殊规则|r",
            "  · 十字军的试炼 1-4：诺森德猛兽使用 34816/35909，加拉克苏斯使用 35035，阵营冠军使用 35766，瓦格里双子使用 35770；对话者与正常 BOSS/ADD 开怪者合并。",
            "  · 锋鳞：团队目标指向远征军指挥官 33210 后沿用对话开怪检测。",
            "  · 尤格-萨隆：命中“监狱/疯狂阶梯”后读取当前副本 CD，确认维扎克斯将军已击杀并脱离将军战斗，才启用首战检测；守护者和触须不作为单独开怪依据。",
            "  · 基尔加丹：欺诈者之手 25588 记录为关联小怪，并参与“仅通报团队 Boss”范围。",
            "  · 首领召唤物会依据 SPELL_SUMMON 来源动态归入对应首领。",
        }, "\n"))
        rules:Show()
        local measured = rules.GetStringHeight and tonumber(rules:GetStringHeight()) or nil
        y = y + math.max(90, (measured or 80) + 8)
    end

    if headerIndex == 0 then
        headerIndex = 1
        local header = AcquireBossHeader(1)
        header.raidKey = nil
        header:SetText("没有匹配的首领资料")
        header:ClearAllPoints()
        header:SetPoint("TOPLEFT", 4, -4)
        header:Show()
        y = 40
    end
    for index = headerIndex + 1, #bossHeaderPool do bossHeaderPool[index]:Hide() end
    for index = lineIndex + 1, #bossLinePool do bossLinePool[index]:Hide() end
    bossContent:SetHeight(math.max(180, y + 18))
    if bossScroll.UpdateScrollRange then bossScroll.UpdateScrollRange() end
end
end

SelectTab = function(index)
    local previousTab = selectedTab
    selectedTab = math.max(1, math.min(#pages, index or 1))
    settings.selectedTab = selectedTab
    for i, page in ipairs(pages) do
        page:SetShown(i == selectedTab)
        tabUnderlines[i]:SetShown(i == selectedTab)
        tabButtons[i]:SetSelected(i == selectedTab)
        tabButtons[i]:SetAlpha(1)
    end
    if selectedTab == 1 then
        RefreshRecordList()
    elseif selectedTab == 3 then
        RefreshBossList()
    end
    if listFrame:IsShown() and selectedTab ~= previousTab then
        UI.PlayMotion(pages[selectedTab], 0, 1, 1, 1, 0.17)
    end
    if type(WhoAddDB) == "table" then
        WhoAddDB.selectedTab = selectedTab
    end
end
end

do
    local ok, err = pcall(BuildMainUI)
    if not ok then
        print("|cffff4444[WhoAdd Lite]|r 主界面构建失败：" .. tostring(err))
        print("|cffff4444[WhoAdd Lite]|r 开怪检测仍会继续加载，请把这条错误反馈给作者。")
    end
end

UpdateWindowPosition = function()
    local window = type(WhoAddDB) == "table" and WhoAddDB.window
    local screenWidth = UIParent:GetWidth() or 1920
    local screenHeight = UIParent:GetHeight() or 1080
    local maxWidth = math.max(WhoAdd.WindowLayout.minWidth,
        screenWidth - WhoAdd.WindowLayout.screenMargin)
    local maxHeight = math.max(WhoAdd.WindowLayout.minHeight,
        screenHeight - WhoAdd.WindowLayout.screenMargin)
    local width = math.max(WhoAdd.WindowLayout.minWidth, math.min(maxWidth,
        tonumber(window and window.width) or WhoAdd.WindowLayout.defaultWidth))
    local height = math.max(WhoAdd.WindowLayout.minHeight, math.min(maxHeight,
        tonumber(window and window.height) or WhoAdd.WindowLayout.defaultHeight))
    listFrame:SetSize(width, height)
    ApplyWindowResizeLimits()
    listFrame:ClearAllPoints()
    if window and tonumber(window.x) and tonumber(window.y) then
        listFrame:SetPoint(window.point or "CENTER", UIParent,
            window.relativePoint or window.point or "CENTER",
            tonumber(window.x) or 0, tonumber(window.y) or 0)
    else
        listFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

function WhoAdd.EnsureMainFrameOnScreen()
    local wasShown = listFrame:IsShown()
    local wasDismissing = listFrame._isDismissing == true
    listFrame._isDismissing = false
    listFrame:Show()
    listFrame:Raise()
    if WhoAdd.SyncThemeCharm then WhoAdd.SyncThemeCharm(false) end
    if not wasShown or wasDismissing then
        UI.Present(listFrame, {
            duration = 0.30,
            response = 0.36,
            scaleFrom = 0.975,
            alphaFrom = 0,
        })
    end
    local left, right = listFrame:GetLeft(), listFrame:GetRight()
    local top, bottom = listFrame:GetTop(), listFrame:GetBottom()
    local screenWidth = UIParent:GetWidth() or 1920
    local screenHeight = UIParent:GetHeight() or 1080
    local visible = left and right and top and bottom
        and right > 40 and left < screenWidth - 40
        and top > 40 and bottom < screenHeight - 40
    if not visible then
        listFrame:ClearAllPoints()
        listFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        if type(WhoAddDB) == "table" then
            SaveWindowGeometry()
        end
    end
end

function WhoAdd.DismissMainFrame()
    if not listFrame or not listFrame:IsShown() or listFrame._isDismissing then return end
    listFrame._isDismissing = true
    UI.Dismiss(listFrame, {
        duration = 0.20,
        scaleTo = 0.975,
        onComplete = function()
            listFrame._isDismissing = false
        end,
    })
end

local function ToggleMainFrame()
    if listFrame:IsShown() and not listFrame._isDismissing then
        WhoAdd.DismissMainFrame()
    else
        WhoAdd.EnsureMainFrameOnScreen()
        SelectTab(selectedTab or 1)
    end
end

-- 小地图按钮：使用 LibDBIcon-1.0
if WA.IsModernClient then
    function WhoAddLite_OnAddonCompartmentClick(_, button)
        if button == "RightButton" then
            if WhoAdd.OpenSelfBuffReminderConfirm then WhoAdd.OpenSelfBuffReminderConfirm() end
            return
        end
        ToggleMainFrame()
    end

    function WhoAddLite_OnAddonCompartmentEnter(_, button)
        GameTooltip:SetOwner(button, "ANCHOR_LEFT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("WhoAdd Lite", 1, 1, 1)
        GameTooltip:AddLine("左键：打开引怪记录", 1, .82, 0)
        GameTooltip:AddLine("右键：补BUFF提醒", 1, .82, 0)
        GameTooltip:Show()
    end

    function WhoAddLite_OnAddonCompartmentLeave()
        GameTooltip_Hide()
    end
end

function WhoAdd.SetupMinimapIcon()
    if WA.IsRetail then return end
    local libStub = _G.LibStub
    local ldb = libStub and libStub("LibDataBroker-1.1", true)
    local ldbicon = libStub and libStub("LibDBIcon-1.0", true)
    if not ldb or not ldbicon then
        print("|cffff4444[WhoAdd Lite]|r LibDBIcon 未加载，小地图图标不可用")
        return
    end

    if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
    local minimapDB = type(WhoAddDB.minimap) == "table" and WhoAddDB.minimap or {}
    minimapDB.minimapPos = tonumber(minimapDB.minimapPos)
        or tonumber(WhoAddDB.minimapAngle) or 225
    if minimapDB.minimapPos < 0 or minimapDB.minimapPos >= 360 then
        minimapDB.minimapPos = 225
    end
    minimapDB.hide = false
    WhoAddDB.minimap = minimapDB
    WhoAddDB.minimapAngle = nil

    local function ensureButtonVisible()
        if ldbicon.Show then
            pcall(ldbicon.Show, ldbicon, "WhoAddLite")
        end
        local button = ldbicon:GetMinimapButton("WhoAddLite")
        if button then
            button:SetAlpha(1)
            button:Show()
            if not button.whoAddPositionHooked then
                button.whoAddPositionHooked = true
                button:HookScript("OnDragStop", function()
                    SaveSettings(true)
                end)
            end
        end
    end

    if ldbicon:IsRegistered("WhoAddLite") then
        ldbicon:Refresh("WhoAddLite", minimapDB)
        ensureButtonVisible()
        return
    end

    local dataObject = ldb:NewDataObject("WhoAddLite", {
        type = "launcher",
        text = "WhoAdd Lite",
        icon = "Interface\\AddOns\\WhoAddLite\\Media\\WhoAddIcon",
        OnClick = function(_, button)
            if button == "RightButton" then
                if WhoAdd.OpenSelfBuffReminderConfirm then WhoAdd.OpenSelfBuffReminderConfirm() end
            elseif button == "LeftButton" or not button then
                ToggleMainFrame()
            end
        end,
    })
    ldbicon:Register("WhoAddLite", dataObject, minimapDB)
    ensureButtonVisible()
end

function WhoAdd.RefreshMinimapIcon()
    local libStub = _G.LibStub
    local ldbicon = libStub and libStub("LibDBIcon-1.0", true)
    if ldbicon and ldbicon:IsRegistered("WhoAddLite") and type(WhoAddDB.minimap) == "table" then
        WhoAddDB.minimap.hide = false
        ldbicon:Refresh("WhoAddLite", WhoAddDB.minimap)
        local button = ldbicon:GetMinimapButton("WhoAddLite")
        if button then
            button:SetAlpha(1)
            button:Show()
        end
    end
end

-- Core API for files loaded after WhoAdd.lua.
WA.WhoAdd = WhoAdd

WhoAdd.Runtime = {
    BuildRosterCache = BuildRosterCache,
    BuildPetMap = BuildPetMap,
    CaptureSnapshot = CaptureSnapshot,
    ResolveOwner = ResolveOwner,
    ResolveOwnerByGUID = ResolveOwnerByGUID,
    NpcIDFromGUID = NpcIDFromGUID,
    UnitTargetToken = UnitTargetToken,
    FindUnitForGUID = FindUnitForGUID,
    ReportPull = ReportPull,
    DebugPrint = DebugPrint,
    GetGroupUnits = function() return groupUnits end,
    GetBossByName = function(name) return BOSS_BY_NAME[name] end,
    EnsureCombatStarted = function()
        if combatStartedAt then return end
        combatStartedAt = GetTime()
        if WhoAdd.PullCountdown then WhoAdd.PullCountdown.CaptureCombatStart() end
    end,
    AllowCurrentCombatReport = function() suppressCurrentCombat = false end,
    SaveSettings = SaveSettings,
}
WA.Runtime = WhoAdd.Runtime

function WhoAdd.StartYoggPrisonWatcher()
    local watcher = WhoAdd.YoggPrison
    if watcher and watcher.StartWatcher then watcher.StartWatcher() end
end

-- ============================================================
-- 事件
-- ============================================================

WhoAdd:SetScript("OnUpdate", function(_, elapsed)
    local now = GetTime()
    if WhoAdd.PullCountdown and now >= (WhoAdd.nextPullCountdownPoll or 0) then
        WhoAdd.nextPullCountdownPoll = now + 0.2
        WhoAdd.PullCountdown.Tick()
    end
    if now >= nextHistoryPruneAt then
        nextHistoryPruneAt = now + 60
        PruneExpiredHistory()
    end
    if #pendingAnnouncements.items == 0 then return end
    if now < (WhoAdd.nextAnnouncementCheck or 0) then return end
    WhoAdd.nextAnnouncementCheck = now + 0.25

    if AnyoneInCombat() then
        pendingAnnouncements.waitingCombat = true
    elseif pendingAnnouncements.waitingCombat then
        pendingAnnouncements.waitingCombat = false
        pendingAnnouncements.readyAt = now + (tonumber(settings.delaySeconds) or 3)
    end
    FlushPendingAnnouncements()
end)

WhoAdd:SetScript("OnEvent", function(_, event, ...)
    if event == "START_PLAYER_COUNTDOWN" or event == "CANCEL_PLAYER_COUNTDOWN" then
        if WhoAdd.PullCountdown then WhoAdd.PullCountdown.OnEvent(event, ...) end
        return
    end
    if event == "PLAYER_LOGIN" then
        local ok, err = pcall(WhoAdd.SetupMinimapIcon)
        if not ok then
            print("|cffff4444[WhoAdd Lite]|r 小地图图标恢复失败：" .. tostring(err))
        end
        return
    end

    if event == "ADDON_LOADED" then
        local loadedAddon = ...
        if WA.addonName and loadedAddon and loadedAddon ~= WA.addonName then return end
        InitDatabase()
        if not WhoAddBootAnnounced then
            WhoAddBootAnnounced = true
            print("|cff66ccff[WhoAdd Lite]|r v" .. WhoAddVersion .. " 已加载，点击 ADD 图标打开面板")
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        if type(WhoAddDB) ~= "table" then InitDatabase() end
        BuildRosterCache()
        BuildPetMap()
        UpdateScanState()
        UpdateWindowPosition()
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.SyncInstanceProgress then yogg.SyncInstanceProgress() end
        local zoneName = GetRealZoneText and GetRealZoneText() or nil
        if lastZoneName ~= zoneName then
            lastZoneName = zoneName
            deadMobs = {}
            dynamicAddBoss = {}
        end
        if AnyoneInCombat() then
            local yogg = WhoAdd.YoggPrison
            suppressCurrentCombat = not (yogg and yogg.IsScene and yogg.IsScene())
        else
            ResetCombatState("entering_world")
        end
        WhoAdd.StartYoggPrisonWatcher()
        return
    end

    if event == "PLAYER_LOGOUT" then
        SaveHistory()
        SaveSettings(true)
        return
    end

    if event == "GROUP_ROSTER_UPDATE" or event == "UNIT_PET" then
        BuildRosterCache()
        BuildPetMap()
        WhoAdd.StartYoggPrisonWatcher()
        UpdateScanState()
        ScheduleScan(0.05)
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        resetGeneration = resetGeneration + 1
        combatStartedAt = combatStartedAt or GetTime()
        if not WhoAdd.firstCombatPlayer then
            local playerName = UnitName("player")
            if playerName then
                WhoAdd.firstCombatPlayer = playerName
                WhoAdd.firstCombatGUID = UnitGUID and UnitGUID("player") or nil
                WhoAdd.firstCombatUnit = "player"
                WhoAdd.firstCombatAt = GetTime()
            end
        end
        if WhoAdd.PullCountdown then WhoAdd.PullCountdown.CaptureCombatStart() end
        BuildRosterCache()
        BuildPetMap()
        WhoAdd.StartYoggPrisonWatcher()
        if not bossReported then
            local openingBoss
            local openingAt
            for _, entry in pairs(npcInteractions) do
                for npcGUID in pairs(entry.npcs or {}) do
                    local npcId = NpcIDFromGUID(npcGUID)
                    local dialogue = npcId and DIALOGUE_NPCS[npcId] or nil
                    local opening = npcId and OPENING_BY_ID[npcId] or nil
                    if dialogue and opening and opening.boss and not dialogue.raidWide then
                        local seenAt = entry.lastClickAt or entry.lastSeenAt or entry.firstAt or 0
                        if not openingAt or seenAt > openingAt then
                            openingBoss = opening.boss
                            openingAt = seenAt
                        end
                    end
                end
            end
            if openingBoss then
                if IsTocDialogueBoss(openingBoss) then
                    ScheduleDialogueFallback(openingBoss, 0.8)
                else
                    local record = ReportDialogueEncounter(openingBoss.name)
                    if record then ClearNpcInteractions() end
                end
            end
        end
        ScheduleScan(0.03)
        return
    end

    if event == "PLAYER_REGEN_ENABLED" then
        if not AnyoneInCombat() then
            local yogg = WhoAdd.YoggPrison
            if yogg and yogg.ArmAfterGeneralCombat then yogg.ArmAfterGeneralCombat() end
            SaveHistory()
            PersistToDisk()
            ScheduleCombatReset()
            if #pendingAnnouncements.items > 0 then
                pendingAnnouncements.readyAt = GetTime() + (tonumber(settings.delaySeconds) or 3)
            end
        end
        return
    end

    if event == "ENCOUNTER_START" then
        local encounterId, encounterName, difficulty, groupSize = ...
        activeEncounter = {
            id = encounterId,
            name = encounterName,
            difficulty = difficulty,
            groupSize = groupSize,
            startedAt = GetTime(),
        }
        local registeredBoss = RegisterEncounterBoss(encounterName)
        local reportedBossKey = registeredBoss and ("boss:" .. tostring(registeredBoss.raid or "")
            .. ":" .. registeredBoss.name) or nil
        if encounterId and reportedBossKey and reportedMobs[reportedBossKey] then
            reportedEncounterBosses[encounterId] = true
        end
        if not encounterId or not reportedEncounterBosses[encounterId] then
            bossReported = false
            bossEngagedAt = nil
        end
        initialAddReports = 0
        local firstCombatPlayer = WhoAdd.firstCombatPlayer
        local firstCombatGUID = WhoAdd.firstCombatGUID
        local firstCombatUnit = WhoAdd.firstCombatUnit
        local firstCombatAt = WhoAdd.firstCombatAt
        if firstCombatPlayer and firstCombatAt and GetTime() - firstCombatAt <= 3
            and registeredBoss
            and (not reportedBossKey or not reportedMobs[reportedBossKey]) then
            local bossGUID, bossUnit = FindEncounterBossUnit()
            local canUseFirstCombat = true
            if IsNoWalkPullBoss(registeredBoss, nil, registeredBoss.name) then
                -- 黄名首领只能由技能/伤害开怪，不能拿“先进入战斗”硬套走近引怪。
                local cast = bossGUID and recentCastByDest[bossGUID] or nil
                canUseFirstCombat = cast and cast.puller
                    and GetTime() - (tonumber(cast.at) or 0) <= ACTION_LOOKUP_WINDOW
            end
            if canUseFirstCombat then
                if not bossGUID and firstCombatUnit and UnitExists(firstCombatUnit) then
                    local targetUnit = UnitTargetToken(firstCombatUnit)
                    if UnitExists(targetUnit) then
                        local targetGUID = UnitGUID(targetUnit)
                        local _, targetRole = GetPullInfo(targetGUID, UnitName(targetUnit))
                        if targetRole == "boss" or targetRole == "add" then
                            bossGUID = targetGUID
                            bossUnit = targetUnit
                        end
                    end
                end
                if not bossGUID then
                    bossGUID = "Encounter-" .. tostring(encounterId or encounterName or "Boss")
                        .. "-" .. tostring(math.floor(time()))
                end
                local puller = firstCombatPlayer
                local pullerGUID = firstCombatGUID
                local action = "首先进入战斗"
                local evidence = "MRT_STYLE_FIRST_COMBAT"
                if bossGUID and not bossGUID:find("^Encounter%-") then
                    local cast = recentCastByDest[bossGUID]
                    if cast and cast.puller and GetTime() - (tonumber(cast.at) or 0) <= ACTION_LOOKUP_WINDOW
                        and firstCombatAt and cast.at and cast.at + 0.05 < firstCombatAt then
                        puller = cast.puller
                        pullerGUID = cast.pullerGUID or pullerGUID
                        action = "用 " .. (cast.spell or "未知技能") .. " 攻击了"
                        evidence = "LOG_CAST"
                        recentCastByDest[bossGUID] = nil
                    end
                end
                ReportPull({
                    guid = bossGUID,
                    mobName = encounterName or registeredBoss.name,
                    unit = bossUnit,
                    boss = registeredBoss,
                    role = "boss",
                    puller = puller,
                    pullerGUID = pullerGUID,
                    source = "ENCOUNTER",
                    action = action,
                    evidence = evidence,
                    snapshot = CaptureSnapshot(bossGUID, encounterName or registeredBoss.name, bossUnit),
                })
                WhoAdd.firstCombatPlayer = nil
                WhoAdd.firstCombatGUID = nil
                WhoAdd.firstCombatUnit = nil
                WhoAdd.firstCombatAt = nil
            end
        end
        local clickers = GetNpcInteractionSummary(encounterName)
        if #clickers > 0 then
            local dialogueBoss = BOSS_BY_NAME[encounterName] or registeredBoss
            if IsTocDialogueBoss(dialogueBoss) then
                ScheduleDialogueFallback(dialogueBoss, 0.8)
            else
                ReportDialogueEncounter(encounterName)
                ClearNpcInteractions()
            end
        end
        ScheduleScan(0.03)
        return
    end

    if event == "ENCOUNTER_END" then
        local encounterId, encounterName, _, _, success = ...
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.ObserveEncounterEnd then
            yogg.ObserveEncounterEnd(encounterId, encounterName, success)
        end
        local chess = WhoAdd.KarazhanChess
        if chess and chess.ObserveEncounterEnd then
            chess.ObserveEncounterEnd(encounterId, encounterName, success)
        end
        if activeEncounter and activeEncounter.id == encounterId then
            activeEncounter.endedAt = GetTime()
            activeEncounter.endedName = encounterName
        end
        return
    end

    if event == "RAID_INFO_UPDATE" then
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.SyncInstanceProgress then
            yogg.SyncInstanceProgress(true)
            if yogg.generalKilled then WhoAdd.StartYoggPrisonWatcher() end
        end
        return
    end

    if event == "UNIT_TARGET" then
        local unit = ...
        HandleUnitTarget(unit)
        return
    end

    if event == "UNIT_FLAGS" then
        local unit = ...
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.ObserveUnit then yogg.ObserveUnit(unit) end
        if not WhoAdd.firstCombatPlayer
            and unit and UnitAffectingCombat(unit) then
            local isGroupUnit = unit == "player"
                or (unit:match("^raid%d+$") ~= nil)
                or (unit:match("^party%d+$") ~= nil)
                or (unit:match("^raidpet%d+$") ~= nil)
                or (unit:match("^partypet%d+$") ~= nil)
            if isGroupUnit then
                local ownerUnit = unit
                local ownerName
                local ownerGUID
                if unit:find("pet", 1, true) then
                    ownerUnit = unit:gsub("pet", "")
                    if UnitExists(ownerUnit) then
                        ownerName = UnitName(ownerUnit)
                        ownerGUID = UnitGUID(ownerUnit)
                    end
                else
                    ownerName, ownerGUID = ResolveOwner(unit)
                end
                if ownerName then
                    WhoAdd.firstCombatPlayer = ownerName
                    WhoAdd.firstCombatGUID = ownerGUID
                    WhoAdd.firstCombatUnit = ownerUnit
                    WhoAdd.firstCombatAt = GetTime()
                    DebugPrint("MRT式首战记录: " .. tostring(ownerName))
                end
            end
        end
        return
    end

    if event == "GOSSIP_SHOW" then
        TrackNpcInteraction("player", true)
        return
    end

    if event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT"
        or event == "NAME_PLATE_UNIT_ADDED" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
        if event == "NAME_PLATE_UNIT_ADDED" or event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
            WhoAdd.StartYoggPrisonWatcher()
        end
        CheckSpecialTargetForUnit("player")
        EvaluateNpcTarget("target", "TARGET")
        ScheduleScan(0.03)
        return
    end

    if event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_INDOORS" then
        lastZoneName = GetRealZoneText and GetRealZoneText() or nil
        local yogg = WhoAdd.YoggPrison
        if yogg and yogg.InvalidateScene then yogg.InvalidateScene() end
        if yogg and yogg.SyncInstanceProgress then yogg.SyncInstanceProgress() end
        if event == "ZONE_CHANGED_NEW_AREA" then
            deadMobs = {}
            dynamicAddBoss = {}
            ResetCombatState("zone_changed")
        end
        WhoAdd.StartYoggPrisonWatcher()
        UpdateScanState()
        return
    end

    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        HandleCombatLog()
        return
    end
end)
-- Lite 斜杠命令
SLASH_WHOADD1 = "/wadd"
SLASH_WHOADD2 = "/whoadd"
local function LiteOpenTab(index)
    WhoAdd.EnsureMainFrameOnScreen()
    SelectTab(index)
end
SlashCmdList["WHOADD"] = function(message)
    local command = string.lower((tostring(message or ""):match("^(%S*)")) or "")
    local ok, err = pcall(function()
        if command == "" then LiteOpenTab(1)
        elseif command == "close" then WhoAdd.DismissMainFrame()
        elseif command == "reset" then ClearRecords()
        elseif command == "settings" or command == "config" then LiteOpenTab(2)
        elseif command == "bosses" or command == "data" then LiteOpenTab(3)
        elseif command == "buff" or command == "bufflite" then
            if WhoAdd.LiteTabIds and WhoAdd.LiteTabIds.buff then LiteOpenTab(WhoAdd.LiteTabIds.buff) end
        elseif command == "marks" or command == "marklock" then
            if WhoAdd.LiteTabIds and WhoAdd.LiteTabIds.marklock then LiteOpenTab(WhoAdd.LiteTabIds.marklock) end
        elseif command == "all" then SetReportMode("all")
        elseif command == "boss" then SetReportMode("boss")
        elseif command == "none" then SetReportMode("none")
        elseif command == "save" then SaveSettings()
        elseif command == "scale" then
            local options = { 0.85, 0.90, 1.00, 1.10 }
            local current = tonumber(settings.uiScale) or 1
            local nextScale = options[1]
            for i = 1, #options do
                if math.abs(options[i] - current) < 0.001 then nextScale = options[i % #options + 1]; break end
            end
            settings.uiScale = nextScale
            listFrame:SetScale(nextScale)
            SaveSettings()
            if SyncSettingsUI then SyncSettingsUI() end
            print("|cff66ccff[WhoAdd Lite]|r 主界面缩放：" .. math.floor(nextScale * 100 + 0.5) .. "%")
        elseif command == "test" then
            local record = selectedRecord or {
                puller = UnitName("player") or "测试玩家", mobDisplayName = "测试首领", mobName = "测试首领",
                action = "触发了", pullTypeLabel = "技能", bossName = "WhoAdd 测试", sourceLabel = "本地测试",
                role = "boss", distance = 18.6, timeText = date("%H:%M:%S"),
            }
            if not ShowPullPopup(record, true) then error("弹窗对象未创建或被隐藏") end
            PlayAlertSound(true)
        elseif command == "debug" then
            debugEnabled = not debugEnabled
            SaveSettings(true)
            print("|cff66ccff[WhoAdd Lite]|r 调试输出：" .. (debugEnabled and "开启" or "关闭"))
        else
            print("|cff66ccff[WhoAdd Lite]|r 指令：/wadd | close | reset | settings | bosses | buff | marks | all | boss | none | save | scale | test | debug")
        end
    end)
    if not ok then print("|cffff4444[WhoAdd Lite]|r 指令执行失败：" .. tostring(err)) end
end
