---@omw-context menu

local I = require 'openmw.interfaces'
local input = require 'openmw.input'
local D = require('scripts.ier_junk_selling.config.defaults')
local Device = require 'scripts.UIToolkit.config.defaults'.Device
local KEY = input.KEY

I.Settings.registerPage {
    key = D.PageKey,
    l10n = D.L10N,
    name = 'PageName',
    description = 'PageDesc',
}

I.Settings.registerGroup {
    key = D.Section.General,
    page = D.PageKey,
    l10n = D.L10N,
    name = 'GroupGeneral',
    description = 'GroupGeneralDesc',
    order = 0,
    permanentStorage = true,
    settings = {
        {
            key = 'b_EnableMod',
            renderer = 'checkbox',
            name = 'SettingEnabled',
            description = 'SettingEnabledDesc',
            default = true,
        },
    },
}

I.Settings.registerGroup {
    key = D.Section.Mark,
    page = D.PageKey,
    l10n = D.L10N,
    name = 'GroupMark',
    description = 'GroupMarkDesc',
    order = 1,
    permanentStorage = true,
    settings = {
        {
            key = 'c_MarkJunk',
            renderer = 'UIToolkit/BindCustom',
            name = 'SettingMarkKey',
            description = 'SettingMarkKeyDesc',
            default = {
                { device = Device.Keyboard, code = KEY.J },
            },
        },
        {
            key = 'c_SellJunk',
            renderer = 'UIToolkit/BindCustom',
            name = 'SettingSellKey',
            description = 'SettingSellKeyDesc',
            default = {
                { device = Device.Keyboard, code = KEY.X },
            },
        },
        {
            key = 'b_ProtectQuestItems',
            renderer = 'checkbox',
            name = 'SettingProtectQuest',
            description = 'SettingProtectQuestDesc',
            default = false,
        },
    },
}

I.Settings.registerGroup {
    key = D.Section.Display,
    page = D.PageKey,
    l10n = D.L10N,
    name = 'GroupDisplay',
    description = 'GroupDisplayDesc',
    order = 2,
    permanentStorage = true,
    settings = {
        {
            key = 'b_ShowJunkTab',
            renderer = 'checkbox',
            name = 'SettingShowTab',
            description = 'SettingShowTabDesc',
            default = true,
        },
        {
            key = 'b_ShowRowBadge',
            renderer = 'checkbox',
            name = 'SettingShowBadge',
            description = 'SettingShowBadgeDesc',
            default = true,
        },
        {
            key = 'b_ShowTooltipMarker',
            renderer = 'checkbox',
            name = 'SettingShowTooltip',
            description = 'SettingShowTooltipDesc',
            default = true,
        },
    },
}

I.Settings.registerGroup {
    key = D.Section.Barter,
    page = D.PageKey,
    l10n = D.L10N,
    name = 'GroupBarter',
    description = 'GroupBarterDesc',
    order = 3,
    permanentStorage = true,
    settings = {
        {
            key = 'b_AutoQueueOnOpen',
            renderer = 'checkbox',
            name = 'SettingAutoQueue',
            description = 'SettingAutoQueueDesc',
            default = false,
        },
        {
            key = 's_PackingMode',
            renderer = 'select',
            name = 'SettingPacking',
            description = 'SettingPackingDesc',
            default = 'Packing_Smart',
            argument = {
                l10n = D.L10N,
                items = D.PackingMode,
            },
        },
        {
            key = 'i_SmartPriceThreshold',
            renderer = 'UIToolkit/Slider',
            name = 'SettingSmartPrice',
            description = 'SettingSmartPriceDesc',
            default = D.SmartPrice.default,
            ---@type UIToolkit.SettingRenderer.Slider
            argument = {
                min = D.SmartPrice.min,
                max = D.SmartPrice.max,
                default = D.SmartPrice.default,
                integer = true,
                step = D.SmartPrice.step,
            },
        },
        {
            key = 'i_SmartGoldPercentThreshold',
            renderer = 'UIToolkit/Slider',
            name = 'SettingSmartPercent',
            description = 'SettingSmartPercentDesc',
            default = D.SmartPercent.default,
            ---@type UIToolkit.SettingRenderer.Slider
            argument = {
                min = D.SmartPercent.min,
                max = D.SmartPercent.max,
                default = D.SmartPercent.default,
                integer = true,
                step = D.SmartPercent.step,
            },
        },
    },
}
