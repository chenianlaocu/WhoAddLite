-- 分BUFF Lite：WhoAdd Lite 专用的独立分BUFF/补BUFF提醒实现（独立实现）。
local _, WA = ...
local WhoAdd = WA and WA.WhoAdd
if not WhoAdd then return end

local UI = WhoAdd.UI
local BuffLite = {}
WhoAdd.BuffLite = BuffLite

local BUFF_DEFS = {
    { id = 25899, ids = { 25899, 20911 }, label = "庇护", classes = { "PALADIN" }, pally = "4444444444", monitor = true },
    { id = 48934, ids = { 48934, 48932 }, label = "力量", classes = { "PALADIN" }, pally = "22n222n222", monitor = true, monitorFilter = "physical", monitorPet = true },
    { id = 25898, ids = { 25898, 20217 }, label = "王者", classes = { "PALADIN" }, pally = "3333333333", monitor = true, monitorPet = true },
    { id = 48938, ids = { 48938, 48936 }, label = "智慧", classes = { "PALADIN" }, pally = "nn1111111n", monitor = true, monitorFilter = "wisdom" },
    { id = 48170, ids = { 48170, 48169 }, label = "暗抗", classes = { "PRIEST" }, monitor = true },
    { id = 48162, ids = { 48162, 48161 }, label = "耐力", classes = { "PRIEST" }, monitor = true, monitorPet = true },
    { id = 48074, ids = { 48074, 48073 }, label = "精神", classes = { "PRIEST" }, monitor = true, monitorFilter = "caster" },
    { id = 48470, ids = { 48470, 48469 }, label = "爪子", classes = { "DRUID" }, monitor = true, monitorPet = true },
    { id = 43002, ids = { 43002, 42995, 61024, 61316 }, label = "智力", classes = { "MAGE" }, monitor = true, monitorFilter = "mana" },
    { id = 58659, ids = { 58659 }, label = "桌子", classes = { "MAGE" } },
    { id = 43015, ids = { 43015 }, auraIds = { 57399 }, label = "鱼肉筵席", item = true, monitor = true, noBroadcast = true, noWhisper = true },
}
local BUFF_BY_ID = {}
for index, def in ipairs(BUFF_DEFS) do
    def.index = index
    def.idset = {}
    for _, id in ipairs(def.ids) do
        BUFF_BY_ID[id] = index
        def.idset[id] = true
    end
    def.auraset = {}
    for _, id in ipairs(def.auraIds or {}) do
        def.auraset[id] = true
    end
end

-- 原版特有的额外监控项（不可分配、只在监控窗显示）
local EXTRA_MONITORS = {
    { key = "flask", label = "合剂", id = 53755,
      ids = { 53755, 53758, 53760, 54212, 53752, 62380, 60347, 17627 },
      monitor = true, noBroadcast = true, noWhisper = true, countMode = "all" },
    { key = "burst_potion", label = "吃药", id = 53908,
      ids = { 28714, 53908, 53909, 53762, 1282971 },
      monitor = true, noBroadcast = true, noWhisper = true, countMode = "burstPotion" },
    { key = "focus_magic", label = "专注", id = 54646, ids = { 54646 },
      monitor = true, noBroadcast = true, noWhisper = true, countMode = "casterClass", casterClass = "MAGE" },
    { key = "personal_buff", label = "常驻", id = 25780, ids = {},
      monitor = true, noBroadcast = true, noWhisper = true, countMode = "personalBuff" },
}
local ALL_MONITOR_DEFS = {}
for i, def in ipairs(BUFF_DEFS) do ALL_MONITOR_DEFS[i] = def end
for i, def in ipairs(EXTRA_MONITORS) do
    def.index = #BUFF_DEFS + i
    def.idset = {}
    for _, id in ipairs(def.ids or {}) do def.idset[id] = true end
    def.auraset = def.auraset or {}
    ALL_MONITOR_DEFS[#ALL_MONITOR_DEFS + 1] = def
end
BuffLite.BUFF_DEFS = BUFF_DEFS
local PERSONAL_BUFF_RULES = {
    MAGE = { idset = { [43046] = true, [43045] = true, [30482] = true }, displayID = 43046 },
    WARLOCK = { idset = { [47893] = true }, displayID = 47893 },
    HUNTER = { idset = { [61847] = true, [34074] = true, [5118] = true }, displayID = 61847 },
    PRIEST = { idset = { [48168] = true }, displayID = 48168 },
}
local PALADIN_PERSONAL_BUFF = { idset = { [25780] = true }, displayID = 25780 }
local DK_PERSONAL_BUFF = { idset = { [48263] = true }, displayID = 48263 }

local function DB()
    if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
    local db = WhoAddDB.buffLite
    if type(db) ~= "table" then db = {}; WhoAddDB.buffLite = db end
    if type(db.assignments) ~= "table" then db.assignments = {} end
    if type(db.settings) ~= "table" then db.settings = {} end
    if type(db.talents) ~= "table" then db.talents = {} end
    return db
end

local function Persist()
    if WhoAdd.Runtime and WhoAdd.Runtime.SaveSettings then
        pcall(WhoAdd.Runtime.SaveSettings, true)
    end
end

local function Trim(value)
    return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function SetEditClassColor(edit, classFile)
    if not edit then return end
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if color then
        edit:SetTextColor(color.r or 1, color.g or 1, color.b or 1, 1)
    else
        edit:SetTextColor(UI.colors.text[1], UI.colors.text[2], UI.colors.text[3], 1)
    end
end

local function ApplyEditClassColor(index)
    local edit = BuffLite.edits and BuffLite.edits[index]
    if not edit then return end
    local name = DB().assignments[index]
    local member = name and name ~= "" and BuffLite.FindRosterMember(name) or nil
    SetEditClassColor(edit, member and member.class or nil)
end
BuffLite.SetEditClassColor = SetEditClassColor
BuffLite.ApplyEditClassColor = ApplyEditClassColor

-- 天赋坐标与天赋名称（WLK 三系顺序）
local TALENT_ROLE = {
    WARRIOR = { "DAMAGER", "DAMAGER", "TANK" },
    PALADIN = { "HEALER", "TANK", "DAMAGER", "DAMAGER" },
    HUNTER = { "DAMAGER", "DAMAGER", "DAMAGER" },
    ROGUE = { "DAMAGER", "DAMAGER", "DAMAGER" },
    PRIEST = { "HEALER", "HEALER", "DAMAGER" },
    DEATHKNIGHT = { "TANK", "DAMAGER", "DAMAGER", "DAMAGER" },
    SHAMAN = { "DAMAGER", "DAMAGER", "HEALER" },
    MAGE = { "DAMAGER", "DAMAGER", "DAMAGER" },
    WARLOCK = { "DAMAGER", "DAMAGER", "DAMAGER" },
    DRUID = { "DAMAGER", nil, "HEALER" },
    MONK = { "TANK", "HEALER", "DAMAGER" },
}
local TALENT_DPS = {
    WARRIOR = { 1, 1, 0 }, PALADIN = { 0, 0, 1, 1 }, HUNTER = { 2, 2, 2 },
    ROGUE = { 1, 1, 1 }, PRIEST = { 0, 0, 2 }, DEATHKNIGHT = { 0, 1, 1, 1 },
    SHAMAN = { 2, 1, 0 }, MAGE = { 2, 2, 2 }, WARLOCK = { 2, 2, 2 },
    DRUID = { 2, 0, 0 }, MONK = { 0, 0, 1 },
}
local TALENT_NAMES = {
    WARRIOR = { "武器", "狂怒", "防护" },
    PALADIN = { "神圣", "防护", "惩戒", "惩戒(大牺牲)" },
    HUNTER = { "野兽控制", "射击", "生存" },
    ROGUE = { "刺杀", "战斗", "敏锐" },
    PRIEST = { "戒律", "神圣", "暗影" },
    DEATHKNIGHT = { "鲜血", "冰霜", "邪恶", "DPS" },
    SHAMAN = { "元素", "增强", "恢复" },
    MAGE = { "奥术", "火焰", "冰霜" },
    WARLOCK = { "痛苦", "恶魔学识", "毁灭" },
    DRUID = { "平衡", "野性", "恢复" },
    MONK = { "酒仙", "织雾", "踏风" },
}

local function GetSpecName(classFile, spec)
    local names = classFile and TALENT_NAMES[classFile]
    if not names or not spec then return nil end
    return names[spec]
end

local function TalentSpecOf(member)
    if type(member) == "string" then return DB().talents[member] end
    if type(member) ~= "table" then return nil end
    if member.talent ~= nil then return member.talent end
    local spec = DB().talents[member.name]
    member.talent = spec
    return spec
end

local function GetClassRole(classFile, spec)
    local roles = classFile and TALENT_ROLE[classFile]
    if not roles or not spec then return nil end
    return roles[spec]
end

local function IsTankMember(member)
    if type(member) ~= "table" then return false end
    local spec = TalentSpecOf(member)
    if spec then
        if GetClassRole(member.class, spec) == "TANK" then return true end
        return member.class == "DRUID" and spec == 2 and member.role == "TANK"
    end
    if member.role == "TANK" then return true end
    if GetPartyAssignment and member.unit then
        local ok, mainTank = pcall(GetPartyAssignment, "MAINTANK", member.unit)
        if ok and mainTank then return true end
    end
    return false
end

local function IsHealerMember(member)
    if type(member) ~= "table" then return false end
    local spec = TalentSpecOf(member)
    if spec then return GetClassRole(member.class, spec) == "HEALER" end
    return member.role == "HEALER"
end

local function IsDpsMember(member)
    if type(member) ~= "table" then return false end
    local spec = TalentSpecOf(member)
    if spec then
        if GetClassRole(member.class, spec) == "DAMAGER" then return true end
        return member.class == "DRUID" and spec == 2 and member.role == "DAMAGER"
    end
    return member.role == "DAMAGER"
end

local function IsDps1Member(member)
    if type(member) ~= "table" then return false end
    local spec = TalentSpecOf(member)
    local dps = spec and TALENT_DPS[member.class] and TALENT_DPS[member.class][spec]
    if dps ~= nil then return dps == 1 end
    if member.role ~= "DAMAGER" then return false end
    local class = member.class
    return class == "DEATHKNIGHT" or class == "PALADIN" or class == "WARRIOR" or class == "ROGUE"
end

local function IsDps2Member(member)
    if type(member) ~= "table" then return false end
    local spec = TalentSpecOf(member)
    local dps = spec and TALENT_DPS[member.class] and TALENT_DPS[member.class][spec]
    if dps ~= nil then return dps == 2 end
    if member.role ~= "DAMAGER" then return false end
    local class = member.class
    return class == "HUNTER" or class == "MAGE" or class == "WARLOCK" or class == "PRIEST"
end

BuffLite.TalentSpecOf = TalentSpecOf
BuffLite.GetSpecName = GetSpecName
BuffLite.IsTankMember = IsTankMember
BuffLite.IsHealerMember = IsHealerMember
BuffLite.IsDpsMember = IsDpsMember
BuffLite.IsDps1Member = IsDps1Member
BuffLite.IsDps2Member = IsDps2Member

local function GetLink(def)
    if def.isItem then
        local ok, _, link = pcall(GetItemInfo, def.id)
        if ok and link then return link end
        return def.label
    end
    if C_Spell and C_Spell.GetSpellLink then
        local ok, link = pcall(C_Spell.GetSpellLink, def.id)
        if ok and link then return link end
    end
    if GetSpellLink then
        local ok, link = pcall(GetSpellLink, def.id)
        if ok and link then return link end
    end
    return def.label
end

BuffLite.GetLink = GetLink

local function GetBuffTexture(def)
    if def.isItem and GetItemInfoInstant then
        local ok, icon = pcall(function() return select(5, GetItemInfoInstant(def.id)) end)
        if ok and icon then return icon end
    end
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, texture = pcall(C_Spell.GetSpellTexture, def.id)
        if ok and texture then return texture end
    end
    if GetSpellTexture then
        local ok, texture = pcall(GetSpellTexture, def.id)
        if ok and texture then return texture end
    end
    return 134400
end

local function ShowBuffTooltip(owner, def)
    if not GameTooltip or not GameTooltip.SetOwner then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOPLEFT")
    GameTooltip:ClearLines()
    local shown = false
    if def.isItem then
        if GameTooltip.SetItemByID then
            shown = pcall(GameTooltip.SetItemByID, GameTooltip, def.id)
        end
    else
        if GameTooltip.SetSpellByID then
            shown = pcall(GameTooltip.SetSpellByID, GameTooltip, def.id)
        end
    end
    if not shown and GameTooltip.SetHyperlink then
        pcall(GameTooltip.SetHyperlink, GameTooltip, GetLink(def))
    end
    GameTooltip:AddLine((def.isItem and "物品ID：" or "法术ID：") .. tostring(def.id), 1, 0.82, 0)
    GameTooltip:Show()
end
BuffLite.ShowBuffTooltip = ShowBuffTooltip

function BuffLite.GetRoster()
    local roster = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, subgroup, level, _, class = GetRaidRosterInfo(i)
            if name then
                roster[#roster + 1] = {
                    name = name, class = class, rank = rank or 0,
                    unit = "raid" .. i, role = UnitGroupRolesAssigned("raid" .. i),
                    guid = UnitGUID and UnitGUID("raid" .. i) or nil,
                }
            end
        end
    elseif IsInGroup() then
        for i = 0, GetNumSubgroupMembers() do
            local unit = i == 0 and "player" or "party" .. i
            local name = UnitName(unit)
            if name then
                local _, class = UnitClass(unit)
                roster[#roster + 1] = {
                    name = name, class = class, rank = 0,
                    unit = unit, role = UnitGroupRolesAssigned(unit),
                    guid = UnitGUID and UnitGUID(unit) or nil,
                }
            end
        end
    else
        local name = UnitName("player")
        local _, class = UnitClass("player")
        if name then
            roster[1] = { name = name, class = class, rank = 0, unit = "player", role = "NONE",
                guid = UnitGUID and UnitGUID("player") or nil }
        end
    end
    return roster
end

function BuffLite.FindRosterMember(name)
    name = Trim(name)
    if name == "" then return nil end
    for _, member in ipairs(BuffLite.GetRoster()) do
        if member.name == name then return member end
    end
    return nil
end

local function CanProvide(def, member)
    if type(member) ~= "table" then return false end
    local class = member.class
    if not class then return false end
    -- 鱼/大餐没有职业限制，原版是手工选人，不参与一键安排。
    if def.isItem then return true end
    if def.index == 4 then
        if class == "PALADIN" then return true end
        -- 智慧祝福的萨满候选仅限奶萨（恢复天赋/治疗职责）。
        if class == "SHAMAN" then return IsHealerMember(member) end
        return false
    end
    for _, allowed in ipairs(def.classes or {}) do
        if allowed == class then return true end
    end
    return false
end

function BuffLite.GetCandidates(index, exclude)
    local def = BUFF_DEFS[index]
    local out = {}
    if not def then return out end
    for _, member in ipairs(BuffLite.GetRoster()) do
        if CanProvide(def, member) and not (exclude and exclude[member.name]) then
            out[#out + 1] = member
        end
    end
    return out
end

function BuffLite.SetAssignment(index, name)
    local db = DB()
    db.assignments[index] = (name and name ~= "") and name or nil
    if BuffLite.edits and BuffLite.edits[index] then
        BuffLite.edits[index]:SetText(name or "")
        ApplyEditClassColor(index)
    end
    Persist()
end

function BuffLite.GetAssignment(index)
    return DB().assignments[index] or ""
end

function BuffLite.GetAllAssignments()
    local out = {}
    local db = DB()
    for i = 1, #BUFF_DEFS do
        local name = db.assignments[i]
        if name and name ~= "" then out[i] = name end
    end
    return out
end

function BuffLite.ApplyAssignments(assignments)
    local db = DB()
    db.assignments = {}
    for index, name in pairs(assignments or {}) do
        if BUFF_DEFS[index] and name and name ~= "" then db.assignments[index] = name end
    end
    for i = 1, #BUFF_DEFS do
        if BuffLite.edits and BuffLite.edits[i] then BuffLite.edits[i]:SetText(db.assignments[i] or "") end
        ApplyEditClassColor(i)
    end
    Persist()
end

function BuffLite.ClearAssignments()
    BuffLite.ApplyAssignments({})
end

local function IsMainAssistMember(member)
    if not (GetPartyAssignment and member and member.unit) then return false end
    local ok, value = pcall(GetPartyAssignment, "MAINASSIST", member.unit)
    return ok and value and true or false
end

local function FilteredRoster(classTbl, role)
    local allowed
    if classTbl then
        allowed = {}
        for _, class in ipairs(classTbl) do allowed[class] = true end
    end
    local function match(member)
        if allowed and not allowed[member.class] then return false end
        if IsMainAssistMember(member) then return false end
        if role == "tank" then return IsTankMember(member) end
        if role == "healer" then return IsHealerMember(member) end
        if role == "dps" then return IsDpsMember(member) end
        return true
    end
    local out = {}
    if classTbl then
        for _, class in ipairs(classTbl) do
            for _, member in ipairs(BuffLite.GetRoster()) do
                if member.class == class and match(member) then out[#out + 1] = member end
            end
        end
    else
        for _, member in ipairs(BuffLite.GetRoster()) do
            if match(member) then out[#out + 1] = member end
        end
    end
    return out
end

function BuffLite.GetWisdomBuffShamans()
    local result, seen = {}, {}
    local function add(member)
        if not member or seen[member.name] then return end
        if TalentSpecOf(member) == 3 or IsHealerMember(member) then
            seen[member.name] = true
            result[#result + 1] = member
        end
    end
    for _, member in ipairs(BuffLite.GetRoster()) do
        if member.class == "SHAMAN" and TalentSpecOf(member) == 3 then add(member) end
    end
    for _, member in ipairs(BuffLite.GetRoster()) do
        if member.class == "SHAMAN" and IsHealerMember(member) then add(member) end
    end
    return result
end

-- 与原版“一键安排”相同的优先规则（WLK 天赋阵列）。
local function BuildAutoChooseAssignments()
    local assigned = {}
    local function assign(member, index)
        if not member or not BUFF_DEFS[index] or assigned[index] then return end
        assigned[index] = member
    end

    for _, member in ipairs(FilteredRoster({ "PALADIN" }, "tank")) do assign(member, 1) end
    local paladinHealer = FilteredRoster({ "PALADIN" }, "healer")
    local paladinDps = FilteredRoster({ "PALADIN" }, "dps")
    if #paladinHealer == 1 and #paladinDps >= 2 then
        local filled = {}
        for _, member in ipairs(paladinDps) do
            for _, index in ipairs({ 2, 3 }) do
                if not filled[index] then assign(member, index); filled[index] = true; break end
            end
        end
        for _, member in ipairs(paladinHealer) do assign(member, 4) end
    elseif #paladinHealer == 0 then
        local filled = {}
        for _, member in ipairs(paladinDps) do
            for _, index in ipairs({ 2, 3, 4 }) do
                if not filled[index] then assign(member, index); filled[index] = true; break end
            end
        end
    else
        local filled = {}
        for _, member in ipairs(paladinHealer) do
            for _, index in ipairs({ 3, 4 }) do
                if not filled[index] then assign(member, index); filled[index] = true; break end
            end
        end
        for _, member in ipairs(paladinDps) do assign(member, 2) end
    end
    if not assigned[4] then
        local shamans = BuffLite.GetWisdomBuffShamans()
        if shamans[1] then assign(shamans[1], 4) end
    end

    local priestDps = FilteredRoster({ "PRIEST" }, "dps")
    local priestHealer = FilteredRoster({ "PRIEST" }, "healer")
    if #priestDps > 0 then
        for _, member in ipairs(priestDps) do assign(member, 5) end
        if #priestHealer >= 2 then
            local filled = {}
            for _, member in ipairs(priestHealer) do
                for _, index in ipairs({ 6, 7 }) do
                    if not filled[index] then assign(member, index); filled[index] = true; break end
                end
            end
        else
            for _, member in ipairs(priestHealer) do
                assign(member, 6); assign(member, 7); break
            end
        end
    elseif #priestHealer >= 3 then
        local filled = {}
        for _, member in ipairs(priestHealer) do
            for _, index in ipairs({ 5, 6, 7 }) do
                if not filled[index] then assign(member, index); filled[index] = true; break end
            end
        end
    elseif #priestHealer == 2 then
        for _, member in ipairs(priestHealer) do
            assign(member, 6); assign(member, 7); break
        end
        assign(priestHealer[2], 5)
    elseif priestHealer[1] then
        assign(priestHealer[1], 5); assign(priestHealer[1], 6); assign(priestHealer[1], 7)
    end

    local druids = FilteredRoster({ "DRUID" }, "healer")
    for _, member in ipairs(FilteredRoster({ "DRUID" }, "dps")) do druids[#druids + 1] = member end
    for _, member in ipairs(druids) do assign(member, 8) end

    local mages = FilteredRoster({ "MAGE" }, nil)
    if #mages == 1 then
        assign(mages[1], 9); assign(mages[1], 10)
    elseif #mages >= 2 then
        local filled = {}
        for _, member in ipairs(mages) do
            for _, index in ipairs({ 9, 10 }) do
                if not filled[index] then assign(member, index); filled[index] = true; break end
            end
        end
    end
    return assigned
end
BuffLite.BuildAutoChooseAssignments = BuildAutoChooseAssignments

function BuffLite.AutoAssign()
    local db = DB()
    db.assignments = {}
    local assigned = BuildAutoChooseAssignments()
    for index = 1, #BUFF_DEFS do
        if assigned[index] then db.assignments[index] = assigned[index].name end
    end
    local count = 0
    for i = 1, #BUFF_DEFS do
        if BuffLite.edits and BuffLite.edits[i] then BuffLite.edits[i]:SetText(db.assignments[i] or "") end
        ApplyEditClassColor(i)
        if db.assignments[i] then count = count + 1 end
    end
    if count == 0 then
        print("|cff66ccff[WhoAdd Lite]|r 没有可分配的目标（团队职业/天赋不足）。")
    end
    Persist()
end


-- 其他 WhoAdd 用户发来的分BUFF分配 / 其他插件的分BUFF同步接口也会用到这个入口。
function BuffLite.ImportAssignments(assignments, source)
    local valid = {}
    local roster = {}
    for _, member in ipairs(BuffLite.GetRoster()) do roster[member.name] = member end
    local invalid = 0
    for index, name in pairs(assignments or {}) do
        local def = BUFF_DEFS[index]
        local member = roster[name]
        if def and member and CanProvide(def, member) then
            valid[index] = member.name
        else
            invalid = invalid + 1
        end
    end
    if not next(valid) then
        print("|cff66ccff[WhoAdd Lite]|r " .. tostring(source or "分BUFF") .. " 的分配没有有效项（职业/天赋或团队成员不符），已忽略。")
        return 0
    end
    BuffLite.ApplyAssignments(valid)
    local n = 0
    for _ in pairs(valid) do n = n + 1 end
    local suffix = invalid > 0 and ("（已忽略 " .. invalid .. " 条无效项）") or ""
    print("|cff66ccff[WhoAdd Lite]|r 已同步 "..tostring(source or "分BUFF").."："..n.." 条。" .. suffix)
    return n
end


local function UnitHasBuff(unit, def)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for index = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
            if not ok or not aura then break end
            if aura.spellId and (def.idset[aura.spellId] or (def.auraset and def.auraset[aura.spellId])) then return true end
        end
    else
        for index = 1, 60 do
            local name = UnitBuff(unit, index)
            if not name then break end
            local spellID = select(10, UnitBuff(unit, index))
            if spellID and (def.idset[spellID] or (def.auraset and def.auraset[spellID])) then return true end
        end
    end
    return false
end

local MANA_SPRING_IDS = {
    [5675] = true, [5677] = true, [10493] = true, [10494] = true, [10495] = true,
    [10496] = true, [10497] = true, [24854] = true, [25569] = true, [25570] = true,
    [58771] = true, [58773] = true, [58774] = true, [58775] = true, [58776] = true,
}
local MANA_SPRING_TERMS = { "回蓝图腾", "回藍圖騰", "法力之泉", "mana spring" }

local function IsManaSpringName(name)
    if type(name) ~= "string" or name == "" then return false end
    local lower = string.lower(name)
    for _, term in ipairs(MANA_SPRING_TERMS) do
        if lower:find(term, 1, true) then return true end
    end
    return false
end

local function UnitHasManaSpring(unit)
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for index = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
            if not ok or not aura then break end
            if aura.spellId and MANA_SPRING_IDS[aura.spellId] then return true end
            if IsManaSpringName(aura.name) then return true end
        end
    else
        for index = 1, 60 do
            local name = UnitBuff(unit, index)
            if not name then break end
            local spellID = select(10, UnitBuff(unit, index))
            if spellID and MANA_SPRING_IDS[spellID] then return true end
            if IsManaSpringName(name) then return true end
        end
    end
    return false
end

local function GetManaSpringLink()
    if C_Spell and C_Spell.GetSpellLink then
        local ok, link = pcall(C_Spell.GetSpellLink, 5675)
        if ok and link then return link end
    end
    if GetSpellLink then
        local ok, link = pcall(GetSpellLink, 5675)
        if ok and link then return link end
    end
    return "回蓝图腾"
end

local function IsSelf(unit)
    return unit == "player" or UnitIsUnit and UnitIsUnit(unit, "player")
end

function BuffLite.BuildReminderPlan()
    local db = DB()
    local roster = BuffLite.GetRoster()
    local plan = { inGroup = IsInGroup(), requests = {}, selfBuffs = {}, unresolved = {}, missingCount = 0 }
    local requests = {}
    for index, def in ipairs(BUFF_DEFS) do
        if def.monitor and not def.noBroadcast and db.settings["noRemind" .. index] ~= true then
            if not UnitHasBuff("player", def) then
                plan.missingCount = plan.missingCount + 1
                local owner = db.assignments[index]
                local ownerMember
                for _, member in ipairs(roster) do
                    if member.name == owner then ownerMember = member; break end
                end
                -- 奶萨已经用回蓝图腾承担智慧祝福时，不再催圣骑士。
                local shamanTotem = index == 4 and ownerMember and ownerMember.class == "SHAMAN" and IsHealerMember(ownerMember)
                if not (owner and owner ~= "") then
                    local candidates = BuffLite.GetCandidates(index)
                    if candidates[1] then
                        owner = candidates[1].name
                        ownerMember = candidates[1]
                    end
                end
                if owner and owner ~= "" and not shamanTotem then
                    if owner == UnitName("player") then
                        plan.selfBuffs[#plan.selfBuffs + 1] = GetLink(def)
                    else
                        requests[owner] = requests[owner] or {}
                        table.insert(requests[owner], GetLink(def))
                    end
                elseif not shamanTotem then
                    plan.unresolved[#plan.unresolved + 1] = GetLink(def)
                end
            end
        end
    end
    for name, buffs in pairs(requests) do
        table.insert(plan.requests, { name = name, buffs = buffs })
    end
    table.sort(plan.requests, function(a, b) return a.name < b.name end)
    return plan
end

function BuffLite.ExecuteReminder(plan)
    for _, request in ipairs(plan.requests or {}) do
        local message = "请帮我补" .. table.concat(request.buffs, "、") .. "，谢谢"
        SendChatMessage(message, "WHISPER", nil, request.name)
    end
    if plan.selfBuffs and #plan.selfBuffs > 0 then
        print("|cff66ccff[WhoAdd Lite]|r 自己补：" .. table.concat(plan.selfBuffs, "、"))
    end
end

function BuffLite.OpenReminderConfirm()
    local plan = BuffLite.BuildReminderPlan()
    if not plan.inGroup then
        print("|cff66ccff[WhoAdd Lite]|r 加入团队后才能补BUFF提醒。")
        return
    end
    if plan.missingCount == 0 then
        print("|cff66ccff[WhoAdd Lite]|r 你身上的团队BUFF已齐全。")
        return
    end
    if #plan.requests == 0 and #plan.selfBuffs == 0 then
        local unresolved = #plan.unresolved > 0 and table.concat(plan.unresolved, "、") or "未知"
        print("|cff66ccff[WhoAdd Lite]|r 暂时找不到负责人：" .. unresolved)
        return
    end
    local lines = { "将为以下负责人发送密语：" }
    for _, request in ipairs(plan.requests) do
        lines[#lines + 1] = request.name .. "：" .. table.concat(request.buffs, "、")
    end
    if #plan.selfBuffs > 0 then lines[#lines + 1] = "自己补：" .. table.concat(plan.selfBuffs, "、") end
    if #plan.unresolved > 0 then lines[#lines + 1] = "未找到负责人：" .. table.concat(plan.unresolved, "、") end
    local text = table.concat(lines, "\n")
    if UI.ShowConfirm and GetSetting("reminderConfirm", true) then
        UI.ShowConfirm("一键补BUFF提醒", text, "发送", function()
            BuffLite.ExecuteReminder(plan)
        end, false, nil, "取消")
    else
        BuffLite.ExecuteReminder(plan)
    end
end
WhoAdd.OpenSelfBuffReminderConfirm = BuffLite.OpenReminderConfirm

function BuffLite.RemindMissingBuffs()
    BuffLite.ExecuteReminder(BuffLite.BuildReminderPlan())
end


local monitorFrame
local monitorRows = {}
local monitorWanted = false
local monitorTicker

local MANA_CLASS = {
    PALADIN = true, HUNTER = true, PRIEST = true, SHAMAN = true,
    MAGE = true, WARLOCK = true, DRUID = true,
}

local function ShouldCountMember(def, member)
    local filter = def.monitorFilter
    if not filter then return true end
    if filter == "physical" then
        return IsTankMember(member) or IsDps1Member(member) or member.class == "HUNTER"
    elseif filter == "wisdom" then
        if member.class == "DEATHKNIGHT" or member.class == "WARRIOR" or member.class == "ROGUE" then
            return false
        elseif member.class == "DRUID" then
            local spec = TalentSpecOf(member)
            if spec then return spec ~= 2 end
            return not (IsTankMember(member) or IsDps1Member(member))
        end
        return true
    elseif filter == "caster" then
        return IsHealerMember(member) or (member.class ~= "HUNTER" and IsDps2Member(member))
    elseif filter == "mana" then
        return MANA_CLASS[member.class] == true
    end
    return true
end
BuffLite.ShouldCountMember = ShouldCountMember

local function WisdomOwnerIsShaman()
    local owner = DB().assignments[4]
    if not owner or owner == "" then return false end
    local member = BuffLite.FindRosterMember(owner)
    return member and member.class == "SHAMAN"
end

local monitorClickAt = {}
local monitorBroadcastAt = 0

local function GetMonitorOwner(index)
    local name = DB().assignments[index]
    if name and name ~= "" then return name end
    for i = 1, #BUFF_DEFS do
        local assignedName = DB().assignments[i]
        if assignedName and assignedName ~= "" then return nil end
    end
    if BuffLite.BuildAutoChooseAssignments then
        local assigned = BuffLite.BuildAutoChooseAssignments()
        local member = assigned and assigned[index]
        if member then return member.name end
    end
    return nil
end

local function MonitorWhisper(row, ignoreCooldown)
    if not row or not row.def or not row.missing or #row.missing == 0 then return false end
    if row.def.noBroadcast then
        print("|cff66ccff[WhoAdd Lite]|r 该 BUFF 不支持催促。")
        return false
    end
    local index = row.def.index
    local now = GetTime()
    if not ignoreCooldown and monitorClickAt[index] and now - monitorClickAt[index] < 8 then
        print("|cff66ccff[WhoAdd Lite]|r 该 BUFF 提醒正在冷却中。")
        return false
    end
    local owner = GetMonitorOwner(index)
    if not owner or owner == "" then
        print("|cff66ccff[WhoAdd Lite]|r 未分配该 BUFF 的负责人。")
        return false
    end
    local ownerMember = BuffLite.FindRosterMember(owner)
    if not ownerMember then
        print("|cff66ccff[WhoAdd Lite]|r 负责人已不在团队中：" .. tostring(owner))
        return false
    end
    if ownerMember.unit and UnitIsConnected and not UnitIsConnected(ownerMember.unit) then
        print("|cff66ccff[WhoAdd Lite]|r 负责人当前离线：" .. tostring(owner))
        return false
    end
    local target = index == 4 and WisdomOwnerIsShaman() and GetManaSpringLink() or GetLink(row.def)
    local message
    if #row.missing > 5 then
        message = string.format("有%d名玩家缺少%s", #row.missing, target)
    else
        message = string.format("有%d名玩家缺少%s：%s", #row.missing, target, table.concat(row.missing, "，"))
    end
    SendChatMessage(message, "WHISPER", nil, owner)
    monitorClickAt[index] = now
    return true
end

local function MonitorWhisperAll()
    local now = GetTime()
    if now < monitorBroadcastAt then
        print(string.format("|cff66ccff[WhoAdd Lite]|r 一键催全团冷却中，%.1f 秒后再试。", monitorBroadcastAt - now))
        return 0
    end
    local sent = 0
    for _, row in pairs(monitorRows) do
        if row.def and not row.def.noBroadcast and row.missing and #row.missing > 0 then
            if MonitorWhisper(row, true) then sent = sent + 1 end
        end
    end
    if sent > 0 then
        monitorBroadcastAt = now + 12
        print(string.format("|cff66ccff[WhoAdd Lite]|r 已催 %d 项缺少的团队 BUFF。", sent))
    else
        print("|cff66ccff[WhoAdd Lite]|r 没有可催的团队 BUFF 或找不到负责人。")
    end
    return sent
end
BuffLite.MonitorWhisperAll = MonitorWhisperAll

local function GetPersonalBuffRule(member)
    if not member then return nil end
    if member.class == "PALADIN" and IsTankMember(member) then return PALADIN_PERSONAL_BUFF end
    if member.class == "DEATHKNIGHT" and IsTankMember(member) then return DK_PERSONAL_BUFF end
    return PERSONAL_BUFF_RULES[member.class]
end

local function HasAuraIdSet(unit, idset)
    return UnitHasBuff(unit, { idset = idset })
end

local function GetFocusMagicCasters(roster)
    local set = {}
    for _, member in ipairs(roster) do
        if member.unit then
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                for auraIndex = 1, 60 do
                    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, member.unit, auraIndex, "HELPFUL")
                    if not ok or not aura then break end
                    if aura.spellId == 54646 and aura.sourceUnit then
                        local guid = UnitGUID(aura.sourceUnit)
                        if guid then set[guid] = true end
                    end
                end
            elseif UnitBuff then
                for auraIndex = 1, 60 do
                    local auraName = UnitBuff(member.unit, auraIndex)
                    if not auraName then break end
                    local info = { UnitBuff(member.unit, auraIndex) }
                    if info[10] == 54646 and info[7] then
                        local guid = UnitGUID(info[7])
                        if guid then set[guid] = true end
                    end
                end
            end
        end
    end
    return set
end

local function RefreshBuffMonitor()
    if not monitorFrame then return end
    if not (monitorWanted and IsInRaid()) then
        monitorFrame:Hide()
        return
    end
    monitorFrame:Show()
    local roster = BuffLite.GetRoster()
    local shamanWisdom = WisdomOwnerIsShaman()
    local focusCasters
    for index, def in ipairs(ALL_MONITOR_DEFS) do
        local row = monitorRows[index]
        if row then
            local has, total = 0, 0
            local missing = {}
            if def.countMode == "personalBuff" then
                for _, member in ipairs(roster) do
                    local rule = GetPersonalBuffRule(member)
                    if rule then
                        total = total + 1
                        if HasAuraIdSet(member.unit, rule.idset) then
                            has = has + 1
                        else
                            missing[#missing + 1] = member.name
                        end
                    end
                end
            elseif def.countMode == "casterClass" then
                if not focusCasters then focusCasters = GetFocusMagicCasters(roster) end
                for _, member in ipairs(roster) do
                    if member.class == def.casterClass then
                        total = total + 1
                        if member.guid and focusCasters[member.guid] then
                            has = has + 1
                        else
                            missing[#missing + 1] = member.name
                        end
                    end
                end
            elseif def.countMode == "burstPotion" then
                for _, member in ipairs(roster) do
                    if member.unit then
                        total = total + 1
                        if UnitHasBuff(member.unit, def) then
                            has = has + 1
                        else
                            missing[#missing + 1] = member.name
                        end
                    end
                end
            else
                for _, member in ipairs(roster) do
                    if member.unit and ShouldCountMember(def, member) then
                        total = total + 1
                        local hasBuff
                        if index == 4 and shamanWisdom then
                            hasBuff = UnitHasManaSpring(member.unit)
                        else
                            hasBuff = UnitHasBuff(member.unit, def)
                        end
                        if hasBuff then
                            has = has + 1
                        else
                            missing[#missing + 1] = member.name
                        end
                    end
                end
            end
            row.has, row.total, row.missing = has, total, missing
            row.count:SetText(has .. "/" .. total)
            if total == 0 then
                row.bar:SetMinMaxValues(0, 1)
                row.bar:SetValue(0)
                row.bar:SetStatusBarColor(UI.colors.panelHover[1], UI.colors.panelHover[2], UI.colors.panelHover[3], 0.72)
                row.count:SetTextColor(UI.colors.textDim[1], UI.colors.textDim[2], UI.colors.textDim[3], 1)
            elseif has >= total then
                row.bar:SetMinMaxValues(0, 1)
                row.bar:SetValue(1)
                row.bar:SetStatusBarColor(UI.colors.success[1], UI.colors.success[2], UI.colors.success[3], 0.72)
                row.count:SetTextColor(UI.colors.success[1], UI.colors.success[2], UI.colors.success[3], 1)
            else
                row.bar:SetMinMaxValues(0, math.max(1, total))
                row.bar:SetValue(has)
                row.bar:SetStatusBarColor(UI.colors.warning[1], UI.colors.warning[2], UI.colors.warning[3], 0.70)
                row.count:SetTextColor(UI.colors.warning[1], UI.colors.warning[2], UI.colors.warning[3], 1)
            end
            if DB().settings.hideComplete and has >= total and total > 0 then row:Hide() else row:Show() end
        end
    end
end

local function EnsureBuffMonitor()
    if monitorFrame then return end
    monitorFrame = CreateFrame("Frame", "WhoAddLiteBuffMonitor", UIParent)
    monitorFrame:SetSize(150, 300)
    monitorFrame:SetPoint("CENTER", UIParent, "CENTER", 480, 0)
    monitorFrame:SetFrameStrata(DB().settings.monitorTop == true and "FULLSCREEN_DIALOG" or "DIALOG")
    monitorFrame:SetScale(tonumber(DB().settings.monitorScale) or 1)
    monitorFrame:EnableMouse(true)
    monitorFrame:SetMovable(true)
    monitorFrame:RegisterForDrag("LeftButton")
    monitorFrame:SetScript("OnDragStart", function(self)
        if DB().settings.monitorLocked == true then return end
        self:StartMoving()
    end)
    monitorFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        DB().settings.monitorPoint = { point = point, relativePoint = relativePoint, x = x, y = y }
        Persist()
    end)
    UI.ApplyCard(monitorFrame, UI.colors.panel, UI.colors.border, 8)
    local savedPoint = DB().settings.monitorPoint
    if type(savedPoint) == "table" then
        monitorFrame:ClearAllPoints()
        monitorFrame:SetPoint(savedPoint.point or "CENTER", UIParent,
            savedPoint.relativePoint or "CENTER", tonumber(savedPoint.x) or 0, tonumber(savedPoint.y) or 0)
    end

    local title = UI.Label(monitorFrame, "团队BUFF", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 7, -5)
    local close = UI.Button(monitorFrame, "×", 18, 18, "ghost")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() BuffLite.ToggleMonitor(false) end)
    local broadcast = UI.Button(monitorFrame, "催", 22, 18, "secondary")
    broadcast:SetPoint("RIGHT", close, "LEFT", -4, 0)
    broadcast:SetScript("OnClick", function() MonitorWhisperAll() end)
    broadcast:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("一键催全团", 1, 1, 1)
        GameTooltip:Show()
    end)
    broadcast:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    local y = -28
    for index, def in ipairs(ALL_MONITOR_DEFS) do
        if def.monitor then
            local row = CreateFrame("Frame", nil, monitorFrame)
            row:SetSize(136, 22)
            row:SetPoint("TOPLEFT", 7, y)
            local icon = row:CreateTexture(nil, "ARTWORK")
            icon:SetSize(16, 16)
            icon:SetPoint("LEFT", 0, 0)
            icon:SetTexture(GetBuffTexture(def))
            icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
            local name = UI.Label(row, GetLink(def), "GameFontHighlightSmall", UI.colors.text, 70)
            name:SetPoint("LEFT", icon, "RIGHT", 3, 0)
            local count = UI.Label(row, "0/0", "GameFontHighlightSmall", UI.colors.textDim, 28)
            count:SetPoint("RIGHT", row, "RIGHT", -2, 0)
            local bar = CreateFrame("StatusBar", nil, row)
            bar:SetPoint("LEFT", name, "RIGHT", 2, 0)
            bar:SetPoint("RIGHT", count, "LEFT", -2, 0)
            bar:SetHeight(14)
            bar:SetStatusBarTexture(UI.ROUNDED_TEXTURE)
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            row.def = def
            row.count = count
            row.bar = bar
            row:SetScript("OnEnter", function(self)
                ShowBuffTooltip(self, def)
                if GameTooltip then
                    GameTooltip:AddLine(GetLink(def) .. "  " .. tostring(self.count:GetText() or ""))
                    if self.missing and #self.missing > 0 then
                        GameTooltip:AddLine("缺少：" .. table.concat(self.missing, "、"), 1, 1, 1, true)
                    end
                    GameTooltip:AddLine("左键：单催责任人；右上角催：一键催全团", 1, 0.82, 0)
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            row:SetScript("OnMouseUp", function(self, button)
                if button == "LeftButton" then MonitorWhisper(self) end
            end)
            monitorRows[index] = row
            y = y - 22
        end
    end

    monitorFrame:SetSize(150, math.max(40, -y + 2))
    monitorFrame:SetScript("OnShow", function() RefreshBuffMonitor() end)
    monitorFrame:Hide()
    if not monitorTicker and C_Timer and C_Timer.NewTicker then
        monitorTicker = C_Timer.NewTicker(1, function() RefreshBuffMonitor() end)
    end
end

function BuffLite.ApplyMonitorSettings()
    if not monitorFrame then return end
    monitorFrame:SetScale(tonumber(DB().settings.monitorScale) or 1)
    monitorFrame:SetFrameStrata(DB().settings.monitorTop == true and "FULLSCREEN_DIALOG" or "DIALOG")
end

function BuffLite.ToggleMonitor(force)
    EnsureBuffMonitor()
    if force == nil then
        monitorWanted = not monitorWanted
    else
        monitorWanted = force and true or false
    end
    if monitorWanted then
        monitorFrame:Show()
        RefreshBuffMonitor()
    else
        monitorFrame:Hide()
    end
end



-- ============================================================
-- 多插件分BUFF同步：团队频道文本 / NoWCL / TiTan / PallyPower(PLPWR)
-- ============================================================
local externalPending = {}

local function StripFormat(text)
    text = tostring(text or "")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    text = text:gsub("{rt%d}", "")
    return text
end

local function ShortName(name)
    return name and (tostring(name):match("^([^-]+)") or tostring(name)) or nil
end

local function RoleText(sender)
    local member = BuffLite.FindRosterMember(sender)
    if member and member.rank == 2 then return "团长" end
    if member and member.rank == 1 then return "助理" end
    return "团队成员"
end

local function ShowExternalPrompt(record)
    if not record or not record.assignments or not next(record.assignments) then return end
    local count = 0
    for _ in pairs(record.assignments) do count = count + 1 end
    local message = "收到来自 " .. record.sender .. "（" .. RoleText(record.sender) .. "）的"
        .. record.label .. "分BUFF分配（" .. count .. " 条）。\n是否覆盖当前分BUFF分配？"
    if UI.ShowConfirm then
        UI.ShowConfirm("同步分BUFF", message, "同步", function()
            BuffLite.ImportAssignments(record.assignments, record.label)
        end, false, nil, "忽略")
    end
end

local function QueueExternal(label, sender, assignments)
    if not assignments or not next(assignments) then return end
    local key = tostring(label) .. "\1" .. tostring(sender)
    local record = externalPending[key]
    if not record then
        record = { label = label, sender = sender, assignments = {}, token = 0 }
        externalPending[key] = record
    end
    for index, name in pairs(assignments) do record.assignments[index] = name end
    record.token = record.token + 1
    local token = record.token
    C_Timer.After(1.2, function()
        if externalPending[key] ~= record or record.token ~= token then return end
        externalPending[key] = nil
        ShowExternalPrompt(record)
    end)
end

local function ParseSpellLine(text)
    local cleaned = StripFormat(text)
    local id = tonumber(text:match("|Hspell:(%d+)"))
    if not id then return nil end
    local after = cleaned:match("|h%[[^%]]*%]|h(.*)$")
    if not after then return nil end
    after = after:gsub("→", ""):gsub("->", "")
    local pos = after:find("：", 1, true)
    local name
    if pos then name = after:sub(pos + #"：") else
        pos = after:find(":", 1, true)
        if pos then name = after:sub(pos + 1) else name = after end
    end
    name = Trim(name)
    if name == "" then return nil end
    local index = BUFF_BY_ID[id]
    if not index then
        local linkName = cleaned:match("|h%[(.-)%]|h")
        for i, def in ipairs(BUFF_DEFS) do if linkName == def.label .. "祝福" then index = i break end end
    end
    if not index then return nil end
    return index, name
end

local NOWCL_KEY_INDEX = {
    sanctuary = 1, attackPower = 2, kings = 3, manaRegen = 4,
    shadow = 5, stamina = 6, spirit = 7, wild = 8, intellect = 9,
}
local NOWCL_LABEL_INDEX = {
    ["庇护祝福"] = 1, ["力量祝福"] = 2, ["王者祝福"] = 3, ["智慧祝福"] = 4,
    ["暗影防护"] = 5, ["耐力"] = 6, ["精神"] = 7, ["野性赐福"] = 8, ["智力"] = 9,
}

local function UnescapeNoWCL(value)
    return (tostring(value or ""):gsub("\\(.)", function(c)
        if c == "t" then return "~" end
        if c == "p" then return "|" end
        if c == "s" then return ";" end
        if c == "\\" then return "\\" end
        return c
    end))
end

local function SplitNoWCL(value, sep, limit)
    local out = {}
    local start = 1
    for _ = 1, (limit or 0) - 1 do
        local pos = value:find(sep, start, true)
        if not pos then break end
        out[#out + 1] = value:sub(start, pos - 1)
        start = pos + #sep
    end
    out[#out + 1] = value:sub(start)
    return out
end

local function ParseNoWCLConfig(payload)
    if type(payload) ~= "string" or payload == "" then return nil end
    local fields = SplitNoWCL(payload, "@", 6)
    local packed = fields[5]
    if not packed or packed == "" then return nil end
    local assignments, overrides = {}, {}
    for item in packed:gmatch("[^;]+") do
        if item:sub(1, 3) == "!e|" then
            local parts = SplitNoWCL(item, "|", 10)
            local key, name = parts[2], UnescapeNoWCL(parts[4])
            local index = key and NOWCL_KEY_INDEX[key]
            if index and parts[7] == "v" and name ~= "" then assignments[index] = name end
        elseif item:sub(1, 4) ~= "!r2|" then
            local key, name = item:match("^([^|]+)|(.+)$")
            local index = key and NOWCL_KEY_INDEX[key]
            if index then overrides[index] = UnescapeNoWCL(name) end
        end
    end
    for index, name in pairs(overrides) do
        if not assignments[index] then assignments[index] = name end
    end
    if not next(assignments) then return nil end
    return assignments
end

local nclChunks = {}

local function OnNoWCLAddon(msg, sender)
    local parts = SplitNoWCL(tostring(msg or ""), "\1", 5)
    if parts[1] ~= "CFG" or #parts < 5 then return end
    local id, seq, total = parts[2], tonumber(parts[3]), tonumber(parts[4])
    if not id or not seq or not total then return end
    local now = GetTime()
    for key, chunk in pairs(nclChunks) do
        if now - (chunk.at or 0) > 60 then nclChunks[key] = nil end
    end
    local key = tostring(sender) .. "\0" .. tostring(id)
    local chunk = nclChunks[key]
    if not chunk then
        chunk = { total = total, parts = {}, count = 0, at = now }
        nclChunks[key] = chunk
    end
    if not chunk.parts[seq] then
        chunk.parts[seq] = parts[5] or ""
        chunk.count = chunk.count + 1
    end
    if chunk.count >= chunk.total then
        nclChunks[key] = nil
        local assignments = ParseNoWCLConfig(table.concat(chunk.parts))
        if assignments then QueueExternal("NoWCL 团队BUFF配置", ShortName(sender), assignments) end
    end
end
BuffLite.ParseNoWCLConfig = ParseNoWCLConfig
BuffLite.OnNoWCLAddon = OnNoWCLAddon

local function ParseNoWCLLine(text)
    local cleaned = StripFormat(text)
    local pos = cleaned:find("：", 1, true)
    local len = #"："
    if not pos then pos = cleaned:find(":", 1, true); len = 1 end
    if not pos then return nil end
    local owner = Trim(cleaned:sub(1, pos - 1))
    if owner == "" or owner == "待安排" then return nil end
    local rest = cleaned:sub(pos + len)
    local assignments = {}
    local start = 1
    while true do
        local sep = rest:find("、", start, true)
        local item = sep and rest:sub(start, sep - 1) or rest:sub(start)
        item = Trim(item)
        local id = tonumber(item:match("|Hspell:(%d+)"))
        local index = id and BUFF_BY_ID[id]
        if not index then
            local label = item:match("|h%[(.-)%]|h") or item:gsub("^%[", ""):gsub("%]$", "")
            index = NOWCL_LABEL_INDEX[label]
        end
        if not index then
            for i, def in ipairs(BUFF_DEFS) do
                if item == def.label or item == def.label .. "祝福" then index = i break end
            end
        end
        if index then assignments[index] = owner end
        if not sep then break end
        start = sep + #"、"
    end
    if not next(assignments) then return nil end
    return assignments
end

local nclAnnounceUntil = {}
local nclIgnoreUntil = {}
local titanAnnounceUntil = {}

local function OnExternalChat(text, playerName)
    local sender = ShortName(playerName)
    if not sender or sender == UnitName("player") then return end
    local member = BuffLite.FindRosterMember(sender)
    if not member then return end
    local isLeader = member.rank == 2
    local authority = isLeader or member.rank == 1
    if not authority then return end
    local cleaned = StripFormat(text)
    if cleaned:find("[NCL] 团队 Buff 安排", 1, true) then
        -- 只有团长在 NoWCL 里点了「通报安排」按钮才会发出这条消息；助理或自动广播不接受。
        if isLeader then
            nclAnnounceUntil[sender] = GetTime() + 15
        else
            nclIgnoreUntil[sender] = GetTime() + 15
        end
        return
    end
    if nclIgnoreUntil[sender] and GetTime() <= nclIgnoreUntil[sender] then return end
    if nclAnnounceUntil[sender] and GetTime() <= nclAnnounceUntil[sender] then
        local assignments = ParseNoWCLLine(text)
        if assignments then QueueExternal("NoWCL", sender, assignments); return end
    end
    if cleaned:find("【泰坦团" .. "队助手】本次BUFF分配如下", 1, true) then
        titanAnnounceUntil[sender] = GetTime() + 15
        return
    end
    if cleaned:find("→", 1, true) and not (titanAnnounceUntil[sender] and GetTime() <= titanAnnounceUntil[sender]) then
        return
    end
    local index, name = ParseSpellLine(text)
    if index and name then QueueExternal("团队频道", sender, { [index] = name }) end
end

local function NormalizeAssign(assign)
    return tostring(assign or ""):lower():gsub("n", "0")
end

local function PallyIndexForAssign(assign)
    local normalized = NormalizeAssign(assign)
    for i, def in ipairs(BUFF_DEFS) do
        if def.pally and NormalizeAssign(def.pally) == normalized then return i end
    end
end

local function OnAddonExternal(prefix, msg, channel, sender)
    if prefix == "PLPWR" then
        local name, assign = tostring(msg or ""):match("^PASSIGN%s+(.-)@([0-9nN]+)")
        if name and assign then
            local index = PallyIndexForAssign(assign)
            if index then QueueExternal("PallyPower", ShortName(sender), { [index] = Trim(name) }) end
        end
    elseif (prefix == "EMUCOM" or prefix == "ATEADD" or prefix == "ATECOM" or prefix == "EMUADD")
        and BuffLite.HandleTalentEmuMessage then
        BuffLite.HandleTalentEmuMessage(msg, sender)
    end
end

local BUFF_KEYWORDS = {
    { index = 1, keywords = { "庇护" } },
    { index = 2, keywords = { "力量" } },
    { index = 3, keywords = { "王者" } },
    { index = 4, keywords = { "智慧" } },
    { index = 5, keywords = { "暗抗", "暗影防护" } },
    { index = 6, keywords = { "耐力" } },
    { index = 7, keywords = { "精神" } },
    { index = 8, keywords = { "爪子", "野性" } },
    { index = 9, keywords = { "智力" } },
}
local reminderChatCooldown = {}

local function IsSelfLeaderOrAssistant()
    local me = UnitName("player")
    local member = me and BuffLite.FindRosterMember(me)
    return member and (member.rank == 1 or member.rank == 2)
end

function BuffLite.OnBuffReminderChat(text, playerName)
    if DB().settings.sendTips == false then return end
    if not IsSelfLeaderOrAssistant() then return end
    if type(text) ~= "string" or #text == 0 or #text > 200 then return end
    local sender = ShortName(playerName)
    local member = sender and BuffLite.FindRosterMember(sender)
    if not member or not member.unit then return end
    for _, entry in ipairs(BUFF_KEYWORDS) do
        local hit = false
        for _, word in ipairs(entry.keywords) do
            if text:find(word, 1, true) then hit = true; break end
        end
        if hit then
            local def = BUFF_DEFS[entry.index]
            if def and UnitExists(member.unit) and not UnitHasBuff(member.unit, def) then
                local key = tostring(member.name) .. ":" .. tostring(entry.index)
                local now = GetTime()
                if not reminderChatCooldown[key] or now - reminderChatCooldown[key] > 30 then
                    local owner = GetMonitorOwner(entry.index)
                    if owner and owner ~= member.name then
                        local message = string.format("有1名玩家缺少%s：%s", GetLink(def), member.name)
                        SendChatMessage(message, "WHISPER", nil, owner)
                        reminderChatCooldown[key] = now
                    end
                end
            end
        end
    end
end

local function HandleFishFeastCast(...)
    local args = { ... }
    local subevent = args[2]
    local sourceName = args[5]
    local spellID = args[12]
    if not subevent and CombatLogGetCurrentEventInfo then
        local info = { CombatLogGetCurrentEventInfo() }
        subevent, sourceName, spellID = info[2], info[5], info[12]
    end
    if subevent ~= "SPELL_CAST_SUCCESS" or tonumber(spellID) ~= 57426 then return end
    if not IsInRaid() then return end
    local me = UnitName("player")
    local member = me and BuffLite.FindRosterMember(me)
    if not member or (member.rank ~= 1 and member.rank ~= 2) then return end
    local sender = ShortName(sourceName or "")
    if not sender or sender == "" then return end
    local link = select(2, GetItemInfo(43015)) or "鱼肉筵席"
    SendChatMessage(sender .. "放鱼了" .. link .. "，大家快吃！", "RAID_WARNING")
end

local function BuffLiteWhisperFilter(_, event, msg)
    if DB().settings.banWhisper ~= true then return end
    if type(msg) == "string" and msg:find("通知: 你的任务=>", 1, true) then return true end
end
if ChatFrame_AddMessageEventFilter then
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER_INFORM", BuffLiteWhisperFilter)
    pcall(ChatFrame_AddMessageEventFilter, "CHAT_MSG_WHISPER", BuffLiteWhisperFilter)
end

local function SetupBuffLiteEvents()
    local frame = CreateFrame("Frame")
    local chatEvents = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
        "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }
    for _, event in ipairs(chatEvents) do frame:RegisterEvent(event) end
    frame:RegisterEvent("CHAT_MSG_ADDON")
    frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    frame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3, arg4, arg5)
        if event == "CHAT_MSG_ADDON" then
            OnAddonExternal(arg1, arg2, arg3, arg5)
        elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
            HandleFishFeastCast(arg1, arg2, arg3, arg4, arg5)
        else
            OnExternalChat(arg1, arg2)
            if BuffLite.OnBuffReminderChat then BuffLite.OnBuffReminderChat(arg1, arg2) end
        end
    end)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        for _, prefix in ipairs({ "PLPWR", "EMUCOM", "ATEADD", "ATECOM", "EMUADD" }) do
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, prefix)
        end
    end
end


-- ============================================================
-- 天赋更新 / TalentEmu 远程观察兼容
-- ============================================================
local B64, DEB64 = {}, {}
for i = 0, 9 do B64[i] = tostring(i) end
B64[10] = "-"; B64[11] = "="
for i = 0, 25 do B64[12 + i] = string.char(65 + i); B64[38 + i] = string.char(97 + i) end
for i = 0, 63 do DEB64[B64[i]] = i end

local CLASS_BY_INDEX = { [1] = 11, [2] = 3, [3] = 8, [4] = 2, [5] = 5, [6] = 4, [7] = 7, [8] = 9, [9] = 1, [10] = 6, [11] = 10, [12] = 12 }
local CLASS_FILE_BY_ID = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [6] = "DEATHKNIGHT", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [10] = "MONK", [11] = "DRUID", [12] = "DEMONHUNTER" }
local TALENT_TAB_COUNTS = {
    WARRIOR = { 31, 27, 27 }, PALADIN = { 26, 26, 28 }, HUNTER = { 26, 27, 28 },
    ROGUE = { 27, 28, 30 }, PRIEST = { 28, 27, 29 }, DEATHKNIGHT = { 28, 32, 31 },
    SHAMAN = { 26, 30, 26 }, MAGE = { 30, 28, 32 }, WARLOCK = { 28, 27, 27 }, DRUID = { 29, 30, 27 },
}
local clientMajor = math.floor((tonumber((select(4, GetBuildInfo()))) or 38001) / 10000)

local function DecodeTalentBlock(code)
    local out, raw, magic, n = {}, 0, 1, 0
    for index = 1, #code do
        local c = code:sub(index, index)
        if c ~= ":" then
            local digit = DEB64[c]
            if not digit then return "" end
            raw = raw + digit * magic
            magic = magic * 64
            n = n + 1
        end
        if c == ":" or n == 5 or index == #code then
            magic, n = 1, 0
            local count = 0
            while raw > 0 do
                local val = raw % 6
                out[#out + 1] = string.sub("012345", val + 1, val + 1)
                raw = (raw - val) / 6
                count = count + 1
            end
            while count < 11 do out[#out + 1] = "0"; count = count + 1 end
        end
    end
    return table.concat(out)
end

local function DecodeTalentV2(code)
    if code:sub(1, 2) ~= "!T" then return end
    if DEB64[code:sub(3, 3)] ~= clientMajor then return end
    local version = DEB64[code:sub(4, 4)]
    local body = code:sub(5)
    if version ~= 1 and version ~= 2 then return end
    if version == 1 then
        local classID = CLASS_BY_INDEX[DEB64[body:sub(1, 1)] or -1]
        if not classID then return end
        return { class = classID, activeGroup = 1, talents = { DecodeTalentBlock(body:sub(2, -3)) } }
    end
    local classID = CLASS_BY_INDEX[DEB64[body:sub(1, 1)] or -1]
    local numGroups = DEB64[body:sub(4, 4)]
    local activeGroup = DEB64[body:sub(5, 5)]
    local len1 = DEB64[body:sub(6, 6)]
    if not classID or not numGroups or not activeGroup or not len1 then return end
    local code1 = body:sub(7, 6 + len1)
    if #code1 ~= len1 then return end
    local talents = { DecodeTalentBlock(code1) }
    if numGroups > 1 then
        local len2 = DEB64[body:sub(7 + len1, 7 + len1)]
        if not len2 then return end
        talents[2] = DecodeTalentBlock(body:sub(8 + len1, 7 + len1 + len2))
    end
    return { class = classID, activeGroup = activeGroup, talents = talents }
end

local function TalentSpecFromCode(classFile, code)
    local counts = classFile and TALENT_TAB_COUNTS[classFile]
    if not counts or type(code) ~= "string" then return nil end
    local pos, best, bestPoints = 1, nil, 0
    for tab = 1, 3 do
        local points = 0
        for _ = 1, counts[tab] do
            points = points + (tonumber(code:sub(pos, pos)) or 0)
            pos = pos + 1
        end
        if points > 0 and points >= bestPoints then best, bestPoints = tab, points end
    end
    return best
end

local function SaveTalentSpec(name, classFile, code)
    local spec = TalentSpecFromCode(classFile, code)
    if spec then
        DB().talents[name] = spec
        Persist()
        if BuffLite.RefreshBuffTalentLabels then BuffLite.RefreshBuffTalentLabels() end
    end
    return spec
end

local recvTalentBuffers = {}
local function HandleTalentEmuMessage(msg, sender)
    if type(msg) ~= "string" or #msg == 0 or #msg > 12288 then return end
    if msg:sub(1,1) == "!" and msg:sub(1,2) == "!P" then
        local num = (DEB64[msg:sub(5,5)] or -1) + (DEB64[msg:sub(6,6)] or 0) * 64
        local idx = (DEB64[msg:sub(7,7)] or -1) + (DEB64[msg:sub(8,8)] or 0) * 64
        if num < 1 or idx < 1 or idx > num then return end
        local key = tostring(sender)
        local buf = recvTalentBuffers[key] or {}
        buf[num] = buf[num] or {}
        buf[num].parts = buf[num].parts or {}
        buf[num].parts[idx] = msg:sub(9)
        local got = buf[num].parts
        for i = 1, num do if not got[i] then return end end
        recvTalentBuffers[key] = nil
        msg = table.concat(got)
    end
    local pos = 1
    while pos <= #msg do
        local first, last, code = string.find(msg, "(![^!]+)", pos)
        if not first then break end
        if code:sub(1,2) == "!T" then
            local decoded = DecodeTalentV2(code)
            if decoded and decoded.talents then
                local classFile = CLASS_FILE_BY_ID[decoded.class]
                local name = ShortName(sender)
                local member = BuffLite.FindRosterMember(name)
                if not classFile and member then classFile = member.class end
                local code1 = decoded.talents[decoded.activeGroup or 1] or decoded.talents[1]
                SaveTalentSpec(name, classFile, code1)
            end
        end
        pos = last + 1
    end
end

local function CheckOtherTalent(member, spec, group)
    if not member or not spec then return spec end
    local class = member.class
    if class == "DEATHKNIGHT" and spec == 1 then
        spec = 4
        for i = 1, 31 do
            local talentName, _, tier, column, rank, maxRank = GetTalentInfo(1, i, true, nil, group)
            if talentName and tier == 9 and column == 1 and maxRank > 0 and rank > 0 then
                spec = 1
                break
            end
        end
    elseif class == "PALADIN" and spec == 3 then
        for i = 1, 31 do
            local talentName, _, tier, column, rank, maxRank = GetTalentInfo(2, i, true, nil, group)
            if talentName and tier == 3 and column == 1 and maxRank > 0 and rank > 0 then
                spec = 4
                break
            end
        end
    elseif class == "WARRIOR" and spec == 1 then
        for i = 1, 31 do
            local talentName, _, tier, column, rank, maxRank = GetTalentInfo(3, i, true, nil, group)
            if talentName and tier == 3 and column == 2 and maxRank > 0 and rank > 0 then
                spec = 3
                break
            end
        end
    end
    return spec
end

local inspectQueue, inspectIndex, inspectBusy = {}, 0, false
local inspectWaitToken = 0
local inspectFrame = CreateFrame("Frame")
inspectFrame:RegisterEvent("INSPECT_READY")

local function AdvanceInspect()
    inspectBusy = false
    inspectIndex = inspectIndex + 1
    while inspectIndex <= #inspectQueue do
        local member = inspectQueue[inspectIndex]
        local unit = member.unit
        if unit and UnitExists(unit) then
            local isSelf = unit == "player" or member.name == UnitName("player")
            local canNative = isSelf
            if not canNative and CheckInteractDistance then
                local ok, can = pcall(CheckInteractDistance, unit, 1)
                canNative = ok and can and true or false
            end
            if not canNative then
                -- 超出原生观察距离：走 TalentEmu 远程观察请求（!Q<clientMajor><libMajor>TE）。
                if DB().settings.talentRemote ~= false then
                    local target = member.name
                    local query = "!Q" .. (B64[clientMajor] or "3") .. (B64[2] or "2") .. "TE"
                    pcall(C_ChatInfo.SendAddonMessage, "EMUCOM", query, "WHISPER", target)
                    pcall(C_ChatInfo.SendAddonMessage, "EMUCOM", "_q_tal", "WHISPER", target)
                end
            else
                inspectBusy = true
                local ok = pcall(NotifyInspect, unit)
                if ok then
                    local waitIndex = inspectIndex
                    inspectWaitToken = inspectWaitToken + 1
                    local waitToken = inspectWaitToken
                    C_Timer.After(1.5, function()
                        if inspectBusy and inspectIndex == waitIndex and inspectWaitToken == waitToken then
                            inspectBusy = false
                            AdvanceInspect()
                        end
                    end)
                    return
                end
            end
        end
        inspectIndex = inspectIndex + 1
    end
    print("|cff66ccff[WhoAdd Lite]|r 天赋更新完成。")
end

inspectFrame:SetScript("OnEvent", function(_, _, guid)
    if not inspectBusy then return end
    local member = inspectQueue[inspectIndex]
    if not member or (guid and UnitGUID(member.unit or "") ~= guid) then return end
    local group = GetActiveTalentGroup and GetActiveTalentGroup(true) or nil
    local best, bestPoints
    for tab = 1, 3 do
        local info = { GetTalentTabInfo(tab, true, nil, group) }
        local points = tonumber(info[5]) or tonumber(info[3]) or 0
        if points > 0 and (not best or points >= bestPoints) then best, bestPoints = tab, points end
    end
    if best and GetTalentInfo then
        local ok, adjusted = pcall(CheckOtherTalent, member, best, group)
        if ok and adjusted then best = adjusted end
    end
    if best then DB().talents[member.name] = best; Persist() end
    inspectWaitToken = inspectWaitToken + 1
    if BuffLite.RefreshBuffTalentLabels then BuffLite.RefreshBuffTalentLabels() end
    C_Timer.After(0.4, AdvanceInspect)
end)

function BuffLite.UpdateTalents()
    inspectQueue, inspectIndex, inspectBusy = BuffLite.GetRoster(), 0, false
    AdvanceInspect()
end

function BuffLite.GetTalentSpec(name)
    return DB().talents[name]
end

local function TalentLabel(classFile, spec)
    local name = GetSpecName(classFile, spec)
    if name then return name end
    if spec then return "天赋" .. tostring(spec) end
    return "未知"
end
BuffLite.TalentLabel = TalentLabel

function BuffLite.RefreshBuffTalentLabels()
    BuffLite.talentLabels = BuffLite.talentLabels or {}
    for index = 1, #BUFF_DEFS do
        local label = BuffLite.talentLabels[index]
        if label then
            local name = DB().assignments[index] or ""
            local member = name ~= "" and BuffLite.FindRosterMember(name) or nil
            if member then
                label:SetText("天赋 " .. TalentLabel(member.class, TalentSpecOf(member)))
            else
                label:SetText("")
            end
        end
    end
end

BuffLite.HandleTalentEmuMessage = HandleTalentEmuMessage
BuffLite.DecodeTalentV2 = DecodeTalentV2
BuffLite.TalentSpecFromCode = TalentSpecFromCode


-- ============================================================
-- 通报 / PallyPower 同步
-- ============================================================
local function GetSetting(key, default)
    local value = DB().settings[key]
    if value == nil then return default end
    return value
end

function BuffLite.GetAnnouncementLines()
    local lines = { "——通报BUFF任务——" }
    for index, def in ipairs(BUFF_DEFS) do
        local name = DB().assignments[index]
        if name and name ~= "" then
            lines[#lines + 1] = "{rt1}" .. GetLink(def) .. "：" .. name
        end
    end
    return lines
end

function BuffLite.SyncPallyPower()
    if not IsSelfLeaderOrAssistant() then
        print("|cff66ccff[WhoAdd Lite]|r 需要团长或助理权限才能同步 PallyPower。")
        return 0
    end
    local sent = 0
    for index, def in ipairs(BUFF_DEFS) do
        if def.pally then
            local name = DB().assignments[index]
            if name and name ~= "" then
                if _G.PallyPower_Assignments then
                    local values = {}
                    for classIndex = 1, 10 do
                        local c = def.pally:sub(classIndex, classIndex)
                        values[classIndex] = (c ~= "" and c ~= "n") and tonumber(c) or 0
                    end
                    _G.PallyPower_Assignments[name] = values
                end
                if C_ChatInfo and C_ChatInfo.SendAddonMessage then
                    pcall(C_ChatInfo.SendAddonMessage, "PLPWR", "PASSIGN " .. name .. "@" .. def.pally, "RAID")
                    sent = sent + 1
                end
            end
        end
    end
    if sent > 0 and _G.PallyPower and _G.PallyPower.UpdateLayout then
        pcall(_G.PallyPower.UpdateLayout, _G.PallyPower)
    end
    return sent
end

local announceCooldownUntil = 0

function BuffLite.Announce()
    local now = GetTime()
    if now < announceCooldownUntil then
        print(string.format("|cff66ccff[WhoAdd Lite]|r 通报冷却中，%.1f 秒后再试。", announceCooldownUntil - now))
        return
    end
    if not IsInGroup() then
        print("|cff66ccff[WhoAdd Lite]|r 需要加入团队才能通报分BUFF。")
        return
    end
    local lines = BuffLite.GetAnnouncementLines()
    if #lines <= 1 then
        print("|cff66ccff[WhoAdd Lite]|r 分BUFF分配是空的。")
        return
    end
    local channel = IsInRaid() and "RAID" or "PARTY"
    announceCooldownUntil = now + math.max(2, #lines * 0.3 + 0.5)
    for index, line in ipairs(lines) do
        C_Timer.After((index - 1) * 0.3, function() SendChatMessage(line, channel) end)
    end
    if GetSetting("sendNoWCL", false) then
        local noLines = { "——BUFF分配——" }
        for index, def in ipairs(BUFF_DEFS) do
            local name = DB().assignments[index]
            if name and name ~= "" then noLines[#noLines + 1] = GetLink(def) .. "：" .. name end
        end
        if #noLines > 1 then
            local delay = #lines * 0.3 + 0.2
            for i, line in ipairs(noLines) do
                C_Timer.After(delay + (i - 1) * 0.3, function() SendChatMessage(line, channel) end)
            end
        end
    end
    if GetSetting("whisper", true) then
        C_Timer.After(#lines * 0.3 + 0.2, function()
            for index, def in ipairs(BUFF_DEFS) do
                local name = DB().assignments[index]
                if name and name ~= "" and name ~= UnitName("player") then
                    SendChatMessage("通知: 你的任务=> " .. GetLink(def), "WHISPER", nil, name)
                end
            end
        end)
    end
    if GetSetting("pally", true) then BuffLite.SyncPallyPower() end
end

-- ============================================================
-- 分BUFF Lite 页面
-- ============================================================
local function RefreshBuffEdits()
    local db = DB()
    for i = 1, #BUFF_DEFS do
        if BuffLite.edits[i] then BuffLite.edits[i]:SetText(db.assignments[i] or "") end
        ApplyEditClassColor(i)
    end
end

local CANDIDATE_PAGE_SIZE = 8
local candidateMenu
local candidateRows = {}
local candidateMembers = {}
local candidateOnPick
local candidateCurrentName
local candidateTitle = "选择玩家"
local candidatePage = 1
local candidatePageText
local candidateTitleText
local candidatePrev, candidateNext

local function ClassColor(classFile)
    local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not color then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x",
        math.floor((color.r or 1) * 255), math.floor((color.g or 1) * 255), math.floor((color.b or 1) * 255))
end

local function CloseCandidateMenu()
    if candidateMenu then candidateMenu:Hide() end
end

local function RenderCandidateMenu()
    if not candidateMenu then return end
    local total = #candidateMembers
    local pageCount = math.max(1, math.ceil(total / CANDIDATE_PAGE_SIZE))
    if candidatePage < 1 then candidatePage = 1 end
    if candidatePage > pageCount then candidatePage = pageCount end
    candidateTitleText:SetText(candidateTitle .. " · " .. tostring(total) .. " 人")
    local start = (candidatePage - 1) * CANDIDATE_PAGE_SIZE + 1
    for i = 1, CANDIDATE_PAGE_SIZE do
        local row = candidateRows[i]
        local member = candidateMembers[start + i - 1]
        if member then
            local spec = TalentSpecOf(member)
            local text = ClassColor(member.class) .. member.name .. "|r  ·  "
                .. TalentLabel(member.class, spec)
            local isCurrent = false
            if type(candidateCurrentName) == "function" then
                isCurrent = candidateCurrentName(member) and true or false
            elseif type(candidateCurrentName) == "string" then
                isCurrent = candidateCurrentName == member.name
            end
            if isCurrent then text = text .. "  ✓" end
            row.member = member
            row:SetText(text)
            row:Show()
        else
            row.member = nil
            row:Hide()
        end
    end
    if pageCount > 1 then
        candidatePageText:SetText(candidatePage .. "/" .. pageCount)
        candidatePrev:Show()
        candidateNext:Show()
    else
        candidatePageText:SetText("")
        candidatePrev:Hide()
        candidateNext:Hide()
    end
    local visibleCount = math.min(CANDIDATE_PAGE_SIZE, math.max(0, total - (candidatePage - 1) * CANDIDATE_PAGE_SIZE))
    candidateMenu:SetSize(250, 30 + math.max(1, visibleCount) * 22 + (pageCount > 1 and 28 or 8))
end

local function EnsureCandidateMenu()
    if candidateMenu then return candidateMenu end
    candidateMenu = CreateFrame("Frame", "WhoAddLiteBuffCandidateMenu", UIParent)
    candidateMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    candidateMenu:SetToplevel(true)
    candidateMenu:SetClampedToScreen(true)
    candidateMenu:EnableMouse(true)
    candidateMenu:SetSize(250, 150)
    UI.ApplyCard(candidateMenu, UI.colors.panel, UI.colors.border, 8)
    if candidateMenu.RegisterEvent then pcall(candidateMenu.RegisterEvent, candidateMenu, "GLOBAL_MOUSE_DOWN") end
    candidateMenu:SetScript("OnEvent", function(self, event)
        if event == "GLOBAL_MOUSE_DOWN" and self:IsShown() and not self:IsMouseOver() then
            CloseCandidateMenu()
        end
    end)

    candidateTitleText = UI.Label(candidateMenu, "", "GameFontNormal", UI.colors.accent, 230)
    candidateTitleText:SetPoint("TOPLEFT", 10, -6)

    for i = 1, CANDIDATE_PAGE_SIZE do
        local row = UI.Button(candidateMenu, "", 234, 22, "ghost")
        row:SetPoint("TOPLEFT", 8, -26 - (i - 1) * 22)
        row:SetScript("OnMouseDown", function(self)
            local member = self.member
            if member and candidateOnPick then candidateOnPick(member) end
            CloseCandidateMenu()
        end)
        candidateRows[i] = row
    end

    candidatePrev = UI.Button(candidateMenu, "上一页", 60, 18, "ghost")
    candidatePrev:SetPoint("BOTTOMLEFT", 10, 5)
    candidatePrev:SetScript("OnClick", function() candidatePage = candidatePage - 1; RenderCandidateMenu() end)
    candidateNext = UI.Button(candidateMenu, "下一页", 60, 18, "ghost")
    candidateNext:SetPoint("BOTTOMRIGHT", -10, 5)
    candidateNext:SetScript("OnClick", function() candidatePage = candidatePage + 1; RenderCandidateMenu() end)
    candidatePageText = UI.Label(candidateMenu, "", "GameFontHighlightSmall", UI.colors.textDim, 70)
    candidatePageText:SetPoint("BOTTOM", 0, 5)
    candidateMenu:Hide()
    return candidateMenu
end

function BuffLite.ShowMemberPicker(anchor, title, members, currentName, onPick)
    EnsureCandidateMenu()
    candidateMembers = members or {}
    candidateOnPick = onPick
    candidateCurrentName = currentName
    candidateTitle = title or "选择玩家"
    candidatePage = 1
    candidateMenu:ClearAllPoints()
    candidateMenu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    RenderCandidateMenu()
    candidateMenu:Show()
    candidateMenu:Raise()
end

function BuffLite.ShowCandidateMenu(index, anchor)
    local def = BUFF_DEFS[index]
    if not def then return end
    local candidates = BuffLite.GetCandidates(index)
    if #candidates == 0 then
        print("|cff66ccff[WhoAdd Lite]|r 团队里没有符合该 BUFF 的职业。")
        return
    end
    BuffLite.ShowMemberPicker(anchor, "选择「" .. def.label .. "」负责人", candidates,
        DB().assignments[index] or "",
        function(member)
            BuffLite.SetAssignment(index, member.name)
            if BuffLite.talentLabels and BuffLite.talentLabels[index] then
                BuffLite.talentLabels[index]:SetText("天赋 " .. TalentLabel(member.class, TalentSpecOf(member)))
            end
        end)
end

function BuffLite.CloseCandidateMenu()
    CloseCandidateMenu()
end

local settingsFrame

local function CreateSettingCheck(parent, text, x, y, width, key, default)
    local check = UI.Checkbox(parent, text, width or 250, function(self, checked)
        DB().settings[key] = checked and true or false
        Persist()
        if BuffLite.ApplyMonitorSettings then pcall(BuffLite.ApplyMonitorSettings) end
    end)
    check:SetPoint("TOPLEFT", x, y)
    check:SetChecked(GetSetting(key, default))
    return check
end

function BuffLite.OpenSettings()
    if not settingsFrame then
        settingsFrame = CreateFrame("Frame", "WhoAddLiteBuffSettings", UIParent)
        settingsFrame:SetSize(620, 650)
        settingsFrame:SetPoint("CENTER")
        settingsFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        settingsFrame:SetToplevel(true)
        settingsFrame:EnableMouse(true)
        UI.ApplyCard(settingsFrame, UI.colors.panel, UI.colors.border, 8)

        local title = UI.Label(settingsFrame, "分BUFF Lite 设置", "GameFontNormalLarge", UI.colors.accent)
        title:SetPoint("TOPLEFT", 18, -12)
        local close = UI.Button(settingsFrame, "×", 28, 24, "ghost")
        close:SetPoint("TOPRIGHT", -10, -10)
        close:SetScript("OnClick", function() settingsFrame:Hide() end)

        local y = -48
        local function Section(text)
            local label = UI.Label(settingsFrame, text, "GameFontNormal", UI.colors.accent)
            label:SetPoint("TOPLEFT", 18, y)
            y = y - 25
            return label
        end

        Section("通报与密语")
        CreateSettingCheck(settingsFrame, "通报任务时密语责任人", 18, y, 240, "whisper", true)
        CreateSettingCheck(settingsFrame, "通报时同步 PallyPower", 290, y, 240, "pally", true)
        y = y - 28
        CreateSettingCheck(settingsFrame, "屏蔽我通报的密语", 18, y, 240, "banWhisper", false)
        CreateSettingCheck(settingsFrame, "发送补BUFF提醒（需要你是团长或助理）", 290, y, 300, "sendTips", true)
        y = y - 28
        CreateSettingCheck(settingsFrame, "一键补BUFF提醒前显示确认窗口", 18, y, 240, "reminderConfirm", true)
        CreateSettingCheck(settingsFrame, "通报时同时发送 NoWCL 格式", 290, y, 240, "sendNoWCL", false)
        y = y - 42

        Section("不催的 BUFF（勾选后一键补BUFF提醒会跳过）")
        local col, row = 0, 0
        for index, def in ipairs(BUFF_DEFS) do
            if def.monitor and not def.noBroadcast then
                local check = UI.Checkbox(settingsFrame, "不催 " .. GetLink(def), 196, function(self, checked)
                    DB().settings["noRemind" .. index] = checked and true or nil
                    Persist()
                end)
                check:SetPoint("TOPLEFT", 18 + col * 200, y - row * 28)
                check:SetChecked(GetSetting("noRemind" .. index, false) == true)
                col = col + 1
                if col >= 3 then col = 0; row = row + 1 end
            end
        end
        y = y - math.max(1, row + (col > 0 and 1 or 0)) * 28 - 12

        Section("更新天赋")
        CreateSettingCheck(settingsFrame, "打开分BUFF页面时自动更新天赋", 18, y, 280, "autoTalent", true)
        CreateSettingCheck(settingsFrame, "使用 TalentEmu 远程观察", 290, y, 240, "talentRemote", true)
        y = y - 34
        local updateNow = UI.Button(settingsFrame, "立即更新天赋", 110, 26, "secondary")
        updateNow:SetPoint("TOPLEFT", 18, y)
        updateNow:SetScript("OnClick", function() BuffLite.UpdateTalents() end)
        y = y - 40

        Section("监控窗口")
        CreateSettingCheck(settingsFrame, "锁定监控窗位置", 18, y, 240, "monitorLocked", false)
        CreateSettingCheck(settingsFrame, "监控窗置顶显示", 290, y, 240, "monitorTop", false)
        y = y - 28
        CreateSettingCheck(settingsFrame, "隐藏已齐全的监控行", 18, y, 240, "hideComplete", false)
        local scaleButton = UI.Button(settingsFrame, "", 140, 24, "secondary")
        scaleButton:SetPoint("TOPLEFT", 290, y)
        local scaleValues = { 0.8, 0.9, 1.0, 1.1, 1.2 }
        local function RefreshScaleText()
            local v = tonumber(DB().settings.monitorScale) or 1
            scaleButton:SetText(string.format("监控窗缩放：%d%%", math.floor(v * 100 + 0.5)))
        end
        RefreshScaleText()
        scaleButton:SetScript("OnClick", function()
            local cur = tonumber(DB().settings.monitorScale) or 1
            local nextValue = scaleValues[1]
            for i, v in ipairs(scaleValues) do
                if math.abs(v - cur) < 0.01 then nextValue = scaleValues[i % #scaleValues + 1]; break end
            end
            DB().settings.monitorScale = nextValue
            Persist()
            RefreshScaleText()
            if BuffLite.ApplyMonitorSettings then BuffLite.ApplyMonitorSettings() end
        end)
        y = y - 30

        local hint = UI.Label(settingsFrame, "设置会即时保存。", "GameFontHighlightSmall", UI.colors.textDim, 500)
        hint:SetPoint("TOPLEFT", 18, y)
        local closeBtn = UI.Button(settingsFrame, "关闭", 70, 26, "secondary")
        closeBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        closeBtn:SetScript("OnClick", function() settingsFrame:Hide() end)
        settingsFrame:Hide()
    end
    settingsFrame:Show()
    settingsFrame:Raise()
end

local lastAutoTalentAt = 0

function BuffLite.BuildPage(page)
    BuffLite.page = page
    BuffLite.edits = {}

    local title = UI.Label(page, "分BUFF Lite", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 0, 0)
    local hint = UI.Label(page, "把负责人填到对应 BUFF 后面；点“选择”打开候选名单（显示天赋），点击即可指派。", "GameFontHighlightSmall", UI.colors.textDim, 760)
    hint:SetPoint("TOPLEFT", 0, -24)

    local bx = 0
    local function AddToolButton(text, width, kind, callback)
        local button = UI.Button(page, text, width, 26, kind or "secondary")
        button:SetPoint("TOPLEFT", bx, -50)
        button:SetScript("OnClick", function() callback(button) end)
        bx = bx + width + 6
        return button
    end
    AddToolButton("通报任务", 82, "primary", function() BuffLite.Announce() end)
    AddToolButton("一键安排", 82, "secondary", function() BuffLite.AutoAssign() end)
    AddToolButton("同步 PallyPower", 110, "secondary", function()
        local n = BuffLite.SyncPallyPower()
        print("|cff66ccff[WhoAdd Lite]|r 已同步 PallyPower：" .. tostring(n) .. " 条。")
    end)
    AddToolButton("监控界面", 82, "secondary", function() BuffLite.ToggleMonitor() end)
    AddToolButton("更新天赋", 82, "secondary", function() BuffLite.UpdateTalents() end)
    AddToolButton("一键补BUFF提醒", 92, "secondary", function() BuffLite.OpenReminderConfirm() end)
    AddToolButton("设置", 56, "secondary", function() BuffLite.OpenSettings() end)
    AddToolButton("查看他人分BUFF", 96, "secondary", function()
        if WhoAdd.BuffShareLite then WhoAdd.BuffShareLite.ShowPanel() end
    end)
    AddToolButton("清空", 56, "secondary", function() BuffLite.ClearAssignments() end)

    local y = -88
    for index, def in ipairs(BUFF_DEFS) do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(790, 30)
        row:SetPoint("TOPLEFT", 0, y)
        UI.ApplyCard(row, UI.colors.panelAlt, UI.colors.border, 5)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self) ShowBuffTooltip(self, def) end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(20, 20)
        icon:SetPoint("LEFT", 6, 0)
        icon:SetTexture(GetBuffTexture(def))
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

        local label = UI.Label(row, GetLink(def), "GameFontNormal", UI.colors.text, 150)
        label:SetPoint("LEFT", icon, "RIGHT", 6, 0)

        local edit = UI.EditBox(row, nil, 150, 24)
        edit:SetPoint("LEFT", label, "RIGHT", 10, 0)
        edit:SetText(DB().assignments[index] or "")
        edit:SetScript("OnTextChanged", function(self)
            local name = Trim(self:GetText())
            DB().assignments[index] = name ~= "" and name or nil
            local member = name ~= "" and BuffLite.FindRosterMember(name) or nil
            SetEditClassColor(self, member and member.class or nil)
        end)
        edit:SetScript("OnEditFocusLost", function(self)
            local name = Trim(self:GetText())
            local member = BuffLite.FindRosterMember(name)
            if member then
                DB().assignments[index] = member.name
                self:SetText(member.name)
            elseif name ~= "" then
                DB().assignments[index] = name
            end
            Persist()
            ApplyEditClassColor(index)
            C_Timer.After(0, function()
                if candidateMenu and candidateMenu:IsShown() and not candidateMenu:IsMouseOver() then
                    CloseCandidateMenu()
                end
            end)
        end)
        edit:HookScript("OnEscapePressed", function(self)
            self:ClearFocus()
            CloseCandidateMenu()
        end)
        BuffLite.edits[index] = edit

        local pick = UI.Button(row, "选择", 46, 22, "ghost")
        pick:SetPoint("LEFT", edit, "RIGHT", 8, 0)
        pick:SetScript("OnClick", function() BuffLite.ShowCandidateMenu(index, pick) end)
        edit:HookScript("OnEditFocusGained", function() BuffLite.ShowCandidateMenu(index, edit) end)

        local talent = UI.Label(row, "", "GameFontHighlightSmall", UI.colors.textDim, 130)
        talent:SetPoint("LEFT", pick, "RIGHT", 10, 0)
        row.talentLabel = talent
        row.index = index
        BuffLite.talentLabels = BuffLite.talentLabels or {}
        BuffLite.talentLabels[index] = talent

        y = y - 32
    end

    local tip = UI.Label(page, "点“设置”可配置通报、补BUFF提醒、密语和不催的 BUFF；左键小地图 ADD 打开主界面，右键一键补BUFF提醒。", "GameFontHighlightSmall", UI.colors.textDim, 760)
    tip:SetPoint("TOPLEFT", 0, y - 4)

    page:SetScript("OnShow", function()
        RefreshBuffEdits()
        BuffLite.RefreshBuffTalentLabels()
        if GetSetting("autoTalent", true) and (GetTime() - lastAutoTalentAt) > 60
            and not (InCombatLockdown and InCombatLockdown()) then
            lastAutoTalentAt = GetTime()
            BuffLite.UpdateTalents()
        end
    end)
    page:HookScript("OnHide", CloseCandidateMenu)

    return page
end

-- 初始化：注册事件与页签
SetupBuffLiteEvents()
WhoAdd.LiteTabIds = WhoAdd.LiteTabIds or {}
WhoAdd.LiteTabIds.buff = WhoAdd.AddLiteTab("分BUFF Lite", BuffLite.BuildPage)
