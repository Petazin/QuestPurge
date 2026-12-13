-- Panel flotante de auditoría de objetos de misión (/qp)
local _, ns = ...

local Inspector = {}
ns.InspectorFrame = Inspector

local frame = nil
local activeTab = "clean"
local searchQuery = ""
local rowPool = {}
local ROW_HEIGHT = 42

local function FormatSnapshotAge(timestamp)
    if not timestamp or timestamp <= 0 then
        return ns.L.UI_BANK_NEVER
    end
    local diff = math.max(0, time() - timestamp)
    if diff < 60 then
        return "hace menos de 1 min"
    elseif diff < 3600 then
        return string.format("hace %d min", math.floor(diff / 60))
    elseif diff < 86400 then
        return string.format("hace %d h", math.floor(diff / 3600))
    else
        return string.format("hace %d d", math.floor(diff / 86400))
    end
end

local function FormatLocation(loc, isBankOnly)
    if not loc then return "" end
    local L = ns.L
    if isBankOnly or loc.bag == -1 or (loc.bag >= 5 and loc.bag <= 11) then
        return string.format(L.UI_LOC_BANK, loc.slot)
    elseif loc.bag == -2 then
        return string.format(L.UI_LOC_KEYRING, loc.slot)
    else
        return string.format(L.UI_LOC_BAG, loc.bag, loc.slot)
    end
end

local function GetShortStatusLabel(status)
    local L = ns.L
    if status == "COMPLETED_ORPHAN" then return L.SHORT_COMPLETED_ORPHAN
    elseif status == "INACTIVE_ORPHAN" then return L.SHORT_INACTIVE_ORPHAN
    elseif status == "STARTS_QUEST" then return L.SHORT_STARTS_QUEST
    elseif status == "ACTIVE_OBJECTIVE" then return L.SHORT_ACTIVE_OBJECTIVE
    elseif status == "ACTIVE_TOOL" then return L.SHORT_ACTIVE_TOOL
    elseif status == "PROTECTED" then return L.SHORT_PROTECTED
    end
    return ""
end

local function GetQuestSubtitle(record)
    local L = ns.L
    local parts = {}
    local q = record.linkedQuests and record.linkedQuests[1]
    if q then
        local title = q.title
        if not title and q.questID and C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local t = C_QuestLog.GetTitleForQuestID(q.questID)
            if type(t) == "string" and not ns.IsSecret(t) and t ~= "" then
                title = t
            end
        end
        title = title or ("Quest #" .. tostring(q.questID))

        if record.status == "ACTIVE_OBJECTIVE" and q.required then
            parts[#parts + 1] = string.format("%s (%d/%d)", title, q.fulfilled or 0, q.required)
        else
            parts[#parts + 1] = title
        end
    end

    if record.isSellable and record.totalSellValue and record.totalSellValue > 0 then
        parts[#parts + 1] = string.format(L.UI_TAG_SELLABLE, ns.FormatMoney(record.totalSellValue))
    end
    if record.isTradeable then
        parts[#parts + 1] = L.UI_TAG_TRADEABLE
    end

    local locText = FormatLocation(record.locations and record.locations[1], record.isBankOnly)
    if locText ~= "" then
        parts[#parts + 1] = locText
    end

    return table.concat(parts, "  •  ")
end

local function MatchesSearch(record, query)
    if not query or query == "" then return true end
    local q = strlower(query)
    if record.name and string.find(strlower(record.name), q, 1, true) then
        return true
    end
    if record.linkedQuests then
        for _, quest in ipairs(record.linkedQuests) do
            if quest.title and string.find(strlower(quest.title), q, 1, true) then
                return true
            end
        end
    end
    return false
end

local function SaveFramePosition()
    if not frame or not QuestPurgeDB or not QuestPurgeDB.settings then return end
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    local w, h = frame:GetSize()
    QuestPurgeDB.settings.windowPos = {
        point = point,
        relativePoint = relativePoint,
        x = x,
        y = y,
        width = w,
        height = h,
    }
end

local function RestoreFramePosition()
    if not frame then return end
    local pos = QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.windowPos
    frame:ClearAllPoints()
    if pos and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
        if pos.width and pos.height then
            frame:SetSize(pos.width, pos.height)
        end
    else
        frame:SetSize(560, 460)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

local function OpenQuestInLog(questID)
    if not questID or questID <= 0 then return end
    if InCombatLockdown() then return end

    if C_QuestLog and C_QuestLog.SetSelectedQuest then
        C_QuestLog.SetSelectedQuest(questID)
    end
    if QuestMapFrame_OpenToQuestDetails then
        pcall(QuestMapFrame_OpenToQuestDetails, questID)
    elseif ShowUIPanel and QuestLogFrame then
        pcall(ShowUIPanel, QuestLogFrame)
    elseif ToggleQuestLog then
        if not (QuestLogFrame and QuestLogFrame:IsShown()) then
            pcall(ToggleQuestLog)
        end
    end
end

local function HandleRowClick(row, button)
    local record = row.record
    if not record then return end

    if button == "LeftButton" and IsShiftKeyDown() then
        ns.Addon:ToggleProtectedItem(record.itemID, record.link)
        return
    end

    if button == "LeftButton" and IsAltKeyDown() then
        if InCombatLockdown() then
            print(ns.L.UI_COMBAT_BLOCKED)
            return
        end
        local canPick = (not record.isBankOnly) or (ns.Addon and ns.Addon:IsBankOpen())
        if not canPick then
            print(ns.L.UI_BANK_ONLY_HINT)
            return
        end
        local loc = record.locations and record.locations[1]
        if loc and C_Container and C_Container.PickupContainerItem then
            C_Container.PickupContainerItem(loc.bag, loc.slot)
            print(string.format(ns.L.UI_PICKED_UP, FormatLocation(loc, record.isBankOnly)))
            if record.isSellable and record.totalSellValue and record.totalSellValue > 0 then
                print(string.format(ns.L.UI_PICKED_UP_SELLABLE, ns.FormatMoney(record.totalSellValue)))
            elseif record.isTradeable then
                print(ns.L.UI_PICKED_UP_TRADEABLE)
            end
        end
        return
    end

    if button == "LeftButton" then
        local q = record.linkedQuests and record.linkedQuests[1]
        if q and q.questID and (record.status == "ACTIVE_OBJECTIVE" or record.status == "ACTIVE_TOOL") then
            OpenQuestInLog(q.questID)
        end
    end
end

local function GetOrCreateRow(parent, index)
    if rowPool[index] then
        return rowPool[index]
    end

    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    row:SetBackdropColor(0.10, 0.11, 0.14, 0.85)
    row:SetBackdropBorderColor(0.22, 0.24, 0.28, 0.80)

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.08)

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon

    local badge = row:CreateTexture(nil, "OVERLAY")
    badge:SetSize(13, 13)
    badge:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
    row.badge = badge

    local titleText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetJustifyH("LEFT")
    titleText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    titleText:SetPoint("RIGHT", row, "RIGHT", -105, 0)
    titleText:SetWordWrap(false)
    row.titleText = titleText

    local subText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subText:SetJustifyH("LEFT")
    subText:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 1)
    subText:SetPoint("RIGHT", row, "RIGHT", -105, 0)
    subText:SetTextColor(0.70, 0.72, 0.76)
    subText:SetWordWrap(false)
    row.subText = subText

    local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusText:SetJustifyH("RIGHT")
    statusText:SetPoint("RIGHT", row, "RIGHT", -10, 0)
    statusText:SetWidth(90)
    row.statusText = statusText

    row:SetScript("OnClick", HandleRowClick)
    row:SetScript("OnEnter", function(self)
        if not self.record then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local loc = self.record.locations and self.record.locations[1]
        if not self.record.isBankOnly and loc and loc.bag >= 0 and loc.bag <= 4 then
            GameTooltip:SetBagItem(loc.bag, loc.slot)
        elseif self.record.link then
            GameTooltip:SetHyperlink(self.record.link)
        elseif self.record.itemID then
            GameTooltip:SetItemByID(self.record.itemID)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    rowPool[index] = row
    return row
end

local function CreateUI()
    if frame then return frame end
    local L = ns.L

    frame = CreateFrame("Frame", "QuestPurgeInspectorFrame", UIParent, "BackdropTemplate")
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetClampedToScreen(true)
    if frame.SetResizeBounds then
        frame:SetResizeBounds(510, 340, 860, 760)
    elseif frame.SetMinResize then
        frame:SetMinResize(510, 340)
        frame:SetMaxResize(860, 760)
    end

    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.06, 0.07, 0.09, 0.94)
    frame:SetBackdropBorderColor(0.30, 0.35, 0.42, 0.95)

    RestoreFramePosition()

    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveFramePosition()
    end)

    -- Permitir cerrar con tecla ESC
    tinsert(UISpecialFrames, "QuestPurgeInspectorFrame")

    -- Barra de título
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -12)
    title:SetText("|cff33ff99" .. L.UI_TITLE .. "|r")

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)

    -- Subtítulo resumen de impacto (Bolsas primero)
    local summaryText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summaryText:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    summaryText:SetJustifyH("LEFT")
    frame.summaryText = summaryText

    -- Fila de controles (Buscador + Reescanear + Overlays)
    local searchBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    searchBox:SetSize(210, 22)
    searchBox:SetPoint("TOPLEFT", summaryText, "BOTTOMLEFT", 4, -10)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnTextChanged", function(self)
        searchQuery = strtrim(self:GetText() or "")
        if self.placeholder then
            self.placeholder:SetShown(searchQuery == "")
        end
        Inspector:Refresh()
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local placeholder = searchBox:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", searchBox, "LEFT", 4, 0)
    placeholder:SetText(L.UI_SEARCH_PLACEHOLDER)
    searchBox.placeholder = placeholder
    frame.searchBox = searchBox

    local scanBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    scanBtn:SetSize(96, 22)
    scanBtn:SetPoint("LEFT", searchBox, "RIGHT", 8, 0)
    scanBtn:SetText(L.UI_BTN_SCAN)
    scanBtn:SetScript("OnClick", function()
        if ns.Addon then ns.Addon:RunAudit(true) end
    end)

    local overlayBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    overlayBtn:SetSize(145, 22)
    overlayBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
    overlayBtn:SetScript("OnClick", function()
        if QuestPurgeDB and QuestPurgeDB.settings then
            QuestPurgeDB.settings.enableBagOverlays = not QuestPurgeDB.settings.enableBagOverlays
            if ns.BagOverlay then ns.BagOverlay:RefreshAll() end
            Inspector:Refresh()
        end
    end)
    frame.overlayBtn = overlayBtn

    -- Barra de 5 pestañas
    local tabDefs = {
        { key = "clean",     label = L.UI_TAB_CLEAN },
        { key = "active",    label = L.UI_TAB_ACTIVE },
        { key = "starters",  label = L.UI_TAB_STARTERS },
        { key = "bank",      label = L.UI_TAB_BANK },
        { key = "protected", label = L.UI_TAB_PROTECTED },
    }
    frame.tabs = {}
    local prevTab = nil
    for i, def in ipairs(tabDefs) do
        local tabBtn = CreateFrame("Button", nil, frame, "BackdropTemplate")
        tabBtn:SetHeight(24)
        tabBtn:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
        })
        if not prevTab then
            tabBtn:SetPoint("TOPLEFT", searchBox, "BOTTOMLEFT", -4, -10)
        else
            tabBtn:SetPoint("LEFT", prevTab, "RIGHT", 4, 0)
        end
        tabBtn:SetWidth(92)

        local tabText = tabBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tabText:SetPoint("CENTER")
        tabBtn.text = tabText
        tabBtn.key = def.key

        tabBtn:SetScript("OnClick", function()
            activeTab = def.key
            Inspector:Refresh()
        end)

        frame.tabs[i] = tabBtn
        prevTab = tabBtn
    end

    -- Nota informativa del banco (solo visible en la pestaña Banco)
    local bankMetaText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bankMetaText:SetPoint("TOPLEFT", frame.tabs[1], "BOTTOMLEFT", 2, -6)
    bankMetaText:Hide()
    frame.bankMetaText = bankMetaText

    -- Contenedor scrollable
    local scrollFrame = CreateFrame("ScrollFrame", "QuestPurgeScrollFrame", frame, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame.tabs[1], "BOTTOMLEFT", 0, -10)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 34)
    frame.scrollFrame = scrollFrame

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(480, 100)
    scrollFrame:SetScrollChild(scrollChild)
    frame.scrollChild = scrollChild

    scrollFrame:SetScript("OnSizeChanged", function(self, w)
        scrollChild:SetWidth(w)
        Inspector:LayoutRows()
    end)

    -- Mensaje de estado vacío
    local emptyText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyText:SetPoint("CENTER", scrollFrame, "CENTER", 0, 0)
    emptyText:SetWidth(380)
    emptyText:SetJustifyH("CENTER")
    emptyText:SetTextColor(0.65, 0.70, 0.75)
    emptyText:Hide()
    frame.emptyText = emptyText

    -- Pie de instrucciones rápidas
    local hintText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hintText:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 14, 12)
    hintText:SetPoint("RIGHT", frame, "RIGHT", -28, 0)
    hintText:SetJustifyH("LEFT")
    hintText:SetText(L.UI_HINT_ACTIONS)

    -- Asa de redimensionamiento manual en la esquina inferior derecha
    local resizeBtn = CreateFrame("Button", nil, frame)
    resizeBtn:SetSize(16, 16)
    resizeBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -4, 4)
    resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resizeBtn:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
    resizeBtn:SetScript("OnMouseUp", function()
        frame:StopSizing()
        SaveFramePosition()
        Inspector:Refresh()
    end)

    return frame
end

function Inspector:LayoutRows()
    if not frame or not frame.scrollChild then return end
    local width = frame.scrollFrame:GetWidth()
    if not width or width <= 20 then width = 480 end
    frame.scrollChild:SetWidth(width)

    local visibleCount = frame.visibleRowCount or 0
    for i = 1, visibleCount do
        local row = rowPool[i]
        if row and row:IsShown() then
            row:SetWidth(width - 4)
        end
    end
end

function Inspector:Refresh()
    if not frame then return end
    local L = ns.L
    local res = ns.Classifier and ns.Classifier.result
    if not res then return end

    local s = res.summary
    local summaryStr = string.format(L.UI_HEADER_SUMMARY, s.totalQuestSlots, s.neededSlots, s.reclaimableSlots)
    if (s.reclaimableSellValue or 0) > 0 then
        summaryStr = summaryStr .. string.format(L.UI_HEADER_SELL_BONUS, ns.FormatMoney(s.reclaimableSellValue))
    end
    frame.summaryText:SetText(summaryStr)

    local overlaysOn = QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.enableBagOverlays
    frame.overlayBtn:SetText(string.format(L.UI_BTN_OVERLAYS, overlaysOn and L.UI_ON or L.UI_OFF))

    -- Actualizar contadores y estado visual de pestañas
    local counts = {
        clean = #res.lists.clean,
        active = #res.lists.active,
        starters = #res.lists.starters,
        bank = #res.lists.bank,
        protected = #res.lists.protected,
    }
    local formats = {
        clean = L.UI_TAB_CLEAN,
        active = L.UI_TAB_ACTIVE,
        starters = L.UI_TAB_STARTERS,
        bank = L.UI_TAB_BANK,
        protected = L.UI_TAB_PROTECTED,
    }
    for _, tabBtn in ipairs(frame.tabs) do
        local k = tabBtn.key
        tabBtn.text:SetText(string.format(formats[k], counts[k] or 0))
        if k == activeTab then
            tabBtn:SetBackdropColor(0.20, 0.34, 0.28, 0.95)
            tabBtn:SetBackdropBorderColor(0.35, 0.85, 0.60, 1)
            tabBtn.text:SetTextColor(1, 1, 1)
        else
            tabBtn:SetBackdropColor(0.11, 0.12, 0.15, 0.85)
            tabBtn:SetBackdropBorderColor(0.25, 0.28, 0.32, 0.85)
            tabBtn.text:SetTextColor(0.75, 0.78, 0.82)
        end
    end

    -- Ajustar cabecera de banco y margen del scrollFrame
    frame.scrollFrame:ClearAllPoints()
    if activeTab == "bank" then
        local snap = QuestPurgeCharDB and QuestPurgeCharDB.bankSnapshot
        if ns.Addon and ns.Addon:IsBankOpen() then
            frame.bankMetaText:SetText(L.UI_BANK_OPEN_NOW)
        else
            frame.bankMetaText:SetText(string.format(L.UI_BANK_SNAPSHOT_AGE, FormatSnapshotAge(snap and snap.timestamp)))
        end
        frame.bankMetaText:Show()
        frame.scrollFrame:SetPoint("TOPLEFT", frame.bankMetaText, "BOTTOMLEFT", -2, -6)
    else
        frame.bankMetaText:Hide()
        frame.scrollFrame:SetPoint("TOPLEFT", frame.tabs[1], "BOTTOMLEFT", 0, -10)
    end
    frame.scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 34)

    -- Filtrar lista activa según buscador
    local sourceList = res.lists[activeTab] or {}
    local filtered = {}
    for _, record in ipairs(sourceList) do
        if MatchesSearch(record, searchQuery) then
            filtered[#filtered + 1] = record
        end
    end

    -- Pintar filas reutilizando el pool
    local width = frame.scrollFrame:GetWidth()
    if not width or width <= 20 then width = 480 end
    frame.scrollChild:SetWidth(width)

    for _, row in ipairs(rowPool) do
        row:Hide()
    end

    local yOffset = 0
    for i, record in ipairs(filtered) do
        local row = GetOrCreateRow(frame.scrollChild, i)
        row.record = record
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.scrollChild, "TOPLEFT", 2, -yOffset)
        row:SetWidth(width - 4)

        row.icon:SetTexture(record.icon or 134400)
        local style = ns.StatusColors[record.status] or ns.StatusColors.INACTIVE_ORPHAN
        if style.badge then
            row.badge:SetTexture(style.badge)
            row.badge:SetVertexColor(style.r, style.g, style.b, 1)
            row.badge:Show()
        else
            row.badge:Hide()
        end

        local countSuffix = ""
        if (record.totalCount or 1) > 1 then
            countSuffix = string.format(" |cffffffffx%d|r", record.totalCount)
        end
        if (record.slotsOccupied or 1) > 1 then
            countSuffix = countSuffix .. string.format(" |cffaaaaaa[%d slots]|r", record.slotsOccupied)
        end

        local starPrefix = (record.status == "PROTECTED") and "|cffffd100* |r" or ""
        local displayName = record.link or record.name or ("Item #" .. record.itemID)
        row.titleText:SetText(starPrefix .. displayName .. countSuffix)
        row.subText:SetText(GetQuestSubtitle(record))
        row.statusText:SetText(style.hex .. GetShortStatusLabel(record.status) .. "|r")

        row:Show()
        yOffset = yOffset + ROW_HEIGHT + 4
    end

    frame.visibleRowCount = #filtered
    frame.scrollChild:SetHeight(math.max(yOffset, 10))

    if #filtered == 0 then
        local emptyMsgs = {
            clean = L.UI_EMPTY_CLEAN,
            active = L.UI_EMPTY_ACTIVE,
            starters = L.UI_EMPTY_STARTERS,
            bank = L.UI_EMPTY_BANK,
            protected = L.UI_EMPTY_PROTECTED,
        }
        frame.emptyText:SetText(emptyMsgs[activeTab] or "")
        frame.emptyText:Show()
    else
        frame.emptyText:Hide()
    end
end

function Inspector:Show()
    CreateUI()
    self:Refresh()
    frame:Show()
end

function Inspector:Hide()
    if frame then
        frame:Hide()
    end
end

function Inspector:Toggle()
    if frame and frame:IsShown() then
        self:Hide()
    else
        self:Show()
    end
end

function Inspector:IsShown()
    return frame and frame:IsShown()
end

function Inspector:ResetPosition()
    if frame then
        RestoreFramePosition()
        SaveFramePosition()
    end
end
