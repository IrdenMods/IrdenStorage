local PLAYER_TRANSFER_MESSAGE = "irdenStorage:transferRequest"

function init()
    message.setHandler(PLAYER_TRANSFER_MESSAGE, function(_, _, request)
        if type(request) ~= "table"
            or type(request.transferRequest) ~= "table"
            or type(request.transferRequest.request_item_list) ~= "table"
            or #request.transferRequest.request_item_list == 0
            or type(request.items) ~= "table" then
            return false
        end

        local scriptPane = root.assetJson("/interface/storage_interface/modal/incoming_transfer/config.json")
        scriptPane.scriptConfig = { request = request }
        player.interact("ScriptPane", scriptPane)
        return true
    end)
end
