local _, P = ...
local NS, S = P.NS, P.Suite
local IsSecret = NS.IsSecret
local IN_COMBAT = { inCombat = true }
local M = {}
local ID = "combatMovementCue"
local MAX_IDS, THROTTLE, CHECK_INTERVAL = 8, 20, 1
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local SAMPLE_SPELL = 1953 -- Blink, the menu sample

local function ParseIDs(raw)
    local ids, seen = {}, {}
    if type(raw) ~= "string" then return ids end
    for token in raw:gmatch("[^,%s;]+") do
        local id = tonumber(token)
        if S.Finite(id) and id > 0 and id < 10000000 and id == math.floor(id)
            and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
            if #ids == MAX_IDS then break end
        end
    end
    return ids
end

local CARD = { width = 230, height = 38, fill = { .07, .09, .12, .92 }, stripe = 3, line = { .86, .7, .38 } }
-- "Show": icon and text on the card, the text alone without the card, or the icon alone on a square card.
local LAYOUTS = {
    { width = CARD.width, icon = true, text = true, card = true },
    { width = CARD.width, text = true },
    { width = CARD.height, icon = true, card = true },
}

-- The card of `view`: the module itself, or the menu sample on `parent`.
local function Build(view, parent)
    local host, bg, stripe = S.QoLCard(CARD, parent)
    local icon = S.PrepareIconTexture(S.CreateTexture(host, nil, "ARTWORK"), true)
    icon:SetSize(27, 27)
    local label = S.CreateFontString(host, nil, "OVERLAY")
    host:Hide()
    view.host, view.bg, view.stripe, view.icon, view.label = host, bg, stripe, icon, label
end

local function Create(self)
    if not self.host then Build(self) end
end

local function Layout(view, layout)
    local icon, label = view.icon, view.label
    view.host:SetSize(layout.width, CARD.height)
    icon:SetShown(layout.icon == true)
    label:SetShown(layout.text == true)
    view.bg:SetShown(layout.card == true)
    view.stripe:SetShown(layout.card == true)
    icon:ClearAllPoints()
    icon:SetPoint(layout.text and "LEFT" or "CENTER", layout.text and 8 or 0, 0)
    label:ClearAllPoints()
    if layout.icon then label:SetPoint("LEFT", icon, "RIGHT", 8, 0) else label:SetPoint("LEFT", view.host, "LEFT", 8, 0) end
    label:SetPoint("RIGHT", view.host, "RIGHT", -8, 0)
    label:SetJustifyH(layout.icon and "LEFT" or "CENTER")
end

local function Paint(view, c)
    Layout(view, LAYOUTS[c.layout] or LAYOUTS[1])
    if S.QoLTextChanged(view, c) then S.QoLStyleText(view.label, c, S.ResolveFont(c.font), 13) end
    if view.sampleText then
        view.label:SetText(view.sampleText)
        view.sampleText = nil
    end
    local style = S.PaintQoLCard(ID, c, view.bg)
    S.QoLShapeCard("combat", view.host, view.bg, view.stripe)
    S.QoLShapeIcon("combat", view.host, view.icon)
    S.QoLColor(view.stripe, style.accent)
    view.label:SetTextColor(S.RGB(c.textColor ~= "" and c.textColor or style.text))
    S.QoLPulse(view.host, c.pulse)
end

local function Place(self)
    Paint(self, self.config)
    S.PlaceHost(self.host, self.config)
end

-- A spell that waits only for the global cooldown counts as ready. isActive
-- and isEnabled are NeverSecret in SpellCooldownInfo; isOnGCD can be trusted
-- only inside SPELL_UPDATE_COOLDOWN (SpellSharedDocumentation), so on a
-- movement start the cooldown without the GCD answers: none, or a readable
-- inactive one.
local function OffCooldown(id)
    local info = C_Spell.GetSpellCooldown(id)
    if IsSecret(info) or type(info) ~= "table" then return false end
    local active, enabled = info.isActive, info.isEnabled
    if IsSecret(active) or IsSecret(enabled) or enabled ~= true then return false end
    if active == false then return true end
    local real = C_Spell.GetSpellCooldownDuration(id, true)
    if not real then return true end
    if real:HasSecretValues() then return false end
    local running = real:IsActive()
    return not IsSecret(running) and running == false
end

-- IsSpellUsable and spell text may still be restricted, so silence is the
-- only safe answer when any part cannot be read publicly.
local function Ready(id)
    local known = C_SpellBook.IsSpellKnown(id)
    if not S.Public(known) or known ~= true then return nil end
    if not OffCooldown(id) then return nil end
    local usable = C_Spell.IsSpellUsable(id)
    if not S.Public(usable) or usable ~= true then return nil end
    local name = S.PublicText(C_Spell.GetSpellName(id))
    if not name then return nil end
    local icon = C_Spell.GetSpellTexture(id)
    if not S.Public(icon) then icon = nil end
    return name, icon
end

local function HideCue(self)
    if not S.editMode then self.host:Hide() end
end

-- A newer cue restarts the timeout of the one on screen.
local function Show(self, name, icon, now)
    self.lastShown = now
    self.icon:SetTexture(icon or QUESTION)
    self.label:SetText(string.format(S.Text("%s ready for movement"), name))
    self.host:Show()
    if self.config.sound then S.QoLWarningSound(self.config.soundChoice) end
    self.context:After(self.config.duration, HideCue)
end

local function StartedMoving(self)
    if not self.active or S.editMode then return end
    if self.config.combatOnly and not NS.IsCombatLocked() then return end
    local now = GetTime()
    if not S.Finite(now) then return end
    if self.lastShown and now - self.lastShown < THROTTLE then return end
    if self.lastChecked and now - self.lastChecked < CHECK_INTERVAL then return end
    self.lastChecked = now
    for i = 1, #self.ids do
        local name, icon = Ready(self.ids[i])
        if name then
            Show(self, name, icon, now)
            return
        end
    end
end

local function SyncEvent(self)
    if #self.ids > 0 then
        self.context:Event("PLAYER_STARTED_MOVING", StartedMoving, IN_COMBAT)
    else
        self.context:RemoveEvent("PLAYER_STARTED_MOVING")
    end
end

function M:Enable()
    Create(self)
    self:Refresh()
end

function M:Refresh()
    self.ids = ParseIDs(self.config.spellIDs)
    self.lastChecked = nil
    SyncEvent(self)
    Place(self)
    self.context:Cancel(HideCue)
    if S.editMode then
        self.icon:SetTexture(QUESTION)
        self.label:SetText(S.Text("Movement ability ready"))
        self.host:Show()
    else
        self.host:Hide()
    end
end

-- The context's Release drops a cue timeout still due.
function M:Disable()
    self.lastChecked = nil
    if self.host then self.host:Hide() end
end

-- Menu sample (Pages/QualityOfLife/QualityOfLifePreview.lua): Blink's cue in the current look.
local function BuildSample(view, parent)
    Build(view, parent)
    local name, icon = S.PublicText(C_Spell.GetSpellName(SAMPLE_SPELL)), C_Spell.GetSpellTexture(SAMPLE_SPELL)
    view.icon:SetTexture(S.Public(icon) and icon or QUESTION)
    view.sampleText = name and string.format(S.Text("%s ready for movement"), name) or S.Text("Movement ability ready")
end

function S.DrawMovementCuePreview(parent, config, _, viewport)
    return S.QoLCardSample(parent, "suiteMovementCuePreview", CARD, BuildSample, Paint, config, viewport)
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "combat", {
        label = "Movement cue", order = 647,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return NS.AnchorPoints[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "scale" },
        sizeKeys = { "scale" },
    })
end

S.Install(ID, M)
