require("/interface/storage_interface/struct/warehouse_struct.lua")
require("/scripts/messageutil.lua")

function init()
    self.warehouseSelectCombobox = Combobox:bind("btn_left_warehouse", function(data)
        chat.addMessage("Selected warehouse: " .. tostring(data))
    end, { "123", "456", "789", "1", "1", "1", "1", "1", "1", "1", "1", "1" }, nil, true, nil, { 0, -79 })
end

function update(dt)

end

function uninit()

end