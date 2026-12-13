-- Motor de correlación multicapa: cruza Bolsas/Banco contra el Quest Log y asigna los 6 estados
local _, ns = ...

local Classifier = {}
ns.Classifier = Classifier

-- Último resultado consolidado listo para consultas O(1) desde Tooltips, Overlays y Panel
Classifier.result = {
    summary = {
        totalQuestSlots = 0,
        neededSlots = 0,
        reclaimableSlots = 0,
        reclaimableSellValue = 0,
        sellableOrphansCount = 0,
        startersCount = 0,
        protectedCount = 0,
        bankCount = 0,
    },
    byItemID = {},      -- [itemID] -> BagAuditRecord (prioridad bolsas)
    byBagSlot = {},     -- [bagID][slot] -> BagAuditRecord
    lists = {
        clean = {},     -- COMPLETED_ORPHAN + INACTIVE_ORPHAN en bolsas
        active = {},    -- ACTIVE_OBJECTIVE + ACTIVE_TOOL en bolsas
        starters = {},  -- STARTS_QUEST en bolsas
        protected = {}, -- PROTECTED en bolsas
        bank = {},      -- Todos los ítems de misión detectados en el último snapshot de banco
    },
}

local function IsQuestCompletedOnServer(questID)
    if not questID or questID <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(questID) == true
    elseif IsQuestFlaggedCompleted then
        return IsQuestFlaggedCompleted(questID) == true
    end
    return false
end

local STOPWORDS = {
    ["para"] = true, ["como"] = true, ["este"] = true, ["esta"] = true, ["unos"] = true, ["unas"] = true,
    ["entre"] = true, ["sobre"] = true, ["hacia"] = true, ["desde"] = true, ["hasta"] = true,
    ["with"] = true, ["from"] = true, ["that"] = true, ["this"] = true, ["into"] = true, ["your"] = true,
}

--- Extrae palabras significativas (>= 4 letras, no genéricas) de un nombre normalizado.
local function ExtractSignificantWords(normName)
    local words = {}
    for w in string.gmatch(normName, "[%a]+") do
        if #w >= 4 and not STOPWORDS[w] then
            words[#words + 1] = w
        end
    end
    return words
end

--- Busca menciones literales o coincidencia fuerte de palabras clave del ítem dentro de misiones activas.
local function FindLexicalMatchesInActiveQuests(normName, activeByQuestID)
    local matches = {}
    if not normName or normName == "" or #normName < 4 then
        return matches
    end

    -- 1. Coincidencia exacta de frase completa en título, objetivos o descripción
    for qID, qData in pairs(activeByQuestID) do
        local titleNorm = ns.NormalizeText(qData.title or "")
        local hay = (qData.fullText or "") .. " " .. titleNorm
        if hay ~= "" and string.find(hay, normName, 1, true) then
            matches[#matches + 1] = {
                questID = qID,
                title = qData.title,
                level = qData.level,
            }
        end
    end

    if #matches > 0 then
        return matches
    end

    -- 2. Fallback prudente por palabras clave: si el nombre tiene >= 2 palabras significativas
    -- (ej. "espada entrenamiento linken") y TODAS aparecen en el texto de una misión activa
    local sigWords = ExtractSignificantWords(normName)
    if #sigWords >= 2 then
        for qID, qData in pairs(activeByQuestID) do
            local titleNorm = ns.NormalizeText(qData.title or "")
            local hay = (qData.fullText or "") .. " " .. titleNorm
            if hay ~= "" then
                local hits = 0
                for _, w in ipairs(sigWords) do
                    if string.find(hay, w, 1, true) then
                        hits = hits + 1
                    end
                end
                if hits == #sigWords then
                    matches[#matches + 1] = {
                        questID = qID,
                        title = qData.title,
                        level = qData.level,
                    }
                end
            end
        end
    end

    return matches
end

--- Clasifica un registro de objeto (proveniente de bolsas o del snapshot de banco) según la taxonomía de 6 estados.
local function EvaluateItemRecord(rec, questIndex, pendingFromColdCache)
    local itemID = rec.itemID
    local name = rec.name
    local normName = name and ns.NormalizeText(name) or nil
    local allowNormalItems = QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.includeNormalQuestObj ~= false

    -- 0. ¿Es un objeto protegido manualmente o por lista blanca de reliquias?
    if ns.Addon and ns.Addon:IsItemProtected(itemID) then
        return "PROTECTED", {}
    end

    -- 1. Coincidencia directa con objetivo contable de misión activa (por nombre localizado)
    if normName and questIndex.byItemName[normName] then
        local matches = questIndex.byItemName[normName]
        local isQuestObj = (rec.classID == 12) or rec.isQuestItem
        if isQuestObj or allowNormalItems then
            -- Auto-aprendizaje: recordamos este itemID asociado a las misiones activas
            if ns.StaticDB then
                for _, m in ipairs(matches) do
                    ns.StaticDB:LearnAssociation(itemID, m.questID, "OBJECTIVE")
                end
            end
            return "ACTIVE_OBJECTIVE", matches
        end
    end

    -- 2. Coincidencia por ID con herramienta/especial de misión activa
    if questIndex.byItemID[itemID] then
        local links = {}
        for _, entry in ipairs(questIndex.byItemID[itemID]) do
            local q = questIndex.byQuestID[entry.questID]
            if q then
                links[#links + 1] = {
                    questID = q.questID,
                    title = q.title,
                    level = q.level,
                }
            end
        end
        if #links > 0 then
            return "ACTIVE_TOOL", links
        end
    end

    -- 3. ¿El objeto inicia una misión?
    local startQuestID = rec.startsQuestID or (ns.StaticDB and ns.StaticDB:GetStartQuestForItem(itemID))
    if startQuestID and startQuestID > 0 then
        if ns.StaticDB then
            ns.StaticDB:LearnAssociation(itemID, startQuestID, "STARTER")
        end

        local activeQ = questIndex.byQuestID[startQuestID]
        if activeQ then
            return "ACTIVE_TOOL", { { questID = activeQ.questID, title = activeQ.title, level = activeQ.level } }
        elseif IsQuestCompletedOnServer(startQuestID) then
            return "COMPLETED_ORPHAN", { { questID = startQuestID } }
        else
            return "STARTS_QUEST", { { questID = startQuestID } }
        end
    end

    -- 4. Filtro de pertenencia: si ni siquiera es objeto de misión conocido, lo ignoramos
    local isQuestLike = (rec.classID == 12)
        or rec.isQuestItem
        or (ns.StaticDB and ns.StaticDB:IsKnownQuestItem(itemID))
    if not isQuestLike then
        return nil, nil
    end

    -- 5. Si el nombre aún no ha terminado de llegar del servidor (caché fría), evitar marcarlo como huérfano prematuro
    if not normName or pendingFromColdCache then
        return nil, nil
    end

    -- 6. Capa de prudencia léxica: ¿El texto de alguna misión activa cita literalmente este ítem?
    local lexicalMatches = FindLexicalMatchesInActiveQuests(normName, questIndex.byQuestID)
    if #lexicalMatches > 0 then
        if ns.StaticDB then
            for _, m in ipairs(lexicalMatches) do
                ns.StaticDB:LearnAssociation(itemID, m.questID, "TOOL")
            end
        end
        return "ACTIVE_TOOL", lexicalMatches
    end

    -- 7. Es un Huérfano confirmado. Verificamos si conocemos su(s) questID(s) históricas y si ya están completadas.
    local knownQuests = ns.StaticDB and ns.StaticDB:GetQuestsForItem(itemID) or {}
    if #knownQuests > 0 then
        local allCompleted = true
        local linked = {}
        for _, qID in ipairs(knownQuests) do
            linked[#linked + 1] = { questID = qID }
            if not IsQuestCompletedOnServer(qID) then
                allCompleted = false
            end
        end
        if allCompleted then
            return "COMPLETED_ORPHAN", linked
        end
        return "INACTIVE_ORPHAN", linked
    end

    return "INACTIVE_ORPHAN", {}
end

local function SortByName(a, b)
    return (a.name or "") < (b.name or "")
end

local function SortCleanPriority(a, b)
    if a.status ~= b.status then
        -- COMPLETED_ORPHAN (100% seguro destruir) va arriba de INACTIVE_ORPHAN
        return a.status == "COMPLETED_ORPHAN"
    end
    return (a.name or "") < (b.name or "")
end

--- Reconstruye toda la auditoría combinando Bolsas (prioridad) + Banco (secundario).
function Classifier:Rebuild()
    local questIndex = ns.QuestScanner and ns.QuestScanner.index or { byQuestID = {}, byItemName = {}, byItemID = {} }
    local bagItems = ns.BagScanner and ns.BagScanner.bagItems or {}
    local bankSnapshot = QuestPurgeCharDB and QuestPurgeCharDB.bankSnapshot or { items = {} }

    local out = {
        summary = {
            totalQuestSlots = 0,
            neededSlots = 0,
            reclaimableSlots = 0,
            reclaimableSellValue = 0,
            sellableOrphansCount = 0,
            startersCount = 0,
            protectedCount = 0,
            bankCount = 0,
        },
        byItemID = {},
        byBagSlot = {},
        lists = {
            clean = {},
            active = {},
            starters = {},
            protected = {},
            bank = {},
        },
    }

    -- Mapa rápido de existencias en banco por itemID para anotación en tooltips
    local bankCountByID = {}
    if bankSnapshot.items then
        for itemID, bankRec in pairs(bankSnapshot.items) do
            bankCountByID[itemID] = bankRec.totalCount or 0
        end
    end

    -- 1. Auditar Bolsas Activas (Prioridad Principal)
    for itemID, rec in pairs(bagItems) do
        local isCold = ns.BagScanner and ns.BagScanner:HasPendingItem(itemID)
        local status, linkedQuests = EvaluateItemRecord(rec, questIndex, isCold)

        if status then
            local sellUnit = rec.sellPrice or 0
            local totalSell = sellUnit * (rec.totalCount or 1)
            local auditRecord = {
                itemID = itemID,
                name = rec.name or ("Item #" .. itemID),
                link = rec.link,
                quality = rec.quality,
                icon = rec.icon,
                sellPrice = sellUnit,
                totalSellValue = totalSell,
                isSellable = (rec.isSellable == true) or (sellUnit > 0 and rec.hasNoValue ~= true),
                isTradeable = rec.isTradeable == true,
                totalCount = rec.totalCount,
                slotsOccupied = rec.slotsOccupied,
                locations = rec.locations,
                bankCount = bankCountByID[itemID] or 0,
                status = status,
                linkedQuests = linkedQuests or {},
                isBankOnly = false,
            }

            out.byItemID[itemID] = auditRecord
            for _, loc in ipairs(rec.locations) do
                out.byBagSlot[loc.bag] = out.byBagSlot[loc.bag] or {}
                out.byBagSlot[loc.bag][loc.slot] = auditRecord
            end

            out.summary.totalQuestSlots = out.summary.totalQuestSlots + rec.slotsOccupied

            if status == "COMPLETED_ORPHAN" or status == "INACTIVE_ORPHAN" then
                out.summary.reclaimableSlots = out.summary.reclaimableSlots + rec.slotsOccupied
                if auditRecord.isSellable and totalSell > 0 then
                    out.summary.reclaimableSellValue = out.summary.reclaimableSellValue + totalSell
                    out.summary.sellableOrphansCount = out.summary.sellableOrphansCount + 1
                end
                out.lists.clean[#out.lists.clean + 1] = auditRecord
            elseif status == "ACTIVE_OBJECTIVE" or status == "ACTIVE_TOOL" then
                out.summary.neededSlots = out.summary.neededSlots + rec.slotsOccupied
                out.lists.active[#out.lists.active + 1] = auditRecord
            elseif status == "STARTS_QUEST" then
                out.summary.startersCount = out.summary.startersCount + 1
                out.lists.starters[#out.lists.starters + 1] = auditRecord
            elseif status == "PROTECTED" then
                out.summary.protectedCount = out.summary.protectedCount + 1
                out.lists.protected[#out.lists.protected + 1] = auditRecord
            end
        end
    end

    -- 2. Auditar Instantánea del Banco (Secundario)
    if bankSnapshot.items then
        for itemID, bankRec in pairs(bankSnapshot.items) do
            local status, linkedQuests = EvaluateItemRecord(bankRec, questIndex, false)
            if status then
                local bankSellUnit = bankRec.sellPrice or 0
                local bankAudit = {
                    itemID = itemID,
                    name = bankRec.name or ("Item #" .. itemID),
                    link = bankRec.link,
                    quality = bankRec.quality,
                    icon = bankRec.icon,
                    sellPrice = bankSellUnit,
                    totalSellValue = bankSellUnit * (bankRec.totalCount or 1),
                    isSellable = (bankRec.isSellable == true) or (bankSellUnit > 0),
                    isTradeable = bankRec.isTradeable == true,
                    totalCount = bankRec.totalCount,
                    slotsOccupied = bankRec.slotsOccupied,
                    locations = bankRec.locations or {},
                    status = status,
                    linkedQuests = linkedQuests or {},
                    isBankOnly = true,
                }
                out.lists.bank[#out.lists.bank + 1] = bankAudit
                out.summary.bankCount = out.summary.bankCount + 1

                -- Si no estaba en bolsas, permitir que TooltipHook también identifique el ítem cuando lo veas en el banco o chat
                if not out.byItemID[itemID] then
                    out.byItemID[itemID] = bankAudit
                end
            end
        end
    end

    table.sort(out.lists.clean, SortCleanPriority)
    table.sort(out.lists.active, SortByName)
    table.sort(out.lists.starters, SortByName)
    table.sort(out.lists.protected, SortByName)
    table.sort(out.lists.bank, SortCleanPriority)

    self.result = out
    return out
end
