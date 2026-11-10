---@class TransferRequest
---@field source_storage_id number
---@field target_storage_id number
---@field request_item_list TransferRequestItem[]
---@field request_character number -- Просто ставим 0, сервер сам подставит ID текущего персонажа
---@field request_author_uuid string
---@field comment string
---@field autoAccept boolean
TransferRequest = {}
TransferRequest.__index = TransferRequest

---@return TransferRequest
function TransferRequest.new(data)
    local instance = setmetatable({}, TransferRequest)
    if data == nil then
        data = {}
    end
    instance.source_storage_id = data.source_storage_id or 0
    instance.target_storage_id = data.target_storage_id or 0
    instance.request_item_list = data.request_item_list or {}
    instance.request_character = data.request_character or 0
    instance.request_author_uuid = data.request_author_uuid or nil
    instance.comment = data.comment or ""
    instance.autoAccept = data.autoAccept or false
    return instance
end

--- Adds an item to the transfer request
---@param item TransferRequestItem
---@return void
function TransferRequest:addItem(item)
    table.insert(self.request_item_list, item:serialize())
end

--- Clears all items from the transfer request
---@return void
function TransferRequest:clearItems()
    self.request_item_list = {}
end

--- Sets the comment for the transfer request
---@param comment string
---@return void
function TransferRequest:setComment(comment)
    self.comment = comment
end

--- Sets whether the transfer request should be auto-accepted
---@param autoAccept boolean
---@return void
function TransferRequest:setAutoAccept(autoAccept)
    self.autoAccept = autoAccept
end

--- Sets the source storage ID for the transfer request
---@param storageId number
---@return void
function TransferRequest:setSourceStorageId(storageId)
    self.source_storage_id = storageId
end

--- Sets the request storage ID for the transfer request
---@param storageId number
---@return void
function TransferRequest:setRequestStorageId(storageId)
    self.target_storage_id = storageId
end

--- Sets the UUID of the player who authored the request
---@param authorUuid string
function TransferRequest:setAuthorUuid(authorUuid)
    self.request_author_uuid = authorUuid
end

--- Gets the source storage ID
---@return number
function TransferRequest:getSourceStorageId()
    return self.source_storage_id
end

--- Gets the request storage ID
---@return number
function TransferRequest:getRequestStorageId()
    return self.target_storage_id
end
--- Gets the list of requested items
---@return TransferRequestItem[]
function TransferRequest:getRequestItemList()
    return self.request_item_list
end
--- Gets the comment for the transfer request
---@return string
function TransferRequest:getComment()
    return self.comment
end
--- Gets whether the transfer request is set to auto-accept
---@return boolean
function TransferRequest:getAutoAccept()
    return self.autoAccept
end
--- Serializes the TransferRequest object into a table for transmission
---@return table
function TransferRequest:serialize()
    return {
        source_storage_id = self.source_storage_id,
        target_storage_id = self.target_storage_id,
        request_item_list = self.request_item_list,
        request_character = self.request_character,
        request_author_uuid = self.request_author_uuid,
        comment = self.comment,
        autoAccept = self.autoAccept
    }
end

---@class TransferRequestItem
---@field item number -- WarehouseItem ID
---@field amount number
TransferRequestItem = {}
TransferRequestItem.__index = TransferRequestItem

---@return TransferRequestItem
function TransferRequestItem.new(data)
    local instance = setmetatable({}, TransferRequestItem)
    instance.item = data.item
    instance.amount = data.amount
    return instance
end

--- Gets the item ID
---@return number
function TransferRequestItem:getItem()
    return self.item
end

--- Gets the amount of the item
---@return number
function TransferRequestItem:getAmount()
    return self.amount
end

--- Sets the item ID
---@param itemId number
---@return void
function TransferRequestItem:setItem(itemId)
    self.item = itemId
end

--- Sets the amount of the item
---@param amount number
---@return void
function TransferRequestItem:setAmount(amount)
    self.amount = amount
end

--- Serializes the TransferRequestItem object into a table for transmission
---@return table
function TransferRequestItem:serialize()
    return {
        item = self.item,
        amount = self.amount
    }
end