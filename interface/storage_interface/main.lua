require("/scripts/util.lua")
require("/scripts/vec2.lua")
require("/scripts/messageutil.lua")
require("/interface/storage_interface/struct/warehouse_item_struct.lua")
require("/scripts/polling/messageSocket.lua")

function init()
    interface.bindCanvas("storageCanvas", true)
    initWarehouses()
    self.warehouses = {}
    self.selectedWarehouseId = nil
    self.selectedCategory = nil
    self.socket = createSocket("storageInterface")
    self.socket:on("transferRequestModal:close", function()
        widget.setButtonEnabled("btn_create_transfer_request", true)
    end)
    self.socket:on("transferRequestModal:requestWarehouseItems", function(data)
        reqeustWarehouseItems(data.id, true)
    end)
    self.socket:on("transferRequestModal:lockInterface", function(data)
        locker:lock(data.locked)
    end)
    self.socket:on("transferRequestModal:successTransfer", function(data)
        locker:lock(true)
        local warehouseId = tonumber(data.id)
        local forceUpdate = data.force
        --reqeustWarehouseItems(warehouseId, false, forceUpdate)
        promises:add(world.sendEntityMessage(0, "warehouse:request", warehouseId), function(warehouse)
            putWarehouseIfAbsent(warehouseId, warehouse, forceUpdate)
            if self.selectedWarehouseId == warehouseId then
                if self.selectedCategory ~= nil then
                    populateItemsInCategory(warehouseId, self.selectedCategory)
                else
                    populateWarehouseCategoryButtons(warehouseId)
                end
            end
            locker:lock(false)
        end, fail)
    end)
end

function initWarehouses()
    locker:lock(true)
    promises:add(world.sendEntityMessage(0, "warehouses:request", nil), function(warehouses)
        populateWarehousesButtons(warehouses)
        locker:lock(false)
    end, fail)
end

function fail(error)
    chat.addMessage("Failed: " .. error)
end

function selectCategory(widgetName, widgetData)
    local categories = widgetData.categories
    for _, c in pairs(categories) do
        widget.setChecked("sa_warehouse_categories." .. c, false)
    end
    widget.setChecked("sa_warehouse_categories." .. widgetName, true)
    self.selectedCategory = widgetData.category
    populateItemsInCategory(widgetData.warehouseId, widgetData.category)
end

function populateItemsInCategory(warehouseId, categoryName)
    widget.setVisible("sa_warehouse_items", true)
    widget.clearListItems("sa_warehouse_items.list_items")
    widget.registerMemberCallback("sa_warehouse_items.list_items", "showItemDescription", showItemDescription)

    for _, item in pairs(self.warehouses[warehouseId][categoryName].items) do
        local listItem = widget.addListItem("sa_warehouse_items.list_items")
        widget.setText("sa_warehouse_items.list_items." .. listItem .. ".lbl_item_amount", item:getItemAmount())
        widget.setData("sa_warehouse_items.list_items." .. listItem .. ".lbl_item_amount", { defaultTooltip = tostring(item:getItemAmount()) })
        widget.setText("sa_warehouse_items.list_items." .. listItem .. ".lbl_item_name", item:getItemName())
        widget.setData("sa_warehouse_items.list_items." .. listItem .. ".btn_item_description", { description = item:getItemDescription(), name = item:getItemName() })
        local cost = item:getItemCost()
        if cost == nil then
            cost = "N/A"
        else
            cost = tostring(cost)
        end
        widget.setText("sa_warehouse_items.list_items." .. listItem .. ".lbl_item_value", cost)
        widget.setData("sa_warehouse_items.list_items." .. listItem .. ".lbl_item_value", { defaultTooltip = cost })
    end
end

function showItemDescription(_, widgetData)
    local description = widgetData.description
    local name = widgetData.name
    local scriptPane = root.assetJson("/interface/storage_interface/modal/description/config.json")
    scriptPane.gui.lbl_name.value = name
    scriptPane.gui.sa_description.children.lbl_description.value = description
    local paneSize = pane.getSize()
    local panePos = pane.getPosition()
    scriptPane.gui.panefeature.offset = { panePos[1] + paneSize[1], panePos[2] }
    player.interact("ScriptPane", scriptPane)
end

function createTransferRequest()
    local scriptPane = root.assetJson("/interface/storage_interface/modal/transfer_request/config.json")
    local paneSize = pane.getSize()
    local panePos = pane.getPosition()
    scriptPane.gui.panefeature.offset = { panePos[1] + paneSize[1], panePos[2] }
    local loadedWarehouses = {}
    for k, v in pairs(self.warehouseNames) do
        loadedWarehouses[k] = {
            name = v.name,
            items = jarray(),
            isPublic = v.isPublic
        }
        local categories = self.warehouses[k]
        if categories then
            for _, category in pairs(categories) do
                if category.items then
                    for _, item in ipairs(category.items) do
                        table.insert(loadedWarehouses[k].items, item:serialize())
                    end
                end
            end
        end
    end

    widget.setButtonEnabled("btn_create_transfer_request", false)
    self.socket:emit("transferRequestModal", "onOpen", true, loadedWarehouses, function()
        player.interact("ScriptPane", scriptPane)
    end)
end

function getWarehouse(widgetName, widgetData)

    locker:lock(true)
    widget.setVisible("sa_warehouse_categories", false)
    widget.setVisible("sa_warehouse_items", false)
    local warehouseId = widgetData.warehouseId
    local warehouseIds = widgetData.warehouseIds
    for _, id in pairs(warehouseIds) do
        widget.setChecked("sa_warehouses." .. id, false)
    end
    widget.setChecked("sa_warehouses." .. widgetName, true)
    self.selectedWarehouseId = warehouseId
    if ifWarehouseLoaded(warehouseId) then
        locker:lock(false)
        return populateWarehouseCategoryButtons(warehouseId)
    else
        self.socket:emit("transferRequestModal", "queryStatus", false, { true })
        reqeustWarehouseItems(warehouseId)
    end
end

function reqeustWarehouseItems(warehouseId, updateOnly, forceUpdate)
    locker:lock(true)
    warehouseId = tonumber(warehouseId)
    promises:add(world.sendEntityMessage(0, "warehouse:request", warehouseId), function(warehouse)
        putWarehouseIfAbsent(warehouseId, warehouse, forceUpdate)
        if not updateOnly then
            populateWarehouseCategoryButtons(warehouseId)
        end
        locker:lock(false)
        self.socket:emit("transferRequestModal", "queryStatus", false, { false })
    end, fail)
end

function putWarehouseIfAbsent(warehouseId, warehouseItems, forceUpdate)
    if self.warehouses[warehouseId] == nil or forceUpdate then
        self.warehouses[warehouseId] = {}
        for _, item in pairs(warehouseItems) do
            local wi = WarehouseItem.new(item)
            local category = wi:getCategoryName()
            if self.warehouses[warehouseId][category] == nil then
                self.warehouses[warehouseId][category] = {
                    name = category,
                    warehouseId = warehouseId,
                    items = { wi }
                }
            else
                table.insert(self.warehouses[warehouseId][category].items, wi)
            end
        end
        self.socket:emit("transferRequestModal", "updateWarehouseItems", false, { id = warehouseId, items = warehouseItems })
        return true
    else
        return false
    end
end

function ifWarehouseLoaded(warehouseId)
    return self.warehouses[warehouseId] ~= nil
end

function populateWarehouseCategoryButtons(warehouseId)
    widget.removeAllChildren("sa_warehouse_categories")
    widget.setVisible("sa_warehouse_categories", true)
    local buttonTemplate = {
        type = "button",
        caption = "template",
        position = { 0, 190 },
        textAlign = "left",
        textOffset = { 4, 0 },
        callback = "selectCategory",
        base = "/interface/storage_interface/buttons/simple_button/button.png:base",
        hover = "/interface/storage_interface/buttons/simple_button/button.png:hover",
        baseImageChecked = "/interface/storage_interface/buttons/simple_button/button.png:selected",
        hoverImageChecked = "/interface/storage_interface/buttons/simple_button/button.png:selectedhover",
        pressedOfsset = { 0, 0 },
        checked = false,
        checkable = true,
        data = {
            category = nil,
            categories = jarray(),
            warehouseId = nil,
            defaultTooltip = "Click to select this warehouse.",
        }
    }
    local warehouse = self.warehouses[warehouseId]
    for c, _ in pairs(warehouse) do
        table.insert(buttonTemplate.data.categories, c)
    end
    for c, _ in pairs(warehouse) do
        buttonTemplate.caption = c
        buttonTemplate.data.category = c
        buttonTemplate.data.warehouseId = warehouseId
        buttonTemplate.position = vec2.sub(buttonTemplate.position, { 0, 18 })
        buttonTemplate.data.defaultTooltip = c
        widget.addChild("sa_warehouse_categories", buttonTemplate, c)
    end
end

function populateWarehousesButtons(warehouses)
    widget.removeAllChildren("sa_warehouses")
    widget.setVisible("sa_warehouses", true)
    local buttonTemplate = {
        type = "button",
        caption = "template",
        position = { 0, 190 },
        textAlign = "left",
        textOffset = { 4, 0 },
        callback = "getWarehouse",
        base = "/interface/storage_interface/buttons/simple_button/button.png:base",
        hover = "/interface/storage_interface/buttons/simple_button/button.png:hover",
        baseImageChecked = "/interface/storage_interface/buttons/simple_button/button.png:selected",
        hoverImageChecked = "/interface/storage_interface/buttons/simple_button/button.png:selectedhover",
        pressedOfsset = { 0, 0 },
        checked = false,
        checkable = true,
        data = {
            warehouseId = nil,
            warehouseIds = jarray(),
            defaultTooltip = "Click to select this warehouse.",
        }
    }
    for _, warehouse in pairs(warehouses) do
        table.insert(buttonTemplate.data.warehouseIds, tostring(warehouse.warehouse_id))
    end
    self.warehouseNames = {}
    for _, warehouse in pairs(warehouses) do
        buttonTemplate.caption = warehouse.name
        buttonTemplate.data.warehouseId = warehouse.warehouse_id
        buttonTemplate.position = vec2.sub(buttonTemplate.position, { 0, 18 })
        buttonTemplate.data.defaultTooltip = warehouse.name
        widget.addChild("sa_warehouses", buttonTemplate, tostring(warehouse.warehouse_id))
        self.warehouseNames[warehouse.warehouse_id] = { name = warehouse.name, isPublic = warehouse.is_public }
    end
end

function update(dt)
    self.socket:update()
    promises:update()
end

function createTooltip(screenPosition)
    local mousePos = vec2.sub(pane.getPosition(), screenPosition)
    sb.setLogMap("screenPosition", sb.print(mousePos))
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
    self.socket:emit("transferRequestModal", "close")
    self.socket:close()
    pane.dismiss()
end