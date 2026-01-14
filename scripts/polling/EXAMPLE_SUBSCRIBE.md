# Примеры использования Subscribe/Publish в MessageSocket

## Основные концепции

MessageSocket теперь поддерживает паттерн pub/sub (publish/subscribe), который позволяет сокетам подписываться на события других сокетов и автоматически получать уведомления.

### Методы:

- **subscribe(targetSocketId, eventName, handler, onSuccess, onError)** - подписаться на событие
- **unsubscribe(targetSocketId, eventName, onSuccess, onError)** - отписаться от события  
- **publish(eventName, args)** - опубликовать событие для всех подписчиков

## Пример 1: Простая подписка на событие

```lua
-- Создаем два сокета
local publisherSocket = MessageSocket.new()
local subscriberSocket = MessageSocket.new()

-- Подписчик подписывается на событие "dataUpdated" от издателя
subscriberSocket:subscribe(
    publisherSocket:getId(),
    "dataUpdated",
    function(args, fromSocketId)
        sb.logInfo("Получены обновленные данные: %s", args.data)
    end,
    function(result)
        sb.logInfo("Успешно подписались на событие")
    end,
    function(error)
        sb.logError("Ошибка подписки: %s", error)
    end
)

-- Издатель публикует событие
publisherSocket:publish("dataUpdated", {
    data = "Новые данные",
    timestamp = os.time()
})
```

## Пример 2: Подписка на изменения в хранилище

```lua
-- Сокет хранилища
local storageSocket = MessageSocket.new()

-- Сокет интерфейса подписывается на изменения
local uiSocket = MessageSocket.new()

uiSocket:subscribe(
    storageSocket:getId(),
    "itemAdded",
    function(args, fromSocketId)
        -- Обновить UI когда добавлен предмет
        updateItemList(args.item)
    end
)

uiSocket:subscribe(
    storageSocket:getId(),
    "itemRemoved",
    function(args, fromSocketId)
        -- Обновить UI когда удален предмет
        removeItemFromList(args.itemId)
    end
)

-- Когда хранилище изменяется, оно публикует событие
storageSocket:publish("itemAdded", {
    item = {
        name = "Iron Ore",
        count = 100
    }
})
```

## Пример 3: Множественные подписчики

```lua
-- Один издатель
local inventorySocket = MessageSocket.new()

-- Несколько подписчиков
local uiSocket1 = MessageSocket.new()
local uiSocket2 = MessageSocket.new()
local loggerSocket = MessageSocket.new()

-- Все подписываются на одно событие
local subscribers = {uiSocket1, uiSocket2, loggerSocket}
for _, socket in ipairs(subscribers) do
    socket:subscribe(
        inventorySocket:getId(),
        "inventoryChanged",
        function(args, fromSocketId)
            sb.logInfo("Инвентарь изменился: %s", args.changeType)
        end
    )
end

-- Одна публикация достигает всех подписчиков
inventorySocket:publish("inventoryChanged", {
    changeType = "add",
    itemCount = 5
})
```

## Пример 4: Отписка от событий

```lua
local socket1 = MessageSocket.new()
local socket2 = MessageSocket.new()

-- Подписка
socket2:subscribe(
    socket1:getId(),
    "test",
    function(args)
        sb.logInfo("Получено событие")
    end
)

-- Отписка
socket2:unsubscribe(
    socket1:getId(),
    "test",
    function(result)
        sb.logInfo("Успешно отписались")
    end
)
```

## Пример 5: Использование в update()

```lua
-- В init()
function init()
    socket1 = MessageSocket.new()
    socket2 = MessageSocket.new()
    
    socket2:subscribe(socket1:getId(), "update", function(args)
        widget.setText("label", args.message)
    end)
end

-- В update()
function update(dt)
    socket1:update()
    socket2:update()
    
    -- Периодически публикуем обновления
    if frameCounter % 60 == 0 then
        socket1:publish("update", {
            message = "Обновление #" .. frameCounter
        })
    end
    
    frameCounter = frameCounter + 1
end

-- В uninit()
function uninit()
    socket1:close()
    socket2:close()
end
```

## Преимущества subscribe/publish

1. **Слабая связанность** - подписчики не нуждаются в прямой ссылке на издателя
2. **Один ко многим** - одно событие может быть доставлено множеству подписчиков
3. **Асинхронность** - события обрабатываются асинхронно через систему сообщений
4. **Централизованное управление** - messageKeeper управляет всеми подписками

## Важные замечания

- Не забывайте вызывать `socket:update()` в каждом фрейме
- Закрывайте сокеты через `socket:close()` чтобы освободить ресурсы
- События доставляются только открытым сокетам
- Подписки автоматически очищаются при закрытии сокета

