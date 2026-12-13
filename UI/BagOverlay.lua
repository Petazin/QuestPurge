-- Insignias visuales ligeras sobre las casillas de bolsas (Soporte dual: Bolsas Nativas Blizzard + Bagnon)
local _, ns = ...

local BagOverlay = {}
ns.BagOverlay = BagOverlay

local nativeInitialized = false
local bagnonHooked = false
local hookedContainers = {}
local trackedButtons = setmetatable({}, { __mode = "k" })

--- Obtiene o crea la textura de insignia en un botón de bolsa sin mutar ningún atributo protegido.
local function GetOrCreateBadge(button)
    if button.QuestPurgeBadge then
        return button.QuestPurgeBadge
    end
    local badge = button:CreateTexture(nil, "OVERLAY", nil, 7)
    badge:SetSize(14, 14)
    badge:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    badge:Hide()
    button.QuestPurgeBadge = badge
    trackedButtons[button] = true
    return badge
end

--- Aplica o limpia la insignia de un botón de contenedor según su (bagID, slotID).
function BagOverlay:UpdateButton(button, bagID, slotID)
    if not button then return end

    local enabled = QuestPurgeDB and QuestPurgeDB.settings and QuestPurgeDB.settings.enableBagOverlays
    if not enabled or not bagID or not slotID then
        if button.QuestPurgeBadge then
            button.QuestPurgeBadge:Hide()
        end
        return
    end

    local byBagSlot = ns.Classifier and ns.Classifier.result and ns.Classifier.result.byBagSlot
    local record = byBagSlot and byBagSlot[bagID] and byBagSlot[bagID][slotID]
    if not record then
        if button.QuestPurgeBadge then
            button.QuestPurgeBadge:Hide()
        end
        return
    end

    local status = record.status
    local showActive = QuestPurgeDB.settings.showActiveOverlay == true
    local shouldShow = (status == "COMPLETED_ORPHAN")
        or (status == "INACTIVE_ORPHAN")
        or (status == "STARTS_QUEST")
        or (status == "PROTECTED")
        or (showActive and (status == "ACTIVE_OBJECTIVE" or status == "ACTIVE_TOOL"))

    if not shouldShow then
        if button.QuestPurgeBadge then
            button.QuestPurgeBadge:Hide()
        end
        return
    end

    local style = ns.StatusColors[status]
    if not style or not style.badge then
        if button.QuestPurgeBadge then
            button.QuestPurgeBadge:Hide()
        end
        return
    end

    local badge = GetOrCreateBadge(button)
    -- La moneda dorada se reserva exclusivamente para huérfanos vendibles al mercader (sellPrice > 0)
    local isSellableOrphan = (status == "COMPLETED_ORPHAN" or status == "INACTIVE_ORPHAN") and (record.isSellable == true)
    if isSellableOrphan then
        badge:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        badge:SetVertexColor(1, 1, 1, 1)
    else
        badge:SetTexture(style.badge)
        if status == "COMPLETED_ORPHAN" then
            badge:SetVertexColor(0.75, 0.75, 0.75, 1)
        elseif status == "INACTIVE_ORPHAN" then
            badge:SetVertexColor(1, 0.25, 0.25, 1)
        elseif status == "STARTS_QUEST" or status == "PROTECTED" then
            badge:SetVertexColor(1, 0.88, 0.2, 1)
        else
            badge:SetVertexColor(style.r, style.g, style.b, 1)
        end
    end
    badge:Show()
end

--- Actualiza todos los ítems de un contenedor nativo de Blizzard (Forever 16001).
local function UpdateNativeContainer(container)
    if not container or not container:IsShown() then return end

    if type(container.EnumerateValidItems) == "function" then
        for _, button in container:EnumerateValidItems() do
            local bagID = button.GetBagID and button:GetBagID()
            local slotID = button.GetID and button:GetID()
            BagOverlay:UpdateButton(button, bagID, slotID)
        end
    elseif container.size and container.GetName and container.GetID then
        local name = container:GetName()
        local bagID = container:GetID()
        for i = 1, container.size do
            local button = _G[name .. "Item" .. i]
            if button then
                local slotID = button.GetID and button:GetID()
                BagOverlay:UpdateButton(button, bagID, slotID)
            end
        end
    end
end

local function HookNativeContainer(container)
    if not container or hookedContainers[container] then return end
    hookedContainers[container] = true
    if type(container.UpdateItems) == "function" then
        hooksecurefunc(container, "UpdateItems", UpdateNativeContainer)
    end
end

--- Engancha bolsas nativas individuales y la bolsa unificada de Blizzard.
function BagOverlay:HookNativeBags()
    if nativeInitialized then return end
    nativeInitialized = true

    local maxFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, maxFrames do
        HookNativeContainer(_G["ContainerFrame" .. i])
    end

    if _G.ContainerFrameCombinedBags then
        HookNativeContainer(_G.ContainerFrameCombinedBags)
    end

    if type(ContainerFrame_Update) == "function" then
        hooksecurefunc("ContainerFrame_Update", UpdateNativeContainer)
    end
end

--- Engancha dinámicamente el prototipo de botones de Bagnon si está presente o se carga bajo demanda.
function BagOverlay:HookBagnon()
    if bagnonHooked then return end
    local bagnon = _G.Bagnon
    if not bagnon then return end

    local itemProto = bagnon.Item or bagnon.ItemSlot
    if not itemProto or type(itemProto.Update) ~= "function" then
        return
    end

    bagnonHooked = true
    hooksecurefunc(itemProto, "Update", function(slotFrame)
        if not slotFrame then return end
        local bagID = slotFrame.GetBag and slotFrame:GetBag()
        local slotID = slotFrame.GetID and slotFrame:GetID()
        if not bagID and slotFrame.info then
            bagID = slotFrame.info.bag
        end
        if not slotID and slotFrame.info then
            slotID = slotFrame.info.slot
        end
        BagOverlay:UpdateButton(slotFrame, bagID, slotID)
    end)
end

function BagOverlay:Init()
    self:HookNativeBags()
    self:HookBagnon()
end

--- Refresca inmediatamente todos los contenedores abiertos tras cada auditoría o cambio de ajustes.
function BagOverlay:RefreshAll()
    if not QuestPurgeDB or not QuestPurgeDB.settings or not QuestPurgeDB.settings.enableBagOverlays then
        for button in pairs(trackedButtons) do
            if button.QuestPurgeBadge then
                button.QuestPurgeBadge:Hide()
            end
        end
        return
    end

    local maxFrames = NUM_CONTAINER_FRAMES or 13
    for i = 1, maxFrames do
        local f = _G["ContainerFrame" .. i]
        if f and f:IsShown() then
            UpdateNativeContainer(f)
        end
    end

    if _G.ContainerFrameCombinedBags and _G.ContainerFrameCombinedBags:IsShown() then
        UpdateNativeContainer(_G.ContainerFrameCombinedBags)
    end

    -- Si Bagnon está abierto, sus slots visibles se actualizan en el ciclo siguiente o mediante Update
    if bagnonHooked and _G.Bagnon and _G.Bagnon.Frames and type(_G.Bagnon.Frames.Update) == "function" then
        pcall(_G.Bagnon.Frames.Update, _G.Bagnon.Frames)
    end
end
