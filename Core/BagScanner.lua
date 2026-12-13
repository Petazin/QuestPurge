-- Escáner de bolsas equipadas (prioridad principal) y snapshot secundario del banco
local _, ns = ...

local BagScanner = {}
ns.BagScanner = BagScanner

-- Contenedores físicos de bolsas activas: Mochila (0), Bolsas 1..4 y Llavero (-2)
local BAG_IDS = { 0, 1, 2, 3, 4 }
if Enum and Enum.BagIndex and Enum.BagIndex.Keyring then
    BAG_IDS[#BAG_IDS + 1] = Enum.BagIndex.Keyring
else
    BAG_IDS[#BAG_IDS + 1] = -2
end

-- Contenedores de banco: Banco principal (-1) y Bolsas de banco (5..11)
local BANK_IDS = {}
if Enum and Enum.BagIndex and Enum.BagIndex.Bank then
    BANK_IDS[#BANK_IDS + 1] = Enum.BagIndex.Bank
else
    BANK_IDS[#BANK_IDS + 1] = -1
end
local firstBankBag = (NUM_BAG_SLOTS or 4) + 1
local lastBankBag = (NUM_BAG_SLOTS or 4) + (NUM_BANKBAGSLOTS or 7)
for b = firstBankBag, lastBankBag do
    BANK_IDS[#BANK_IDS + 1] = b
end

BagScanner.bagItems = {}
BagScanner.pendingItemIDs = {}

function BagScanner:HasPendingItem(itemID)
    return self.pendingItemIDs[itemID] == true
end

--- Escanea un conjunto de contenedores y agrupa las instancias físicas encontradas por itemID.
local function ScanContainerList(containerIDs, pendingTracker)
    local grouped = {}

    if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
        return grouped
    end

    for _, bagID in ipairs(containerIDs) do
        local numSlots = C_Container.GetContainerNumSlots(bagID) or 0
        for slot = 1, numSlots do
            local itemInfo = C_Container.GetContainerItemInfo(bagID, slot)
            if ns.IsPublicTable(itemInfo) and itemInfo.itemID and not ns.IsSecret(itemInfo.itemID) then
                local itemID = itemInfo.itemID
                local questInfo = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bagID, slot)
                local isQuestItem = false
                local startsQuestID = nil
                local questActive = false

                if ns.IsPublicTable(questInfo) then
                    isQuestItem = questInfo.isQuestItem == true
                    if type(questInfo.questID) == "number" and questInfo.questID > 0 then
                        startsQuestID = questInfo.questID
                    end
                    questActive = questInfo.isActive == true
                end

                -- Obtener metadatos instantáneos y nombre en caché (incluyendo precio de venta y ligado real en Forever)
                local _, _, _, _, iconInstant, classID = C_Item.GetItemInfoInstant(itemID)
                local itemName, itemLink, quality, _, _, _, _, _, _, iconCached, sellPrice, _, _, bindType = C_Item.GetItemInfo(itemInfo.hyperlink or itemID)
                local hasNoValue = itemInfo.hasNoValue == true
                local isBound = itemInfo.isBound
                if isBound == nil and C_Item and C_Item.IsBound and ItemLocation and ItemLocation.CreateFromBagAndSlot then
                    local okLoc, itemLoc = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bagID, slot)
                    if okLoc and itemLoc and itemLoc.IsValid and itemLoc:IsValid() then
                        local okBound, boundRes = pcall(C_Item.IsBound, itemLoc)
                        if okBound and boundRes ~= nil then
                            isBound = boundRes == true
                        end
                    end
                end
                if isBound == nil then
                    isBound = (bindType == 1) or (bindType == 4)
                end

                local unitSellPrice = (not hasNoValue and type(sellPrice) == "number" and sellPrice > 0) and sellPrice or 0
                -- Solo es comerciable/subastable si NO está ligado al alma y su bindType es None(0), BoE(2) o BoU(3).
                -- Los ítems con bindType == 4 (Objeto de misión) jamás se pueden comerciar ni subastar.
                local isTradeable = (isBound == false) and (bindType == 0 or bindType == 2 or bindType == 3)

                if not itemName and pendingTracker then
                    pendingTracker[itemID] = true
                    if C_Item.RequestLoadItemDataByID then
                        C_Item.RequestLoadItemDataByID(itemID)
                    end
                end

                local record = grouped[itemID]
                if not record then
                    record = {
                        itemID = itemID,
                        name = itemName,
                        link = itemLink or itemInfo.hyperlink,
                        quality = quality or itemInfo.quality or 1,
                        icon = itemInfo.iconFileID or iconCached or iconInstant,
                        classID = classID,
                        sellPrice = unitSellPrice,
                        hasNoValue = hasNoValue,
                        isBound = isBound == true,
                        bindType = bindType,
                        isSellable = unitSellPrice > 0,
                        isTradeable = isTradeable,
                        totalCount = 0,
                        slotsOccupied = 0,
                        isQuestItem = isQuestItem,
                        startsQuestID = startsQuestID,
                        questActive = questActive,
                        locations = {},
                    }
                    grouped[itemID] = record
                else
                    if isQuestItem then record.isQuestItem = true end
                    if startsQuestID and not record.startsQuestID then record.startsQuestID = startsQuestID end
                    if questActive then record.questActive = true end
                    if not record.name and itemName then record.name = itemName end
                    if not record.link and (itemLink or itemInfo.hyperlink) then
                        record.link = itemLink or itemInfo.hyperlink
                    end
                    if unitSellPrice > 0 and (record.sellPrice or 0) == 0 then
                        record.sellPrice = unitSellPrice
                        record.isSellable = true
                    end
                    if isTradeable then
                        record.isTradeable = true
                    end
                end

                local stackCount = itemInfo.stackCount or 1
                record.totalCount = record.totalCount + stackCount
                record.slotsOccupied = record.slotsOccupied + 1
                record.locations[#record.locations + 1] = {
                    bag = bagID,
                    slot = slot,
                    count = stackCount,
                }
            end
        end
    end

    return grouped
end

--- Escanea todas las bolsas activas (Mochila, Bolsas 1..4 y Llavero).
function BagScanner:ScanBags()
    self.pendingItemIDs = {}
    self.bagItems = ScanContainerList(BAG_IDS, self.pendingItemIDs)
    return self.bagItems
end

--- Escanea el banco mientras esté abierto y guarda un snapshot ligero en SavedVariablesPerCharacter.
function BagScanner:ScanBank()
    if not (ns.Addon and ns.Addon:IsBankOpen()) then
        return
    end

    local scanned = ScanContainerList(BANK_IDS, nil)
    local snapshotItems = {}
    local questSlotsUsed = 0

    for itemID, rec in pairs(scanned) do
        local isCandidate = (rec.classID == 12)
            or rec.isQuestItem
            or (rec.startsQuestID ~= nil)
            or (ns.StaticDB and ns.StaticDB:IsKnownQuestItem(itemID))
            or (ns.Addon and ns.Addon:IsItemProtected(itemID))

        if isCandidate then
            snapshotItems[itemID] = {
                itemID = itemID,
                name = rec.name,
                link = rec.link,
                quality = rec.quality,
                icon = rec.icon,
                classID = rec.classID,
                sellPrice = rec.sellPrice,
                isSellable = rec.isSellable,
                isTradeable = rec.isTradeable,
                totalCount = rec.totalCount,
                slotsOccupied = rec.slotsOccupied,
                isQuestItem = rec.isQuestItem,
                startsQuestID = rec.startsQuestID,
                locations = rec.locations,
            }
            questSlotsUsed = questSlotsUsed + rec.slotsOccupied
        end
    end

    if QuestPurgeCharDB then
        QuestPurgeCharDB.bankSnapshot = {
            timestamp = time(),
            slotsUsed = questSlotsUsed,
            items = snapshotItems,
        }
    end
end
