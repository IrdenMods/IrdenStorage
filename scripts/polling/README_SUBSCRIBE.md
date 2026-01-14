# MessageSocket - Система подписок

## Обзор

Система MessageSocket теперь полностью поддерживает паттерн **Publish/Subscribe** для асинхронного обмена сообщениями между интерфейсами.

## Архитектура

```
┌─────────────────┐
│  Publisher      │
│  Socket         │
│                 │
│  publish()      │
└────────┬────────┘
         │
         │ 1. publish event
         ▼
┌─────────────────┐
│  MessageKeeper  │◄─── 2. store subscriptions
│  (Player Script)│
│                 │
│  subscriptions  │
└────────┬────────┘
         │
         │ 3. dispatch to subscribers
         ▼
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│  Subscriber 1   │     │  Subscriber 2   │     │  Subscriber N   │
│  Socket         │     │  Socket         │     │  Socket         │
│                 │     │                 │     │                 │
│  handler()      │     │  handler()      │     │  handler()      │
└─────────────────┘     └─────────────────┘     └─────────────────┘
```

## Компоненты

### MessageSocket (scripts/polling/messageSocket.lua)
Клиентский сокет для отправки/получения сообщений и управления подписками.

**Новые методы:**
- `subscribe(targetSocketId, eventName, handler, onSuccess, onError)` - подписаться на событие
- `unsubscribe(targetSocketId, eventName, onSuccess, onError)` - отписаться от события
- `publish(eventName, args)` - опубликовать событие

### MessageKeeper (scripts/polling/messageKeeper.lua)
Серверная часть на скрипте игрока. Хранит очереди сообщений и управляет подписками.

**Новые обработчики:**
- `messageSocket:subscribe` - зарегистрировать подписку
- `messageSocket:unsubscribe` - удалить подписку
- `messageSocket:publish` - отправить событие всем подписчикам

## Структура данных

### Подписки в MessageKeeper
```lua
self.subscriptions = {
    ["publisherSocketId"] = {
        ["eventName"] = {
            "subscriberSocketId1",
            "subscriberSocketId2",
            ...
        }
    }
}
```

### Подписки в MessageSocket
```lua
self.subscriptions = {
    ["targetSocketId"] = {
        ["eventName"] = handlerFunction
    }
}
```

### Формат события
```lua
{
    fromSocket = "publisherSocketId",
    action = "__event__eventName",
    args = { ... },
    timestamp = 1234567890,
    isEvent = true,
    eventName = "eventName"
}
```

## Поток работы

### Подписка
1. Клиент вызывает `socket:subscribe(targetSocketId, eventName, handler)`
2. Локально сохраняется обработчик в `self.subscriptions[targetSocketId][eventName]`
3. Отправляется запрос в MessageKeeper через `messageSocket:subscribe`
4. MessageKeeper регистрирует подписку в `self.subscriptions[targetSocketId][eventName]`

### Публикация
1. Издатель вызывает `socket:publish(eventName, args)`
2. Отправляется запрос в MessageKeeper через `messageSocket:publish`
3. MessageKeeper находит всех подписчиков для данного события
4. Создается сообщение с `isEvent=true` и `eventName`
5. Сообщение добавляется в очередь каждого подписчика

### Обработка
1. Подписчик вызывает `socket:update()` в каждом фрейме
2. Сообщения получаются через `messageSocket:receive`
3. Метод `_handleMessage` проверяет флаг `isEvent`
4. Если это событие, вызывается соответствующий обработчик из `self.subscriptions`

## Отличия от emit()

| Функция | Назначение | Паттерн |
|---------|------------|---------|
| `emit()` | Отправка действия конкретному сокету | Point-to-point |
| `publish()` | Публикация события для всех подписчиков | Pub/Sub |

## Пример полного цикла

```lua
-- Interface 1: Хранилище
require("/scripts/polling/messageSocket.lua")

function init()
    storageSocket = MessageSocket.new()
end

function addItem(item)
    -- Логика добавления...
    
    -- Уведомить всех подписчиков
    storageSocket:publish("itemAdded", {
        item = item,
        totalCount = getTotalItemCount()
    })
end

function update(dt)
    storageSocket:update()
end

-- Interface 2: UI
require("/scripts/polling/messageSocket.lua")

function init()
    uiSocket = MessageSocket.new()
    
    -- Получить ID хранилища (например, из конфига)
    local storageSocketId = widget.getData("storageId")
    
    -- Подписаться на события
    uiSocket:subscribe(
        storageSocketId,
        "itemAdded",
        function(args)
            refreshInventoryDisplay()
            showNotification("Добавлен: " .. args.item.name)
        end
    )
end

function update(dt)
    uiSocket:update()
end

function uninit()
    uiSocket:close()
end
```

## Преимущества реализации

✅ **Асинхронность** - события обрабатываются без блокировки  
✅ **Масштабируемость** - неограниченное количество подписчиков  
✅ **Надежность** - автоматическая очистка при закрытии сокетов  
✅ **Гибкость** - множественные подписки на разные события  
✅ **Безопасность** - обработка ошибок через pcall  

## Смотрите также

- `EXAMPLE_SUBSCRIBE.md` - детальные примеры использования
- `messageSocket.lua` - исходный код клиента
- `messageKeeper.lua` - исходный код сервера

