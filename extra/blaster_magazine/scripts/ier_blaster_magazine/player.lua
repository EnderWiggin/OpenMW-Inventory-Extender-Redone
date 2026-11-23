---@omw-context player

-- Shows the magazine capacity of Starwind FPS Overhaul blasters in the item tooltip.
-- Capacity is a per-magazine-class player setting in the host mod, so it is known for
-- every blaster, equipped or stowed.
-- Also makes tooltips show only max damage for ranged weapons, as that mod makes them always deal max damage.

local core        = require 'openmw.core'
local I           = require 'openmw.interfaces'
local types       = require 'openmw.types'
local l10n        = core.l10n 'ier_blaster_magazine'

local HOST_GROUP  = 'SettingsPlasmaCrossbowsGameplay'
local ENTRY_NAME  = 'blaster-magazine'

local Weapon      = types.Weapon
local WeaponType  = Weapon.TYPE

local isRanged    = {
    [WeaponType.MarksmanBow] = true,
    [WeaponType.MarksmanCrossbow] = true,
    [WeaponType.MarksmanThrown] = true,
    [WeaponType.Arrow] = true,
    [WeaponType.Bolt] = true,
}

local initialized = false

local function tryInit()
    initialized = true

    local Tooltips = I.UTKTooltips
    if not Tooltips then return end

    -- The host interface only exists once its own scripts are loaded, which is what makes
    -- requiring its internal catalog safe: requiring a path it does not ship would error.
    if not I.PlasmaCrossbows then return end

    local catalog = require('scripts.plasma_crossbows.catalog')
    local helpers = require 'scripts.UIToolkit.tooltips.utils'
    local gameplay = require('openmw.storage').globalSection(HOST_GROUP)


    Tooltips.addPreCreateTooltipHandler(function(recipe, tooltip)
        local item = tooltip.object
        if not item or not Weapon.objectIsInstance(item) then return end

        ---@type openmw.types.WeaponRecord?
        local record = Weapon.record(item)
        if not record or not isRanged[record.type] then return end

        local items = recipe and recipe.items
        if not items then return end

        local damage, damageIdx = helpers.findByName(items, Tooltips.CONTENT.Damage)
        if not damage then return end
        --All ranged do max damage with FPS Overhaul
        damage.value = record.chopMaxDamage

        -- With reloads off the host never fills a clip, so the capacity is decorative.
        if gameplay:get('reloading') == false then return end

        -- One call is the whole gate: nil for non-blasters and for the host's excluded
        -- grenade launchers. The returned table is the host's per-record cache, read only.
        local def = catalog.weapon(item)
        if not def then return end

        local capacity = def.capacity
        if not capacity or capacity <= 0 then return end

        local found, index = helpers.findByName(items, Tooltips.CONTENT.Speed)
        if not found then
            found, index = damage, damageIdx
        end
        index = index + 1

        table.insert(items, index, { text = l10n 'Magazine', value = capacity, name = ENTRY_NAME })
    end)
end

return {
    engineHandlers = {
        onInit = tryInit,
        onLoad = tryInit,
        -- interfaces appear once their scripts load; retry until both sides are present
        onFrame = function()
            if not initialized then tryInit() end
        end,
    },
}
