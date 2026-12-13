---@omw-context player

local core = require('openmw.core')
local self = require('openmw.self')
local types = require('openmw.types')

local D = require('scripts.InventoryExtenderRedone.config.defaults')
local configGlobal = require('scripts.InventoryExtenderRedone.config.global')
local L = require('scripts.InventoryExtenderRedone.util.logger').get 'Disp'

local NPC = types.NPC

-- the engine's Dialogue mode is not one of IER's mode keys: no spec claims it, only the mode
-- transitions are read here
local DIALOGUE = 'Dialogue'

--- What IER's model says the NPC's base disposition should be right now: the value at conversation
--- start plus every barter delta IER applied plus every persuasion delta observed at its response.
--- Anything the engine moved beyond that is its own bookkeeping re-anchoring the conversation.
---@param ctx InventoryExtenderRedone.Context
---@param npc openmw.Object?
local function openConversation(ctx, npc)
    if not npc or not NPC.objectIsInstance(npc) then
        return
    end
    ctx.conversationDisposition = {
        npc = npc,
        expected = NPC.getBaseDisposition(npc, self),
        tempBaked = 0,
        temp = 0,
        pendingBake = false,
        applied = 0,
        writes = 0,
    }
end

--- The Dialogue mode pop carries no actor, so the record names the conversation that ended.
--- The engine wrote its goodbye value into base before the pop: temporaries written after the
--- last barter write were already discarded by that write, ones written before it were absorbed
--- into the engine's original value and survive in base.
---@param ctx InventoryExtenderRedone.Context
local function closeConversation(ctx)
    local record = ctx.conversationDisposition
    ctx.conversationDisposition = nil
    if not record or record.writes == 0 then
        return
    end
    local npc = record.npc
    if not npc:isValid() then
        return
    end
    local baked = record.tempBaked
    if record.pendingBake then
        baked = baked + record.temp
    end
    local revert = baked
    if not configGlobal.gameplay.b_BarterDispositionChangesPermanent then
        revert = revert + record.applied
    end
    if revert == 0 then
        return
    end
    L.debug('conversation disposition revert', npc.id, baked, record.applied)
    core.sendGlobalEvent('IER_ModDisposition', {
        target = npc,
        player = self,
        amount = -revert,
    })
end

--- A persuasion response just fired: persuade() re-anchors the engine's bookkeeping to base
--- before it writes its own temporary change, so a pending barter write means every temporary
--- held so far is now inside the engine's original value and will survive the goodbye.
---@param ctx InventoryExtenderRedone.Context
---@param npc openmw.Object
local function notePersuasion(ctx, npc)
    local record = ctx.conversationDisposition
    if not record or record.npc.id ~= npc.id then
        return
    end
    if record.pendingBake then
        record.tempBaked = record.tempBaked + record.temp
        record.pendingBake = false
    end
    local base = NPC.getBaseDisposition(npc, self)
    record.temp = record.temp + (base - record.expected)
    record.expected = base
end

--- IER's built-in applied amount to the merchant's base. The write itself lands later, through the
--- global event, so it is predicted into the model instead of observed. It leaves base out of sync
--- with the engine's running value, so the next re-anchor absorbs the temporaries held so far.
---@param ctx InventoryExtenderRedone.Context
---@param npc openmw.Object
---@param amount number
local function noteOfferApplied(ctx, npc, amount)
    local record = ctx.conversationDisposition
    if not record or record.npc.id ~= npc.id then
        return
    end
    record.applied = record.applied + amount
    record.expected = record.expected + amount
    record.writes = record.writes + 1
    record.pendingBake = true
end

--- Whether a barter against merchant runs inside the tracked conversation.
---@param ctx InventoryExtenderRedone.Context
---@param merchant openmw.Object
---@return boolean
local function inConversation(ctx, merchant)
    local record = ctx.conversationDisposition
    return record ~= nil and record.npc.id == merchant.id
end

--- The Dialogue push starts the record; the transition that takes the conversation off the mode
--- stack ends it. Opening or closing Trade keeps it.
---@param ctx InventoryExtenderRedone.Context
---@param oldMode string?
---@param newMode string?
---@param arg openmw.Object? the Dialogue mode's actor on the push
local function onUiModeChanged(ctx, oldMode, newMode, arg)
    if newMode == DIALOGUE and oldMode ~= DIALOGUE then
        openConversation(ctx, arg)
        return
    end
    if oldMode == DIALOGUE and newMode ~= DIALOGUE and newMode ~= D.Modes.Barter then
        closeConversation(ctx)
    end
end

return {
    onUiModeChanged = onUiModeChanged,
    notePersuasion = notePersuasion,
    noteOfferApplied = noteOfferApplied,
    inConversation = inConversation,
}
