-- Core: namespace, saved variables, events, boss lookup, today's claims, slash commands.
local addonName, ns = ...

RealDeal = ns   -- for /dump and macros
ns.name = addonName
ns.title = "Real Deal"
local log = ns.Logger("Core")

local DB_DEFAULTS = {
    version = 1,
    learned = {},          -- [npcID] = { name, dungeon, reals, at }: bosses seen dropping a Real that aren't in Data/Bosses.lua
    settings = {
        sound = true,      -- raid warning sound with the alert (and again every 20 s while it's up, 3 times)
        enterSummary = true, -- entering a dungeon: say how many bosses still have a Real for you today
        pos = nil,         -- alert position { point, x, y }
    },
}
local CHAR_DEFAULTS = {
    claims = {},           -- [encounter key] = { until = time() of the daily reset, at = time(), reals = n, how = "looted"|"none" }
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            if type(v) == "table" then target[k] = {}; ApplyDefaults(target[k], v) else target[k] = v end
        elseif type(v) == "table" and type(target[k]) == "table" then
            ApplyDefaults(target[k], v)
        end
    end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
local QUIET = { COMBAT_LOG_EVENT_UNFILTERED = true, CURRENCY_DISPLAY_UPDATE = true, ZONE_CHANGED_NEW_AREA = true }

function ns.On(event, fn)
    if not handlers[event] then
        local ok, err = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then
            log.warn("Event %s not available on this client: %s", event, tostring(err))
            return false
        end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    if not QUIET[event] then log.debug("Event %s (%s)", event, tostring((...))) end
    for i = 1, #list do ns.SafeCall("Event:" .. event, list[i], event, ...) end
end)

local listeners = {}
function ns.Listen(msg, fn) listeners[msg] = listeners[msg] or {}; table.insert(listeners[msg], fn) end
function ns.Fire(msg, ...) for _, fn in ipairs(listeners[msg] or {}) do ns.SafeCall("Msg:" .. msg, fn, ...) end end

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function StripColors(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

function ns.Print(msg, ...)
    if select("#", ...) > 0 then msg = msg:format(...) end
    print("|cffffd100Real Deal|r: " .. msg)
    log.info("Chat: %s", StripColors(msg))
end

function ns.After(delay, label, fn) C_Timer.After(delay, function() ns.SafeCall(label, fn) end) end

-- NPC ID from a creature GUID ("Creature-0-1-2-3-<npcID>-<spawn>").
function ns.NpcID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

-- Seconds until the daily reset (the same one as daily quests).
function ns.SecondsToReset()
    local s = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
    if not s or s <= 0 then s = GetQuestResetTime and GetQuestResetTime() end
    if not s or s <= 0 then s = 86400 end
    return s
end

function ns.Duration(s)
    s = math.max(0, math.floor(s))
    if s >= 3600 then return ("%dh %02dm"):format(math.floor(s / 3600), math.floor(s / 60) % 60) end
    return ("%dm"):format(math.max(1, math.floor(s / 60 + 0.5)))
end

-- Reals you have and the carry cap (nil cap = unknown).
function ns.Currency()
    local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(ns.CURRENCY)
    if not info then return 0, nil, nil end
    local cap = info.maxQuantity
    if not cap or cap <= 0 then cap = nil end
    return info.quantity or 0, cap, info.iconFileID
end

function ns.AtCap()
    local have, cap = ns.Currency()
    return cap ~= nil and have >= cap, have, cap
end

---------------------------------------------------------------------------
-- Bosses
---------------------------------------------------------------------------
ns.ByNpc, ns.ByKey = {}, {}
for _, d in ipairs(ns.Dungeons) do
    for i, b in ipairs(d.bosses) do
        local boss = { key = b[1], name = b[2], reals = b[3], npcs = b[4], dungeon = d.name }
        d.bosses[i] = boss
        ns.ByKey[boss.key] = boss
        for _, id in ipairs(boss.npcs) do ns.ByNpc[id] = boss end
    end
end

-- A boss learned from a Real seen in its loot.
local function AddLearned(npcID, info)
    if ns.ByNpc[npcID] then return ns.ByNpc[npcID] end
    local boss = { key = "npc" .. npcID, name = info.name or ("NPC " .. npcID), reals = info.reals or 1, npcs = { npcID },
        dungeon = info.dungeon or "?", learned = true }
    ns.ByKey[boss.key], ns.ByNpc[npcID] = boss, boss
    return boss
end

function ns.Learn(npcID, name, reals)
    if ns.ByNpc[npcID] then return ns.ByNpc[npcID] end
    local dungeon = GetInstanceInfo and GetInstanceInfo() or GetZoneText()
    local info = { name = name, dungeon = dungeon, reals = reals, at = time() }
    ns.db.learned[npcID] = info
    log.info("Learned a new Real boss: %s (NPC %d) in %s, %d Real(s)", tostring(name), npcID, tostring(dungeon), reals or 1)
    ns.Print("Learned a new boss that drops Reals: |cffffffff%s|r (%s). It will be on the list from now on.", tostring(name), tostring(dungeon))
    return AddLearned(npcID, info)
end

-- The dungeon groups for the current instance (LBRS and UBRS share one, so do the three Dire Maul wings).
function ns.HereDungeons()
    local inInstance = IsInInstance()
    if not inInstance then return {} end
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    local out = {}
    for _, d in ipairs(ns.Dungeons) do
        local match = false
        for _, id in ipairs(d.instanceIDs or {}) do if id == instanceID then match = true end end
        for _, n in ipairs(d.names or { d.name }) do if n == name then match = true end end
        if match then out[#out + 1] = d end
    end
    return out, name
end

---------------------------------------------------------------------------
-- Today's claims (per character, until the daily reset)
---------------------------------------------------------------------------
function ns.Claim(key, how, reals)
    local untilT = time() + ns.SecondsToReset()
    ns.char.claims[key] = { ["until"] = untilT, at = time(), reals = reals or 0, how = how }
    log.info("Claim %s: %s (%s Reals) until %s", key, how, tostring(reals), date("%Y-%m-%d %H:%M", untilT))
    ns.Fire("CLAIMS")
end

function ns.Claimed(key)
    local c = ns.char.claims[key]
    if c and c["until"] > time() then return c end
    return nil
end

local function PruneClaims()
    local now, dropped = time(), 0
    for key, c in pairs(ns.char.claims) do
        if type(c) ~= "table" or not c["until"] or c["until"] <= now then ns.char.claims[key] = nil; dropped = dropped + 1 end
    end
    if dropped > 0 then log.info("Daily reset passed: %d claims cleared", dropped) end
end

-- Still to loot today: bosses, Reals.
function ns.Remaining(dungeons)
    local bosses, reals, total = 0, 0, 0
    for _, d in ipairs(dungeons) do
        for _, b in ipairs(d.bosses) do
            total = total + 1
            if not ns.Claimed(b.key) then bosses, reals = bosses + 1, reals + b.reals end
        end
    end
    return bosses, reals, total
end

function ns.PrintStatus(all)
    PruneClaims()
    local here, instance = ns.HereDungeons()
    local list = (#here > 0 and not all) and here or ns.Dungeons
    local have, cap = ns.Currency()
    ns.Print("You have %d%s Reals. Daily reset in %s.", have, cap and ("/" .. cap) or "", ns.Duration(ns.SecondsToReset()))
    for _, d in ipairs(list) do
        local left, reals, total = ns.Remaining({ d })
        local names = {}
        for _, b in ipairs(d.bosses) do
            local c = ns.Claimed(b.key)
            local label = b.name .. (b.reals > 1 and (" x" .. b.reals) or "")
            if c then names[#names + 1] = "|cff707070" .. label .. "|r" else names[#names + 1] = "|cffffffff" .. label .. "|r" end
        end
        print(("  |cffffd100%s|r: %d of %d bosses left (%d Reals)%s"):format(d.name, left, total, reals,
            (#here > 0 and not all) and (": " .. table.concat(names, ", ")) or ""))
    end
    local learned = {}
    for _, b in pairs(ns.ByKey) do if b.learned then learned[#learned + 1] = b.name .. (ns.Claimed(b.key) and " (done)" or "") end end
    if #learned > 0 then print("  Learned: " .. table.concat(learned, ", ")) end
    if #here == 0 and not all then print("  (Gray = looted today. Inside a dungeon, /reals lists its bosses.)") end
end

---------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------
ns.On("ADDON_LOADED", function(_, name)
    if name ~= addonName then return end
    ns.InitLog()
    RealDealDB = RealDealDB or {}
    RealDealCharDB = RealDealCharDB or {}
    ApplyDefaults(RealDealDB, DB_DEFAULTS)
    ApplyDefaults(RealDealCharDB, CHAR_DEFAULTS)
    ns.db, ns.char = RealDealDB, RealDealCharDB
    for npcID, info in pairs(ns.db.learned) do AddLearned(npcID, info) end
    PruneClaims()
    local bosses = 0
    for _ in pairs(ns.ByNpc) do bosses = bosses + 1 end
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    log.info("Loaded %s %s: %d boss NPCs (%d learned), %d claims today, client %s", addonName,
        tostring(getMeta and getMeta(addonName, "Version") or "?"), bosses, ns.CountKeys(ns.db.learned),
        ns.CountKeys(ns.char.claims), tostring((GetBuildInfo())))
    ns.Fire("LOADED")
end)
ns.On("PLAYER_LOGIN", function()
    local have, cap = ns.Currency()
    log.info("Login: %s, %d/%s Reals, daily reset in %s", tostring(UnitName("player")), have, tostring(cap),
        ns.Duration(ns.SecondsToReset()))
    ns.Fire("LOGIN")
end)

function ns.CountKeys(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end

-- The daily reset passes while you play: forget yesterday's claims.
local function ResetTimer()
    local s = ns.SecondsToReset()
    ns.After(s + 5, "DailyReset", function()
        PruneClaims()
        ns.Fire("CLAIMS")
        ResetTimer()
    end)
end
ns.Listen("LOGIN", ResetTimer)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_REALDEAL1, SLASH_REALDEAL2 = "/reals", "/realdeal"
SlashCmdList.REALDEAL = function(msg)
    ns.SafeCall("Slash", function()
        local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
        cmd = cmd:lower()
        log.info("Command: /reals %s", msg or "")
        if cmd == "" or cmd == "today" then
            ns.PrintStatus(false)
        elseif cmd == "all" then
            ns.PrintStatus(true)
        elseif cmd == "test" then
            ns.TestAlert()
        elseif cmd == "sound" then
            local s = ns.db.settings
            if rest == "on" then s.sound = true elseif rest == "off" then s.sound = false else s.sound = not s.sound end
            ns.Print("Alert sound: %s.", s.sound and "on" or "off")
        elseif cmd == "summary" then
            local s = ns.db.settings
            if rest == "on" then s.enterSummary = true elseif rest == "off" then s.enterSummary = false else s.enterSummary = not s.enterSummary end
            ns.Print("Summary when entering a dungeon: %s.", s.enterSummary and "on" or "off")
        elseif cmd == "forget" then
            wipe(ns.char.claims)
            ns.Fire("CLAIMS")
            ns.Print("Forgot today's looted bosses for this character: every boss alerts again until it's looted.")
        elseif cmd == "reset" then
            ns.ResetAlertPosition()
        elseif cmd == "log" then
            ns.LogCommand(rest)
        else
            ns.Print("Commands:")
            for _, line in ipairs({
                "/reals - bosses still to loot today (in a dungeon: its bosses; outside: every dungeon)",
                "/reals all - every dungeon, even inside one",
                "/reals test - show the alert",
                "/reals sound [on|off] - the alert's raid warning sound",
                "/reals summary [on|off] - entering a dungeon, say what's left there today",
                "/reals reset - put the alert back at the top of the screen (drag it to move it)",
                "/reals forget - forget today's looted bosses for this character",
                "/reals log [n] | level <debug|info|warn|error> | echo | clear",
            }) do print("  " .. line) end
        end
    end)
end
