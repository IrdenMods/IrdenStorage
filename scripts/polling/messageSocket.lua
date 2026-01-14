require("/scripts/messageutil.lua")

-- MessageSocket - двусторонний сокет для общения между интерфейсами через polling
-- Поддерживает actions, очереди сообщений, batch отправку
MessageSocket = {}
MessageSocket.__index = MessageSocket

-- Создать новый сокет
function MessageSocket.new(socketId)
    local self = setmetatable({}, MessageSocket)

    if promises == nil then
        pcall(require, "/scripts/messageutil.lua")
    end

    self.socketId = socketId or sb.makeUuid()
    self.isOpen = true
    self.messageQueue = {}
    self.actionHandlers = {}
    self.pendingMessages = {}
    self.batchSize = 10 -- максимум сообщений за раз
    self.receivePromise = nil -- текущий promise получения сообщений

    return self
end

-- Зарегистрировать обработчик для action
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
function MessageSocket:emit(targetSocketId, action, args, onSuccess, onError)
    if not self.isOpen then
        if onError then
            onError("Socket закрыт")
        end
        return false
    end

    if #targetSocketId ~= 32 then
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
        world.sendEntityMessage(player.id(), "messageSocket:send", targetSocketId, message),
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
function MessageSocket:_sendMessage(targetSocketId, message)
    return world.sendEntityMessage(player.id(), "messageSocket:send", targetSocketId, message)
end

-- Получить сообщения из очереди (batch) - возвращает promise
function MessageSocket:_receiveMessages()
    return world.sendEntityMessage(player.id(), "messageSocket:receive", self.socketId, self.batchSize)
end

-- Обработать полученное сообщение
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
function MessageSocket:isConnected()
    return self.isOpen
end

-- Получить ID сокета
function MessageSocket:getId()
    return self.socketId
end

-- Установить размер batch для получения сообщений
function MessageSocket:setBatchSize(size)
    if size and size > 0 then
        self.batchSize = size
    end
end

-- Update - вызывать в каждом фрейме
-- dt не используется, но оставлен для совместимости с интерфейсом update()
function MessageSocket:update(_)
    if not self.isOpen then
        return
    end

    -- Обновить promises для emit
    --promises:update()

    -- Проверить готовность promise получения сообщений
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

        -- Сбросить promise для следующего запроса
        self.receivePromise = nil
    elseif not self.receivePromise then
        -- Нет активного promise - начать новый запрос
        self.receivePromise = self:_receiveMessages()
    end
end

-- Создать глобальный экземпляр для удобства
function createSocket(socketId)
    return MessageSocket.new(socketId)
end

