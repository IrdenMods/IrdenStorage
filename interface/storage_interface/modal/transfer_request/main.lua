require("/interface/storage_interface/struct/warehouse_item_struct.lua")
require("/interface/storage_interface/struct/transfer_request_struct.lua")
require("/scripts/messageutil.lua")
require("/scripts/polling/messageSocket.lua")
require("/interface/storage_interface/scripts/utf8.lua")

--- Чтобы идейка чувствовала себя комфортно
---@class Warehouse
---@field name string
---@field isPublic boolean
---@field items WarehouseItem[]

local CONSTANTS = {
    WORLD_STORAGE_NAME = "Мир",
    WORLD_MAX_AMOUNT = 99999,
    ANIMATION_SPEED = 2,
    ANIMATION_TARGET_WIDTH = 100,
    STRETCH_PANEL_WIDTH = 100,
    PLAYER_QUERY_RADIUS = 50,
    PLAYER_TRANSFER_MESSAGE = "irdenStorage:transferRequest",
    COMBOBOX_OFFSET = { 0, -79 },
    FORBIDDEN_FROM_STORAGE_NAMES = {
        "Повозка"
    } -- Склады, с которых нельзя отправлять предметы. Чувствую выстрел в колено в будущем
}

local WIDGETS = {
    ITEM_SELECTOR_LIST = "strimg_background_right.sa_items.list_right_items",
    REQUESTED_ITEMS_LIST = "sa_items_to_transfer.list_items",
    LEFT_WAREHOUSE_BTN = "btn_left_warehouse",
    RIGHT_WAREHOUSE_BTN = "btn_right_warehouse",
    RIGHT_WAREHOUSE_FIND_TBX = "strimg_background_right.strimg_search_background.tbx_search",
    SWITCH_BTN = "btn_arrow",
    STRETCH_BACKGROUND = "strimg_background_right",
    WAREHOUSE_HEADER = "strimg_background_right.strimg_header_background_frame.lbl_right_warehouse",
    COMMENT_INPUT = "tbx_comment",
    AUTO_ACCEPT_CHECKBOX = "chk_auto_accept"
}

local WidgetHelper = {}

---@param widgetName string
---@param text string
---@param tooltip string|nil
function WidgetHelper.setTextWithTooltip(widgetName, text, tooltip)
    widget.setText(widgetName, text or "")
    local wdata = widget.getData(widgetName) or {}
    wdata.defaultTooltip = tooltip or text or ""
    widget.setData(widgetName, wdata)
end

---@param widgetName string
---@param newData table
function WidgetHelper.mergeData(widgetName, newData)
    local existingData = widget.getData(widgetName) or {}
    widget.setData(widgetName, sb.jsonMerge(existingData, newData))
end

---@param storageName string|nil
---@return boolean
local function isWorldStorage(storageName)
    return storageName == CONSTANTS.WORLD_STORAGE_NAME
end

---@param item WarehouseItem
---@param query string
---@return boolean
local function itemMatchesSearchQuery(item, query)
    if not query or query == "" then
        return true
    end

    local lowerQuery = utf8.lower(query)
    local itemName = utf8.lower(item:getItemName() or "")
    local itemDescription = utf8.lower(item:getItemDescription() or "")
    return string.find(itemName, lowerQuery, 1, true) or string.find(itemDescription, lowerQuery, 1, true)
end

---@param item WarehouseItem
---@param isWorld boolean
---@return number
local function getMaxItemAmount(item, isWorld)
    return isWorld and CONSTANTS.WORLD_MAX_AMOUNT or item:getItemAmount()
end

local WarehouseManager = {}

---@param excludeId string
---@param needPublic boolean
---@return table|nil
function WarehouseManager.findAlternative(excludeId, needPublic)
    for id, warehouse in pairs(self.warehouses) do
        if id ~= excludeId and warehouse.isPublic == needPublic then
            return { id = id, name = warehouse.name }
        end
    end
    return nil
end

---@param warehouses table
function WarehouseManager.deserializeItems(warehouses)
    for _, warehouse in pairs(warehouses) do
        if warehouse.items then
            warehouse.items = WarehouseItem.deserializeArray(warehouse.items)
        end
    end
end

---@param warehouses table
---@return table
function WarehouseManager.buildNameMap(warehouses)
    local names = {}
    for k, v in pairs(warehouses) do
        names[tostring(k)] = v.name
    end
    return names
end

function WarehouseManager.findNearbyPlayers()
    local names = {}
    self.playerTargets = {}
    local nearbyPlayers = world.entityQuery(world.entityPosition(player.id()), CONSTANTS.PLAYER_QUERY_RADIUS, {
        includedTypes = { "player" },
        order = "nearest"
    })

    for _, entityId in ipairs(nearbyPlayers) do
        local name = world.entityName(entityId)
        if entityId ~= player.id() and name and name ~= "" then
            local playerKey = "player:" .. tostring(entityId)
            names[playerKey] = "Игрок: " .. name
            self.playerTargets[playerKey] = entityId
        end
    end

    return names
end

function WarehouseManager.buildTargetNameMap()
    local names = {}
    for id, name in pairs(self.warehouseNames) do
        names[id] = name
    end
    for id, name in pairs(self.playerNames) do
        names[id] = name
    end
    return names
end

function WarehouseManager.isForbiddenWarehouse(warehouseName)
    for _, name in ipairs(CONSTANTS.FORBIDDEN_FROM_STORAGE_NAMES) do
        if warehouseName == name then
            return true
        end
    end
    return false
end

---Загружает предметы склада если он пустые
---Вернет потом через updateWarehouseItems сокетом
---@param warehouseId string
function WarehouseManager.loadItemsIfEmpty(warehouseId)
    local warehouse = self.warehouses[warehouseId]
    if not warehouse then
        return sb.logInfo("Warehouse with ID " .. tostring(warehouseId) .. " not found.")
    end

    local items = warehouse.items
    if not items or #items == 0 then
        locker:lock(true)
        self.socket:emit("storageInterface", "transferRequestModal:requestWarehouseItems", false,
                { id = warehouseId }, nil, uninit)
    end
end

---@param warehouseId string
---@return Warehouse|nil
function WarehouseManager.get(warehouseId)
    return self.warehouses and self.warehouses[warehouseId]
end

local ItemListManager = {}

---Находит индекс предмета по ID
---@param items WarehouseItem[]
---@param itemId any
---@return number|nil
function ItemListManager.findIndexById(items, itemId)
    for i, item in ipairs(items) do
        if item:getItemId() == itemId then
            return i
        end
    end
    return nil
end

---Очищает все списки предметов
function ItemListManager.clearAll()
    self.itemSelectorItems = {}
    self.requestedItems = {}
    self.itemAmountToRequest = {}
    widget.clearListItems(WIDGETS.ITEM_SELECTOR_LIST)
    widget.clearListItems(WIDGETS.REQUESTED_ITEMS_LIST)
end

---Перемещает предмет из одного списка в другой
---@param item WarehouseItem
---@param fromList table
---@param fromIndex number
---@param toList table
---@param fromWidgetPath string
---@param addToWidgetFunc function
function ItemListManager.moveItem(item, fromList, fromIndex, toList, fromWidgetPath, addToWidgetFunc)
    widget.removeListItem(fromWidgetPath, fromIndex - 1)
    table.remove(fromList, fromIndex)
    table.insert(toList, item)
    addToWidgetFunc(item)
end

---Перемещает все предметы из одного списка в другой
---@param fromList table
---@param toList table
---@param fromWidgetPath string
---@param addToWidgetFunc function
function ItemListManager.moveAllItems(fromList, toList, fromWidgetPath, addToWidgetFunc)
    for _, item in ipairs(fromList) do
        table.insert(toList, item)
        addToWidgetFunc(item)
        widget.removeListItem(fromWidgetPath, 0)
    end
end

local DeferredExecutor = {}

---Добавляет функцию в очередь отложенных вызовов
---@param func function
function DeferredExecutor.add(func)
    table.insert(self.deferredCallbacks, func)
end

---Выполняет все отложенные вызовы
function DeferredExecutor.processAll()
    if #self.deferredCallbacks > 0 then
        local callbacks = self.deferredCallbacks
        self.deferredCallbacks = {}
        for _, func in ipairs(callbacks) do
            func()
        end
    end
end

local AnimationManager = {}

function AnimationManager.updateStretchAnimation()
    if not self.updateAnimation then
        return
    end

    local size = widget.getSize(WIDGETS.STRETCH_BACKGROUND)
    local paneSize = pane.getSize()

    if size[1] < CONSTANTS.ANIMATION_TARGET_WIDTH then
        size[1] = size[1] + CONSTANTS.ANIMATION_SPEED
        widget.setSize(WIDGETS.STRETCH_BACKGROUND, { size[1], paneSize[2] })
    else
        self.updateAnimation = false
    end
end

function init()
    locker:lock(true)

    self.socket = createSocket("transferRequestModal")
    self.socket:on("onOpen", setupWarehouses)
    self.socket:on("close", uninit)

    self.itemSelectorItems = {}
    self.requestedItems = {}
    self.itemAmountToRequest = {}
    self.deferredCallbacks = {}
    self.searchQuery = ""

    -- Регистрация колбэков
    widget.setVisible(WIDGETS.AUTO_ACCEPT_CHECKBOX, true and player.isAdmin() or false) -- Только для админов пока что
    widget.registerMemberCallback(WIDGETS.REQUESTED_ITEMS_LIST, "deleteItemFromRequestList", deleteItemFromRequestList)
    widget.registerMemberCallback(WIDGETS.REQUESTED_ITEMS_LIST, "updateRequestItemAmount", updateRequestItemAmount)
    widget.registerMemberCallback(WIDGETS.ITEM_SELECTOR_LIST, "addItemToRequestList", addItemToRequestList)
    widget.registerMemberCallback(WIDGETS.REQUESTED_ITEMS_LIST, "increaseItemAmount", increaseItemAmount)
    widget.registerMemberCallback(WIDGETS.REQUESTED_ITEMS_LIST, "decreaseItemAmount", decreaseItemAmount)
end

function setupWarehouses(warehouses)
    self.warehouses = warehouses
    if not self.warehouses then
        pane.dismiss()
        return
    end

    WarehouseManager.deserializeItems(self.warehouses)
    self.warehouseNames = WarehouseManager.buildNameMap(self.warehouses)

    self.fromWarehouseId = nil
    self.toWarehouseId = nil
    self.toPlayerId = nil
    self.playerNames = WarehouseManager.findNearbyPlayers()

    setupWarehouseComboboxes()
    setupSocketHandlers()

    locker:lock(false)
end

---Настройка комбобоксов для выбора складов
function setupWarehouseComboboxes()
    ---@type ComboboxOptions
    local comboboxConfig = {
        offset = CONSTANTS.COMBOBOX_OFFSET,
        filter = true,
        closeOnSelect = true
    }

    local function createWarehouseSelectHandler(widgetName, isSource)
        return function(id, name)
            -- Восстанавливаем старое имя в список
            if isSource and WarehouseManager.isForbiddenWarehouse(name) then
                chat.addMessage("^red;Этот склад нельзя использовать как отправителя^reset;")
                return
            end
            local oldData = widget.getData(widgetName)
            if oldData and oldData.targetType == "player" and oldData.playerKey then
                self.playerNames[oldData.playerKey] = widget.getText(widgetName)
            elseif oldData and oldData.warehouseId then
                local oldName = widget.getText(widgetName)
                if oldName and oldName ~= "" then
                    self.warehouseNames[tostring(oldData.warehouseId)] = oldName
                end
            end

            WidgetHelper.setTextWithTooltip(widgetName, tostring(name))

            if isSource then
                WidgetHelper.mergeData(widgetName, { warehouseId = id, targetType = "storage" })
                self.warehouseNames[tostring(id)] = nil
                handleSourceWarehouseSelect(id)
            elseif self.playerTargets[id] then
                self.toWarehouseId = nil
                self.toPlayerId = self.playerTargets[id]
                WidgetHelper.mergeData(widgetName, {
                    warehouseId = nil,
                    targetType = "player",
                    playerId = self.toPlayerId,
                    playerKey = id
                })
                self.playerNames[id] = nil
            else
                self.toWarehouseId = tostring(id)
                self.toPlayerId = nil
                WidgetHelper.mergeData(widgetName, { warehouseId = id, targetType = "storage", playerId = nil, playerKey = nil })
                self.warehouseNames[tostring(id)] = nil
            end

            self.warehouseLeftSelectCombobox:updateValues(self.warehouseNames)
            self.warehouseRightSelectCombobox:updateValues(WarehouseManager.buildTargetNameMap())
            activateSwitchButton()
        end
    end

    self.warehouseLeftSelectCombobox = Combobox:bind(
            WIDGETS.LEFT_WAREHOUSE_BTN,
            self.warehouseNames,
            createWarehouseSelectHandler(WIDGETS.LEFT_WAREHOUSE_BTN, true),
            comboboxConfig
    )
    self.warehouseLeftSelectCombobox.onOpen = function()
        self.warehouseRightSelectCombobox:close()
    end

    self.warehouseRightSelectCombobox = Combobox:bind(
            WIDGETS.RIGHT_WAREHOUSE_BTN,
            WarehouseManager.buildTargetNameMap(),
            createWarehouseSelectHandler(WIDGETS.RIGHT_WAREHOUSE_BTN, false),
            comboboxConfig
    )
    self.warehouseRightSelectCombobox.onOpen = function()
        self.warehouseLeftSelectCombobox:close()
    end
end

---@param id string
function handleSourceWarehouseSelect(id)
    self.fromWarehouseId = tostring(id)
    WarehouseManager.loadItemsIfEmpty(self.fromWarehouseId)
    openStretchItemSelector()
    updateItemSelector(self.warehouses[self.fromWarehouseId].items)

    -- Автоматический выбор целевого склада
    if not self.toWarehouseId and not self.toPlayerId then
        local isPublic = self.warehouses[self.fromWarehouseId].isPublic
        local targetWarehouse = WarehouseManager.findAlternative(self.fromWarehouseId, not isPublic)

        if targetWarehouse then
            self.toWarehouseId = targetWarehouse.id
            WidgetHelper.setTextWithTooltip(WIDGETS.RIGHT_WAREHOUSE_BTN, targetWarehouse.name)
            WidgetHelper.mergeData(WIDGETS.RIGHT_WAREHOUSE_BTN, {
                warehouseId = self.toWarehouseId,
                targetType = "storage"
            })
            self.warehouseNames[self.toWarehouseId] = nil
        end
    end
end

function setupSocketHandlers()
    self.socket:on("queryStatus", function(status)
        locker:lock(status[1])
    end)

    self.socket:on("updateWarehouseItems", function(data)
        local warehouseId = tostring(data.id)
        local warehouse = WarehouseManager.get(warehouseId)

        if warehouse then
            warehouse.items = WarehouseItem.deserializeArray(data.items)

            if self.fromWarehouseId then
                openStretchItemSelector()
            end

            if self.fromWarehouseId == warehouseId then
                updateItemSelector(warehouse.items)
            end
        end
    end)
end

function switchWarehouse()
    if self.toPlayerId then
        return
    end

    local oldFromName = widget.getText(WIDGETS.LEFT_WAREHOUSE_BTN)
    local oldToName = widget.getText(WIDGETS.RIGHT_WAREHOUSE_BTN)
    local oldFromId = self.fromWarehouseId
    local oldToId = self.toWarehouseId

    -- Меняем местами ID складов
    self.fromWarehouseId, self.toWarehouseId = self.toWarehouseId, self.fromWarehouseId

    local fromWarehouse = WarehouseManager.get(self.fromWarehouseId)
    local toWarehouse = WarehouseManager.get(self.toWarehouseId)

    -- Проверка на запрещенный склад
    if fromWarehouse and WarehouseManager.isForbiddenWarehouse(fromWarehouse.name) then
        self.fromWarehouseId, self.toWarehouseId = self.toWarehouseId, self.fromWarehouseId
        chat.addMessage("^red;Этот склад нельзя использовать как отправителя^reset;")
        return
    end

    if oldFromId and oldFromName and oldFromName ~= "" then
        self.warehouseNames[oldFromId] = oldFromName
    end
    if oldToId and oldToName and oldToName ~= "" then
        self.warehouseNames[oldToId] = oldToName
    end

    if self.fromWarehouseId then
        self.warehouseNames[self.fromWarehouseId] = nil
    end
    if self.toWarehouseId then
        self.warehouseNames[self.toWarehouseId] = nil
    end

    WidgetHelper.setTextWithTooltip(WIDGETS.LEFT_WAREHOUSE_BTN, fromWarehouse and fromWarehouse.name)
    WidgetHelper.setTextWithTooltip(WIDGETS.RIGHT_WAREHOUSE_BTN, toWarehouse and toWarehouse.name)
    WidgetHelper.mergeData(WIDGETS.LEFT_WAREHOUSE_BTN, { warehouseId = self.fromWarehouseId })
    WidgetHelper.mergeData(WIDGETS.RIGHT_WAREHOUSE_BTN, { warehouseId = self.toWarehouseId })

    self.warehouseLeftSelectCombobox:updateValues(self.warehouseNames)
    self.warehouseRightSelectCombobox:updateValues(WarehouseManager.buildTargetNameMap())
    self.warehouseLeftSelectCombobox:close()
    self.warehouseRightSelectCombobox:close()

    openStretchItemSelector()
    WarehouseManager.loadItemsIfEmpty(self.fromWarehouseId)

    local isWorld = fromWarehouse and isWorldStorage(fromWarehouse.name)
    updateItemSelector(fromWarehouse and fromWarehouse.items, isWorld)
end

function activateSwitchButton()
    widget.setButtonEnabled(WIDGETS.SWITCH_BTN, self.fromWarehouseId ~= nil and self.toWarehouseId ~= nil and self.toPlayerId == nil)
end

function updateItemSelector(items)
    ItemListManager.clearAll()

    local warehouse = WarehouseManager.get(self.fromWarehouseId)
    widget.setText(WIDGETS.WAREHOUSE_HEADER, warehouse and warehouse.name or "")

    if not items then
        return
    end

    for _, item in ipairs(items) do
        if itemMatchesSearchQuery(item, self.searchQuery) then
            addItemToItemSelector(item)
        end
    end
end

---@param item WarehouseItem
function addItemToItemSelector(item)
    local itemPath = widget.addListItem(WIDGETS.ITEM_SELECTOR_LIST)
    local path = WIDGETS.ITEM_SELECTOR_LIST .. "." .. itemPath
    local buttonPath = path .. ".btn_select_item"

    widget.setText(buttonPath, item:getItemName())
    widget.setData(buttonPath, {
        defaultTooltip = item:getItemDescription(),
        itemId = item:getItemId(),
        isWorld = isWorldStorage(item:getStorageName())
    })

    table.insert(self.itemSelectorItems, item)
end

function addItemToRequestList(_widgetName, data)
    -- Shift+клик - добавить все предметы
    if input.keyHeld("LShift") then
        DeferredExecutor.add(function()
            for _, item in ipairs(self.itemSelectorItems) do
                table.insert(self.requestedItems, item)
                self.itemAmountToRequest[item:getItemId()] = 1
                addItemToRequestListWidget(item, isWorldStorage(item:getStorageName()))
                widget.removeListItem(WIDGETS.ITEM_SELECTOR_LIST, 0)
            end
            self.itemSelectorItems = {}
        end)
        return
    end

    local itemId = data.itemId
    local itemIndex = ItemListManager.findIndexById(self.itemSelectorItems, itemId)

    if not itemIndex then
        return
    end

    local item = self.itemSelectorItems[itemIndex]

    widget.removeListItem(WIDGETS.ITEM_SELECTOR_LIST, itemIndex - 1)
    table.remove(self.itemSelectorItems, itemIndex)
    table.insert(self.requestedItems, item)
    self.itemAmountToRequest[itemId] = 1

    addItemToRequestListWidget(item, data.isWorld or false)
end

---@param item WarehouseItem
---@param isWorld boolean
function addItemToRequestListWidget(item, isWorld)
    local itemPath = widget.addListItem(WIDGETS.REQUESTED_ITEMS_LIST)
    local basePath = WIDGETS.REQUESTED_ITEMS_LIST .. "." .. itemPath

    local paths = {
        itemName = basePath .. ".strimg_item_background.lbl_item_name",
        itemAmount = basePath .. ".strimg_background_item_amount.lbl_item_amount",
        amountInput = basePath .. ".strimg_background_item_amount.tbx_item_amount",
        deleteButton = basePath .. ".btn_delete_item",
        amountIncreaseButton = basePath .. ".strimg_background_item_amount_buttons.btn_item_amount_inc",
        amountDecreaseButton = basePath .. ".strimg_background_item_amount_buttons.btn_item_amount_dec"
    }

    -- Название и описание
    widget.setText(paths.itemName, item:getItemName())
    widget.setData(basePath .. "." .. "strimg_item_background", { defaultTooltip = item:getItemDescription() })

    -- Количество
    if isWorld then
        widget.setVisible(paths.itemAmount, false)
    end
    widget.setText(paths.itemAmount, "/ " .. tostring(item:getItemAmount()))

    -- Поле ввода количества
    local maxAmount = getMaxItemAmount(item, isWorld)
    local itemData = {
        maxAmount = maxAmount,
        itemId = item:getItemId(),
        widgetPath = paths.amountInput
    }

    widget.setData(paths.amountInput, itemData)
    widget.setText(paths.amountInput, "1")

    -- Кнопка удаления
    WidgetHelper.mergeData(paths.deleteButton, { itemId = item:getItemId() })

    -- Кнопки изменения количества предмета
    WidgetHelper.mergeData(paths.amountIncreaseButton, itemData)
    WidgetHelper.mergeData(paths.amountDecreaseButton, itemData)

    -- Очистить поле поиска предметов
    clearItemInRightWarehouse()
end

function clearComment(widgetName, data)
    widget.setText(WIDGETS.COMMENT_INPUT, "")
    widget.focus(WIDGETS.COMMENT_INPUT)
end

function deleteItemFromRequestList(_widgetName, data)
    -- Shift+клик - удалить все предметы
    if input.keyHeld("LShift") then
        DeferredExecutor.add(function()
            for i = #self.requestedItems, 1, -1 do
                local item = self.requestedItems[i]
                -- Добавляем только если предмет соответствует поиску
                if itemMatchesSearchQuery(item, self.searchQuery) then
                    addItemToItemSelector(item)
                end
                widget.removeListItem(WIDGETS.REQUESTED_ITEMS_LIST, 0)
            end
            self.requestedItems = {}
            self.itemAmountToRequest = {}
        end)
        return
    end

    local itemId = data.itemId
    local itemIndex = ItemListManager.findIndexById(self.requestedItems, itemId)

    if not itemIndex then
        return
    end

    local item = self.requestedItems[itemIndex]

    -- Добавляем в селектор только если предмет соответствует поисковому запросу
    if itemMatchesSearchQuery(item, self.searchQuery) then
        addItemToItemSelector(item)
    end

    widget.removeListItem(WIDGETS.REQUESTED_ITEMS_LIST, itemIndex - 1)
    table.remove(self.requestedItems, itemIndex)
    self.itemAmountToRequest[itemId] = nil
end

function findItemInRightWarehouse(widgetName, data)
    local newQuery = widget.getText(WIDGETS.RIGHT_WAREHOUSE_FIND_TBX)
    if newQuery == self.searchQuery then
        return
    end

    self.searchQuery = newQuery
    if self.fromWarehouseId then
        local warehouse = WarehouseManager.get(self.fromWarehouseId)
        if warehouse and warehouse.items then
            widget.clearListItems(WIDGETS.ITEM_SELECTOR_LIST)
            self.itemSelectorItems = {}
            for _, item in ipairs(warehouse.items) do
                local itemId = item:getItemId()
                local inRequestList = ItemListManager.findIndexById(self.requestedItems, itemId)

                if not inRequestList and itemMatchesSearchQuery(item, self.searchQuery) then
                    addItemToItemSelector(item)
                end
            end
        end
    end
end

function clearItemInRightWarehouse(widgetName, data)
    widget.setText(WIDGETS.RIGHT_WAREHOUSE_FIND_TBX, "")
    findItemInRightWarehouse()
    widget.focus(WIDGETS.RIGHT_WAREHOUSE_FIND_TBX)
end

function updateRequestItemAmount(_, data)
    local widgetPath = data.widgetPath
    local itemId = data.itemId
    local text = widget.getText(widgetPath)
    local newAmount = tonumber(text)
    local maxAmount = data.maxAmount or 1

    if not newAmount or text == "" then
        self.itemAmountToRequest[itemId] = nil
        return
    end

    newAmount = math.max(1, math.min(newAmount, maxAmount))

    widget.setText(widgetPath, tostring(newAmount))
    self.itemAmountToRequest[itemId] = newAmount


    -- Выставить соответствующим клавишам статус disabled
    local increaseButton = string.gsub(widgetPath, ".strimg_background_item_amount.tbx_item_amount", ".strimg_background_item_amount_buttons.btn_item_amount_inc")
    local decreaseButton = string.gsub(widgetPath, ".strimg_background_item_amount.tbx_item_amount", ".strimg_background_item_amount_buttons.btn_item_amount_dec")
    
    widget.setButtonEnabled(increaseButton, newAmount ~= maxAmount)
    widget.setButtonEnabled(decreaseButton, newAmount ~= 1)
end

function increaseItemAmount(_, data)
    local widgetPath = data.widgetPath
    local itemId = data.itemId
    local text = widget.getText(widgetPath)
    local amount = tonumber(text) or 0
    local maxAmount = data.maxAmount or 1

    local newAmount = math.min(amount + 1, maxAmount)
    widget.setText(widgetPath, tostring(newAmount))
    self.itemAmountToRequest[itemId] = newAmount
end

function decreaseItemAmount(_, data)
    local widgetPath = data.widgetPath
    local itemId = data.itemId
    local text = widget.getText(widgetPath)
    local amount = tonumber(text) or 0
    local maxAmount = data.maxAmount or 1

    local newAmount = math.max(amount - 1, 1)
    widget.setText(widgetPath, tostring(newAmount))
    self.itemAmountToRequest[itemId] = newAmount
end

function createRequestData()
    local transferRequest = TransferRequest.new()
    transferRequest:setSourceStorageId(tonumber(self.fromWarehouseId))
    transferRequest:setRequestStorageId(self.toWarehouseId and tonumber(self.toWarehouseId) or 0)
    transferRequest:setComment(widget.getText(WIDGETS.COMMENT_INPUT))
    transferRequest:setAutoAccept(widget.getChecked(WIDGETS.AUTO_ACCEPT_CHECKBOX) or false)

    for itemId, amount in pairs(self.itemAmountToRequest) do
        local requestItem = TransferRequestItem.new({
            item = itemId,
            amount = amount
        })
        transferRequest:addItem(requestItem)
    end

    return transferRequest
end

function submitRequest()
    if not self.fromWarehouseId or (not self.toWarehouseId and not self.toPlayerId) then
        return
    end
    if #self.requestedItems == 0 then
        chat.addMessage("^red;Добавьте хотя бы один предмет в запрос.^reset;")
        return
    end

    local requestData = createRequestData()
    if #requestData:getRequestItemList() == 0 then
        chat.addMessage("^red;Укажите количество хотя бы для одного предмета.^reset;")
        return
    end

    self.socket:emit("storageInterface", "transferRequestModal:lockInterface", true, { locked = true })
    locker:lock(true)

    if self.toPlayerId then
        local itemDetails = {}
        for _, item in ipairs(self.requestedItems) do
            local amount = self.itemAmountToRequest[item:getItemId()]
            if amount then
                table.insert(itemDetails, {
                    item_id = item:getItemId(),
                    item_name = item:getItemName(),
                    item_icon = item:getItemIcon(),
                    amount = amount
                })
            end
        end

        requestData:setAuthorUuid(player.uniqueId())

        local playerRequest = {
            transferRequest = requestData:serialize(),
            items = itemDetails,
            senderName = player.name()
        }

        promises:add(
            world.sendEntityMessage(self.toPlayerId, CONSTANTS.PLAYER_TRANSFER_MESSAGE, playerRequest),
            function()
                self.socket:emit("storageInterface", "transferRequestModal:lockInterface", false, { locked = false })
                locker:lock(false)
                chat.addMessage("Запрос на передачу отправлен игроку " .. tostring(world.entityName(self.toPlayerId)) .. ".")
                uninit()
            end,
            function(error)
                self.socket:emit("storageInterface", "transferRequestModal:lockInterface", false, { locked = false })
                locker:lock(false)
                chat.addMessage("^red;Не удалось отправить запрос игроку:^reset; " .. tostring(error))
                uninit()
            end
        )
        return
    end

    promises:add(
            world.sendEntityMessage("server", "warehouse:transfer_request", requestData:serialize()),
            function(_)
                self.socket:emit("storageInterface", "transferRequestModal:successTransfer", false,
                        { id = self.fromWarehouseId, force = true }, nil, function()
                        end)
                chat.addMessage("Запрос на передачу успешно отправлен.")
                uninit()
            end,
            function(error)
                chat.addMessage("^red;Ошибка при отправке запроса на передачу:^reset; " .. tostring(error))
                chat.addMessage("Скорее всего предметы не соответстовали действительности")
                chat.addMessage("Начинаю обновление предметов склада...")
                self.socket:emit("storageInterface", "transferRequestModal:successTransfer", false,
                        { id = self.fromWarehouseId, force = true }, nil, function()
                        end)
                uninit()
            end
    )
end

function update(_)
    self.socket:update()
    promises:update()
    AnimationManager.updateStretchAnimation()
    DeferredExecutor.processAll()
end

function createTooltip(screenPosition)
    local w = widget.getChildAt(screenPosition)
    if w then
        w = w:sub(2)
        local wData = widget.getData(w)
        if wData and type(wData) == "table" and wData.defaultTooltip then
            return wData.defaultTooltip
        end
    end
end

function openStretchItemSelector()
    if self.stretchOpened then
        return
    end

    local paneSize = pane.getSize()
    pane.setSize({ paneSize[1] + CONSTANTS.STRETCH_PANEL_WIDTH, paneSize[2] })

    widget.setVisible(WIDGETS.STRETCH_BACKGROUND, true)
    widget.setPosition(WIDGETS.STRETCH_BACKGROUND, { paneSize[1], 0 })
    widget.setSize(WIDGETS.STRETCH_BACKGROUND, { 0, paneSize[2] })

    self.updateAnimation = true
    self.stretchOpened = true
end

function uninit()
    self.socket:emit("storageInterface", "transferRequestModal:close")
    self.socket:close()
    pane.dismiss()
end
