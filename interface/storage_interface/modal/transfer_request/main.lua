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
    self.socket:on("queryStatus", function(status) locker:lock(status[1])  end)
    self.socket:on("updateWarehouseItems", function(data)
        self.warehouses[data.id].items = WarehouseItem.deserializeArray(data.items)
    end)
end

function setupWarehouses(warehouses)

    self.warehouses = warehouses
    sb.logInfo(sb.print(self.warehouses))
    if not self.warehouses then
        pane.dismiss()
    end

    -- Десериализуем items обратно в объекты WarehouseItem
    for warehouseId, warehouse in pairs(self.warehouses) do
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
                initWarehouseRequestButton(data)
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
end


--function switchWarehouse() TODO: переделать
--    local leftWarehouse = widget.getText("btn_left_warehouse")
--    local rightWarehouse = widget.getText("btn_right_warehouse")
--    local wdataLeft = widget.getData("btn_left_warehouse")
--    local wdataRight = widget.getData("btn_right_warehouse")
--    wdataLeft.defaultTooltip = rightWarehouse
--    wdataRight.defaultTooltip = leftWarehouse
--    widget.setData("btn_left_warehouse", wdataLeft)
--    widget.setData("btn_right_warehouse", wdataRight)
--    widget.setText("btn_left_warehouse", rightWarehouse)
--    widget.setText("btn_right_warehouse", leftWarehouse)
--    self.warehouseLeftSelectCombobox:close()
--    self.warehouseRightSelectCombobox:close()
--    initWarehouseRequestButton(rightWarehouse)
--end

function initWarehouseRequestButton(warehouseId)
    local items = self.warehouses[warehouseId].items and self.warehouses[warehouseId].items or {}
    local listWidget = "sa_items_to_transfer.list_items"
    widget.clearListItems(listWidget)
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

function uninit()
    self.socket:emit("storageInterface","transferRequestModal:close")
    self.socket:close()
    pane.dismiss()
end