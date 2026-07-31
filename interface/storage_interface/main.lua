require("/scripts/util.lua")
require("/scripts/vec2.lua")
require("/scripts/messageutil.lua")
require("/interface/storage_interface/struct/warehouse_item_struct.lua")
require("/scripts/polling/messageSocket.lua")

local CONSTANTS = {
    BUTTON_START_POSITION = { 0, 190 },
    BUTTON_OFFSET = { 0, 18 },
}

-- Пути к виджетам
local WIDGETS = {
    WAREHOUSES_LIST = "sa_warehouses",
    CATEGORIES_LIST = "sa_warehouse_categories",
    ITEMS_LIST = "sa_warehouse_items",
    ITEMS_LIST_ITEMS = "sa_warehouse_items.list_items",
    CREATE_TRANSFER_BTN = "btn_create_transfer_request",
}

local HIDEN_WAREHOUSE_NAMES = {
    "Мир", "Повозка", "Обмен"
}

-- Пути к изображениям кнопок
local BUTTON_IMAGES = {
    base = "/interface/storage_interface/buttons/simple_button/button.png:base",
    hover = "/interface/storage_interface/buttons/simple_button/button.png:hover",
    baseChecked = "/interface/storage_interface/buttons/simple_button/button.png:selected",
    hoverChecked = "/interface/storage_interface/buttons/simple_button/button.png:selectedhover",
}

local ButtonFactory = {}

---@param callback string
---@return table
function ButtonFactory.createBase(callback)
    return {
        type = "button",
        caption = "",
        position = { CONSTANTS.BUTTON_START_POSITION[1], CONSTANTS.BUTTON_START_POSITION[2] },
        textAlign = "left",
        textOffset = { 4, 0 },
        callback = callback,
        base = BUTTON_IMAGES.base,
        hover = BUTTON_IMAGES.hover,
        baseImageChecked = BUTTON_IMAGES.baseChecked,
        hoverImageChecked = BUTTON_IMAGES.hoverChecked,
        pressedOfsset = { 0, 0 },
        checked = false,
        checkable = true,
        data = {}
    }
end

---@param warehouseIds table
---@return table
function ButtonFactory.createWarehouseButton(warehouseIds)
    local template = ButtonFactory.createBase("getWarehouse")
    template.data = {
        warehouseId = nil,
        warehouseIds = warehouseIds or jarray(),
        defaultTooltip = "Click to select this warehouse.",
    }
    return template
end

---@param categories table
---@return table
function ButtonFactory.createCategoryButton(categories)
    local template = ButtonFactory.createBase("selectCategory")
    template.data = {
        category = nil,
        categories = categories or jarray(),
        warehouseId = nil,
        defaultTooltip = "Click to select this category.",
    }
    return template
end

---@param template table
function ButtonFactory.decrementPosition(template)
    template.position = vec2.sub(template.position, CONSTANTS.BUTTON_OFFSET)
end

local WarehouseManager = {}

---@param warehouseId number
---@return boolean
function WarehouseManager.isLoaded(warehouseId)
    return self.warehouses[warehouseId] ~= nil
end

function WarehouseManager.isHidenWarehouse(warehouseName)
    for _, name in ipairs(HIDEN_WAREHOUSE_NAMES) do
        if warehouseName == name then
            return true
        end
    end
    return false
end

---@param warehouseId number
---@param warehouseItems table
---@param forceUpdate boolean|nil
---@return boolean
function WarehouseManager.putIfAbsent(warehouseId, warehouseItems, forceUpdate)
    if self.warehouses[warehouseId] ~= nil and not forceUpdate then
        return false
    end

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

    self.socket:emit("transferRequestModal", "updateWarehouseItems", false, {
        id = warehouseId,
        items = warehouseItems
    })

    return true
end

---@param warehouseId number
---@param updateOnly boolean|nil
---@param forceUpdate boolean|nil
function WarehouseManager.requestItems(warehouseId, updateOnly, forceUpdate)
    locker:lock(true)
    warehouseId = tonumber(warehouseId)

    promises:add(
        world.sendEntityMessage("server", "warehouse:request", warehouseId),
        function(warehouse)
            WarehouseManager.putIfAbsent(warehouseId, warehouse, forceUpdate)

            if not updateOnly then
                populateWarehouseCategoryButtons(warehouseId)
            end

            locker:lock(false)
            self.socket:emit("transferRequestModal", "queryStatus", false, { false })
        end,
        handleError
    )
end

---@return table
function WarehouseManager.collectForTransferModal()
    local loadedWarehouses = {}

    for warehouseId, warehouseInfo in pairs(self.warehouseNames) do
        loadedWarehouses[warehouseId] = {
            name = warehouseInfo.name,
            items = jarray(),
            isPublic = warehouseInfo.isPublic
        }

        local categories = self.warehouses[warehouseId]
        if categories then
            for _, category in pairs(categories) do
                if category.items then
                    for _, item in ipairs(category.items) do
                        table.insert(loadedWarehouses[warehouseId].items, item:serialize())
                    end
                end
            end
        end
    end

    return loadedWarehouses
end


local function setupSocketHandlers()
    self.socket:on("transferRequestModal:close", function()
        widget.setButtonEnabled(WIDGETS.CREATE_TRANSFER_BTN, true)
    end)

    self.socket:on("transferRequestModal:requestWarehouseItems", function(data)
        WarehouseManager.requestItems(data.id, true)
    end)

    self.socket:on("transferRequestModal:lockInterface", function(data)
        locker:lock(data.locked)
    end)

    self.socket:on("transferRequestModal:successTransfer", function(data)
        locker:lock(true)
        local warehouseId = tonumber(data.id)
        local forceUpdate = data.force

        promises:add(
            world.sendEntityMessage("server", "warehouse:request", warehouseId),
            function(warehouse)
                WarehouseManager.putIfAbsent(warehouseId, warehouse, forceUpdate)

                if self.selectedWarehouseId == warehouseId then
                    if self.selectedCategory ~= nil then
                        populateItemsInCategory(warehouseId, self.selectedCategory)
                    else
                        populateWarehouseCategoryButtons(warehouseId)
                    end
                end

                locker:lock(false)
            end,
            handleError
        )
    end)
end

---@param error string
function handleError(error)
    chat.addMessage("Failed: " .. tostring(error))
end

---@param cost number|nil
---@return string
local function formatItemCost(cost)
    return cost and tostring(cost) or "N/A"
end

---@param configPath string
---@return table
local function createModalConfig(configPath)
    local scriptPane = root.assetJson(configPath)
    local paneSize = pane.getSize()
    local panePos = pane.getPosition()
    scriptPane.gui.panefeature.offset = { panePos[1] + paneSize[1], panePos[2] }
    return scriptPane
end

function init()
    interface.bindCanvas("storageCanvas", true)

    self.warehouses = {}
    self.warehouseNames = {}
    self.selectedWarehouseId = nil
    self.selectedCategory = nil

    self.socket = createSocket("storageInterface")
    setupSocketHandlers()

    initWarehouses()
end

function refreshWarehouses()
    initWarehouses(true)
end

function initWarehouses(refresh)
    locker:lock(true)

    promises:add(
        world.sendEntityMessage("server", "warehouses:request", refresh),
        function(warehouses)
            populateWarehousesButtons(warehouses)
            locker:lock(false)
        end,
        handleError
    )
end

function selectCategory(_widgetName, widgetData)
    local categories = widgetData.categories

    -- Снемаем выделение со всех категорий
    for _, categoryName in pairs(categories) do
        widget.setChecked(WIDGETS.CATEGORIES_LIST .. "." .. categoryName, false)
    end

    widget.setChecked(WIDGETS.CATEGORIES_LIST .. "." .. _widgetName, true)
    self.selectedCategory = widgetData.category

    populateItemsInCategory(widgetData.warehouseId, widgetData.category)
end

function populateItemsInCategory(warehouseId, categoryName)
    widget.setVisible(WIDGETS.ITEMS_LIST, true)
    widget.clearListItems(WIDGETS.ITEMS_LIST_ITEMS)
    widget.registerMemberCallback(WIDGETS.ITEMS_LIST_ITEMS, "showItemDescription", showItemDescription)

    ---@type WarehouseItem[]
    local categoryItems = self.warehouses[warehouseId][categoryName].items

    for _, item in pairs(categoryItems) do
        local listItem = widget.addListItem(WIDGETS.ITEMS_LIST_ITEMS)
        local basePath = WIDGETS.ITEMS_LIST_ITEMS .. "." .. listItem

        -- Количество
        local amount = item:getItemAmount()
        widget.setText(basePath .. ".lbl_item_amount", amount)
        widget.setData(basePath .. ".lbl_item_amount", { defaultTooltip = tostring(amount) })

        -- Название
        widget.setText(basePath .. ".lbl_item_name", item:getItemName())
        widget.setData(basePath .. ".lbl_item_name", { defaultTooltip = string.sub(item:getItemDescription(), 1, 100) .. "..." })

        -- Описание
        widget.setData(basePath .. ".btn_item_description", {
            description = item:getItemDescription(),
            name = item:getItemName(),
            defaultTooltip = "^gray; Описание предмета^reset;"
        })

        -- Стоимость
        local cost = formatItemCost(item:getItemCost())
        widget.setText(basePath .. ".lbl_item_value", cost)
        widget.setData(basePath .. ".lbl_item_value", { defaultTooltip = cost })
    end
end

function showItemDescription(_, widgetData)
    local scriptPane = createModalConfig("/interface/storage_interface/modal/description/config.json")
    scriptPane.gui.lbl_name.value = widgetData.name
    scriptPane.gui.sa_description.children.lbl_description.value = widgetData.description
    player.interact("ScriptPane", scriptPane)
end

function createTransferRequest()
    local scriptPane = createModalConfig("/interface/storage_interface/modal/transfer_request/config.json")
    local loadedWarehouses = WarehouseManager.collectForTransferModal()

    widget.setButtonEnabled(WIDGETS.CREATE_TRANSFER_BTN, false)

    self.socket:emit("transferRequestModal", "onOpen", true, loadedWarehouses, function()
        player.interact("ScriptPane", scriptPane)
    end)
end

function getWarehouse(_widgetName, widgetData)
    locker:lock(true)

    widget.setVisible(WIDGETS.CATEGORIES_LIST, false)
    widget.setVisible(WIDGETS.ITEMS_LIST, false)

    local warehouseId = widgetData.warehouseId
    local warehouseIds = widgetData.warehouseIds

    -- Снимаме выделение со всех складов
    for _, id in pairs(warehouseIds) do
        widget.setChecked(WIDGETS.WAREHOUSES_LIST .. "." .. id, false)
    end

    widget.setChecked(WIDGETS.WAREHOUSES_LIST .. "." .. _widgetName, true)
    self.selectedWarehouseId = warehouseId

    if WarehouseManager.isLoaded(warehouseId) then
        locker:lock(false)
        return populateWarehouseCategoryButtons(warehouseId)
    else
        self.socket:emit("transferRequestModal", "queryStatus", false, { true })
        WarehouseManager.requestItems(warehouseId)
    end
end

function populateWarehouseCategoryButtons(warehouseId)
    widget.removeAllChildren(WIDGETS.CATEGORIES_LIST)
    widget.setVisible(WIDGETS.CATEGORIES_LIST, true)

    local warehouse = self.warehouses[warehouseId]

    local categoryNames = {}
    for categoryName, _ in pairs(warehouse) do
        table.insert(categoryNames, categoryName)
    end

    local buttonTemplate = ButtonFactory.createCategoryButton(categoryNames)

    for _, categoryName in ipairs(categoryNames) do
        buttonTemplate.caption = categoryName
        buttonTemplate.data.category = categoryName
        buttonTemplate.data.warehouseId = warehouseId
        buttonTemplate.data.defaultTooltip = categoryName

        ButtonFactory.decrementPosition(buttonTemplate)
        widget.addChild(WIDGETS.CATEGORIES_LIST, buttonTemplate, categoryName)
    end
end

function populateWarehousesButtons(warehouses)
    widget.removeAllChildren(WIDGETS.WAREHOUSES_LIST)
    widget.setVisible(WIDGETS.WAREHOUSES_LIST, true)

    -- Собираем ид всех складов
    local warehouseIds = jarray()
    for _, warehouse in pairs(warehouses) do
        table.insert(warehouseIds, tostring(warehouse.warehouse_id))
    end

    local buttonTemplate = ButtonFactory.createWarehouseButton(warehouseIds)
    self.warehouseNames = {}

    for _, warehouse in pairs(warehouses) do

        local warehouseIdStr = tostring(warehouse.warehouse_id)
        buttonTemplate.caption = warehouse.name
        buttonTemplate.data.warehouseId = warehouse.warehouse_id
        buttonTemplate.data.defaultTooltip = warehouse.name
        self.warehouseNames[warehouse.warehouse_id] = {
            name = warehouse.name,
            isPublic = warehouse.is_public
        }
        if WarehouseManager.isHidenWarehouse(warehouse.name) then -- Ща попробуем так
            goto continue
        end
        ButtonFactory.decrementPosition(buttonTemplate)
        widget.addChild(WIDGETS.WAREHOUSES_LIST, buttonTemplate, warehouseIdStr)
        ::continue:: -- в ахуе работает же
    end

end

function update(_dt)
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
    self.socket:emit("transferRequestModal", "close")
    self.socket:close()
    pane.dismiss()
end