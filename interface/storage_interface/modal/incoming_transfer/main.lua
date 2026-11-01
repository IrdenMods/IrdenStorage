require("/interface/storage_interface/struct/transfer_request_struct.lua")
require("/scripts/messageutil.lua")

local WIDGETS = {
    ITEMS_LIST = "sa_items.list_items",
    TARGET_STORAGE = "btn_target_storage",
    SEND = "btn_send"
}

function init()
    local scriptConfig = config.getParameter("scriptConfig") or {}
    self.request = scriptConfig.request
    if type(self.request) ~= "table" or type(self.request.transferRequest) ~= "table" then
        chat.addMessage("^red;Получен некорректный запрос на передачу.^reset;")
        pane.dismiss()
        return
    end

    populateIncomingItems(self.request.items or {})
    widget.setText("lbl_sender", "От игрока: " .. tostring(self.request.senderName or "неизвестно"))
    widget.setText("lbl_comment", tostring(self.request.transferRequest.comment or ""))
    self.targetStorageId = nil

    self.targetStorageCombobox = Combobox:bind(
        WIDGETS.TARGET_STORAGE,
        {},
        function(id, name)
            self.targetStorageId = tostring(id)
            widget.setText(WIDGETS.TARGET_STORAGE, tostring(name))
            local data = widget.getData(WIDGETS.TARGET_STORAGE) or {}
            data.storageId = self.targetStorageId
            widget.setData(WIDGETS.TARGET_STORAGE, data)
        end,
        {
            offset = {0, -79},
            filter = true,
            closeOnSelect = true
        }
    )

    promises:add(
        world.sendEntityMessage("server", "warehouses:request", false),
        function(warehouses)
            local availableStorages = {}
            for _, warehouse in pairs(warehouses or {}) do
                if warehouse.warehouse_id ~= nil and warehouse.name then
                    availableStorages[tostring(warehouse.warehouse_id)] = warehouse.name
                end
            end

            self.targetStorageCombobox:updateValues(availableStorages)
            if not next(availableStorages) then
                chat.addMessage("^red;Нет доступных складов для этого запроса.^reset;")
                widget.setButtonEnabled(WIDGETS.SEND, false)
            end
        end,
        function(error)
            chat.addMessage("^red;Не удалось загрузить доступные склады:^reset; " .. tostring(error))
            widget.setButtonEnabled(WIDGETS.SEND, false)
        end
    )
end

function populateIncomingItems(items)
    widget.clearListItems(WIDGETS.ITEMS_LIST)
    for _, item in ipairs(items) do
        local listItem = widget.addListItem(WIDGETS.ITEMS_LIST)
        local basePath = WIDGETS.ITEMS_LIST .. "." .. listItem
        widget.setText(basePath .. ".lbl_item_name", tostring(item.item_name or ("Предмет #" .. tostring(item.item_id))))
        widget.setText(basePath .. ".lbl_item_amount", "x" .. tostring(item.amount or 0))
    end
end

function submitIncomingRequest()
    if not self.targetStorageId then
        chat.addMessage("^red;Выберите склад-получатель.^reset;")
        return
    end

    local transferRequest = TransferRequest.new(self.request.transferRequest)
    transferRequest:setRequestStorageId(tonumber(self.targetStorageId))
    widget.setButtonEnabled(WIDGETS.SEND, false)

    promises:add(
        world.sendEntityMessage("server", "warehouse:transfer_request", transferRequest:serialize()),
        function()
            chat.addMessage("Запрос на передачу успешно отправлен.")
            pane.dismiss()
        end,
        function(error)
            chat.addMessage("^red;Ошибка при отправке запроса на передачу:^reset; " .. tostring(error))
            widget.setButtonEnabled(WIDGETS.SEND, true)
        end
    )
end

function update(_)
    promises:update()
end
