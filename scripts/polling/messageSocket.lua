require("/scripts/messageutil.lua")

-- MessageSocket - двусторонний сокет для общения между интерфейсами через polling
-- Поддерживает actions, очереди сообщений, batch отправку
---@class MessageSocket
MessageSocket = {}
MessageSocket.__index = MessageSocket

-- Создать новый сокет
---@param socketId string - ID сокета (если nil, будет сгенерирован новый)
---@return MessageSocket
function MessageSocket.new(socketId, onOpen, onError)
    local self = setmetatable({}, MessageSocket)

    self.socketId = socketId or sb.makeUuid()
    self.isOpen = true
    self.messageQueue = {}
    self.actionHandlers = {}
    self.pendingMessages = {}
    self.batchSize = 10 -- максимум сообщений за раз
    self.receivePromise = nil -- текущий promise получения сообщений

    -- Зарегистрировать сокет на стороне сервера
    promises:add(
        world.sendEntityMessage(player.id(), "messageSocket:create", self.socketId),
        function(result)
            if onOpen then
                onOpen(result)
            end
        end,
        function(error)
            self.isOpen = false
            if onError then
                onError(error)
            end
            sb.logError("MessageSocket:new error: %s", error)
        end
    )

    return self
end

-- Зарегистрировать обработчик для action
---@param action string - имя действия
---@param handler function - функция обработчик (args, fromSocketId)
---@return boolean - успешно ли зарегистрирован обработчик
function MessageSocket:on(action, handler)
    if type(action) ~= "string" then
        sb.logError("MessageSocket:on - action должен быть строкой")
        return false
    end
    if type(handler) ~= "function" then
        sb.logError("MessageSocket:on - handler должен быть функцией")
        return false
    end

    self.actionHandlers[action] = handler
    return true
end

-- Отправить action с аргументами
---@param targetSocketId string - ID целевого сокета
---@param action string - имя действия
---@param createIfNotExists boolean - создавать ли сокет на стороне получателя, если его нет
---@param args table - аргументы действия
---@param onSuccess function - функция обратного вызова при успешной отправке
---@param onError function - функция обратного вызова при ошибке отправки
---@return boolean - успешно ли инициирована отправка
function MessageSocket:emit(targetSocketId, action, createIfNotExists , args, onSuccess, onError)
    if not self.isOpen then
        if onError then
            onError("Socket закрыт")
        end
        return false
    end

    if not targetSocketId then
        if onError then
            onError("Неверный targetSocketId")
        end
        return false
    end

    local message = {
        fromSocket = self.socketId,
        action = action,
        args = args or {},
        timestamp = os.time()
    }

    promises:add(
        world.sendEntityMessage(player.id(), "messageSocket:send", targetSocketId,createIfNotExists, message),
        function(result)
            if onSuccess then
                onSuccess(result)
            end
        end,
        function(error)
            if onError then
                onError(error)
            end
            sb.logError("MessageSocket:emit error: %s", error)
        end
    )

    return true
end

-- Внутренняя отправка сообщения
---@param targetSocketId string
---@param message table
---@return RpcPromise
function MessageSocket:_sendMessage(targetSocketId, message)
    return world.sendEntityMessage(player.id(), "messageSocket:send", targetSocketId, message)
end

-- Получить сообщения из очереди (batch) - возвращает promise
---@return RpcPromise
function MessageSocket:_receiveMessages()
    return world.sendEntityMessage(player.id(), "messageSocket:receive", self.socketId, self.batchSize)
end

-- Обработать полученное сообщение
---@param message table
---@return void
function MessageSocket:_handleMessage(message)
    if not message or not message.action then
        return
    end

    local handler = self.actionHandlers[message.action]
    if handler then
        local success, result = pcall(handler, message.args, message.fromSocket)
        if not success then
            sb.logError("MessageSocket: ошибка в обработчике action '%s': %s", message.action, result)
        end
    else
        sb.logWarn("MessageSocket: нет обработчика для action '%s'", message.action)
    end
end

-- Закрыть сокет
---@param onSuccess function - функция обратного вызова при успешном закрытии
---@param onError function - функция обратного вызова при ошибке закрытия
---@return void
function MessageSocket:close(onSuccess, onError)
    if not self.isOpen then
        return
    end

    self.isOpen = false
    self.receivePromise = nil -- Сбросить активный promise

    promises:add(
        world.sendEntityMessage(player.id(), "messageSocket:close", self.socketId),
        function(result)
            self.actionHandlers = {}
            self.messageQueue = {}
            self.pendingMessages = {}
            if onSuccess then
                onSuccess(result)
            end
        end,
        function(error)
            if onError then
                onError(error)
            end
            sb.logError("MessageSocket:close error: %s", error)
        end
    )
end

-- Проверить, открыт ли сокет
---@return boolean
function MessageSocket:isConnected()
    return self.isOpen
end

-- Получить ID сокета
---@return string
function MessageSocket:getId()
    return self.socketId
end

-- Установить размер batch для получения сообщений
---@param size number - размер batch
---@return void
function MessageSocket:setBatchSize(size)
    if size and size > 0 then
        self.batchSize = size
    end
end

-- Update - вызывать в каждом фрейме
---@return void
function MessageSocket:update()
    if not self.isOpen then
        return
    end

    -- Обновить promises для emit
    --promises:update()

    if self.receivePromise and self.receivePromise:finished() then
        if self.receivePromise:succeeded() then
            local messages = self.receivePromise:result()
            if messages and type(messages) == "table" then
                for _, message in ipairs(messages) do
                    self:_handleMessage(message)
                end
            end
        else
            -- Ошибка получения
            sb.logError("MessageSocket:_receiveMessages error: %s", self.receivePromise:error())
        end

        self.receivePromise = nil
    elseif not self.receivePromise then
        -- Нет активного promise - начать новый запрос
        self.receivePromise = self:_receiveMessages()
    end
end

-- Фабричная функция для создания MessageSocket
---@param socketId string
---@return MessageSocket
function createSocket(socketId, onOpen, onError)
    return MessageSocket.new(socketId, onOpen, onError)
end

