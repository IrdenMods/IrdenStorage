require("/interface/storage_interface/struct/warehouse_item_struct.lua")
require("/interface/storage_interface/struct/transfer_request_struct.lua")
require("/scripts/messageutil.lua")
require("/scripts/polling/messageSocket.lua")

---@class Warehouse
---@field name string
---@field isPublic boolean
---@field items WarehouseItem[]

function init()
    locker:lock(true)
    self.socket = createSocket("transferRequestModal")
    self.socket:on("onOpen", setupWarehouses)
    self.socket:on("close", uninit)

    self.itemSelectorItems = {}
    self.requestedItems = {}
    self.itemAmountToRequest = {} -- itemId -> amount для запрашиваемых предметов
    itemSelectorWidgetPath = "strimg_background_right.sa_items.list_right_items"
    requestedItemsWidgetPath = "sa_items_to_transfer.list_items"
    widget.registerMemberCallback(requestedItemsWidgetPath, "deleteItemFromRequestList", deleteItemFromRequestList)
    widget.registerMemberCallback(requestedItemsWidgetPath, "updateRequestItemAmount", updateRequestItemAmount)
    widget.registerMemberCallback(itemSelectorWidgetPath, "addItemToRequestList", addItemToRequestList)
    self.deferredCallbacks = {}
end

function findFirstAlternativeWarehouse(excludeId, needPublic)
    for id, warehouse in pairs(self.warehouses) do
        if id ~= excludeId and warehouse.isPublic == needPublic then
            return { id = id, name = warehouse.name }
        end
    end
    return nil
end

function setWarehouseWidget(widgetName, name)
    widget.setText(widgetName, name)
    local wdata = widget.getData(widgetName) or {}
    wdata.defaultTooltip = name
    widget.setData(widgetName, wdata)
end
function setupWarehouses(warehouses)

    self.warehouses = warehouses
    if not self.warehouses then
        pane.dismiss()
    end

    -- Десериализуем items обратно в объекты WarehouseItem
    for _, warehouse in pairs(self.warehouses) do
        if warehouse.items then
            warehouse.items = WarehouseItem.deserializeArray(warehouse.items)
        end
    end
    self.warehouseNames = {}
    for k, v in pairs(self.warehouses) do
        self.warehouseNames[tostring(k)] = v.name
    end

    self.fromWarehouseId = nil
    self.toWarehouseId = nil

    local function onWarehouseSelect(widgetName)
        return function(id, name)
            local oldData = widget.getData(widgetName)
            if oldData and oldData.warehouseId then
                local oldName = widget.getText(widgetName)
                if oldName and oldName ~= "" then
                    self.warehouseNames[oldData.warehouseId] = oldName
                end
            end

            widget.setText(widgetName, tostring(name))
            local wdata = widget.getData(widgetName) or {}
            wdata.defaultTooltip = tostring(name)
            wdata.warehouseId = id
            widget.setData(widgetName, wdata)
            self.warehouseNames[id] = nil

            if widgetName == "btn_left_warehouse" then
                self.fromWarehouseId = tostring(id)
                fillWarehouseItemsIfEmpty(self.fromWarehouseId)
                openStretchItemSelector()
                updateItemSelector(self.warehouses[self.fromWarehouseId].items)
                if not self.toWarehouseId then
                    local isPublic = self.warehouses[self.fromWarehouseId].isPublic
                    local targetWarehouse = findFirstAlternativeWarehouse(self.fromWarehouseId, not isPublic)

                    if targetWarehouse then
                        self.toWarehouseId = targetWarehouse.id
                        setWarehouseWidget("btn_right_warehouse", targetWarehouse.name)
                        self.warehouseNames[self.toWarehouseId] = nil
                    end
                end
            else
                self.toWarehouseId = tostring(id)
            end

            self.warehouseLeftSelectCombobox:updateValues(self.warehouseNames)
            self.warehouseRightSelectCombobox:updateValues(self.warehouseNames)
            activateSwitchButton()
        end
    end

    ---@type ComboboxOptions
    local comboboxConfig = {
        offset = { 0, -79 },
        filter = true,
        closeOnSelect = true
    }

    self.warehouseLeftSelectCombobox = Combobox:bind("btn_left_warehouse", self.warehouseNames, onWarehouseSelect("btn_left_warehouse"), comboboxConfig)
    self.warehouseLeftSelectCombobox.onOpen = function()
        self.warehouseRightSelectCombobox:close()
    end

    self.warehouseRightSelectCombobox = Combobox:bind("btn_right_warehouse", self.warehouseNames, onWarehouseSelect("btn_right_warehouse"), comboboxConfig)
    self.warehouseRightSelectCombobox.onOpen = function()
        self.warehouseLeftSelectCombobox:close()
    end
    locker:lock(false)
    self.socket:on("queryStatus", function(status)
        locker:lock(status[1])
    end)
    self.socket:on("updateWarehouseItems", function(data)
        if self.warehouses and self.warehouses[tostring(data.id)] then
            self.warehouses[tostring(data.id)].items = WarehouseItem.deserializeArray(data.items)
            if self.fromWarehouseId then
                openStretchItemSelector()
            end
            if self.fromWarehouseId == tostring(data.id) then
                updateItemSelector(self.warehouses[self.fromWarehouseId].items)
            end
        end
    end)
end

function fillWarehouseItemsIfEmpty(warehouseId)
    local warehouse = self.warehouses[warehouseId]
    if not warehouse then
        return sb.logInfo("Warehouse with ID " .. tostring(warehouseId) .. " not found.")
    end
    local items = warehouse.items
    if not items or #items == 0 then
        locker:lock(true)
        self.socket:emit("storageInterface", "transferRequestModal:requestWarehouseItems", false, { id = warehouseId }, nil, function()
            uninit()
        end) -- Вернёт через событие updateWarehouseItems
    end
end

function switchWarehouse()
    local temp = self.fromWarehouseId
    self.fromWarehouseId = self.toWarehouseId
    self.toWarehouseId = temp

    local fromWarehouse = self.warehouses[self.fromWarehouseId]
    local toWarehouse = self.warehouses[self.toWarehouseId]

    widget.setText("btn_left_warehouse", fromWarehouse and fromWarehouse.name or "")
    local wdataLeft = widget.getData("btn_left_warehouse")
    wdataLeft.defaultTooltip = fromWarehouse and fromWarehouse.name or ""
    widget.setData("btn_left_warehouse", wdataLeft)

    widget.setText("btn_right_warehouse", toWarehouse and toWarehouse.name or "")
    local wdataRight = widget.getData("btn_right_warehouse")
    wdataRight.defaultTooltip = toWarehouse and toWarehouse.name or ""
    widget.setData("btn_right_warehouse", wdataRight)

    self.warehouseLeftSelectCombobox:close()
    self.warehouseRightSelectCombobox:close()
    openStretchItemSelector()
    fillWarehouseItemsIfEmpty(self.fromWarehouseId)
    updateItemSelector(self.warehouses[self.fromWarehouseId].items, self.warehouses[self.fromWarehouseId].name == "Мир")
end

-- Если выбран склад отправки и склад приёма, активируем кнопку переключения
function activateSwitchButton()
    widget.setButtonEnabled("btn_arrow", self.fromWarehouseId ~= nil and self.toWarehouseId ~= nil)
end

function updateItemSelector(items)
    self.itemSelectorItems = {}
    self.requestedItems = {}
    self.itemAmountToRequest = {}
    widget.clearListItems(itemSelectorWidgetPath)
    widget.clearListItems(requestedItemsWidgetPath)
    widget.setText("strimg_background_right.strimg_header_background_frame.lbl_right_warehouse", self.warehouses[self.fromWarehouseId].name or "")

    if not items then
        return
    end
    for _, item in ipairs(items) do
        addItemToItemSelector(item)
    end
end

---@param item WarehouseItem
function addItemToItemSelector(item)
    local widgetPath = itemSelectorWidgetPath
    local itemPath = widget.addListItem(widgetPath)
    local path = widgetPath .. "." .. itemPath
    widget.setText(path .. ".btn_select_item", item:getItemName())
    widget.setData(path .. ".btn_select_item", { defaultTooltip = item:getItemDescription(),
                                                 itemId = item:getItemId(),
                                                 isWorld = item:getStorageName() == "Мир",
    }) -- data for addItemToRequestList
    table.insert(self.itemSelectorItems, item)
end

function addItemToRequestList(widgetName, data)
    if input.keyHeld("LShift") then
        local defeFunc = function()
            for _, item in ipairs(self.itemSelectorItems) do
                table.insert(self.requestedItems, item)
                self.itemAmountToRequest[item:getItemId()] = 1
                local isWorld = item:getStorageName() == "Мир"
                addItemToRequestListWidget(item, isWorld)
                widget.removeListItem(itemSelectorWidgetPath, 0)
            end
            self.itemSelectorItems = {}
        end
        table.insert(self.deferredCallbacks, defeFunc)
        return
    end

    local itemId = data.itemId
    local itemIndex = findItemIndexById(self.itemSelectorItems, itemId)

    if not itemIndex then
        return
    end

    local item = self.itemSelectorItems[itemIndex]

    widget.removeListItem(itemSelectorWidgetPath, itemIndex - 1)
    table.remove(self.itemSelectorItems, itemIndex)
    table.insert(self.requestedItems, item)
    self.itemAmountToRequest[itemId] = 1
    local isWorld = data.isWorld or false
    addItemToRequestListWidget(item, isWorld)
end

function addItemToRequestListWidget(item, isWorld)
    -- isWorld - Если есть флаг isWorld, то нужно снять ограничение на количество вводимого предмета. Из мира может быть запрошено любое количество предметов.
    local itemPath = widget.addListItem(requestedItemsWidgetPath)
    local basePath = requestedItemsWidgetPath .. "." .. itemPath

    local itemNamePath = basePath .. ".strimg_item_background.lbl_item_name"
    local itemAmountPath = basePath .. ".strimg_background_item_amount.lbl_item_amount"
    local amountInputPath = basePath .. ".strimg_background_item_amount.tbx_item_amount"
    local deleteButtonPath = basePath .. ".btn_delete_item"

    widget.setText(itemNamePath, item:getItemName())
    widget.setData(itemNamePath, { defaultTooltip = item:getItemDescription() })
    if isWorld then
        widget.setVisible(itemAmountPath, false)
    end
    widget.setText(itemAmountPath, "/ " .. tostring(item:getItemAmount()))
    local itemAmount
    if isWorld then
        itemAmount = 99999 -- Снимаем ограничение на вводимое количество предметов
    else
        itemAmount = item:getItemAmount()
    end
    widget.setData(amountInputPath, { maxAmount = itemAmount, itemId = item:getItemId(), widgetPath = amountInputPath }) -- data for updateRequestItemAmount
    widget.setText(amountInputPath, "1")
    widget.setData(deleteButtonPath, sb.jsonMerge(widget.getData(deleteButtonPath), { itemId = item:getItemId() }))
end

function createRequestData()
    local transferRequest = TransferRequest.new()
    transferRequest:setSourceStorageId(tonumber(self.fromWarehouseId))
    transferRequest:setRequestStorageId(tonumber(self.toWarehouseId))
    transferRequest:setComment(widget.getText("tbx_comment"))
    transferRequest:setAutoAccept(widget.getChecked("cb_auto_accept") or false)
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
    if not self.fromWarehouseId or not self.toWarehouseId then
        return
    end
    local requestData = createRequestData()
    self.socket:emit("storageInterface", "transferRequestModal:lockInterface", true, { locked = true })
    locker:lock(true)
    promises:add(world.sendEntityMessage(0, "warehouse:transfer_request", requestData:serialize()), function(response)
        self.socket:emit("storageInterface", "transferRequestModal:successTransfer", false, { id = self.fromWarehouseId, force = true }, nil, function()
        end)
        chat.addMessage("Запрос на передачу успешно отправлен.")
        uninit()
    end, function(error)
        chat.addMessage("Ошибка при отправке запроса на передачу: " .. tostring(error))
        uninit()
    end)
end

function updateRequestItemAmount(_, data)
    local widgetPath = data.widgetPath
    local itemId = data.itemId
    local newAmount = tonumber(widget.getText(widgetPath)) or 1
    local maxAmount = data.maxAmount or 1
    if newAmount < 1 then
        newAmount = 1
    elseif newAmount > maxAmount then
        newAmount = maxAmount
    end

    widget.setText(widgetPath, tostring(newAmount))
    self.itemAmountToRequest[itemId] = newAmount
end

function findItemIndexById(items, itemId)
    for i, item in ipairs(items) do
        if item:getItemId() == itemId then
            return i
        end
    end
    return nil
end

function deleteItemFromRequestList(widgetName, data)
    if input.keyHeld("LShift") then
        -- Удаляем все элементы из списка запросов
        local deferFunc = function()
            -- Делаем это в отложенном вызове, так как если удалить кнопку во время работы её колбэка, то возникает ошибка доступа к памяти
            for i = #self.requestedItems, 1, -1 do
                local item = self.requestedItems[i]
                addItemToItemSelector(item)
                widget.removeListItem(requestedItemsWidgetPath, 0)
            end
            self.requestedItems = {}
            self.itemAmountToRequest = {}
        end
        table.insert(self.deferredCallbacks, deferFunc)
        return
    end

    local itemId = data.itemId
    local itemIndex = findItemIndexById(self.requestedItems, itemId)

    if not itemIndex then
        return
    end

    local item = self.requestedItems[itemIndex]
    addItemToItemSelector(item)
    widget.removeListItem(requestedItemsWidgetPath, itemIndex - 1)
    table.remove(self.requestedItems, itemIndex)
    self.itemAmountToRequest[itemId] = nil
end

function update(dt)
    self.socket:update()
    promises:update()
    if self.updateAnimation then
        local size = widget.getSize("strimg_background_right")
        local paneSize = pane.getSize()
        if size[1] < 100 then
            size[1] = size[1] + 2
            widget.setSize("strimg_background_right", { size[1], paneSize[2] })
        else
            self.updateAnimation = false
        end
    end
    if #self.deferredCallbacks > 0 then
        local callbacks = self.deferredCallbacks
        self.deferredCallbacks = {}
        for _, func in ipairs(callbacks) do
            func()
        end
    end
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
    pane.setSize({ paneSize[1] + 100, paneSize[2] })
    widget.setVisible("strimg_background_right", true)
    widget.setPosition("strimg_background_right", { paneSize[1], 0 })
    widget.setSize("strimg_background_right", { 0, paneSize[2] })
    self.updateAnimation = true
    self.stretchOpened = true
end

function uninit()
    self.socket:emit("storageInterface", "transferRequestModal:close")
    self.socket:close()
    pane.dismiss()
end