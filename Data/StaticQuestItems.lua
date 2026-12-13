-- Base de datos estática propia de QuestPurge + motor de aprendizaje local y puente opcional.
-- Funciona 100% de forma autónoma sin requerir Questie ni ningún otro addon de misiones.
local _, ns = ...

local StaticDB = {}
ns.StaticDB = StaticDB

-- Mapeo estático base de herramientas y objetos de misión críticos conocidos (Classic/Forever)
-- Formato: [itemID] = { questID1, questID2, ... }
local ITEM_TO_QUESTS = {
    -- Iniciadores / Sellos / Entregables / Cristales frecuentes en bolsas
    [11133] = { 3908 },  -- Espada de entrenamiento de Linken -> Un secreto bien guardado
    [11184] = { 4284 },  -- Cristal de poder azul -> Los cristales de poder (Un'Goro)
    [11185] = { 4284 },  -- Cristal de poder verde -> Los cristales de poder (Un'Goro)
    [11186] = { 4284 },  -- Cristal de poder rojo -> Los cristales de poder (Un'Goro)
    [11188] = { 4284 },  -- Cristal de poder amarillo -> Los cristales de poder (Un'Goro)
    [12219] = { 4742 },  -- Sello de ascensión sin adornar
    [12846] = { 5401 },  -- Comisión del Alba Argenta
    [13544] = { 5382 },  -- Esencia espectral
    [17126] = { 6621 },  -- Carta elegante
    [17781] = { 7067 },  -- Las instrucciones del paria -> Las instrucciones del paria (Desolace/Maraudon)
}

-- Herramientas o entregables provistos al aceptar una misión (no aparecen como objetivo X/Y en el Quest Log)
-- Formato: [questID] = { itemID1, ... }
local QUEST_TO_TOOLS = {
    [3908] = { 11133 },  -- Un secreto bien guardado -> Espada de entrenamiento de Linken
    [7067] = { 17781 },  -- Las instrucciones del paria -> Las instrucciones del paria
}

--- Registra en la memoria persistente del jugador una asociación ítem <-> misión aprendida en vivo.
function StaticDB:LearnAssociation(itemID, questID, relation)
    if not itemID or not questID or itemID <= 0 or questID <= 0 then
        return
    end
    if not QuestPurgeDB then
        return
    end
    QuestPurgeDB.learnedItems = QuestPurgeDB.learnedItems or {}
    local entry = QuestPurgeDB.learnedItems[itemID]
    if not entry then
        entry = { quests = {}, relation = relation or "UNKNOWN" }
        QuestPurgeDB.learnedItems[itemID] = entry
    end
    entry.quests[questID] = true
    if relation and (entry.relation == "UNKNOWN" or relation == "TOOL") then
        entry.relation = relation
    end
end

--- Obtiene todas las herramientas estáticas o aprendidas vinculadas a un questID activo.
function StaticDB:GetToolsForQuest(questID)
    local results = {}
    local seen = {}

    local staticTools = QUEST_TO_TOOLS[questID]
    if staticTools then
        for _, itemID in ipairs(staticTools) do
            if not seen[itemID] then
                seen[itemID] = true
                results[#results + 1] = itemID
            end
        end
    end

    -- Consultar memoria persistente aprendida en partidas anteriores
    if QuestPurgeDB and QuestPurgeDB.learnedItems then
        for itemID, entry in pairs(QuestPurgeDB.learnedItems) do
            if entry.quests and entry.quests[questID] and not seen[itemID] then
                seen[itemID] = true
                results[#results + 1] = itemID
            end
        end
    end

    -- Puente opcional pasivo: si QuestieDB (API v6: QuestDB.Get(id, campo)) está presente, consultar sin crear dependencia
    if QuestDB and type(QuestDB.Get) == "function" then
        local okSrc, sourceItemId = pcall(QuestDB.Get, questID, "sourceItemId")
        if okSrc and type(sourceItemId) == "number" and sourceItemId > 0 and not seen[sourceItemId] then
            seen[sourceItemId] = true
            results[#results + 1] = sourceItemId
        end

        local okReq, reqItems = pcall(QuestDB.Get, questID, "requiredSourceItems")
        if okReq and type(reqItems) == "table" then
            for _, reqID in ipairs(reqItems) do
                if type(reqID) == "number" and reqID > 0 and not seen[reqID] then
                    seen[reqID] = true
                    results[#results + 1] = reqID
                end
            end
        end

        -- Algunos entregables aparecen en la lista de objetivos de item de la DB aunque el Quest Log sea de habla/entrega
        local okObj, objectives = pcall(QuestDB.Get, questID, "objectives")
        if okObj and type(objectives) == "table" and type(objectives[3]) == "table" then
            for _, itemObj in ipairs(objectives[3]) do
                local objItemID = type(itemObj) == "table" and itemObj[1]
                if type(objItemID) == "number" and objItemID > 0 and not seen[objItemID] then
                    seen[objItemID] = true
                    results[#results + 1] = objItemID
                end
            end
        end
    end

    return results
end

--- Obtiene la lista de questIDs conocidos asociados a un itemID (estático + aprendido + puente opcional).
function StaticDB:GetQuestsForItem(itemID)
    local list = {}
    local seen = {}

    local function addQuest(qID)
        if type(qID) == "number" and qID > 0 and not seen[qID] then
            seen[qID] = true
            list[#list + 1] = qID
        end
    end

    -- 1. Tabla estática interna
    local staticList = ITEM_TO_QUESTS[itemID]
    if staticList then
        for _, qID in ipairs(staticList) do
            addQuest(qID)
        end
    end

    -- 2. Memoria aprendida automáticamente en sesiones del usuario
    if QuestPurgeDB and QuestPurgeDB.learnedItems and QuestPurgeDB.learnedItems[itemID] then
        local learned = QuestPurgeDB.learnedItems[itemID]
        if learned.quests then
            for qID in pairs(learned.quests) do
                addQuest(qID)
            end
        end
    end

    -- 3. Puente opcional (si el usuario tiene QuestieDB cargado: ItemDB.Get(itemID, campo))
    if ItemDB and type(ItemDB.Get) == "function" then
        local okStart, startQuest = pcall(ItemDB.Get, itemID, "startQuest")
        if okStart and type(startQuest) == "number" and startQuest > 0 then
            addQuest(startQuest)
        end
        local okRel, relatedQuests = pcall(ItemDB.Get, itemID, "relatedQuests")
        if okRel and type(relatedQuests) == "table" then
            for _, qID in ipairs(relatedQuests) do
                addQuest(qID)
            end
        end
    end

    return list
end

--- Devuelve el questID si el objeto inicia una misión según la DB interna o el puente opcional.
function StaticDB:GetStartQuestForItem(itemID)
    if ItemDB and type(ItemDB.Get) == "function" then
        local okStart, startQuest = pcall(ItemDB.Get, itemID, "startQuest")
        if okStart and type(startQuest) == "number" and startQuest > 0 then
            return startQuest
        end
    end
    return nil
end

--- Verifica si un ítem está registrado como objeto de misión conocido en nuestra base local.
function StaticDB:IsKnownQuestItem(itemID)
    if ITEM_TO_QUESTS[itemID] then
        return true
    end
    if QuestPurgeDB and QuestPurgeDB.learnedItems and QuestPurgeDB.learnedItems[itemID] then
        return true
    end
    return false
end
