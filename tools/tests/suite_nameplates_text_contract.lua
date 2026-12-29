local root = assert(arg[1])
local secret = {}
NamePlateSetupOptions = {}
local private = { NS = { NameplateStyle = {}, Safety = { IsForbidden = function() return false end } }, Suite = {
    Public = function(value) return not rawequal(value, secret) end,
    Finite = function(value) return type(value) == "number" end,
    SetFont = function(region, ...) region:SetFont(...) end,
}, CanAccess = function(f) return not rawequal(f, secret) and f end }
private.NS.Finite = private.Suite.Finite
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", private.NS)
assert(loadfile(os.getenv("SUITE_NAMEPLATES_TEXT_OVERRIDE") or root .. "/MSUF_Suite_Nameplates/Text.lua"))("nameplates", private)
local Text = private.Text
local region = { path = "native", size = 10, flags = "", shadow = { 0, 0, 0, .6 }, offset = { 1, -1 }, reads = 0, writes = 0 }
function region:GetFont() self.reads = self.reads + 1; return self.path, self.size, self.flags end
function region:SetFont(path, size, flags)
    self.writes = self.writes + 1
    if self.reject then return false end
    self.path, self.size, self.flags = path, size, flags or ""
end
function region:SetTextHeight(height) self.textHeight = height end
function region:GetShadowColor() return unpack(self.shadow) end
function region:GetShadowOffset() return unpack(self.offset) end
function region:SetShadowColor(...) self.shadow = { ... } end
function region:SetShadowOffset(...) self.offset = { ... } end
local style = { enabled = true, flags = "", shadow = false }
local function Apply(size, reads, writes)
    region.reads, region.writes = 0, 0
    Text.Apply(region, style, size or 0)
    assert(region.reads == reads and region.writes == writes,
        "font apply: GetFont=" .. region.reads .. ", SetFont=" .. region.writes .. "; expected " .. reads .. ", " .. writes)
end
Apply(0, 1, 0)
Apply(0, 1, 0)
Apply(12, 2, 1)
assert(region.textHeight == 12, "a new size left Blizzard's text height drawn")
Apply(12, 1, 0)
-- Blizzard resets a pooled region: capture its latest font and shadow.
region.path, region.size, region.flags, region.shadow = "locale", 11, "SLUG", { .1, .2, .3, .8 }
Apply(12, 2, 1)
assert(Text.originals[region][1] == "locale" and Text.originals[region][2] == 11 and Text.originals[region][3] == "SLUG")
Apply(12, 1, 0)
Text.Restore(region)
assert(region.path == "locale" and region.size == 11 and region.flags == "SLUG" and region.shadow[4] == .8
    and region.textHeight == 11, "restore lost Blizzard's recaptured font/shadow or text height")
region.path, region.size, region.flags = "pooled", 9, ""
Apply(0, 1, 0)
assert(Text.originals[region][1] == "pooled" and not Text.originals[region].restored, "pool reuse skipped recapture")
style.shadow = true
Apply(0, 1, 0)
assert(region.shadow[4] == 1, "shadow-only change was skipped")
region.shadow[4] = .5
Text.Invalidate(region)
Apply(0, 1, 0)
assert(region.shadow[4] == 1, "Blizzard shadow invalidation was skipped")
region.reject = true
Apply(15, 2, 1)
assert(Text.originals[region].appliedSize == 9, "failed SetFont cached the requested size")
region.reject = false
Apply(15, 2, 1)
style.enabled = false
Apply(0, 0, 1)
assert(region.size == 9, "disabled style did not restore the native font")
style.enabled, region.path = true, secret
Apply(0, 1, 0)
assert(rawequal(region.path, secret), "restricted font was written")
region.path = "native"
region.color, region.colorWrites = { .2, .3, .4, .5 }, 0
function region:GetTextColor() return unpack(self.color) end
function region:SetTextColor(...)
    self.color, self.colorWrites = { ... }, self.colorWrites + 1
end
style.color = { r = .7, g = .8, b = .9, a = .75 }
Text.Apply(region, style, 12, true)
assert(region.color[1] == .7 and region.color[4] == .75, "shared text color and opacity were ignored")
local colorWrites = region.colorWrites
for _ = 1, 1000 do Text.Apply(region, style, 12, true) end
assert(region.colorWrites == colorWrites, "steady text repaint repeated shared color writes")
Text.Restore(region)
assert(region.color[1] == .2 and region.color[4] == .5, "shared color release lost the native text color")
-- Blizzard changes the drawn height independently of GetFont and only resets the cast text height.
private.Suite.FontRevision = 1
NamePlateSetupOptions = { healthBarFontHeight = 12, castBarFontHeight = 10 }
region.path, region.size, region.flags = "blizzard", 9, ""
style.enabled, style.font = true, "suite"
Text.Apply(region, style, 14, nil, 12)
NamePlateSetupOptions.healthBarFontHeight = 17
region.path, region.size, region.textHeight = "blizzard", 9, 17
Text.Invalidate(region)
Text.Apply(region, style, 0, nil, 17)
assert(region.size == 17 and region.textHeight == 17, "size zero ignored the client's drawn height")
Text.Restore(region)
assert(region.size == 9 and region.textHeight == 17, "font restore discarded Blizzard's independent text height")
Text.Apply(region, style, 16, nil, 10)
region.textHeight = 10
Text.Invalidate(region, true)
Text.Apply(region, style, 16, nil, 10)
assert(region.textHeight == 16, "ApplyFrameOptions reset the spell name's drawn height")
region.size, region.textHeight = 10, 10
Text.Invalidate(region, true)
Text.Apply(region, style, 16, nil, 10)
Text.Restore(region)
assert(region.path == "blizzard" and region.size == 9 and region.textHeight == 10, "Suite font survived a cast height reset")
-- The result after SetFont has its own visibility and can differ from the request.
for _, grouped in ipairs({ true, false }) do
    local triples = 0
    private.NS.HasSecretValues = grouped and function(...)
        if select("#", ...) == 3 then triples = triples + 1 end
        for i = 1, select("#", ...) do
            if rawequal(select(i, ...), secret) then return true end
        end
        return false
    end or nil
    assert(loadfile(os.getenv("SUITE_NAMEPLATES_TEXT_OVERRIDE") or root .. "/MSUF_Suite_Nameplates/Text.lua"))("nameplates", private)
    local text, read = private.Text, region.GetFont
    local blocked
    function region:GetFont()
        local path, size, flags = read(self)
        if self.reads == 2 then
            if blocked == 1 then return secret, size, flags end
            if blocked == 2 then return path, secret, flags end
            if blocked == 3 then return path, size, secret end
            if blocked == 4 then return path, math.huge, flags end
            if blocked == 5 then return path, 0 / 0, flags end
            if blocked == 6 then return path, nil, flags end
            if blocked == 7 then return path, "16", flags end
        end
        return path, size, flags
    end
    for i = 0, 7 do
        region.reads, triples, blocked = 0, 0, i
        text.Apply(region, style, 16)
        assert(triples == (grouped and 2 or 0), "check each GetFont tuple once, including the result after SetFont")
        local record = text.originals[region]
        assert(record.reqFace == (i == 0 and "suite" or false), "cached an unreadable font result")
        assert(record.appliedSize == (i == 0 and 16 or 9), "an unreadable result replaced the captured size")
        text.Restore(region)
        assert(region.path == "blizzard" and region.size == 9, "font round trip lost the native face")
    end
    region.GetFont = read
end
print("Suite nameplate text: one no-write GetFont; native resets, pool reuse, failed writes, shadows and restoration passed")
