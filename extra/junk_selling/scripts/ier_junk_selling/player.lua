---@omw-context player

-- Junk mark & auto-sell: marks item records as junk from hovered rows, shows the mark on
-- rows, tooltips and the category tab, and queues marked items into a barter offer.

local async = require 'openmw.async'
local core = require 'openmw.core'
local storage = require 'openmw.storage'
local ui = require 'openmw.ui'
local util = require 'openmw.util'
local I = require 'openmw.interfaces'

local D = require('scripts.ier_junk_selling.config.defaults')
local state = require('scripts.ier_junk_selling.state')
local sellMod = require('scripts.ier_junk_selling.barter')
local iconPack = require('scripts.InventoryExtenderRedone.util.iconPack')
local L = require('scripts.InventoryExtenderRedone.util.logger').get 'JunkSelling'

local IER = I.InventoryExtenderRedone
local Toolkit = I.UIToolkit
local l10n = core.l10n(D.L10N)
local v2 = util.vector2
local Device = require 'scripts.UIToolkit.config.defaults'.Device

-- SharedTooltip ships no LuaLS meta, so the surface this mod consumes is declared here.
---@class openmw.interfaces.SharedTooltip
---@field registerLine fun(opts:table)
---@class openmw.interfaces.Player
---@field SharedTooltip openmw.interfaces.SharedTooltip

local BADGE_COLOR = util.color.rgb(0.95, 0.5, 0.2)

-- live-subscribed mirrors of the mod's own settings sections: sliders and checkboxes can
-- change while windows are open, so every consumer reads this cached table at call time
local settings = {
    enabled = true,
    markBinds = nil,
    sellBinds = nil,
    protectQuestItems = false,
    showTab = true,
    showBadge = true,
    showTooltip = true,
    autoQueue = false,
    packing = 'Packing_Smart',
    smartPrice = D.SmartPrice.default,
    smartPct = D.SmartPercent.default,
}

local sections = {}
for _, key in pairs(D.Section) do
    sections[key] = storage.playerSection(key)
end

local function refresh()
    local general = sections[D.Section.General]:asTable()
    settings.enabled = general.b_EnableMod ~= false

    local marking = sections[D.Section.Mark]:asTable()
    settings.markBinds = marking.c_MarkJunk
    settings.sellBinds = marking.c_SellJunk
    settings.protectQuestItems = marking.b_ProtectQuestItems == true

    local display = sections[D.Section.Display]:asTable()
    settings.showTab = display.b_ShowJunkTab ~= false
    settings.showBadge = display.b_ShowRowBadge ~= false
    settings.showTooltip = display.b_ShowTooltipMarker ~= false

    local barter = sections[D.Section.Barter]:asTable()
    settings.autoQueue = barter.b_AutoQueueOnOpen == true
    settings.packing = barter.s_PackingMode or 'Packing_Smart'
    settings.smartPrice = barter.i_SmartPriceThreshold or D.SmartPrice.default
    settings.smartPct = barter.i_SmartGoldPercentThreshold or D.SmartPercent.default
end

local junkCategory

local function syncCategory()
    local wanted = settings.enabled and settings.showTab
    local present = false
    for _, category in ipairs(IER.getCategories()) do
        if category.key:lower() == 'junk' then
            present = true
            break
        end
    end
    if wanted and not present then
        IER.registerCategory(junkCategory)
    elseif not wanted and present then
        IER.unregisterCategory('Junk')
    end
end

local function onSettingsChanged()
    refresh()
    syncCategory()
    IER.update()
end

local function sellJunk()
    if not settings.enabled then return end
    sellMod.sellJunk(settings)
end

local function toggleMark()
    if not settings.enabled then return end
    local row = IER.getHoveredRow()
    if not row or not row.item then return end
    if settings.protectQuestItems then
        local QIM = I.QuestItemMarker
        if QIM and QIM.isQuestItem and QIM.isQuestItem(row.item) then
            ui.showMessage(l10n('Msg_QuestProtected'))
            return
        end
    end
    state.toggleJunk(row.item)
    IER.update()
end

local function bindMatches(binds, event, device)
    if not binds then return false end
    for _, bind in ipairs(binds) do
        if bind.device == device and bind.code == event.code then
            return true
        end
    end
    return false
end

local btn
-- auto-queue is requested at Trade open and counted down in onFrame; the paired
-- Inventory window finishes building its rows one frame later still, so two frames
local pendingAutoQueueFrames = 0

local function bridge()
    refresh()

    -- Row badge: Redone owns placement in the list and grid views; the provider only names
    -- the icon and its color. Favorited instances stay shielded from the mark.
    IER.registerRowBadge('ier_junk_selling', function(row, _)
        if not settings.enabled or not settings.showBadge then return end
        local item = row.item
        if not item then return end
        if IER.isFavorite(item) then return end
        if not state.isJunk(item) then return end
        return D.BadgeIcon, BADGE_COLOR
    end)

    -- Tooltip line: Redone tooltips are UTKTooltips recipes; insert the junk line before
    -- the Footer block
    local UTK = I.UTKTooltips
    if UTK and UTK.addPreCreateTooltipHandler then
        UTK.addPreCreateTooltipHandler(function(recipe, tooltip)
            if not settings.enabled or not settings.showTooltip then return end
            local item = tooltip.object
            if not item or IER.isFavorite(item) or not state.isJunk(item) then return end
            local items = recipe and recipe.items
            if not items then return end
            local footer = UTK.CONTENT and UTK.CONTENT.Footer
            local index = #items + 1
            for i = 1, #items do
                if items[i].name == footer then
                    index = i
                    break
                end
            end
            table.insert(items, index, { type = 'gap', size = 4 })
            table.insert(items, index, {
                type = 'text',
                text = l10n('Badge_Junk'),
                color = BADGE_COLOR,
                name = 'junkLine',
            })
        end)
    end

    -- QuickLoot/SharedTooltip popup line, governed by the same tooltip toggle
    local ST = I.SharedTooltip
    if ST and ST.registerLine then
        ST.registerLine({
            id = 'ier_junk_selling',
            priority = 0,
            func = function(ctx)
                if not settings.enabled or not settings.showTooltip then return nil end
                local item = ctx.item
                if item then
                    if IER.isFavorite(item) then return nil end
                    return state.isJunk(item) and l10n('Badge_Junk') or nil
                end
                local recordId = ctx.rawRecord and ctx.rawRecord.id or (ctx.record and ctx.record.id)
                if recordId and state.isJunk(recordId) then
                    return l10n('Badge_Junk')
                end
            end,
        })
    end

    -- the Junk tab shows the same columns as the All tab; the icon follows the icon pack
    -- selected in the IER settings, re-resolved at render time via iconPackRelativePath
    local allCategory = IER.getCategory('All')
    junkCategory = {
        key = 'Junk',
        name = l10n('Category_Junk'),
        icon = iconPack.getPath(D.TabIconRelative),
        iconPackRelativePath = D.TabIconRelative,
        hiddenColumns = allCategory and allCategory.hiddenColumns,
        filter = function(item)
            return settings.enabled and settings.showTab
                and not IER.isFavorite(item)
                and state.isJunk(item)
        end,
    }

    syncCategory()

    -- Sell Junk button in the barter window's info bar plus auto-queue on barter open
    IER.patchMode(IER.Modes.Barter, {
        id = 'ier_junk_selling',
        lifecycle = {
            onOpened = function(handler, arg)
                if handler.role ~= 'Trade' then return end
                if not settings.enabled or not settings.autoQueue then return end
                -- simulation timers never advance while dialogue pauses the world, so
                -- the queue is applied from onFrame instead; the paired Inventory
                -- window needs two frames to finish building its rows
                pendingAutoQueueFrames = 2
            end,
        },
        roles = {
            Trade = {
                infoBar = {
                    add = { {
                        id = 'ier_junk_selling',
                        before = 'barterCancel',
                        create = function(handler)
                            local theme = Toolkit.getTheme()
                            local sz = handler.infoBar:getHeight()
                            btn = Toolkit.Components.textButton {
                                name = 'ier_junk_sell_button',
                                text = l10n('Button_SellJunk'),
                                style = theme.IntRe and 'empty' or 'thin',
                                size = v2(1, 1) * sz,
                                onClick = function()
                                    sellJunk()
                                end,
                            }
                            return function()
                                if not btn then return nil end
                                return btn.element
                            end
                        end,
                        cleanup = function()
                            if not btn then return end
                            Toolkit.queueDestroy(btn.element)
                            btn = nil
                        end,
                    } },
                },
            },
        },
    })

    for _, section in pairs(sections) do
        section:subscribe(async:callback(onSettingsChanged))
    end
end

local registered = false
local function ensureBridge()
    if registered then return end
    -- interfaces appear once their scripts load; re-read until the IER side is present
    if not IER then IER = I.InventoryExtenderRedone end
    if not IER or not IER.registerRowBadge or not IER.registerCategory then return end
    bridge()
    registered = true
end

return {
    engineHandlers = {
        onLoad = function(data)
            state.onLoad(data)
        end,
        onSave = function()
            return state.onSave()
        end,
        onFrame = function()
            ensureBridge()
            if pendingAutoQueueFrames > 0 then
                pendingAutoQueueFrames = pendingAutoQueueFrames - 1
                if pendingAutoQueueFrames == 0 and IER.getWindow('Trade') then
                    sellJunk()
                end
            end
        end,
        onKeyPress = function(key)
            if bindMatches(settings.markBinds, key, Device.Keyboard) then
                toggleMark()
            elseif bindMatches(settings.sellBinds, key, Device.Keyboard) then
                sellJunk()
            end
        end,
        onControllerButtonPress = function(event)
            if bindMatches(settings.markBinds, event, Device.Controller) then
                toggleMark()
            elseif bindMatches(settings.sellBinds, event, Device.Controller) then
                sellJunk()
            end
        end,
    },
}
