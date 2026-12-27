-- Supplies bar: compact, collapsible consumable bar.
-- One 34px button per consumable kind (healing potion, food, buff food,
-- healthstone, bandage, Thistle Tea, scroll, elixir, stone), each showing the
-- best item you carry with a count badge and cooldown sweep.
--
--   Click: use that exact stack ("/use <bag> <slot>").
--   Stone button: left-click main hand, right-click off hand.
--   The little tab at the end collapses or expands the bar.
--
-- Movable when unlocked, horizontal or vertical, scalable, categories can be
-- toggled individually, empty kinds hidden by default (Settings > Features).
--
-- Secure buttons: what each one uses, and the layout, only change out of
-- combat. In combat the counts and cooldowns still update; a new pick waits
-- for combat to end. Off when the "supplies" feature is off: hidden, no events.
local _, ns = ...
local UI = ns.UI

local SB = {}
ns.SuppliesBar = SB
SB.SIZE, SB.GAP = 34, 4

local frame, toggle
local pending
SB.buttons = {}
SB.picks = {}

local function cfg() return ns.db.char.supplies end

-- Attributes for one kind (pure, for tests): { macrotext1, macrotext2 } or nil.
function SB.Actions(kind, p)
    if not p or not p.entry then return nil end
    if kind == "stone" then
        return { macrotext1 = ns.Supplies.StoneMacro(p.mh, 16), macrotext2 = ns.Supplies.StoneMacro(p.oh, 17) }
    end
    local line = ns.Supplies.UseLine(p.entry)
    return { macrotext1 = line, macrotext2 = line }
end

local function makeButton(kind)
    local b = CreateFrame("Button", "RipsAddonSupply_" .. kind, frame, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(SB.SIZE, SB.SIZE)
    UI.Backdrop(b, { 0, 0, 0, 0.7 }, UI.C.border)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.icon:SetTexture(ns.Supplies.ICONS[kind])
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.count = UI.Text(b, 11)
    UI.Font(b.count, 11, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.count:SetJustifyH("RIGHT")
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetAllPoints()
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b.kind = kind
    b:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        local p = SB.picks[kind]
        local entry = p and p.entry
        if entry and entry.link then
            GameTooltip:SetHyperlink(entry.link)
            GameTooltip:AddLine(" ")
            if kind == "stone" then
                GameTooltip:AddLine("Supplies · Left-click: main hand. Right-click: off hand.", 0.6, 0.6, 0.6, true)
            else
                GameTooltip:AddLine("Supplies · " .. ns.Supplies.LABELS[kind] .. ": click to use this stack.", 0.6, 0.6, 0.6, true)
            end
        else
            GameTooltip:SetText(ns.Supplies.LABELS[kind], 1, 0.82, 0)
            GameTooltip:AddLine("None in your bags.", 0.7, 0.7, 0.7)
        end
        if kind == "tea" then
            GameTooltip:AddLine("Thistle Tea's effect on Forever isn't published yet.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    SB.buttons[kind] = b
    return b
end

function SB.Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "RipsAddonSuppliesBar", UIParent, "BackdropTemplate")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    UI.Backdrop(frame, { 0.05, 0.05, 0.08, 0.85 }, UI.C.softBorder)
    frame:SetScript("OnDragStart", function() if not InCombatLockdown() and not cfg().locked then frame:StartMoving() end end)
    frame:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, rel, x, y = frame:GetPoint()
        cfg().point = { point, rel, x, y }
    end)
    for _, kind in ipairs(ns.Supplies.KINDS) do makeButton(kind) end
    toggle = CreateFrame("Button", nil, frame, "BackdropTemplate")
    toggle:SetSize(12, SB.SIZE)
    UI.Backdrop(toggle, { 0.15, 0.15, 0.2, 0.9 }, { 0, 0, 0, 0 })
    toggle.text = UI.Text(toggle, 11, UI.C.dim)
    toggle.text:SetPoint("CENTER")
    toggle:SetScript("OnClick", function()
        if InCombatLockdown() then ns.Print("The Supplies bar can't change in combat.") return end
        cfg().collapsed = not cfg().collapsed
        SB.Refresh()
    end)
    toggle:SetScript("OnEnter", function(s)
        GameTooltip:SetOwner(s, "ANCHOR_TOP")
        GameTooltip:SetText("Supplies bar", 1, 1, 1)
        GameTooltip:AddLine((cfg().collapsed and "Expand" or "Collapse") .. ". " .. (cfg().locked and "Unlock in Settings > Features to move it." or "Drag the bar to move it."), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", function() GameTooltip:Hide() end)
    SB.frame, SB.toggle = frame, toggle
    SB.Place()
    frame:Hide()
    return frame
end

function SB.Place()
    if not frame then return end
    frame:ClearAllPoints()
    local p = cfg().point
    if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", UIParent, "CENTER", -160, -280) end
end

function SB.ResetPosition()
    cfg().point = nil
    SB.Place()
end

-- Which kinds get a button right now (reads SB.picks).
function SB.Visible()
    local c, out = cfg(), {}
    if c.collapsed then return out end
    local show = c.show or {}
    for _, kind in ipairs(ns.Supplies.KINDS) do
        if show[kind] ~= false then
            local p = SB.picks[kind]
            if (p and p.entry) or c.keepEmpty then
                table.insert(out, { kind = kind, pick = p })
            end
        end
    end
    return out
end

-- Counts and cooldowns (safe in combat).
function SB.Update()
    if not ns.Features.On("supplies") then return end
    if not frame or not frame:IsShown() then return end
    local scan = ns.Supplies.Scan()
    for kind, b in pairs(SB.buttons) do
        local p = SB.picks[kind]
        local entry = p and p.entry
        if entry then
            local n = 0
            for _, e in ipairs(scan.byKind[kind] or {}) do
                if e.itemID == entry.itemID then n = n + (e.count or 1) end
            end
            p.count = ns.Supplies.Count(scan.byKind[kind])
            b.count:SetText(n > 1 and n or (n == 1 and "" or UI.Hex(UI.C.bad) .. "0|r"))
            if C_Container and C_Container.GetContainerItemCooldown then
                local ok, start, dur, enable = pcall(C_Container.GetContainerItemCooldown, entry.bag, entry.slot)
                if ok and type(start) == "number" and not ns.Auras.IsSecret(start) and enable ~= 0 and b.cd.SetCooldown then
                    b.cd:SetCooldown(start, dur or 0)
                end
            end
        else
            b.count:SetText("")
        end
    end
end

-- Layout, picks and show/hide (out of combat; deferred otherwise).
function SB.Refresh()
    if InCombatLockdown() then pending = true SB.Update() return end
    pending = false
    SB.Build()
    if not ns.Features.On("supplies") then
        for _, b in pairs(SB.buttons) do b:Hide() end
        frame:Hide()
        return
    end
    local c = cfg()
    frame:SetScale(math.max(0.6, math.min(2, c.scale or 1)))
    SB.picks = ns.Supplies.Picks()
    local list = SB.Visible()
    for _, b in pairs(SB.buttons) do b:Hide() end
    local step = SB.SIZE + SB.GAP
    for i, v in ipairs(list) do
        local b = SB.buttons[v.kind]
        local p = v.pick
        b:ClearAllPoints()
        if c.vertical then b:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4 - (i - 1) * step)
        else b:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 + (i - 1) * step, -4) end
        local a = SB.Actions(v.kind, p)
        if a then
            b:SetAttribute("type", "macro")
            b:SetAttribute("macrotext1", a.macrotext1)
            b:SetAttribute("macrotext2", a.macrotext2)
            local icon
            if p and p.entry and C_Item and C_Item.GetItemIconByID then
                local ok, tex = pcall(C_Item.GetItemIconByID, p.entry.itemID)
                if ok and tex then icon = tex end
            end
            b.icon:SetTexture(icon or ns.Supplies.ICONS[v.kind])
            b.icon:SetDesaturated(false)
        else
            b:SetAttribute("type", nil)
            b:SetAttribute("macrotext1", nil)
            b:SetAttribute("macrotext2", nil)
            b.icon:SetTexture(ns.Supplies.ICONS[v.kind])
            b.icon:SetDesaturated(true)
        end
        b:Show()
    end
    local n = #list
    toggle:ClearAllPoints()
    toggle.text:SetText(c.collapsed and "+" or "-")
    if c.vertical then
        toggle:SetSize(SB.SIZE, 12)
        toggle:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4 - n * step)
        frame:SetSize(SB.SIZE + 8, n * step + 12 + 8)
    else
        toggle:SetSize(12, SB.SIZE)
        toggle:SetPoint("TOPLEFT", frame, "TOPLEFT", 4 + n * step, -4)
        frame:SetSize(n * step + 12 + 8, SB.SIZE + 8)
    end
    frame:Show()
    SB.Update()
    return list
end

function SB.Shown()
    local out = {}
    if not frame or not frame:IsShown() then return out end
    for _, v in ipairs(SB.Visible()) do out[v.kind] = true end
    return out
end

ns.On("WOW_PLAYER_REGEN_ENABLED", function() if pending then SB.Refresh() end end)
