-- 标记锁定 Lite：WhoAdd Lite 专用的独立标记锁定页面（独立实现）。
local _, WA = ...
local WhoAdd = WA and WA.WhoAdd
if not WhoAdd then return end

local UI = WhoAdd.UI
local MarkLock = {}
WhoAdd.MarkLockLite = MarkLock

local COORDS = {
    { 0, 0.25, 0, 0.25 }, { 0.25, 0.50, 0, 0.25 }, { 0.5, 0.75, 0, 0.25 }, { 0.75, 1, 0, 0.25 },
    { 0, 0.25, 0.25, 0.5 }, { 0.25, 0.50, 0.25, 0.5 }, { 0.5, 0.75, 0.25, 0.5 }, { 0.75, 1, 0.25, 0.5 },
}
local PLANS = {
    { 2, 6, 1, 3, 4, 5, 7, 8 },
    { 1, 2, 3, 4, 5, 6, 7, 8 },
}

local function DB()
    if type(WhoAddDB) ~= "table" then WhoAddDB = {} end
    local db = WhoAddDB.markLockLite
    if type(db) ~= "table" then db = {}; WhoAddDB.markLockLite = db end
    if type(db.slots) ~= "table" then db.slots = {} end
    if type(db.order) ~= "number" then db.order = 1 end
    return db
end

local function Persist()
    if WhoAdd.Runtime and WhoAdd.Runtime.SaveSettings then
        pcall(WhoAdd.Runtime.SaveSettings, true)
    end
end

local function Trim(value) return (tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function SetLockEditColor(edit, name)
    local buff = WhoAdd.BuffLite
    if not (buff and buff.SetEditClassColor) then return end
    local class
    if name and name ~= "" then
        for _, member in ipairs(GetRoster()) do
            if member.name == name then class = member.class; break end
        end
    end
    buff.SetEditClassColor(edit, class)
end

local function GetRoster()
    local roster = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, subgroup, level, classLocal, class, zone, online, isDead, raidRole, isML, combatRole =
                GetRaidRosterInfo(i)
            if name then
                local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned("raid" .. i) or ""
                if (role == "" or role == "NONE") and combatRole then role = combatRole end
                roster[#roster + 1] = { name = name, class = class, rank = rank or 0, unit = "raid" .. i,
                    role = role, raidRole = raidRole, combatRole = combatRole }
            end
        end
    elseif IsInGroup() then
        for i = 0, GetNumSubgroupMembers() do
            local unit = i == 0 and "player" or "party" .. i
            local name = UnitName(unit)
            if name then
                local _, class = UnitClass(unit)
                local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit) or ""
                roster[#roster + 1] = { name = name, class = class, rank = 0, unit = unit,
                    role = role, combatRole = role }
            end
        end
    else
        local name = UnitName("player")
        if name then
            local _, class = UnitClass("player")
            roster[1] = { name = name, class = class, rank = 0, unit = "player", role = "NONE" }
        end
    end
    return roster
end

local function FindUnit(name)
    for _, member in ipairs(GetRoster()) do
        if member.name == name then return member.unit, member end
    end
end

local function CanTarget(name)
    if not name or name == "" then return false end
    if CanBeRaidTarget then return CanBeRaidTarget(name) and true or false end
    return FindUnit(name) ~= nil
end

local function SetSlot(i, name)
    local db = DB()
    db.slots[i] = (name and name ~= "") and name or nil
    if MarkLock.edits and MarkLock.edits[i] then
        MarkLock.edits[i]:SetText(name or "")
        SetLockEditColor(MarkLock.edits[i], name or "")
    end
    Persist()
end

local function ApplyMarks()
    local db = DB()
    for i = 1, 8 do
        local name = db.slots[i]
        if name and name ~= "" and CanTarget(name) then
            local unit = FindUnit(name)
            if unit and GetRaidTargetIndex(unit) ~= i then
                SetRaidTarget(unit, i)
            end
        end
    end
end

local tickFrame = CreateFrame("Frame")
local tickElapsed = 0
local function UpdateTick()
    if DB().active then
        tickFrame:SetScript("OnUpdate", function(_, elapsed)
            tickElapsed = tickElapsed + elapsed
            if tickElapsed >= 1 then tickElapsed = 0; ApplyMarks() end
        end)
    else
        tickFrame:SetScript("OnUpdate", nil)
    end
end

function MarkLock.SetActive(active)
    DB().active = active and true or false
    UpdateTick()
    if MarkLock.toggleButton then MarkLock.toggleButton:SetText(DB().active and "停用" or "启用") end
    Persist()
    print(DB().active and "|cff00ff00[WhoAdd Lite]|r 已启用标记锁定！" or "|cffff0000[WhoAdd Lite]|r 已停用标记锁定！")
end

local TANK_CLASS = { DEATHKNIGHT = true, WARRIOR = true, DRUID = true, PALADIN = true, MONK = true }

local function IsMainAssistMember(member)
    if member and member.raidRole == "MAINASSIST" then return true end
    if not (GetPartyAssignment and member and member.unit) then return false end
    local ok, value = pcall(GetPartyAssignment, "MAINASSIST", member.unit)
    return ok and value and true or false
end

local function IsTankMember(member)
    local buff = WhoAdd.BuffLite
    local spec = buff and buff.TalentSpecOf and buff.TalentSpecOf(member) or nil
    if spec then
        if buff.IsTankMember then
            local ok, result = pcall(buff.IsTankMember, member)
            if ok and result then return true end
        end
        if member.class == "DRUID" and spec == 2 then
            return member.combatRole == "TANK" or member.role == "TANK"
        end
        return false
    end
    if member.raidRole == "MAINTANK" or member.combatRole == "TANK" or member.role == "TANK" then
        return true
    end
    if GetPartyAssignment and member.unit then
        local ok, value = pcall(GetPartyAssignment, "MAINTANK", member.unit)
        if ok and value then return true end
    end
    return false
end

local function GetAutoTanks()
    local tanks = {}
    -- 完整版：按团队名单原顺序筛选坦克职业中的坦克，并排除主助理。
    for _, member in ipairs(GetRoster()) do
        if TANK_CLASS[member.class] and not IsMainAssistMember(member) and IsTankMember(member) then
            tanks[#tanks + 1] = member
        end
    end
    return tanks
end

function MarkLock.AutoAssign()
    local tanks = GetAutoTanks()
    local db = DB()
    db.slots = {}
    local plan = PLANS[db.order] or PLANS[1]
    for index = 1, math.min(#tanks, 8) do
        db.slots[plan[index]] = tanks[index].name
    end
    for i = 1, 8 do
        if MarkLock.edits and MarkLock.edits[i] then
            MarkLock.edits[i]:SetText(db.slots[i] or "")
            SetLockEditColor(MarkLock.edits[i], db.slots[i] or "")
        end
    end
    Persist()
    if db.active then ApplyMarks() end
end

function MarkLock.Clear()
    local db = DB()
    db.slots = {}
    for i = 1, 8 do
        if MarkLock.edits and MarkLock.edits[i] then
            MarkLock.edits[i]:SetText("")
            SetLockEditColor(MarkLock.edits[i], "")
        end
    end
    for _, member in ipairs(GetRoster()) do
        if member.unit then pcall(SetRaidTarget, member.unit, 0) end
    end
    Persist()
end

function MarkLock.SwitchOrder()
    local db = DB()
    db.order = db.order % #PLANS + 1
    if MarkLock.orderButton then MarkLock.orderButton:SetText("标记顺序 " .. db.order .. "/" .. #PLANS) end
    Persist()
end

local function CycleTarget(i)
    local roster = GetRoster()
    if #roster == 0 then return end
    local current = DB().slots[i] or ""
    local pos = 0
    for k, member in ipairs(roster) do if member.name == current then pos = k; break end end
    SetSlot(i, roster[(pos % #roster) + 1].name)
end

local function ShowPicker(i, anchor)
    local buff = WhoAdd.BuffLite
    if buff and buff.ShowMemberPicker then
        buff.ShowMemberPicker(anchor, "选择标记 " .. tostring(i) .. " 的玩家", GetRoster(), DB().slots[i],
            function(member) SetSlot(i, member.name) end)
        return
    end
    CycleTarget(i)
end

function MarkLock.BuildPage(page)
    MarkLock.page = page
    MarkLock.edits = {}
    local title = UI.Label(page, "标记锁定 Lite", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 0, 0)
    local hint = UI.Label(page, "给 8 个团队标记填写玩家名；点“启用”后每秒自动保持这些标记。", "GameFontHighlightSmall", UI.colors.textDim, 760)
    hint:SetPoint("TOPLEFT", 0, -24)

    local x = 0
    local function Tool(text, width, kind, cb)
        local b = UI.Button(page, text, width, 26, kind or "secondary")
        b:SetPoint("TOPLEFT", x, -50)
        b:SetScript("OnClick", function() cb(b) end)
        x = x + width + 6
        return b
    end
    MarkLock.toggleButton = Tool("启用", 72, "primary", function() MarkLock.SetActive(not DB().active) end)
    local autoButton = Tool("一键安排", 82, "secondary", function() MarkLock.AutoAssign() end)
    MarkLock.autoButton = autoButton
    autoButton:HookScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine("一键安排", 1, 1, 1)
        local plan = PLANS[DB().order] or PLANS[1]
        GameTooltip:AddLine("把所有坦克依次安排为：" .. table.concat(plan, " → "), 1, 0.82, 0, true)
        for _, member in ipairs(GetAutoTanks()) do
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[member.class]
            GameTooltip:AddLine(member.name or "", color and color.r or 1, color and color.g or 1, color and color.b or 1)
        end
        GameTooltip:Show()
    end)
    autoButton:HookScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    MarkLock.orderButton = Tool("标记顺序 1/" .. #PLANS, 110, "secondary", function() MarkLock.SwitchOrder() end)
    Tool("重置", 60, "secondary", function() MarkLock.Clear() end)

    local y = -90
    for i = 1, 8 do
        local row = CreateFrame("Frame", nil, page)
        row:SetSize(500, 30)
        row:SetPoint("TOPLEFT", 0, y)
        UI.ApplyCard(row, UI.colors.panelAlt, UI.colors.border, 5)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(22, 22)
        icon:SetPoint("LEFT", 5, 0)
        icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
        local c = COORDS[i]
        icon:SetTexCoord(c[1], c[2], c[3], c[4])
        local num = UI.Label(row, tostring(i), "GameFontNormalSmall", UI.colors.textDim, 18)
        num:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        local edit = UI.EditBox(row, nil, 150, 24)
        edit:SetPoint("LEFT", num, "RIGHT", 4, 0)
        edit:SetText(DB().slots[i] or "")
        SetLockEditColor(edit, DB().slots[i] or "")
        edit:SetScript("OnTextChanged", function(self)
            local name = Trim(self:GetText())
            DB().slots[i] = name ~= "" and name or nil
            SetLockEditColor(self, name)
        end)
        edit:SetScript("OnEditFocusLost", function(self)
            Persist()
            C_Timer.After(0, function()
                local buff = WhoAdd.BuffLite
                if buff and buff.CloseCandidateMenu then buff.CloseCandidateMenu() end
            end)
        end)
        edit:HookScript("OnEscapePressed", function(self)
            self:ClearFocus()
            local buff = WhoAdd.BuffLite
            if buff and buff.CloseCandidateMenu then buff.CloseCandidateMenu() end
        end)
        MarkLock.edits[i] = edit
        local pick = UI.Button(row, "选择", 46, 22, "ghost")
        pick:SetPoint("LEFT", edit, "RIGHT", 8, 0)
        pick:SetScript("OnClick", function() ShowPicker(i, pick) end)
        edit:HookScript("OnEditFocusGained", function() ShowPicker(i, edit) end)
        y = y - 32
    end

    local tip = UI.Label(page, "只对团长/助理生效；鼠标提示中会显示自动标记。", "GameFontHighlightSmall", UI.colors.textDim, 500)
    tip:SetPoint("TOPLEFT", 0, y - 4)

    page:SetScript("OnShow", function()
        MarkLock.toggleButton:SetText(DB().active and "停用" or "启用")
        MarkLock.orderButton:SetText("标记顺序 " .. tostring(DB().order) .. "/" .. #PLANS)
        for i = 1, 8 do
            if MarkLock.edits[i] then
                MarkLock.edits[i]:SetText(DB().slots[i] or "")
                SetLockEditColor(MarkLock.edits[i], DB().slots[i] or "")
            end
        end
        for _, member in ipairs(GetRoster()) do
            if member.unit and GetRaidTargetIndex and GetRaidTargetIndex(member.unit) then
                -- 仅刷新显示，不改变现有标记。
            end
        end
    end)
    return page
end

UpdateTick()
WhoAdd.LiteTabIds = WhoAdd.LiteTabIds or {}
WhoAdd.LiteTabIds.marklock = WhoAdd.AddLiteTab("标记锁定 Lite", MarkLock.BuildPage)
