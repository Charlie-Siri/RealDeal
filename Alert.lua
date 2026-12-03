-- Alert: a big, pulsing banner at the top of the screen while a boss's Real is still on its corpse.
-- Raid warning sound and a raid-warning line when it appears, the sound again every 20 s (3 times) while it's up
-- and the loot isn't open. "In this loot!" when the Real is in the open loot window. Goes away when you loot it
-- (a green "Looted!" for a few seconds), when the boss's loot turns out to have none for you, when you leave the
-- instance, or with Dismiss. Drag it to move it (/reals reset puts it back).
local _, ns = ...
local log = ns.Logger("Alert")

local COIN_ICON = 133784    -- Interface\Icons\INV_Misc_Coin_01, until the client gives the currency's own icon
local NAG_EVERY, NAG_TIMES = 20, 3
local frame
local nagAt, nags = 0, 0
local lootedUntil = 0

local function Sound()
    if not ns.db.settings.sound then return end
    local kit = SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959
    PlaySound(kit, "Master")
end

local function SavePosition()
    local point, _, _, x, y = frame:GetPoint(1)
    ns.db.settings.pos = { point = point, x = x, y = y }
end

local function Place()
    frame:ClearAllPoints()
    local p = ns.db.settings.pos
    if p and p.point then frame:SetPoint(p.point, UIParent, p.point, p.x, p.y)
    else frame:SetPoint("TOP", UIParent, "TOP", 0, -120) end
end

function ns.ResetAlertPosition()
    ns.db.settings.pos = nil
    if frame then Place() end
    ns.Print("Alert position reset.")
end

local function Build()
    frame = CreateFrame("Frame", "RealDealAlert", UIParent, "BackdropTemplate")
    frame:SetSize(560, 150)
    frame:SetFrameStrata("MEDIUM")   -- under the loot window, so the Real stays clickable
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition() end)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        frame:SetBackdropColor(0.08, 0.05, 0, 0.92)
        frame:SetBackdropBorderColor(1, 0.82, 0, 1)
    end

    -- Pulsing gold glow behind everything.
    frame.glow = frame:CreateTexture(nil, "BACKGROUND")
    frame.glow:SetPoint("TOPLEFT", -14, 14)
    frame.glow:SetPoint("BOTTOMRIGHT", 14, -14)
    frame.glow:SetColorTexture(1, 0.75, 0, 0.35)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetSize(84, 84)
    frame.icon:SetPoint("LEFT", 22, 4)
    frame.icon:SetTexture(COIN_ICON)

    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    frame.title:SetPoint("TOPLEFT", frame.icon, "TOPRIGHT", 18, -2)
    frame.title:SetPoint("RIGHT", -16, 0)
    frame.title:SetJustifyH("LEFT")
    local font = frame.title:GetFont()
    if font then frame.title:SetFont(font, 34, "OUTLINE") end

    frame.bosses = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    frame.bosses:SetPoint("TOPLEFT", frame.title, "BOTTOMLEFT", 0, -8)
    frame.bosses:SetPoint("RIGHT", -16, 0)
    frame.bosses:SetJustifyH("LEFT")

    frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.hint:SetPoint("TOPLEFT", frame.bosses, "BOTTOMLEFT", 0, -6)
    frame.hint:SetPoint("RIGHT", -16, 0)
    frame.hint:SetJustifyH("LEFT")

    frame.dismiss = CreateFrame("Button", "RealDealAlertDismiss", frame, "UIPanelButtonTemplate")
    frame.dismiss:SetSize(90, 22)
    frame.dismiss:SetPoint("BOTTOMRIGHT", -10, 10)
    frame.dismiss:SetText("Dismiss")
    frame.dismiss:SetScript("OnClick", function()
        log.info("Alert dismissed by hand")
        ns.ClearPending()
        frame:Hide()
    end)
    frame.dismiss:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Hide the alert")
        GameTooltip:AddLine("These bosses will alert again if they die again before you loot their Real.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.dismiss:SetScript("OnLeave", function() GameTooltip:Hide() end)

    frame:SetScript("OnUpdate", function(self)
        local t = GetTime()
        if lootedUntil > 0 then
            if t >= lootedUntil then
                lootedUntil = 0
                ns.Fire("PENDING", ns.PendingList())
            end
            self.glow:SetAlpha(0.3)
            return
        end
        self.glow:SetAlpha(0.25 + 0.35 * (0.5 + 0.5 * math.sin(t * 6)))
        if nags < NAG_TIMES and t >= nagAt then
            local inLoot = false
            for _, p in ipairs(ns.PendingList()) do inLoot = inLoot or p.inLoot end
            if not inLoot then
                nags = nags + 1
                Sound()
                log.debug("Alert nag %d", nags)
            end
            nagAt = t + NAG_EVERY
        end
    end)
    Place()
    frame:Hide()
end

local function Icon()
    local _, _, icon = ns.Currency()
    frame.icon:SetTexture(icon or COIN_ICON)
end

local function Render(list)
    if not frame then Build() end
    if lootedUntil > 0 then return end
    if #list == 0 then
        if frame:IsShown() then log.info("Alert hidden: nothing left to loot") end
        frame:Hide()
        return
    end
    Icon()
    local inLoot, reals, names = false, 0, {}
    for _, p in ipairs(list) do
        reals = reals + p.boss.reals
        inLoot = inLoot or p.inLoot
        names[#names + 1] = ("%s |cffffd100+%d|r"):format(p.boss.name, p.boss.reals)
    end
    frame.title:SetText(reals > 1 and ("LOOT YOUR %d REALS!"):format(reals) or "LOOT YOUR REAL!")
    frame.title:SetTextColor(1, 0.82, 0)
    frame.bosses:SetText(table.concat(names, "\n"))
    if inLoot then
        frame.hint:SetText("|cff40ff40It's in this loot window: click the Tarnished Undermine Real.|r")
    else
        frame.hint:SetText("Open the boss's corpse: the Real doesn't pick itself up.")
    end
    frame:SetHeight(math.max(150, 112 + #list * 18))
    frame:Show()
end

ns.Listen("PENDING", Render)

ns.Listen("BOSS_DOWN", function(p)
    if not frame then Build() end
    lootedUntil = 0
    nags, nagAt = 1, GetTime() + NAG_EVERY
    Render(ns.PendingList())
    Sound()
    local msg = ("Loot your Real: %s!"):format(p.boss.name)
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.82, b = 0 })
    end
    if FlashClientIcon then FlashClientIcon() end
    log.info("Alert shown: %s", p.boss.name)
end)

ns.Listen("LOOTED", function(boss, qty)
    if not frame then Build() end
    local have, cap = ns.Currency()
    log.info("Looted %d Real(s) from %s: now %d/%s", qty or 0, boss and boss.name or "?", have, tostring(cap))
    ns.Print("Looted %d Real%s from %s. You have %d%s.", qty or 1, (qty or 1) == 1 and "" or "s", boss and boss.name or "the boss",
        have, cap and ("/" .. cap) or "")
    Icon()
    frame.title:SetText(("REAL LOOTED! +%d"):format(qty or 1))
    frame.title:SetTextColor(0.25, 1, 0.25)
    frame.bosses:SetText(boss and boss.name or "")
    local left = #ns.PendingList()
    frame.hint:SetText(left > 0 and ("|cffffd100Still %d more boss%s to loot.|r"):format(left, left == 1 and "" or "es")
        or ("You have %d%s Reals."):format(have, cap and ("/" .. cap) or ""))
    frame:Show()
    lootedUntil = GetTime() + 3
end)
