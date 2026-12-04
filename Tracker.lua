-- Tracker: a listed boss dies -> alert (unless you already looted its Real today, or you're at the cap);
-- its loot opens -> is the Real in it?; the Real is picked up -> claimed until the daily reset.
--
-- Boss deaths: WoW Forever doesn't give addons the combat log (StrayPing found COMBAT_LOG_EVENT_UNFILTERED
-- missing in game, and 0.1.0 never saw a single UNIT_DIED), so the death is read from the units you can see:
-- your target, focus, mouseover, boss frames, nameplates and your group's targets. A unit whose GUID carries a
-- listed boss's NPC ID and that is dead = that boss died. Checked on UNIT_HEALTH / UNIT_FLAGS, target and
-- mouseover changes, a nameplate going away, combat ending, ENCOUNTER_END (matched by boss name), and every
-- half second inside a dungeon with Reals. In combat the client may hide unit values ("secret values"): those
-- are skipped and read again as soon as combat ends. The combat log is still used if it ever arrives. The Real is a currency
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
local deadSeen = {}       -- [guid] = true: corpses already handled, so a corpse alerts once (even after Dismiss)
local clogSeen = false    -- has the combat log ever reached us this session?

local function OnBossDied(boss, guid, name, how)
    deadSeen[guid] = true
    local claimed = ns.Claimed(boss.key)
    if claimed then
        log.info("%s died (seen via %s): already %s today, no alert", boss.name, how,
            claimed.how == "none" and "seen without a Real" or "looted")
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
    if p and p.guids[guid] then return end
    local fresh = not p
    if not p then
        p = { boss = boss, guids = {}, at = time() }
        pending[boss.key] = p
    end
    p.guids[guid] = true
    log.info("%s died (seen via %s, %s, NPC %s): %d Real(s) to loot", boss.name, how, tostring(name),
        tostring(ns.NpcID(guid)), boss.reals)
    Changed()
    if fresh then ns.Fire("BOSS_DOWN", p) end
end

-- Values the client hides from addons in combat ("secret values") count as unknown.
local function Plain(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return v
end
local function Read(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return Plain(v) end
end

-- Is this unit a dead listed boss we haven't handled yet?
local function CheckUnit(unit, how)
    local guid = Read(UnitGUID, unit)
    if type(guid) ~= "string" or deadSeen[guid] then return end
    local npcID = ns.NpcID(guid)
    local boss = npcID and ns.ByNpc[npcID]
    if not boss then return end
    if Read(UnitIsDead, unit) ~= true then return end
    OnBossDied(boss, guid, Read(UnitName, unit), how or unit)
end
ns.CheckUnit = CheckUnit

local SWEEP = { "target", "focus", "mouseover", "boss1", "boss2", "boss3", "boss4", "boss5",
    "party1target", "party2target", "party3target", "party4target" }
local function Sweep(how)
    for _, unit in ipairs(SWEEP) do CheckUnit(unit, how) end
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do CheckUnit("raid" .. i .. "target", how) end
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for i = 1, 40 do CheckUnit("nameplate" .. i, how) end
    end
end
ns.SweepUnits = Sweep

local WATCHED = { target = true, focus = true, mouseover = true }
for i = 1, 5 do WATCHED["boss" .. i] = true end
for i = 1, 4 do WATCHED["party" .. i .. "target"] = true end
local function Watched(unit)
    return type(unit) == "string" and (WATCHED[unit] or unit:find("^nameplate%d") or unit:find("^raid%d+target$"))
end

ns.On("UNIT_HEALTH", function(_, unit) if Watched(unit) then CheckUnit(unit) end end)
ns.On("UNIT_FLAGS", function(_, unit) if Watched(unit) then CheckUnit(unit) end end)
ns.On("UNIT_TARGET", function(_, unit)
    if type(unit) == "string" and unit:find("^party%d$") then CheckUnit(unit .. "target", unit .. "'s target") end
end)
ns.On("PLAYER_TARGET_CHANGED", function() CheckUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() CheckUnit("mouseover") end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) CheckUnit(unit, "nameplate") end)
ns.On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() Sweep("boss frames") end)
-- Secret values are readable again once combat ends; the boss dying usually ends it.
ns.On("PLAYER_REGEN_ENABLED", function()
    Sweep("combat end")
    ns.After(1, "RegenSweep", function() Sweep("combat end") end)
end)

-- ENCOUNTER_END(encounterID, name, difficulty, groupSize, success): bosses by name, when the client sends it.
local function Norm(name) return (tostring(name or ""):lower():gsub("[^%a]", "")) end
local ByName = {}
for _, boss in pairs(ns.ByKey) do ByName[Norm(boss.name)] = boss end
ns.On("ENCOUNTER_END", function(_, encounterID, encounterName, _, _, success)
    encounterID, encounterName, success = Plain(encounterID), Plain(encounterName), Plain(success)
    local boss = ByName[Norm(encounterName)]
    log.info("ENCOUNTER_END %s %q success=%s: %s", tostring(encounterID), tostring(encounterName), tostring(success),
        boss and ("boss " .. boss.key) or "not a Real boss")
    if not boss or (success ~= 1 and success ~= true) then return end
    local guid = "Encounter-" .. tostring(encounterID)
    if deadSeen[guid] then return end
    OnBossDied(boss, guid, encounterName, "encounter end")
end)

-- Inside a dungeon with Reals: look twice a second, in case no event says the boss died.
local ticker
local function SetTicker(on)
    if on and not ticker and C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(0.5, function() ns.SafeCall("Sweep", Sweep, "sweep") end)
        log.debug("Unit sweep on")
    elseif not on and ticker then
        ticker:Cancel()
        ticker = nil
        log.debug("Unit sweep off")
    end
end

-- The combat log, if this client ever delivers it to addons.
ns.On("COMBAT_LOG_EVENT_UNFILTERED", function()
    if not CombatLogGetCurrentEventInfo then return end
    local _, sub, _, _, _, _, _, destGUID, destName = CombatLogGetCurrentEventInfo()
    sub, destGUID = Plain(sub), Plain(destGUID)
    if not clogSeen and sub then
        clogSeen = true
        log.info("The combat log reaches addons on this client")
    end
    if sub ~= "UNIT_DIED" and sub ~= "PARTY_KILL" then return end
    local npcID = ns.NpcID(destGUID)
    if not npcID then return end
    deadNames[destGUID] = Plain(destName)
    local boss = ns.ByNpc[npcID]
    if boss and not deadSeen[destGUID] then OnBossDied(boss, destGUID, Plain(destName), "combat log") end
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
        local inThis, found = false, false
        for g in pairs(p.guids) do if lootGuids[g] then inThis = true end end
        for _, r in pairs(realSlots) do if r.key == key then found = true end end
        if found then
            p.inLoot = true
        elseif inThis then
            if #p.boss.npcs == 1 or p.boss.learned then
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
    for g in pairs(deadSeen) do if g:find("^Encounter%-") then deadSeen[g] = nil end end   -- a new run
    local here, name = {}, nil
    if inInstance then here, name = ns.HereDungeons() end
    SetTicker(#here > 0)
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
