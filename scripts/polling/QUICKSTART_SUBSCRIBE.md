# MessageSocket Subscribe/Publish - Быстрый старт

## Что добавлено?

В систему MessageSocket добавлена полная поддержка паттерна **Publish/Subscribe** (Pub/Sub).

## Три новых метода

### 1. subscribe() - Подписаться на событие
```lua
socket:subscribe(publisherSocketId, eventName, handler, onSuccess, onError)
```

### 2. unsubscribe() - Отписаться от события
```lua
socket:unsubscribe(publisherSocketId, eventName, onSuccess, onError)
```

### 3. publish() - Опубликовать событие
```lua
socket:publish(eventName, args)
```

---

## Минимальный пример

```lua
require("/scripts/polling/messageSocket.lua")

-- Создать два сокета
local publisher = MessageSocket.new()
local subscriber = MessageSocket.new()

-- Подписаться на событие
subscriber:subscribe(
    publisher:getId(),  -- ID издателя
    "update",           -- имя события
    function(args)      -- обработчик
        sb.logInfo("Получено: " .. args.message)
    end
)

-- Опубликовать событие
publisher:publish("update", {
    message = "Hello, World!"
})

-- В update() обязательно обновлять оба сокета
function update(dt)
    publisher:update()
    subscriber:update()
end

-- При закрытии
function uninit()
    publisher:close()
    subscriber:close()
end
```

---

## Когда использовать?

### ✅ Используйте publish/subscribe когда:
- Одно событие должно достичь **множества получателей**
- Компоненты должны быть **слабо связаны**
- События происходят **непредсказуемо**
- Нужна **асинхронная коммуникация**

**Пример:** Хранилище публикует "itemsChanged", а несколько UI подписываются и обновляются автоматически.

### ✅ Используйте emit() когда:
- Нужно отправить сообщение **конкретному сокету**
- Требуется **запрос-ответ** (request-response)
- Один получатель, одно действие

**Пример:** UI отправляет "getItems" хранилищу и ожидает ответ.

---

## Паттерн: Реактивное хранилище

```lua
-- storage_interface.lua (издатель)
function init()
    storage = MessageSocket.new()
    storage:getId() -- сохранить этот ID для подписчиков
end

function addItem(item)
    -- Добавить предмет...
    items[#items+1] = item
    
    -- Уведомить всех подписчиков
    storage:publish("itemAdded", { item = item })
end

function update(dt)
    storage:update()
end

-- ui_interface.lua (подписчик)
function init()
    ui = MessageSocket.new()
    
    local storageId = config.getParameter("storageSocketId")
    
    -- Подписаться на события
    ui:subscribe(storageId, "itemAdded", onItemAdded)
    ui:subscribe(storageId, "itemRemoved", onItemRemoved)
end

function onItemAdded(args)
    refreshList()
    showNotification("Добавлен: " .. args.item.name)
end

function onItemRemoved(args)
    refreshList()
end

function update(dt)
    ui:update()
end
```

---

## Важные замечания

### ⚠️ Обязательно:
1. Вызывайте `socket:update()` в каждом фрейме
2. Закрывайте сокеты через `socket:close()` при выходе
3. Сохраняйте ID издателя для подписчиков

### 💡 Рекомендации:
- Используйте осмысленные имена событий: "itemAdded", "playerJoined"
- Передавайте все нужные данные в args
- Обрабатывайте ошибки через onError callback
- Документируйте, какие события публикует компонент

### 🔧 Отладка:
- События логируются через sb.logError при ошибках
- Проверьте, что оба сокета вызывают update()
- Убедитесь, что издатель существует и открыт
- Проверьте правильность socketId

---

## Дополнительная документация

- **EXAMPLE_SUBSCRIBE.md** - 5 детальных примеров
- **README_SUBSCRIBE.md** - полная техническая документация
- **CHANGELOG_SUBSCRIBE.md** - список всех изменений

---

## Быстрая справка

| Метод | Назначение | Кто вызывает |
|-------|-----------|--------------|
| `publish(event, args)` | Отправить событие | Издатель |
| `subscribe(id, event, handler)` | Подписаться | Подписчик |
| `unsubscribe(id, event)` | Отписаться | Подписчик |
| `update()` | Обработать сообщения | Оба |
| `close()` | Закрыть сокет | Оба |

---

Теперь ваша система MessageSocket поддерживает мощный паттерн Pub/Sub! 🚀

