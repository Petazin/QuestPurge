-- Inyección limpia de estado QuestPurge en tooltips de ítems (compatible con bolsas nativas y cualquier addon de bolsas)
local _, ns = ...

local TooltipHook = {}
ns.TooltipHook = TooltipHook

local function GetQuestTitleSafe(questID)
    if not questID or questID <= 0 then return nil end
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local title = C_QuestLog.GetTitleForQuestID(questID)
        if type(title) == "string" and not ns.IsSecret(title) and title ~= "" then
            return title
        end
    end
    return nil
end

--- Construye las líneas informativas de QuestPurge para un ítem clasificado.
local function AppendQuestPurgeLines(tooltip, itemID)
    if not (QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.enableTooltip) then
        return
    end
    if not (ns.Classifier and ns.Classifier.result and ns.Classifier.result.byItemID) then
        return
    end

    local record = ns.Classifier.result.byItemID[itemID]
    if not record then
        return
    end

    local L = ns.L
    local color = ns.StatusColors[record.status] or ns.StatusColors.INACTIVE_ORPHAN
    local hex = color.hex

    if record.status == "ACTIVE_OBJECTIVE" then
        for _, q in ipairs(record.linkedQuests) do
            local prog = string.format("%d/%d", q.fulfilled or 0, q.required or 1)
            local qTitle = q.title or GetQuestTitleSafe(q.questID) or ("Quest #" .. tostring(q.questID))
            tooltip:AddLine(L.TT_PREFIX .. hex .. string.format(L.TT_ACTIVE_OBJECTIVE, qTitle, prog) .. "|r", 1, 1, 1, true)
        end
    elseif record.status == "ACTIVE_TOOL" then
        for _, q in ipairs(record.linkedQuests) do
            local qTitle = q.title or GetQuestTitleSafe(q.questID) or ("Quest #" .. tostring(q.questID))
            tooltip:AddLine(L.TT_PREFIX .. hex .. string.format(L.TT_ACTIVE_TOOL, qTitle) .. "|r", 1, 1, 1, true)
        end
    elseif record.status == "STARTS_QUEST" then
        local q = record.linkedQuests[1]
        local qTitle = q and (q.title or GetQuestTitleSafe(q.questID))
        if qTitle then
            tooltip:AddLine(L.TT_PREFIX .. hex .. string.format(L.TT_STARTS_QUEST, qTitle) .. "|r", 1, 1, 1, true)
        else
            tooltip:AddLine(L.TT_PREFIX .. hex .. L.TT_STARTS_QUEST_UNKNOWN .. "|r", 1, 1, 1, true)
        end
    elseif record.status == "COMPLETED_ORPHAN" then
        local q = record.linkedQuests[1]
        local qTitle = q and (q.title or GetQuestTitleSafe(q.questID))
        if qTitle then
            tooltip:AddLine(L.TT_PREFIX .. hex .. string.format(L.TT_COMPLETED_ORPHAN, qTitle) .. "|r", 1, 1, 1, true)
        else
            tooltip:AddLine(L.TT_PREFIX .. hex .. L.TT_COMPLETED_ORPHAN_GEN .. "|r", 1, 1, 1, true)
        end
    elseif record.status == "INACTIVE_ORPHAN" then
        local slots = record.slotsOccupied or 1
        tooltip:AddLine(L.TT_PREFIX .. hex .. string.format(L.TT_INACTIVE_ORPHAN, slots) .. "|r", 1, 1, 1, true)
    elseif record.status == "PROTECTED" then
        tooltip:AddLine(L.TT_PREFIX .. hex .. L.TT_PROTECTED .. "|r", 1, 1, 1, true)
    end

    -- Aviso de venta al mercader o comerciable en subasta (prioridad destacada en huérfanos)
    if record.isSellable and record.totalSellValue and record.totalSellValue > 0 then
        local moneyStr = ns.FormatMoney(record.totalSellValue)
        if record.status == "COMPLETED_ORPHAN" or record.status == "INACTIVE_ORPHAN" then
            tooltip:AddLine("   |cffffd100" .. string.format(L.TT_SELLABLE_ORPHAN, moneyStr) .. "|r", 1, 1, 1, true)
        else
            tooltip:AddLine("   |cffffd100" .. string.format(L.TT_SELLABLE_INFO, moneyStr) .. "|r", 1, 1, 1, true)
        end
    end
    if record.isTradeable then
        tooltip:AddLine("   |cff66ccff" .. L.TT_TRADEABLE_INFO .. "|r", 1, 1, 1, true)
    end

    -- Nota discreta si además existen copias en el snapshot del banco
    if not record.isBankOnly and record.bankCount and record.bankCount > 0 then
        tooltip:AddLine("   |cff88bbff" .. string.format(L.TT_ALSO_IN_BANK, record.bankCount) .. "|r")
    end
end

local function ExtractItemIDFromTooltip(tooltip, data)
    if data and data.id and not ns.IsSecret(data.id) and type(data.id) == "number" then
        return data.id
    end
    if tooltip.GetItem then
        local name, link = tooltip:GetItem()
        if not ns.IsSecret(link) and type(link) == "string" then
            local id = tonumber(string.match(link, "item:(%d+)"))
            if id then return id end
        end
    end
    return nil
end

-- Registro sobre el procesador moderno de tooltips de WoW Forever (16001)
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) then
            return
        end
        if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
            return
        end
        local itemID = ExtractItemIDFromTooltip(tooltip, data)
        if itemID then
            AppendQuestPurgeLines(tooltip, itemID)
        end
    end)
else
    -- Fallback clásico por compatibilidad
    local function LegacyHook(tooltip)
        if tooltip.IsForbidden and tooltip:IsForbidden() then return end
        local itemID = ExtractItemIDFromTooltip(tooltip, nil)
        if itemID then
            AppendQuestPurgeLines(tooltip, itemID)
        end
    end
    if GameTooltip and GameTooltip.HasScript and GameTooltip:HasScript("OnTooltipSetItem") then
        GameTooltip:HookScript("OnTooltipSetItem", LegacyHook)
    end
    if ItemRefTooltip and ItemRefTooltip.HasScript and ItemRefTooltip:HasScript("OnTooltipSetItem") then
        ItemRefTooltip:HookScript("OnTooltipSetItem", LegacyHook)
    end
end
