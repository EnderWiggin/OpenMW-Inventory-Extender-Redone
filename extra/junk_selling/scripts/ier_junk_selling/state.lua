---@omw-context none

-- Junk marks by item record; items carrying a soul are keyed by their record plus the
-- soul they hold, so marking one filled gem marks every identical gem with the same
-- soul but not other tiers holding it.

---@class IERJunk.State
---@field isJunk fun(itemOrRecordId:string|openmw.Object):boolean
---@field toggleJunk fun(itemOrRecordId:string|openmw.Object):boolean
---@field setJunk fun(itemOrRecordId:string|openmw.Object, value:boolean):boolean
---@field clearAll fun()
---@field onSave fun():table
---@field onLoad fun(data:table?)
local M = {}

local junkRecords = {}

-- Items that carry a soul are keyed by their record plus the soul they hold: marking one
-- filled gem marks every identical gem with the same soul, but not other gem tiers with
-- that soul. Empty gems keep the plain record key. The soul check covers any item with
-- soul data, no record-prefix test.
--- Record ids are lower-cased by the engine at load; normalize incoming strings only.
local function normalizeId(itemOrRecordId)
    if type(itemOrRecordId) == 'string' then
        return itemOrRecordId:lower()
    end
    if itemOrRecordId and itemOrRecordId.recordId then
        local soul = itemOrRecordId.type.itemData(itemOrRecordId).soul
        if soul then
            return itemOrRecordId.recordId .. ':' .. soul
        end
        return itemOrRecordId.recordId
    end
    return nil
end

function M.isJunk(itemOrRecordId)
    local id = normalizeId(itemOrRecordId)
    if not id then return false end
    return junkRecords[id] == true
end

function M.setJunk(itemOrRecordId, value)
    local id = normalizeId(itemOrRecordId)
    if not id then return false end
    if value then
        junkRecords[id] = true
    else
        junkRecords[id] = nil
    end
    return junkRecords[id] == true
end

function M.toggleJunk(itemOrRecordId)
    local id = normalizeId(itemOrRecordId)
    if not id then return false end
    return M.setJunk(id, not M.isJunk(id))
end

function M.clearAll()
    junkRecords = {}
end

function M.onSave()
    return { junkRecords = junkRecords }
end

function M.onLoad(data)
    if data and data.junkRecords then
        junkRecords = data.junkRecords
    else
        junkRecords = {}
    end
end

return M
