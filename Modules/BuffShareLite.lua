-- BuffShareLite：WhoAdd Lite 的分BUFF共享（兼容原版 WhoAddBuff 协议，响应带 Lite 标记）。
local _, WA = ...
local WhoAdd = WA and WA.WhoAdd
if not WhoAdd then return end

local UI = WhoAdd.UI
local BuffLite = WhoAdd.BuffLite
local BuffShareLite = {}
WhoAdd.BuffShareLite = BuffShareLite

local PREFIX = "WhoAddBuff"
local CHUNK_SIZE = 180

local results = {}
local chunks = {}
local lastRequestAt = 0
local lastReply = {}
local responseId = 0
local rowFrames = {}
local panel, scroll, content, emptyLabel

local function Trim(v) return (tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

local function Encode(assignments)
    local parts = {}
    for index=1,#(BuffLite and BuffLite.BUFF_DEFS or {}) do
        local name = assignments[index]
        if name and name ~= "" then parts[#parts+1] = index .. "=" .. name end
    end
    return table.concat(parts, ";")
end

local function Decode(data)
    local map = {}
    for item in tostring(data or ""):gmatch("[^;]+") do
        local index, name = item:match("^(%d+)=(.-)$")
        index = tonumber(index)
        if index and name and name ~= "" then map[index] = name end
    end
    return map
end

local function GetSnapshot()
    if BuffLite and BuffLite.GetAllAssignments then return BuffLite.GetAllAssignments() end
    return {}
end

local function ValidateAssignments(assign)
    local valid = {}
    for index, name in pairs(assign or {}) do
        local candidates = BuffLite.GetCandidates(index)
        for _, member in ipairs(candidates) do
            if member.name == name then valid[index] = name; break end
        end
    end
    return valid
end

local function RankText(sender)
    local member = BuffLite.FindRosterMember(sender)
    if member and member.rank == 2 then return "团长" end
    if member and member.rank == 1 then return "助理" end
    return "团队成员"
end

local function FormatSummary(assign)
    local out = {}
    for index=1,#(BuffLite and BuffLite.BUFF_DEFS or {}) do
        local name = assign[index]
        if name then
            local label = "BUFF"..index
            local ok, link = pcall(function() return BuffLite.GetLink and BuffLite.GetLink(BuffLite.BUFF_DEFS[index]) end)
            if ok and link then label = link end
            out[#out+1] = label .. "→" .. name
        end
    end
    return table.concat(out, "、")
end

local function MakeCopyButton(row, sender, data)
    local button = UI.Button(row, "复制", 58, 24, "secondary")
    button:SetPoint("RIGHT", -8, 0)
    button:SetScript("OnClick", function()
        local valid = ValidateAssignments(data.assignments)
        if not next(valid) then return end
        BuffLite.ApplyAssignments(valid)
        print("|cff66ccff[WhoAdd Lite]|r 已复制 " .. tostring(sender) .. " 的 " .. tostring(#valid) .. " 条分BUFF分配。")
    end)
end

local function Rebuild()
    if not panel then return end
    for _, frame in ipairs(rowFrames) do frame:Hide(); frame:SetParent(nil) end
    rowFrames = {}
    local names = {}
    for sender in pairs(results) do names[#names+1] = sender end
    table.sort(names)
    if #names == 0 then
        if emptyLabel then emptyLabel:Show() end
        if content then content:SetHeight(40) end
    else
        if emptyLabel then emptyLabel:Hide() end
        local y = 0
        for _, sender in ipairs(names) do
            local data = results[sender]
            local row = CreateFrame("Frame", nil, content)
            row:SetSize(520, 44)
            row:SetPoint("TOPLEFT", 0, -y)
            UI.ApplyCard(row, UI.colors.panelAlt, UI.colors.border, 6)
            local nameLabel = UI.Label(row, sender .. "（" .. RankText(sender) .. "）", "GameFontNormal", UI.colors.accent, 180)
            nameLabel:SetPoint("TOPLEFT", 8, -4)
            local summary = UI.Label(row, FormatSummary(data.assignments), "GameFontHighlightSmall", UI.colors.text, 320)
            summary:SetPoint("TOPLEFT", 8, -21)
            summary:SetWordWrap(true)
            summary:SetJustifyH("LEFT")
            MakeCopyButton(row, sender, data)
            rowFrames[#rowFrames+1] = row
            y = y + 50
        end
        if content then content:SetHeight(math.max(y, 40)) end
    end
    if scroll and scroll.UpdateScrollRange then scroll.UpdateScrollRange() end
end

local function EnsurePanel()
    if panel then return end
    panel = CreateFrame("Frame", "WhoAddLiteBuffSharePanel", UIParent)
    panel:SetSize(560, 420)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    UI.ApplyCard(panel, UI.colors.panel, UI.colors.border, 8)

    local title = UI.Label(panel, "查看他人分BUFF（Lite）", "GameFontNormalLarge", UI.colors.accent)
    title:SetPoint("TOPLEFT", 16, -12)
    local close = UI.Button(panel, "×", 28, 24, "ghost")
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() panel:Hide() end)

    scroll = UI.CreateScroll(panel, "WhoAddLiteBuffShareScroll")
    scroll:SetPoint("TOPLEFT", 14, -66)
    scroll:SetPoint("BOTTOMRIGHT", -18, 44)
    content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(520)
    content:SetHeight(40)
    scroll:SetScrollChild(content)

    emptyLabel = UI.Label(content, "正在等待其他 WhoAdd 用户回应……", "GameFontHighlightSmall", UI.colors.textDim, 500)
    emptyLabel:SetPoint("TOPLEFT", 4, 0)

    local refresh = UI.Button(panel, "重新查询", 84, 26, "secondary")
    refresh:SetPoint("BOTTOMLEFT", 16, 12)
    refresh:SetScript("OnClick", function() BuffShareLite.ShowPanel() end)
    local closeBtn = UI.Button(panel, "关闭", 64, 26, "secondary")
    closeBtn:SetPoint("BOTTOMRIGHT", -16, 12)
    closeBtn:SetScript("OnClick", function() panel:Hide() end)
    panel:Hide()
end

local function SendQuery()
    if not IsInGroup() then
        print("|cff66ccff[WhoAdd Lite]|r 需要组队后才能查看其他 WhoAdd 用户的分BUFF。")
        return false
    end
    lastRequestAt = GetTime()
    results = {}
    chunks = {}
    Rebuild()
    local channel = IsInRaid() and "RAID" or "PARTY"
    C_ChatInfo.SendAddonMessage(PREFIX, "R1L", channel)
    return true
end

function BuffShareLite.ShowPanel()
    EnsurePanel()
    panel:Show()
    panel:Raise()
    SendQuery()
end

local function Reply(target)
    local now = GetTime()
    if lastReply[target] and now - lastReply[target] < 2 then return end
    local payload = Encode(GetSnapshot())
    if payload == "" then return end
    responseId = responseId + 1
    local id = tostring(responseId)
    local total = math.max(1, math.ceil(#payload / CHUNK_SIZE))
    for seq = 1, total do
        local chunk = payload:sub((seq - 1) * CHUNK_SIZE + 1, seq * CHUNK_SIZE)
        -- A1L 结尾的 L 是 Lite 标记：原版看到 A1L 就知道是 Lite 回复。
        C_ChatInfo.SendAddonMessage(PREFIX,
            "A1L|" .. id .. "|" .. seq .. "|" .. total .. "|" .. chunk,
            "WHISPER", target)
    end
    lastReply[target] = now
end

local function OnAddonEvent(_, event, prefix, msg, channel, _, sender)
    if prefix ~= PREFIX or not msg or not sender then return end
    local s = tostring(sender):match("^([^-]+)") or tostring(sender)
    if s == UnitName("player") then return end
    if not BuffLite.FindRosterMember(s) then return end
    if msg == "R1" or msg == "R1L" then
        C_Timer.After(math.random() * 0.5, function() Reply(s) end)
        return
    end
    if GetTime() - lastRequestAt > 20 then return end
    local fields = {}
    for item in tostring(msg):gmatch("([^|]+)") do fields[#fields+1] = item end
    local tag = fields[1]
    if tag ~= "A1" and tag ~= "A1L" then return end
    local id, seq, total = tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4])
    if not id or not seq or not total or total < 1 or total > 20 or seq < 1 or seq > total then return end
    local key = tostring(s) .. "|" .. tostring(id)
    local record = chunks[key]
    if not record then record = { total = total, parts = {}, count = 0, at = GetTime() }; chunks[key] = record end
    if not record.parts[seq] then record.parts[seq] = fields[5] or ""; record.count = record.count + 1 end
    if record.count < record.total then return end
    chunks[key] = nil
    local assignments = Decode(table.concat(record.parts))
    assignments = ValidateAssignments(assignments)
    if next(assignments) then
        results[s] = { assignments = assignments, at = GetTime() }
        if panel and panel:IsShown() then Rebuild() end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", OnAddonEvent)
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
end

BuffShareLite.Encode = Encode
BuffShareLite.Decode = Decode
BuffShareLite.ValidateAssignments = ValidateAssignments
