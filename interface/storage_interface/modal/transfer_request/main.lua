require("/interface/storage_interface/struct/warehouse_struct.lua")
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

    self.requestedItems = {}
    self.itemSelectorItems = {}
    itemSelectorWidgetPath = "strimg_background_right.sa_items.list_right_items"
    requestedItemsWidgetPath = "sa_items_to_transfer.list_items"
    widget.registerMemberCallback(requestedItemsWidgetPath, "deleteItemFromRequestList", deleteItemFromRequestList)
    widget.registerMemberCallback(itemSelectorWidgetPath, "addItemToRequestList", addItemToRequestList)
    self.deferredCallbacks = {}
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
            local oldName = widget.getText(widgetName)
            local oldData = widget.getData(widgetName)
            if oldName and oldName ~= "" and oldData then
                self.warehouseNames[oldData.warehouseId] = oldName
            end
            widget.setText(widgetName, tostring(name))
            local wdata = widget.getData(widgetName)
            wdata.defaultTooltip = tostring(name)
            wdata.warehouseId = id
            widget.setData(widgetName, wdata)
            self.warehouseNames[id] = nil
            if widgetName == "btn_left_warehouse" then
                self.fromWarehouseId = tostring(id)
                fillWarehouseItemsIfEmpty(tostring(id))
                openStretchItemSelector()
                updateItemSelector(self.warehouses[self.fromWarehouseId].items)
                if not self.toWarehouseId then
                    local isPublic = self.warehouses[tostring(id)].isPublic
                    if not isPublic then
                        for i, v in pairs(self.warehouses) do -- добавим первый публичный склад
                            if v.isPublic and tostring(id) ~= i then
                                self.toWarehouseId = tostring(i)
                                widget.setText("btn_right_warehouse", self.warehouses[self.toWarehouseId].name)
                                local wdataRight = widget.getData("btn_right_warehouse")
                                wdataRight.defaultTooltip = self.warehouses[self.toWarehouseId].name
                                widget.setData("btn_right_warehouse", wdataRight)
                                self.warehouseNames[self.toWarehouseId] = nil
                                break
                            end
                        end
                    else
                        for i, v in pairs(self.warehouses) do -- добавим первый склад, отличный от выбранного
                            if not v.isPublic and tostring(id) ~= i then
                                self.toWarehouseId = tostring(i)
                                widget.setText("btn_right_warehouse", self.warehouses[self.toWarehouseId].name)
                                local wdataRight = widget.getData("btn_right_warehouse")
                                wdataRight.defaultTooltip = self.warehouses[self.toWarehouseId].name
                                widget.setData("btn_right_warehouse", wdataRight)
                                self.warehouseNames[self.toWarehouseId] = nil
                                break
                            end
                        end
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
    updateItemSelector()
end

-- Если выбран склад отправки и склад приёма, активируем кнопку переключения
function activateSwitchButton()
    widget.setButtonEnabled("btn_arrow", self.fromWarehouseId ~= nil and self.toWarehouseId ~= nil)
end

function updateItemSelector(items)
    self.itemSelectorItems = {}
    local widgetPath = itemSelectorWidgetPath
    widget.clearListItems(widgetPath)
    if not items then
        return
    end
    for i, item in ipairs(items) do
        addItemToItemSelector(item)
    end
end

function addItemToItemSelector(item)
    local widgetPath = itemSelectorWidgetPath
    local itemPath = widget.addListItem(widgetPath)
    local path = widgetPath .. "." .. itemPath
    widget.setText(path .. ".btn_select_item", item:getItemName())
    widget.setData(path .. ".btn_select_item", { defaultTooltip = item:getItemDescription(), itemId = item:getItemId() })
    table.insert(self.itemSelectorItems, item)
end



function addItemToRequestList(widgetName, data)
    if input.keyHeld("LShift") then
        local defeFunc = function()
            for _,item in ipairs(self.itemSelectorItems) do
                table.insert(self.requestedItems, item)
                addItemToRequestListWidget(item)
                widget.removeListItem(itemSelectorWidgetPath, 0)
            end
            self.itemSelectorItems = {}
            end
        table.insert(self.deferredCallbacks, defeFunc)
        return
    end

    local itemId = data.itemId
    local itemIndex = findItemIndexById(self.itemSelectorItems, itemId)

    if not itemIndex then return end

    local item = self.itemSelectorItems[itemIndex]

    widget.removeListItem(itemSelectorWidgetPath, itemIndex - 1)
    table.remove(self.itemSelectorItems, itemIndex)
    table.insert(self.requestedItems, item)

    addItemToRequestListWidget(item)
end

function addItemToRequestListWidget(item)
    local widgetPath = requestedItemsWidgetPath
    local itemPath = widget.addListItem(widgetPath)
    local basePath = widgetPath .. "." .. itemPath

    local itemNamePath = basePath .. ".strimg_item_background.lbl_item_name"
    local itemAmountPath = basePath .. ".strimg_background_item_amount.lbl_item_amount"
    local amountInputPath = basePath .. ".strimg_background_item_amount.tbx_item_amount"
    local deleteButtonPath = basePath .. ".btn_delete_item"

    widget.setText(itemNamePath, item:getItemName())
    widget.setData(itemNamePath, { defaultTooltip = item:getItemDescription() })
    widget.setText(itemAmountPath, "/ " .. tostring(item:getItemAmount()))
    widget.setData(amountInputPath, { maxAmount = item:getItemAmount(), itemId = item:getItemId() })
    widget.setData(deleteButtonPath, sb.jsonMerge(widget.getData(deleteButtonPath), { itemId = item:getItemId() }))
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
    if input.keyHeld("LShift") then -- Удаляем все элементы из списка запросов
        local deferFunc = function() -- Делаем это в отложенном вызове, так как если удалить кнопку во время работы её колбэка, то возникает ошибка доступа к памяти
            for i = #self.requestedItems, 1, -1 do
                local item = self.requestedItems[i]
                addItemToItemSelector(item)
                widget.removeListItem(requestedItemsWidgetPath, 0)
            end
            self.requestedItems = {}
            end
        table.insert(self.deferredCallbacks, deferFunc)
        return
    end

    local itemId = data.itemId
    local itemIndex = findItemIndexById(self.requestedItems, itemId)

    if not itemIndex then return end

    local item = self.requestedItems[itemIndex]
    addItemToItemSelector(item)
    widget.removeListItem(requestedItemsWidgetPath, itemIndex - 1)
    table.remove(self.requestedItems, itemIndex)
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