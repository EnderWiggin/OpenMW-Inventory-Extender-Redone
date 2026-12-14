---@omw-context none

-- bounds feed the renderer arguments, storage defaults and descriptions

---@class IERJunk.Config.Defaults.Section
---@field General string
---@field Mark string
---@field Display string
---@field Barter string

---@class IERJunk.Config.Defaults
---@field PageKey string settings page id
---@field L10N string l10n namespace
---@field Section IERJunk.Config.Defaults.Section storage sections, one per settings group
---@field TabIconRelative string category tab icon path relative to the IER icon pack root
---@field BadgeIcon string row/grid badge icon path
---@field PackingMode string[] select-renderer l10n item keys
local M = {
    PageKey = 'ier_junk_selling',
    L10N = 'ier_junk_selling',
    Section = {
        General = 'Settings/ier_junk_selling/General',
        Mark = 'Settings/ier_junk_selling/Marking',
        Display = 'Settings/ier_junk_selling/Display',
        Barter = 'Settings/ier_junk_selling/Barter',
    },
    TabIconRelative = 'categories/junk_tab.dds',
    BadgeIcon = 'icons/ier_junk_selling/junk_badge.dds',
    PackingMode = { 'Packing_Smart', 'Packing_Weight', 'Packing_Gold' },
    SmartPrice = { default = 500, min = 0, max = 5000, step = 25 },
    SmartPercent = { default = 35, min = 1, max = 100, step = 5 },
}

return M
