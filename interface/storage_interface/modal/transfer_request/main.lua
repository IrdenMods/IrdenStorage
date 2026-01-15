require("/interface/storage_interface/struct/warehouse_struct.lua")
require("/scripts/messageutil.lua")
require("/scripts/polling/messageSocket.lua")

---@class Warehouse
---@field name string
---@field items WarehouseItem[]

function init()
    locker:lock(true)
    self.socket = createSocket("transferRequestModal")
    self.socket:on("onOpen", setupWarehouses)
    self.socket:on("close", uninit)
    stretchTest()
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
        return function(data, name)
            local oldSelect = widget.getText(widgetName)
            if oldSelect and oldSelect ~= "" then
                self.warehouseNames[oldSelect] = oldSelect
            end
            widget.setText(widgetName, tostring(name))
            local wdata = widget.getData(widgetName)
            wdata.defaultTooltip = tostring(name)
            widget.setData(widgetName, wdata)
            self.warehouseNames[name] = nil
            self.warehouseLeftSelectCombobox:updateValues(self.warehouseNames)
            self.warehouseRightSelectCombobox:updateValues(self.warehouseNames)
            if widgetName == "btn_left_warehouse" then
                self.fromWarehouseId = data
                fillWarehouseItemsIfEmpty(data, function()
                    initWarehouseRequestButton(data)
                end)
            else
                self.toWarehouseId = data
            end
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
            if self.fromWarehouseId == tostring(data.id) then
                initWarehouseRequestButton(self.fromWarehouseId)
            end
        end
    end)
end

function fillWarehouseItemsIfEmpty(warehouseId, callback)
    local warehouse = self.warehouses[warehouseId]
    if not warehouse then
        return false
    end
    local items = warehouse.items
    if not items or #items == 0 then
        locker:lock(true)
        self.socket:emit("storageInterface", "transferRequestModal:requestWarehouseItems", false, { id = warehouseId }, nil, function()
            uninit()
        end)
    else
        if callback then
            callback()
        end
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
    initWarehouseRequestButton(self.fromWarehouseId)
    fillWarehouseItemsIfEmpty(self.fromWarehouseId, function()
        initWarehouseRequestButton(self.fromWarehouseId)
    end)
end

function initWarehouseRequestButton(warehouseId)
    local warehouse = self.warehouses[warehouseId]
    local listWidget = "sa_items_to_transfer.list_items"
    widget.clearListItems(listWidget)
    if not warehouse then
        return
    end
    local items = warehouse.items or {}

    if items and #items > 0 then
        local itemPath = widget.addListItem(listWidget)
        ---@type WarehouseItem
        local item = items[1]
        local path = listWidget .. "." .. itemPath
        widget.setText(path .. ".btn_select_item", item:getItemName())
        widget.setData(path .. ".btn_select_item", { defaultTooltip = item:getItemDescription() })

        if #items == 1 then
            widget.setButtonEnabled(path .. ".btn_select_item", false)
        else
            widget.setVisible(path .. ".btn_add_item", true)
        end

    end
end

function update(dt)
    self.socket:update()
    promises:update()
    if self.updateAnimation then
        local size = widget.getSize("strimg_background_right")
        sb.logInfo(sb.printJson(widget.getSize("strimg_background_right")))
        local paneSize = pane.getSize()
        if size[1] < 100 then
            size[1] = size[1] + 2
            widget.setSize("strimg_background_right", { size[1], paneSize[2] })
        else
            self.updateAnimation = false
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

function stretchTest()
    local paneSize = pane.getSize()
    pane.setSize({ paneSize[1] + 100, paneSize[2] })
    widget.setVisible("strimg_background_right", true)
    widget.setPosition("strimg_background_right", { paneSize[1], 0 })
    self.updateAnimation = true

end

function uninit()
    self.socket:emit("storageInterface", "transferRequestModal:close")
    self.socket:close()
    pane.dismiss()
end