require("/scripts/messageutil.lua")

-- MessageSocketKeeper - хранилище сообщений для двусторонних сокетов
-- Поддерживает очереди сообщений и batch операции
-- messages = { ["socketId"] = { queue = {message1, message2, ...} } }

function deepCopy(object)
    local lookup_table = {}
    local function _copy(obj)
        if type(obj) ~= "table" then
            return obj
        elseif lookup_table[obj] then
            return lookup_table[obj]
        end
        local new_table = {}
        lookup_table[obj] = new_table
        for index, value in pairs(obj) do
            new_table[_copy(index)] = _copy(value)
        end
        return setmetatable(new_table, getmetatable(obj))
    end
    return _copy(object)
end

function init()
    self.sockets = {}

    message.setHandler("messageSocket:create", localHandler(function(socketId)
        if not socketId then
            return false
        end
        if not self.sockets[socketId] then
            self.sockets[socketId] = {
                queue = {},
                isOpen = true
            }
        end
        return true
    end))

    -- Отправить сообщение в сокет
    message.setHandler("messageSocket:send", localHandler(function(targetSocketId, createIfNotExists , message)
        if not targetSocketId then
            return false
        end
        if not message or type(message) ~= "table" then
            return false
        end

        if not self.sockets[targetSocketId] then
            if not createIfNotExists then
                return false
            end
            self.sockets[targetSocketId] = {
                queue = {},
                isOpen = true
            }
        end

        if not self.sockets[targetSocketId].isOpen then
            return false
        end

        table.insert(self.sockets[targetSocketId].queue, deepCopy(message))
        return true
    end))

    -- Получить сообщения из сокета (batch)
    message.setHandler("messageSocket:receive", localHandler(function(socketId, batchSize)
        if not socketId then
            return {}
        end

        batchSize = batchSize or 10

        if not self.sockets[socketId] or not self.sockets[socketId].queue then
            return {}
        end

        local messages = {}
        local queue = self.sockets[socketId].queue

        -- Получить до batchSize сообщений из очереди
        for _ = 1, math.min(batchSize, #queue) do
            table.insert(messages, queue[1])
            table.remove(queue, 1)
        end

        -- Очистить сокет если очередь пуста и сокет закрыт
        if #queue == 0 and not self.sockets[socketId].isOpen then
            self.sockets[socketId] = nil
        end

        return messages
    end))

    -- Закрыть сокет
    message.setHandler("messageSocket:close", localHandler(function(socketId)
        if not socketId then
            return false
        end

        if self.sockets[socketId] then
            self.sockets[socketId] = nil
        end

        return true
    end))

    -- Получить статус сокета
    message.setHandler("messageSocket:status", localHandler(function(socketId)
        if not socketId then
            return nil
        end

        if not self.sockets[socketId] then
            return {
                exists = false,
                isOpen = false,
                queueSize = 0
            }
        end

        return {
            exists = true,
            isOpen = self.sockets[socketId].isOpen,
            queueSize = #self.sockets[socketId].queue
        }
    end))

    -- Очистить все сокеты (для отладки)
    message.setHandler("messageSocket:clearAll", localHandler(function()
        self.sockets = {}
        return true
    end))
end