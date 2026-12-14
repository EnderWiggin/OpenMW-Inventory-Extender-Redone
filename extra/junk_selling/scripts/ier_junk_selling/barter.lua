---@omw-context player

-- Queueing marked items into the current barter offer, with the merchant's remaining gold
-- as the budget and three packing strategies deciding which items fit.

local types = require 'openmw.types'
local util = require 'openmw.util'
local self = require 'openmw.self'
local I = require 'openmw.interfaces'

local D = require('scripts.ier_junk_selling.config.defaults')
local state = require('scripts.ier_junk_selling.state')
local barterUtils = require('scripts.InventoryExtenderRedone.util.barter')
local Helpers = require('scripts.InventoryExtenderRedone.util.helpers')
local L = require('scripts.InventoryExtenderRedone.util.logger').get 'JunkSelling'

---@class IERJunk.Settings
---@field enabled boolean
---@field markBinds UIToolkit.SettingRenderer.CustomBind?
---@field sellBinds UIToolkit.SettingRenderer.CustomBind?
---@field protectQuestItems boolean
---@field showTab boolean
---@field showBadge boolean
---@field showTooltip boolean
---@field autoQueue boolean
---@field packing string
---@field smartPrice number
---@field smartPct number

---@param settings IERJunk.Settings cached live-subscribed settings of the mod
---@return number queuedCount units added to the sell side
---@return number queuedGold their predicted contribution to the offer
local sellJunk = function(settings)
    local IER = I.InventoryExtenderRedone
    if not IER then return 0, 0 end
    local ctx = IER.getContext()
    if not ctx then return 0, 0 end

    -- pricing owns the barter gold pool and prices the queue; party holds the sold items
    local pricing, party = barterUtils.resolvePartner(ctx)
    if not pricing then return 0, 0 end

    local merchantGold = pricing.type.getBarterGold(pricing) or 0
    local balance = ctx.barterState.currentBalance or 0
    local budget = math.max(0, merchantGold - balance)

    local selling = ctx.barterState.selling
    local protectQuest = settings.protectQuestItems
    local QIM = protectQuest and I.QuestItemMarker

    -- candidates are the sell-side rows of the open Inventory window, not inventory
    -- objects: queueSell consumes rows, and iterating rows keeps two stacks of the
    -- same record distinct, which a record-keyed row lookup cannot; the rows have
    -- already passed the window's filters (service list, gold/key refusal), so
    -- service-changing mods are respected through them
    local invWindow = IER.getWindow('Inventory')
    local rows = invWindow and invWindow.mode == IER.Modes.Barter
        and invWindow.table and invWindow.table.filteredItems
    local candidates = {}
    if rows then
        for _, row in ipairs(rows) do
            local item = row.item
            if item and not row.isBartered and not row.isDisabled()
                and state.isJunk(item)
                and not IER.isFavorite(item)
                and not Helpers.isGold(item)
                and not Helpers.isItemEquipped(item, party)
                and not (QIM and QIM.isQuestItem and QIM.isQuestItem(item))
            then
                local alreadyQueued = selling[item.id] and selling[item.id].count or 0
                local available = row.getCount() - alreadyQueued
                if available > 0 then
                    local weight = item.type.record(item).weight or 0
                    local unitPrice = barterUtils.getSellOffer(item, 1, pricing, ctx) or 0
                    table.insert(candidates, {
                        item = item,
                        row = row,
                        available = available,
                        alreadyQueued = alreadyQueued,
                        weight = weight,
                        unitPrice = unitPrice,
                        ratio = unitPrice > 0 and weight / unitPrice or weight * 1000,
                    })
                end
            end
        end
    end

    if #candidates == 0 then return 0, 0 end

    local queuedCount, queuedGold = 0, 0

    -- the offer contribution of n more units on top of what is already queued
    local function stackOffer(c, n)
        local full = barterUtils.getSellOffer(c.item, c.alreadyQueued + n, pricing, ctx) or 0
        local base = barterUtils.getSellOffer(c.item, c.alreadyQueued, pricing, ctx) or 0
        return full - base
    end

    -- add as many units of the candidate as fit the remaining budget, binary-searching the
    -- count because the per-unit price is not linear in the stack size
    local function packCandidate(c)
        if budget <= 0 or c.available <= 0 then return end
        local n, gold = 0, 0
        local all = stackOffer(c, c.available)
        if all <= budget then
            n = c.available
            gold = all
        else
            local low, high = 1, c.available
            while low <= high do
                local mid = math.floor((low + high) / 2)
                local g = stackOffer(c, mid)
                if g <= budget then
                    n = mid
                    gold = g
                    low = mid + 1
                else
                    high = mid - 1
                end
            end
        end
        if n > 0 then
            budget = budget - gold
            queuedCount = queuedCount + n
            queuedGold = queuedGold + gold
            c.available = c.available - n
            IER.Barter.queueSell(c.row, n)
        end
    end

    local function byRatio(a, b)
        if math.abs(a.ratio - b.ratio) > 0.001 then return a.ratio > b.ratio end
        return a.weight > b.weight
    end

    local mode = settings.packing or 'Packing_Smart'
    if mode == 'Packing_Weight' then
        -- Encumbrance: worst weight-per-gold first, freeing carry weight
        table.sort(candidates, byRatio)
        for _, c in ipairs(candidates) do
            if budget <= 0 then break end
            packCandidate(c)
        end
    elseif mode == 'Packing_Gold' then
        -- Gold: exact subset-sum knapsack maximizing the gold drained from the merchant,
        -- tie-broken toward high-value items; the DP is bounded, big budgets fall back to
        -- a unit-price-descending greedy pass
        local totalGold = 0
        for _, c in ipairs(candidates) do
            c.totalGold = stackOffer(c, c.available)
            totalGold = totalGold + c.totalGold
        end
        if totalGold <= budget then
            for _, c in ipairs(candidates) do
                if budget <= 0 then break end
                packCandidate(c)
            end
        elseif budget <= 10000 then
            local B = math.floor(budget)
            local chunks = {}
            for _, c in ipairs(candidates) do
                if c.totalGold > 0 and c.available > 0 then
                    local rem = c.available
                    local taken = 0
                    local k = 1
                    while rem > 0 do
                        local take = math.min(k, rem)
                        local chunkGold = stackOffer(c, taken + take) - stackOffer(c, taken)
                        if chunkGold > 0 and chunkGold <= budget then
                            table.insert(chunks, {
                                candidate = c,
                                count = take,
                                gold = chunkGold,
                                score = c.unitPrice * c.unitPrice * take,
                            })
                            taken = taken + take
                            rem = rem - take
                            k = k * 2
                        else
                            if take > 1 then
                                local single = stackOffer(c, taken + 1) - stackOffer(c, taken)
                                if single > 0 and single <= budget then
                                    table.insert(chunks, {
                                        candidate = c,
                                        count = 1,
                                        gold = single,
                                        score = c.unitPrice * c.unitPrice,
                                    })
                                end
                            end
                            break
                        end
                    end
                end
            end

            local dp = { [0] = 0 }
            local takenByChunk = {}
            for i, chunk in ipairs(chunks) do
                local mark = {}
                for g = B, chunk.gold, -1 do
                    local prev = dp[g - chunk.gold]
                    if prev ~= nil then
                        local cand = prev + chunk.score
                        if dp[g] == nil or cand > dp[g] then
                            dp[g] = cand
                            mark[g] = true
                        end
                    end
                end
                takenByChunk[i] = mark
            end

            local best = 0
            for g = B, 1, -1 do
                if dp[g] ~= nil then
                    best = g
                    break
                end
            end

            local countsToPack = {}
            local curr = best
            for i = #chunks, 1, -1 do
                if curr <= 0 then break end
                if takenByChunk[i][curr] then
                    local ch = chunks[i]
                    countsToPack[ch.candidate] = (countsToPack[ch.candidate] or 0) + ch.count
                    curr = curr - ch.gold
                end
            end

            for _, c in ipairs(candidates) do
                local n = countsToPack[c] or 0
                if n > 0 then
                    local orig = c.available
                    c.available = n
                    packCandidate(c)
                    c.available = math.max(0, orig - n)
                end
            end
            if budget > 0 then
                for _, c in ipairs(candidates) do
                    if budget <= 0 then break end
                    if c.available > 0 then packCandidate(c) end
                end
            end
        else
            table.sort(candidates, function(a, b)
                if a.unitPrice ~= b.unitPrice then return a.unitPrice > b.unitPrice end
                return a.unitPrice * a.available > b.unitPrice * b.available
            end)
            for _, c in ipairs(candidates) do
                if budget <= 0 then break end
                packCandidate(c)
            end
        end
    else
        -- Smart: rare high-value items first ("boulders"), then the heaviest clutter fills
        -- the remaining budget ("sand")
        local priceThreshold = settings.smartPrice or D.SmartPrice.default
        local percent = (settings.smartPct or D.SmartPercent.default) / 100
        local oppThreshold = math.max(1, math.floor(merchantGold * percent))

        local opportunities = {}
        for _, c in ipairs(candidates) do
            if (c.unitPrice >= priceThreshold or c.unitPrice >= oppThreshold) and c.unitPrice <= budget then
                table.insert(opportunities, c)
            end
        end
        table.sort(opportunities, function(a, b)
            if a.unitPrice ~= b.unitPrice then return a.unitPrice > b.unitPrice end
            return a.weight > b.weight
        end)
        for _, c in ipairs(opportunities) do
            if budget <= 0 then break end
            packCandidate(c)
        end

        local rest = {}
        for _, c in ipairs(candidates) do
            if c.available > 0 then table.insert(rest, c) end
        end
        table.sort(rest, byRatio)
        for _, c in ipairs(rest) do
            if budget <= 0 then break end
            packCandidate(c)
        end
    end

    if queuedCount > 0 then
        L.info('queued junk:', queuedCount, queuedGold)
    end
    return queuedCount, queuedGold
end

return {
    sellJunk = sellJunk,
}
