-- Tracker: a listed boss dies -> alert (unless you already looted its Real today, or you're at the cap);
-- its loot opens -> is the Real in it?; the Real is picked up -> claimed until the daily reset.
--
-- Boss deaths come from the combat log (UNIT_DIED with the boss's NPC ID in its GUID). The Real is a currency
-- slot in the boss's loot (GetLootSlotType = currency, currency ID 3469); GetLootSourceInfo says which corpse
-- it came from. A pickup is LOOT_SLOT_CLEARED on that slot, or CURRENCY_DISPLAY_UPDATE for 3469 (auto loot).
-- A boss's loot without a Real in it means you already got it today (or can't get it): no more alerts for it.
local _, ns = ...
local log = ns.Logger("Tracker")

local pending = {}        -- [encounter key] = { boss, guids = { [guid] = true }, at = time(), inLoot = false }
local realSlots = {}      -- [loot slot] = { key, qty, guid } for the open loot window
local lootGuids = {}      -- source GUIDs of the open loot window
local deadNames = {}      -- [guid] = name: recent creature deaths, to name a boss learned from its loot
local lastClaimAt = 0     -- GetTime() of the last claim by slot (so the currency event doesn't count it twice)
local capWarned = false

function ns.Pending() return pending end

local function PendingList()
    local list = {}
    for _, p in pairs(pending) do list[#list + 1] = p end
    table.sort(list, function(a, b) return a.at < b.at end)
    return list
end
ns.PendingList = PendingList

local function Changed() ns.Fire("PENDING", PendingList()) end

local function Done(key, how, reals)
    local p = pending[key]
    pending[key] = nil
    ns.Claim(key, how, reals)
    Changed()
    return p
end

---------------------------------------------------------------------------
-- Boss deaths
---------------------------------------------------------------------------
local function OnBossDied(boss, guid, name)
    local claimed = ns.Claimed(boss.key)
    if claimed then
        log.info("%s died: already %s today, no alert", boss.name, claimed.how == "none" and "seen without a Real" or "looted")
        return
    end
    local atCap, have, cap = ns.AtCap()
    if atCap then
        log.info("%s died: at the cap (%d/%d), no alert", boss.name, have, cap)
        if not capWarned then
            capWarned = true
            ns.Print("|cffff6060%s died, but you're at the cap (%d/%d Reals): a Real would be lost. Spend some at Pix Xizzix in Booty Bay.|r",
                boss.name, have, cap)
        end
        return
    end
    local p = pending[boss.key]
    if not p then
        p = { boss = boss, guids = {}, at = time() }
        pending[boss.key] = p
    end
    p.guids[guid] = true
    log.info("%s died (%s, NPC %s): %d Real(s) to loot", boss.name, tostring(name), tostring(ns.NpcID(guid)), boss.reals)
    Changed()
    ns.Fire("BOSS_DOWN", p)
end

ns.On("COMBAT_LOG_EVENT_UNFILTERED", function()
    local _, sub, _, _, _, _, _, destGUID, destName = CombatLogGetCurrentEventInfo()
    if sub ~= "UNIT_DIED" and sub ~= "PARTY_KILL" then return end
    local npcID = ns.NpcID(destGUID)
    if not npcID then return end
    deadNames[destGUID] = destName
    local boss = ns.ByNpc[npcID]
    if boss and not (pending[boss.key] and pending[boss.key].guids[destGUID]) then OnBossDied(boss, destGUID, destName) end
end)

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
local CURRENCY_SLOT = (Enum and Enum.LootSlotType and Enum.LootSlotType.Currency) or LOOT_SLOT_CURRENCY or 3

local function IsReal(slot)
    if GetLootSlotType(slot) ~= CURRENCY_SLOT then return false end
    local _, name, qty, currencyID = GetLootSlotInfo(slot)
    if currencyID == ns.CURRENCY or (name and name:find("Undermine Real", 1, true)) then return true, qty or 1 end
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    if link and link:find("currency:" .. ns.CURRENCY, 1, true) then return true, qty or 1 end
    return false
end

local function Sources(slot)
    if not GetLootSourceInfo then return {} end
    local out, info = {}, { GetLootSourceInfo(slot) }
    for i = 1, #info, 2 do if type(info[i]) == "string" then out[#out + 1] = info[i] end end
    return out
end

local function ScanLoot()
    wipe(realSlots); wipe(lootGuids)
    local n = GetNumLootItems() or 0
    for slot = 1, n do
        local srcs = Sources(slot)
        for _, g in ipairs(srcs) do lootGuids[g] = true end
        local real, qty = IsReal(slot)
        if real then
            local guid = srcs[1]
            local npcID = ns.NpcID(guid)
            local boss = npcID and ns.ByNpc[npcID]
            if not boss and npcID then boss = ns.Learn(npcID, deadNames[guid] or ("NPC " .. npcID), qty) end
            realSlots[slot] = { key = boss and boss.key, qty = qty, guid = guid, boss = boss }
            log.info("Loot slot %d: %d Real(s) from %s", slot, qty, boss and boss.name or tostring(guid))
        end
    end
    -- Pending bosses whose corpse is in this loot: Real here, or not?
    for key, p in pairs(pending) do
        local inThis = false
        for g in pairs(p.guids) do if lootGuids[g] then inThis = true end end
        if inThis then
            local found = false
            for _, r in pairs(realSlots) do if r.key == key then found = true end end
            if found then
                p.inLoot = true
            elseif #p.boss.npcs == 1 or p.boss.learned then
                -- One-NPC boss, its loot, no Real: you got it earlier today (or can't get it). Stop nagging.
                log.info("%s's loot has no Real: already claimed today or not eligible", p.boss.name)
                ns.Print("No Real in %s's loot for you: already looted today (or not for you). It won't alert again until the daily reset.",
                    p.boss.name)
                Done(key, "none", 0)
            end
        end
    end
    Changed()
end

local scanned = false
ns.On("LOOT_READY", function() scanned = true; ScanLoot() end)
ns.On("LOOT_OPENED", function() if not scanned then ScanLoot() end end)
ns.On("LOOT_CLOSED", function()
    scanned = false
    wipe(realSlots); wipe(lootGuids)
    for _, p in pairs(pending) do p.inLoot = false end
    Changed()
end)

ns.On("LOOT_SLOT_CLEARED", function(_, slot)
    local r = realSlots[slot]
    if not r then return end
    realSlots[slot] = nil
    lastClaimAt = GetTime()
    -- The currency event may have come first and claimed it already.
    if r.key and (pending[r.key] or not ns.Claimed(r.key)) then
        local p = Done(r.key, "looted", r.qty)
        ns.Fire("LOOTED", p and p.boss or r.boss, r.qty)
    end
end)

-- Auto loot, or a pickup the slot event missed: the currency itself went up.
ns.On("CURRENCY_DISPLAY_UPDATE", function(_, currencyID, quantity, change)
    if currencyID ~= ns.CURRENCY or not change or change <= 0 then return end
    log.info("Reals +%d (now %s)", change, tostring(quantity))
    if GetTime() - lastClaimAt < 2 then return end
    -- Whose? A boss whose Real is in the open loot, else the oldest pending boss.
    local key
    for _, r in pairs(realSlots) do key = key or r.key end
    if not key then
        local list = PendingList()
        key = list[1] and list[1].boss.key
    end
    if key and pending[key] then
        local p = Done(key, "looted", change)
        ns.Fire("LOOTED", p.boss, change)
    end
end)

---------------------------------------------------------------------------
-- Leaving with Reals on the floor; entering a dungeon
---------------------------------------------------------------------------
local lastInstance = nil
local function OnZone()
    local inInstance = IsInInstance()
    local instance = inInstance and select(8, GetInstanceInfo()) or nil
    if instance == lastInstance then return end
    local left = PendingList()
    if #left > 0 then
        local names = {}
        for _, p in ipairs(left) do names[#names + 1] = p.boss.name end
        log.warn("Left the instance with unlooted Reals: %s", table.concat(names, ", "))
        ns.Print("|cffff6060You left without looting the Real from: %s.|r", table.concat(names, ", "))
        wipe(pending)
        Changed()
    end
    lastInstance = instance
    capWarned = false
    if not inInstance then return end
    local here, name = ns.HereDungeons()
    if #here == 0 then return end
    local bosses, reals, total = ns.Remaining(here)
    log.info("Entered %s: %d of %d Real bosses left today (%d Reals)", tostring(name), bosses, total, reals)
    if ns.db.settings.enterSummary then
        if bosses == 0 then
            ns.Print("You've looted every Real in %s today. Next reset in %s.", name, ns.Duration(ns.SecondsToReset()))
        else
            local have, cap = ns.Currency()
            ns.Print("%d Reals to loot in %s today (%d of %d bosses). You have %d%s. /reals lists them.", reals, name, bosses, total,
                have, cap and ("/" .. cap) or "")
        end
    end
end
ns.On("PLAYER_ENTERING_WORLD", function() ns.After(1, "ZoneCheck", OnZone) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() ns.After(1, "ZoneCheck", OnZone) end)

-- Test: a fake boss down (no claim is recorded).
function ns.TestAlert()
    local boss = { key = "test", name = "Emperor Dagran Thaurissan (test)", reals = 2, npcs = { 0 }, dungeon = "Blackrock Depths" }
    pending.test = { boss = boss, guids = {}, at = time(), test = true }
    Changed()
    ns.Fire("BOSS_DOWN", pending.test)
end
function ns.ClearPending(key)
    if key then pending[key] = nil else wipe(pending) end
    Changed()
end
