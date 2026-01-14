require("/interface/storage_interface/struct/warehouse_struct.lua")
require("/scripts/messageutil.lua")
require("/scripts/polling/messageSocket.lua")

function init()
    self.warehouses = { "Main Warehouse", "Secondary Warehouse", "Overflow Warehouse", "Remote Storage" }
    self.warehouseItems = {}
    for i = 1, 100 do
        self.warehouseItems["Main Warehouse"] = WarehouseItem.generateRandomItem()
    end

    local function onWarehouseSelect(widgetName)
        return function(data)
            local oldSelect = widget.getText(widgetName)
            if oldSelect and oldSelect ~= "" then
                self.warehouses[oldSelect] = oldSelect
            end
            widget.setText(widgetName, tostring(data))
            local wdata = widget.getData(widgetName)
            wdata.defaultTooltip = tostring(data)
            widget.setData(widgetName, wdata)
            self.warehouses[data] = nil
            self.warehouseLeftSelectCombobox:updateValues(self.warehouses)
            self.warehouseRightSelectCombobox:updateValues(self.warehouses)
        end
    end

    ---@type ComboboxOptions
    local comboboxConfig = {
        offset = { 0, -79 },
        filter = true,
        closeOnSelect = true
    }

    self.warehouseLeftSelectCombobox = Combobox:bind("btn_left_warehouse", self.warehouses, onWarehouseSelect("btn_left_warehouse"), comboboxConfig)
    self.warehouseLeftSelectCombobox.onOpen = function()
        self.warehouseRightSelectCombobox:close()
    end

    self.warehouseRightSelectCombobox = Combobox:bind("btn_right_warehouse", self.warehouses, onWarehouseSelect("btn_right_warehouse"), comboboxConfig)
    self.warehouseRightSelectCombobox.onOpen = function()
        self.warehouseLeftSelectCombobox:close()
    end
end

function switchWarehouse()
    local leftWarehouse = widget.getText("btn_left_warehouse")
    local rightWarehouse = widget.getText("btn_right_warehouse")
    local wdataLeft = widget.getData("btn_left_warehouse")
    local wdataRight = widget.getData("btn_right_warehouse")
    wdataLeft.defaultTooltip = rightWarehouse
    wdataRight.defaultTooltip = leftWarehouse
    widget.setData("btn_left_warehouse", wdataLeft)
    widget.setData("btn_right_warehouse", wdataRight)
    widget.setText("btn_left_warehouse", rightWarehouse)
    widget.setText("btn_right_warehouse", leftWarehouse)
end

function update(dt)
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
end