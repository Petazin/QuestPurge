-- Indexador reactivo del registro de misiones usando la API moderna de WoW Forever (C_QuestLog)
local _, ns = ...

local QuestScanner = {}
ns.QuestScanner = QuestScanner

-- Índice en RAM reconstruido únicamente cuando cambia el Quest Log
QuestScanner.index = {
    byQuestID = {},
    byItemName = {},
    byItemID = {},
}

-- Caché de textos por sesión para evitar cambiar la selección del Quest Log repetidamente
local cachedQuestTextByID = {}
local isReadingQuestText = false

function QuestScanner:IsReadingText()
    return isReadingQuestText
end

--- Extrae el nombre base de un objetivo de tipo "item" sin importar si el idioma coloca el contador al final o al inicio.
local function ParseObjectiveItemName(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end

    -- Formato estándar esES / esMX / enUS: "Nombre del objeto: 3/10" o "Nombre : 3/10"
    local name, cur, req = string.match(text, "^(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
    if name and name ~= "" then
        return strtrim(name), tonumber(cur), tonumber(req)
    end

    -- Formato inverso posible: "3/10 Nombre del objeto"
    local cur2, req2, name2 = string.match(text, "^(%d+)%s*/%s*(%d+)%s+(.+)$")
    if name2 and name2 ~= "" then
        return strtrim(name2), tonumber(cur2), tonumber(req2)
    end

    -- Formato sin dos puntos: "Nombre del objeto 3/10"
    local name3, cur3, req3 = string.match(text, "^(.-)%s+(%d+)%s*/%s*(%d+)%s*$")
    if name3 and name3 ~= "" then
        return strtrim(name3), tonumber(cur3), tonumber(req3)
    end

    return strtrim(text), nil, nil
end

--- Obtiene y cachea el texto descriptivo y de objetivos de una misión sin romper la selección actual del jugador.
local function GetQuestTextCached(questID, logIndex)
    if cachedQuestTextByID[questID] ~= nil and cachedQuestTextByID[questID] ~= "" then
        return cachedQuestTextByID[questID]
    end

    local combined = ""
    -- En WoW Forever (16001), GetQuestLogQuestText(logIndex) acepta el índice directamente sin cambiar la selección
    if GetQuestLogQuestText then
        local okDirect, desc, obj = pcall(GetQuestLogQuestText, logIndex)
        if okDirect and ((desc and desc ~= "") or (obj and obj ~= "")) then
            combined = ns.NormalizeText((obj or "") .. " " .. (desc or ""))
        elseif C_QuestLog and C_QuestLog.GetSelectedQuest and C_QuestLog.SetSelectedQuest then
            isReadingQuestText = true
            local prevQuestID = C_QuestLog.GetSelectedQuest()
            local ok = pcall(function()
                C_QuestLog.SetSelectedQuest(questID)
                local d, o = GetQuestLogQuestText()
                combined = ns.NormalizeText((o or "") .. " " .. (d or ""))
            end)
            if prevQuestID and prevQuestID > 0 then
                pcall(C_QuestLog.SetSelectedQuest, prevQuestID)
            elseif ok then
                pcall(C_QuestLog.SetSelectedQuest, 0)
            end
            isReadingQuestText = false
        end
    end

    if combined ~= "" then
        cachedQuestTextByID[questID] = combined
    end
    return combined
end

--- Intenta obtener el enlace de un ítem especial usable asociado a la fila del Quest Log.
local function GetSpecialItemLink(logIndex)
    if GetQuestLogSpecialItemInfo then
        local link = GetQuestLogSpecialItemInfo(logIndex)
        if type(link) == "string" then
            return link
        end
    end
    if C_QuestLog and C_QuestLog.GetQuestLogSpecialItemInfo then
        local link = C_QuestLog.GetQuestLogSpecialItemInfo(logIndex)
        if type(link) == "string" then
            return link
        end
    end
    return nil
end

local function RegisterItemID(idx, itemID, questID, relation)
    if not itemID or itemID <= 0 then return end
    idx.byItemID[itemID] = idx.byItemID[itemID] or {}
    -- Evitar duplicados para el mismo questID
    for _, existing in ipairs(idx.byItemID[itemID]) do
        if existing.questID == questID then
            if relation == "OBJECTIVE" then
                existing.relation = "OBJECTIVE"
            end
            return
        end
    end
    idx.byItemID[itemID][#idx.byItemID[itemID] + 1] = {
        questID = questID,
        relation = relation,
    }
end

--- Escanea todas las misiones activas en el Quest Log y reconstruye el índice en RAM.
function QuestScanner:Scan()
    local idx = {
        byQuestID = {},
        byItemName = {},
        byItemID = {},
    }

    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then
        self.index = idx
        return idx
    end

    local numEntries = C_QuestLog.GetNumQuestLogEntries()
    local currentZone = "General"

    for logIndex = 1, numEntries do
        local info = C_QuestLog.GetInfo(logIndex)
        if ns.IsPublicTable(info) and not ns.IsSecret(info.title) then
            if info.isHeader then
                currentZone = info.title or currentZone
            elseif info.questID and not ns.IsSecret(info.questID) and info.questID > 0 then
                local qID = info.questID
                local isComplete = (C_QuestLog.IsComplete and C_QuestLog.IsComplete(qID)) == true
                local fullText = GetQuestTextCached(qID, logIndex)

                idx.byQuestID[qID] = {
                    questID = qID,
                    logIndex = logIndex,
                    title = info.title or ("Quest #" .. qID),
                    level = info.level or 0,
                    zone = currentZone,
                    isComplete = isComplete,
                    fullText = fullText,
                }

                -- 1. Objetivos contables de tipo "item"
                local objectives = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(qID)
                if ns.IsPublicTable(objectives) then
                    for _, obj in ipairs(objectives) do
                        if ns.IsPublicTable(obj) and not ns.IsSecret(obj.type) and not ns.IsSecret(obj.text) then
                            if obj.type == "item" and type(obj.text) == "string" and obj.text ~= "" then
                                local itemName, cur, req = ParseObjectiveItemName(obj.text)
                                if itemName and itemName ~= "" then
                                    local normName = ns.NormalizeText(itemName)
                                    idx.byItemName[normName] = idx.byItemName[normName] or {}
                                    idx.byItemName[normName][#idx.byItemName[normName] + 1] = {
                                        questID = qID,
                                        title = idx.byQuestID[qID].title,
                                        level = idx.byQuestID[qID].level,
                                        fulfilled = cur or obj.numFulfilled or 0,
                                        required = req or obj.numRequired or 1,
                                        finished = (obj.finished == true) or isComplete,
                                    }
                                end
                            end
                        end
                    end
                end

                -- 2. Ítem especial usable asignado directamente por el registro de misiones
                local specialLink = GetSpecialItemLink(logIndex)
                if specialLink then
                    local specialID = tonumber(string.match(specialLink, "item:(%d+)"))
                    if specialID then
                        RegisterItemID(idx, specialID, qID, "TOOL")
                        if ns.StaticDB then
                            ns.StaticDB:LearnAssociation(specialID, qID, "TOOL")
                        end
                    end
                end

                -- 3. Herramientas provistas conocidas desde StaticDB (tabla propia + aprendida + puente opcional)
                if ns.StaticDB then
                    local toolIDs = ns.StaticDB:GetToolsForQuest(qID)
                    for _, toolID in ipairs(toolIDs) do
                        RegisterItemID(idx, toolID, qID, "TOOL")
                    end
                end
            end
        end
    end

    self.index = idx
    return idx
end
