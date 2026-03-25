---@class WarehouseItem
WarehouseItem = {}
WarehouseItem.__index = WarehouseItem

-- example
--{"storage_name":"ЛС Ди","item_icon":"💞","item_amount":1,"item_description":"Лечебное зелье восстанавливающее 9 хп и дающее эффект [Регенерация]","category_name":"Зелья","item_cost":null,"item_id":92,"item_name":"Зелье H9+R"}

---@return WarehouseItem
function WarehouseItem.new(data)
    local instance = setmetatable({}, WarehouseItem)
    instance.storage_name = data.storage_name or "Мир"
    instance.item_icon = data.item_icon or "❓"
    instance.item_amount = data.item_amount or 0
    instance.item_description = data.item_description or ""
    instance.category_name = data.category_name or "Разное"
    instance.item_cost = data.item_cost or 0
    instance.item_id = data.item_id or 0
    instance.item_name = data.item_name or "Предмет"
    return instance
end

function WarehouseItem:merge(data)
    if data.storage_name ~= nil then self.storage_name = data.storage_name end
    if data.item_icon ~= nil then self.item_icon = data.item_icon end
    if data.item_amount ~= nil then self.item_amount = data.item_amount end
    if data.item_description ~= nil then self.item_description = data.item_description end
    if data.category_name ~= nil then self.category_name = data.category_name end
    if data.item_cost ~= nil then self.item_cost = data.item_cost end
    if data.item_id ~= nil then self.item_id = data.item_id end
    if data.item_name ~= nil then self.item_name = data.item_name end
end

function WarehouseItem.generateRandomItem()
    local randomId = math.random(1, 1000)
    return WarehouseItem.new({
        storage_name = "Склад " .. tostring(math.random(1, 10)),
        item_icon = "📦",
        item_amount = math.random(1, 50),
        item_description = "Описание предмета #" .. tostring(randomId),
        category_name = "Категория " .. tostring(math.random(1, 5)),
        item_cost = math.random(10, 1000),
        item_id = randomId,
        item_name = "Предмет #" .. tostring(randomId)
    })
end

function WarehouseItem:getStorageName()
    return self.storage_name
end
function WarehouseItem:getItemIcon()
    return self.item_icon
end
function WarehouseItem:getItemAmount()
    return self.item_amount
end
function WarehouseItem:getItemDescription()
    return self.item_description or ""
end
function WarehouseItem:getCategoryName()
    return self.category_name
end
function WarehouseItem:getItemCost()
    return self.item_cost
end
function WarehouseItem:getItemId()
    return self.item_id
end
function WarehouseItem:getItemName()
    return self.item_name
end

-- Сериализация объекта в обычную таблицу для передачи через сокет
function WarehouseItem:serialize()
    return {
        storage_name = self.storage_name,
        item_icon = self.item_icon,
        item_amount = self.item_amount,
        item_description = self.item_description,
        category_name = self.category_name,
        item_cost = self.item_cost,
        item_id = self.item_id,
        item_name = self.item_name
    }
end

-- Десериализация массива объектов WarehouseItem
function WarehouseItem.deserializeArray(dataArray)
    local items = {}
    if dataArray and type(dataArray) == "table" then
        for _, itemData in ipairs(dataArray) do
            table.insert(items, WarehouseItem.new(itemData))
        end
    end
    return items
end

