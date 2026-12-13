-- Núcleo de inicialización, configuración persistente, eventos y comandos de QuestPurge
local addonName, ns = ...

local QuestPurge = {}
ns.Addon = QuestPurge
_G.QuestPurge = QuestPurge

-- Colores semánticos compartidos entre Tooltip, Inspector y Overlays
ns.StatusColors = {
    COMPLETED_ORPHAN = { hex = "|cffaaaaaa", r = 0.65, g = 0.65, b = 0.65, badge = "Interface\\RAIDFRAME\\ReadyCheck-NotReady" },
    INACTIVE_ORPHAN  = { hex = "|cffff4d4d", r = 1.00, g = 0.30, b = 0.30, badge = "Interface\\RAIDFRAME\\ReadyCheck-NotReady" },
    STARTS_QUEST     = { hex = "|cffffd100", r = 1.00, g = 0.82, b = 0.00, badge = "Interface\\GossipFrame\\AvailableQuestIcon" },
    ACTIVE_OBJECTIVE = { hex = "|cff40ff40", r = 0.25, g = 1.00, b = 0.25, badge = "Interface\\RAIDFRAME\\ReadyCheck-Ready" },
    ACTIVE_TOOL      = { hex = "|cff4db8ff", r = 0.30, g = 0.72, b = 1.00, badge = "Interface\\RAIDFRAME\\ReadyCheck-Ready" },
    PROTECTED        = { hex = "|cffffc040", r = 1.00, g = 0.75, b = 0.25, badge = "Interface\\Common\\ReputationStar" },
}

local DEFAULT_DB = {
    settings = {
        enableTooltip = true,
        enableBagOverlays = true,
        showActiveOverlay = false, -- Por defecto solo resalta Huérfanos e Iniciadores para no recargar las bolsas
        includeNormalQuestObj = true,
        minimap = { hide = false, minimapPos = 220 },
        windowPos = nil,
    },
    protectedItems = {},
    learnedItems = {},
}

local DEFAULT_CHAR_DB = {
    bankSnapshot = {
        timestamp = 0,
        slotsUsed = 0,
        items = {},
    },
}

--- Copia valores por defecto faltantes de forma recursiva sin sobrescribir preferencias existentes.
local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            ApplyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

--- Helper seguro contra valores secretos introducidos en WoW Forever (16001)
function ns.IsSecret(value)
    return issecretvalue and issecretvalue(value)
end

function ns.IsPublicTable(value)
    return not ns.IsSecret(value) and type(value) == "table" and not (issecrettable and issecrettable(value))
end

local ACCENT_MAP = {
    ["á"] = "a", ["à"] = "a", ["ä"] = "a", ["â"] = "a",
    ["Á"] = "a", ["À"] = "a", ["Ä"] = "a", ["Â"] = "a",
    ["é"] = "e", ["è"] = "e", ["ë"] = "e", ["ê"] = "e",
    ["É"] = "e", ["È"] = "e", ["Ë"] = "e", ["Ê"] = "e",
    ["í"] = "i", ["ì"] = "i", ["ï"] = "i", ["î"] = "i",
    ["Í"] = "i", ["Ì"] = "i", ["Ï"] = "i", ["Î"] = "i",
    ["ó"] = "o", ["ò"] = "o", ["ö"] = "o", ["ô"] = "o",
    ["Ó"] = "o", ["Ò"] = "o", ["Ö"] = "o", ["Ô"] = "o",
    ["ú"] = "u", ["ù"] = "u", ["ü"] = "u", ["û"] = "u",
    ["Ú"] = "u", ["Ù"] = "u", ["Ü"] = "u", ["Û"] = "u",
    ["ñ"] = "n", ["Ñ"] = "n",
}

--- Normaliza texto UTF-8 español/inglés a minúsculas sin acentos para comparaciones léxicas seguras.
function ns.NormalizeText(str)
    if type(str) ~= "string" then return "" end
    local clean = strlower(str)
    clean = string.gsub(clean, "[\195][\128-\191]", ACCENT_MAP)
    return clean
end

--- Formatea una cantidad en cobre a texto legible con colores de oro, plata y cobre.
function ns.FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then return "0c" end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = string.format("|cffffd700%do|r", gold)
    end
    if silver > 0 or gold > 0 then
        parts[#parts + 1] = string.format("|cffc7c7cf%dp|r", silver)
    end
    parts[#parts + 1] = string.format("|cffeda55f%dc|r", cop)
    return table.concat(parts, " ")
end

local auditTimer = nil
local dirtyQuests = true
local dirtyBags = true
local bankOpen = false

function QuestPurge:IsBankOpen()
    return bankOpen
end

--- Ejecuta el ciclo completo de escaneo y clasificación y refresca las capas de interfaz.
function QuestPurge:RunAudit(forceAll)
    if forceAll then
        dirtyQuests = true
        dirtyBags = true
    end

    if dirtyQuests and ns.QuestScanner then
        ns.QuestScanner:Scan()
        dirtyQuests = false
    end

    if dirtyBags and ns.BagScanner then
        ns.BagScanner:ScanBags()
        if bankOpen then
            ns.BagScanner:ScanBank()
        end
        dirtyBags = false
    end

    if ns.Classifier then
        ns.Classifier:Rebuild()
    end

    if ns.MinimapButton then
        ns.MinimapButton:Refresh()
    end

    if ns.BagOverlay then
        ns.BagOverlay:RefreshAll()
    end

    if ns.InspectorFrame and ns.InspectorFrame:IsShown() then
        ns.InspectorFrame:Refresh()
    end
end

--- Programa una re-auditoría con debounce de 0.15s para agrupar ráfagas de eventos.
function QuestPurge:ScheduleAudit(needQuests, needBags, delay)
    if needQuests then dirtyQuests = true end
    if needBags then dirtyBags = true end

    if auditTimer then
        auditTimer:Cancel()
        auditTimer = nil
    end

    local wait = delay or 0.15
    auditTimer = C_Timer.NewTimer(wait, function()
        auditTimer = nil
        QuestPurge:RunAudit(false)
    end)
end

--- Alterna la protección manual (*) sobre un itemID y reaudita inmediatamente.
function QuestPurge:ToggleProtectedItem(itemID, itemLink)
    if not itemID then return end
    local L = ns.L
    local display = itemLink or ("Item #" .. itemID)

    -- Si forma parte de la whitelist fija pero el usuario lo desmarca, lo guardamos con false explícito
    if QuestPurgeDB.protectedItems[itemID] == true then
        QuestPurgeDB.protectedItems[itemID] = false
        print(string.format(L.UI_PROTECTED_REMOVED, display))
    elseif QuestPurgeDB.protectedItems[itemID] == false then
        QuestPurgeDB.protectedItems[itemID] = true
        print(string.format(L.UI_PROTECTED_ADDED, display))
    elseif ns.DefaultProtectedItems and ns.DefaultProtectedItems[itemID] then
        QuestPurgeDB.protectedItems[itemID] = false
        print(string.format(L.UI_PROTECTED_REMOVED, display))
    else
        QuestPurgeDB.protectedItems[itemID] = true
        print(string.format(L.UI_PROTECTED_ADDED, display))
    end

    self:RunAudit(false)
end

--- Devuelve true si el objeto está protegido por el usuario o por la lista blanca por defecto.
function QuestPurge:IsItemProtected(itemID)
    if not itemID then return false end
    local userFlag = QuestPurgeDB and QuestPurgeDB.protectedItems and QuestPurgeDB.protectedItems[itemID]
    if userFlag ~= nil then
        return userFlag == true
    end
    return ns.DefaultProtectedItems and ns.DefaultProtectedItems[itemID] == true
end

-- Manejo de comandos de chat /qp y /questpurge
local function HandleSlashCommand(msg)
    local cmd = strtrim(strlower(msg or ""))
    local L = ns.L

    if cmd == "" then
        if ns.InspectorFrame then
            ns.InspectorFrame:Toggle()
        end
    elseif cmd == "scan" then
        QuestPurge:RunAudit(true)
        if ns.InspectorFrame and not ns.InspectorFrame:IsShown() then
            ns.InspectorFrame:Show()
        end
    elseif cmd == "reset" then
        QuestPurgeDB.settings.windowPos = nil
        if ns.InspectorFrame then
            ns.InspectorFrame:ResetPosition()
        end
    elseif cmd == "overlays" then
        QuestPurgeDB.settings.enableBagOverlays = not QuestPurgeDB.settings.enableBagOverlays
        if ns.BagOverlay then
            ns.BagOverlay:RefreshAll()
        end
        if ns.InspectorFrame and ns.InspectorFrame:IsShown() then
            ns.InspectorFrame:Refresh()
        end
        local stateStr = QuestPurgeDB.settings.enableBagOverlays and L.UI_ON or L.UI_OFF
        print("|cff33ff99[QuestPurge]|r " .. string.format(L.UI_BTN_OVERLAYS, stateStr))
    elseif string.sub(cmd, 1, 5) == "debug" then
        local query = strtrim(string.sub(cmd, 6))
        local bagItems = ns.BagScanner and ns.BagScanner.bagItems or {}
        local res = ns.Classifier and ns.Classifier.result
        local found = 0
        for itemID, rec in pairs(bagItems) do
            local matchID = tonumber(query) == itemID
            local matchName = query == "" or (rec.name and string.find(ns.NormalizeText(rec.name), ns.NormalizeText(query), 1, true))
            if matchID or matchName then
                local audit = res and res.byItemID and res.byItemID[itemID]
                if audit or query ~= "" then
                    found = found + 1
                    print(string.format("|cff33ff99[QP Debug]|r #%d %s | class=%s | quest=%s | status=%s | sell=%s | noVal=%s | bound=%s | bindType=%s | npc=%s | ah=%s",
                        itemID, tostring(rec.name), tostring(rec.classID), tostring(rec.isQuestItem),
                        tostring(audit and audit.status or "IGNORED"),
                        tostring(rec.sellPrice), tostring(rec.hasNoValue), tostring(rec.isBound), tostring(rec.bindType),
                        tostring(rec.isSellable), tostring(rec.isTradeable)))
                end
            end
        end
        if found == 0 then
            print("|cff33ff99[QP Debug]|r Sin coincidencias en bolsas para: " .. query)
        end
    else
        print("|cff33ff99[QuestPurge]|r " .. L.CMD_HELP)
    end
end

-- Marco principal de eventos del ciclo de vida del addon
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("QUEST_LOG_UPDATE")
eventFrame:RegisterEvent("QUEST_ACCEPTED")
eventFrame:RegisterEvent("QUEST_REMOVED")
eventFrame:RegisterEvent("QUEST_TURNED_IN")
eventFrame:RegisterEvent("BAG_UPDATE_DELAYED")
eventFrame:RegisterEvent("BANKFRAME_OPENED")
eventFrame:RegisterEvent("BANKFRAME_CLOSED")
eventFrame:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
eventFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == addonName then
            QuestPurgeDB = QuestPurgeDB or {}
            QuestPurgeCharDB = QuestPurgeCharDB or {}
            ApplyDefaults(QuestPurgeDB, DEFAULT_DB)
            ApplyDefaults(QuestPurgeCharDB, DEFAULT_CHAR_DB)

            SLASH_QUESTPURGE1 = "/qp"
            SLASH_QUESTPURGE2 = "/questpurge"
            SlashCmdList["QUESTPURGE"] = HandleSlashCommand

            local version = (C_AddOns and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "1.0.0"
            print(string.format(ns.L.LOADED_MSG, version))
        elseif arg1 == "Bagnon" and ns.BagOverlay then
            ns.BagOverlay:HookBagnon()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.BagOverlay then
            ns.BagOverlay:Init()
        end
        if ns.MinimapButton then
            ns.MinimapButton:Init()
        end
        QuestPurge:ScheduleAudit(true, true, 0.5)
    elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
        if ns.QuestScanner and ns.QuestScanner:IsReadingText() then
            return
        end
        QuestPurge:ScheduleAudit(true, false, 0.15)
    elseif event == "BAG_UPDATE_DELAYED" then
        QuestPurge:ScheduleAudit(false, true, 0.15)
    elseif event == "BANKFRAME_OPENED" then
        bankOpen = true
        QuestPurge:ScheduleAudit(false, true, 0.10)
    elseif event == "BANKFRAME_CLOSED" then
        bankOpen = false
        if ns.InspectorFrame and ns.InspectorFrame:IsShown() then
            ns.InspectorFrame:Refresh()
        end
    elseif event == "PLAYERBANKSLOTS_CHANGED" then
        if bankOpen then
            QuestPurge:ScheduleAudit(false, true, 0.15)
        end
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Si teníamos un ítem de bolsa pendiente de caché fría, reauditar suavemente
        if arg1 and arg2 and ns.BagScanner and ns.BagScanner:HasPendingItem(arg1) then
            QuestPurge:ScheduleAudit(false, true, 0.20)
        end
    end
end)
