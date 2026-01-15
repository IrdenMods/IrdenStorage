---@class ScreenLocker
ScreenLocker = {}
ScreenLocker.__index = ScreenLocker

local oldInit = init
local oldUpdate = update
local oldUninit = uninit

init = function()
    locker = ScreenLocker.new()
    if oldInit then
        oldInit()
    end

end

update = function(dt)
    if oldUpdate then
        oldUpdate(dt)
    end
    if locker then
        locker:_update(dt)
    end
end

uninit = function()
    if oldUninit then
        oldUninit()
    end
end

-- Создать новый блокиратор экрана
---@return ScreenLocker
function ScreenLocker.new()
    local self = setmetatable({}, ScreenLocker)
    self.locked = nil
    self.loadingAngle = 0
    return self
end

function ScreenLocker:lock(bool)
    if bool == nil then
        bool = true
    end
    if type(bool) ~= "boolean" then
        sb.logError("ScreenLocker:lock - аргумент должен быть булевым")
        return
    end

    if self.locked == bool then
        return
    end
    self.locked = bool
    if self.locked then
        self:_createWidget()
    else
        self:_removeWidget()
    end
end

function ScreenLocker:_update(dt)
    if self:isLocked() then
        self.loadingAngle = self.loadingAngle + dt * 5
        widget.setImageRotation("overlay_loading", self.loadingAngle)
    end
end

function ScreenLocker:_removeWidget()
    pane.removeWidget("overlay_lock")
    pane.removeWidget("overlay_loading")
    pane.removeWidget("overlay_canvas")
end

function ScreenLocker:_createWidget()
    local cnf = config.getParameter("gui")
    local paneSize = pane.getSize()
    local lockerOverlay = sb.jsonQuery(cnf, "overlay_lock")
    if not lockerOverlay then
        lockerOverlay = {
            type = "image",
            file = string.format("/assetmissing.png?setcolor=fff?replace;fff0=000F?crop;0;0;1;1?scalenearest=%d;%d?multiply=000000C8", paneSize[1], paneSize[2]),
            position = { paneSize[1] / 2, paneSize[2] / 2 },
            zlevel = 1000,
            visible = true,
            centered = true
        }
        pane.addWidget(lockerOverlay, "overlay_lock")
    end
    local loadingSpinner = sb.jsonQuery(cnf, "overlay_loading")
    if not loadingSpinner then
        loadingSpinner = {
            type = "image",
            file = "/interface/storage_interface/locker/loading_spinner.png",
            position = { paneSize[1] / 2, paneSize[2] / 2 },
            zlevel = 1001,
            visible = true,
            centered = true
        }
        pane.addWidget(loadingSpinner, "overlay_loading")
    end
    local overlayCanvas = sb.jsonQuery(cnf, "overlay_canvas")
    if not overlayCanvas then
        overlayCanvas = {
            type = "canvas",
            position = { 0, 0 },
            size = { paneSize[1], paneSize[2] },
            zlevel = 999,
            visible = true,
            captureMouseEvents = true
        }
        pane.addWidget(overlayCanvas, "overlay_canvas")
    end

end

function ScreenLocker:isLocked()
    return self.locked
end

