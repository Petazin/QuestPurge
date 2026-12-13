-- Botón de minimapa y fuente LibDataBroker-1.1 con contador exclusivo de huérfanos en bolsas
local _, ns = ...

local MinimapButton = {}
ns.MinimapButton = MinimapButton

local ldbObject = nil
local initialized = false

function MinimapButton:Init()
    if initialized then return end
    local LDB = LibStub("LibDataBroker-1.1", true)
    local DBIcon = LibStub("LibDBIcon-1.0", true)
    if not LDB or not DBIcon then return end

    initialized = true
    local L = ns.L

    ldbObject = LDB:NewDataObject("QuestPurge", {
        type = "data source",
        text = "0",
        icon = "Interface\\Icons\\INV_Misc_Bag_10_Green",
        OnClick = function(_, button)
            if button == "RightButton" then
                if ns.Addon then ns.Addon:RunAudit(true) end
            elseif button == "LeftButton" and IsShiftKeyDown() then
                if QuestPurgeDB and QuestPurgeDB.settings then
                    QuestPurgeDB.settings.enableBagOverlays = not QuestPurgeDB.settings.enableBagOverlays
                    if ns.BagOverlay then ns.BagOverlay:RefreshAll() end
                    if ns.InspectorFrame and ns.InspectorFrame:IsShown() then
                        ns.InspectorFrame:Refresh()
                    end
                end
            else
                if ns.InspectorFrame then
                    ns.InspectorFrame:Toggle()
                end
            end
        end,
        OnTooltipShow = function(tooltip)
            local res = ns.Classifier and ns.Classifier.result
            local s = res and res.summary or { totalQuestSlots = 0, reclaimableSlots = 0, startersCount = 0 }
            tooltip:AddLine("|cff33ff99" .. L.LDB_TITLE .. "|r")
            tooltip:AddLine(" ")
            tooltip:AddDoubleLine(L.LDB_BAGS_SLOTS, tostring(s.totalQuestSlots or 0), 0.85, 0.85, 0.85, 1, 1, 1)
            local orphanCount = s.reclaimableSlots or 0
            local orR, orG, orB = 0.25, 1, 0.25
            if orphanCount > 0 then
                orR, orG, orB = 1, 0.35, 0.35
            end
            tooltip:AddDoubleLine(L.LDB_ORPHANS_FOUND, tostring(orphanCount), 0.85, 0.85, 0.85, orR, orG, orB)
            if (s.reclaimableSellValue or 0) > 0 then
                tooltip:AddDoubleLine(L.LDB_ORPHANS_SELL_VALUE, ns.FormatMoney(s.reclaimableSellValue), 0.85, 0.85, 0.85, 1, 0.82, 0)
            end
            tooltip:AddDoubleLine(L.LDB_STARTERS_FOUND, tostring(s.startersCount or 0), 0.85, 0.85, 0.85, 1, 0.82, 0)
            tooltip:AddLine(" ")
            tooltip:AddLine(L.LDB_LEFT_CLICK)
            tooltip:AddLine(L.LDB_RIGHT_CLICK)
            tooltip:AddLine(L.LDB_SHIFT_CLICK)
        end,
    })

    local minimapCfg = QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.minimap or { hide = false }
    DBIcon:Register("QuestPurge", ldbObject, minimapCfg)
    self:Refresh()
end

function MinimapButton:Refresh()
    if not ldbObject then return end
    local res = ns.Classifier and ns.Classifier.result
    local orphanCount = res and res.summary and res.summary.reclaimableSlots or 0
    if orphanCount > 0 then
        ldbObject.text = string.format("|cffff5555%d|r", orphanCount)
    else
        ldbObject.text = "|cff40ff400|r"
    end
end
