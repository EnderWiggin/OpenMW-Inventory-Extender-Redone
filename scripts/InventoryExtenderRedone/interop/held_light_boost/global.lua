---@omw-context global

local world = require('openmw.world')

-- "Held Light Boost" swaps an equipped light for a generated boosted copy, consumes the
-- original once the copy is confirmed held and puts it back when the copy is unequipped.
-- None of those moves tell IER, so the item tables keep naming the stack the mod emptied
-- and miss the one it created. Its global events name each step of that swap; forwarding
-- one to the player queues it for the next frame, by which time the mod's own store change
-- has landed. Only global events are handled: the mod mutates the store in its global
-- handlers, and its two player events name steps that already have a global event of
-- their own. Inert while that mod is not installed.
local function refreshWindows()
    local player = world.players[1]
    if player then
        player:sendEvent('IER_Update')
    end
end

return {
    eventHandlers = {
        HeldLightBoost_CreateBoostedLight = refreshWindows,
        HeldLightBoost_ConsumeSourceLight = refreshWindows,
        HeldLightBoost_RemoveBoostedLight = refreshWindows,
    },
}
