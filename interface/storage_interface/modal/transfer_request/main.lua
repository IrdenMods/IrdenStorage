require("/interface/storage_interface/struct/warehouse_struct.lua")
require("/scripts/messageutil.lua")
require("/scripts/polling/messageSocket.lua")

function init()
    self.warehouseLeftSelectCombobox = Combobox:bind("btn_left_warehouse", { ["meme"] = "mimi", ["bebe"] = "bibi", ["1"] = "2", ["3"] = "4", ["5"] = "6", ["7"] = "8" }, function(data)
        widget.setText("lbl_left_warehouse",  tostring(data))
        self.warehouseLeftSelectCombobox:close()
    end,{offset = {0, -79}, filter = true})
    self.warehouseRightSelectCombobox = Combobox:bind("btn_right_warehouse", { ["meme"] = "mimi", ["bebe"] = "bibi", ["1"] = "2", ["3"] = "4", ["5"] = "6", ["7"] = "8" }, function(data)
        widget.setText("lbl_right_warehouse",  tostring(data))
        self.warehouseRightSelectCombobox:close()
    end,{offset = {0, -79}, filter = true})
    self.socket = MessageSocket.new("653c8c33457af75b3875d581c2adb0be")
    self.socket:on("test", function(data)
        chat.addMessage("Received test message: " .. sb.print(data))
    end)
    self.socket:emit("653c8c33457af75b3875d581c2adb0be", "test", { hello = "world" }, function()
        chat.addMessage("Test message sent successfully")
    end, function(err)
        chat.addMessage("Failed to send test message: " .. tostring(err))
    end)
end

function update(dt)
    self.socket:update()
    promises:update()
end

function uninit()
    self.socket:close()
end