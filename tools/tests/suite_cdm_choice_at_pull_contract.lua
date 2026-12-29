-- A per-spell choice saved in the frame a fight starts: the flush that applies it runs under lockdown, where the resolve lands
-- frames later (ResolveStages.lua). The icon must take the choice when the build lands, at once or after a short pull.
-- Real controller, resolver and icons, on both clients.
local root = assert(arg[1], "suite root required")
local support = dofile(root .. "/tools/tests/suite_bh3_state_support.lua")

local CHECKS = [=[
do (function()
    local config = S.Config(ID)
    config.captured, config.defaultsVersion = true, Suite.CDM.DEFAULTS_VERSION
    module.config, module.context, module.active = config, S.NewContext(ID), true
    module:Enable()
    S.states[ID].active = true
    Run(3)
    local form = 0
    GetShapeshiftForm = function() return form end
    GetShapeshiftFormInfo = function() return 1, true, true, 768 end
    local function Frames(count) for _ = 1, count do Run(.016) end end
    -- Runs one frame's work alone (Run settles everything that is due): until the staged build has begun.
    local function Begin()
        for _ = 1, 50 do
            if C.Resolve.stage.on then return end
            table.remove(timers, 1).fn()
        end
        error("fixture: no build was staged")
    end
    local function Save(choices)
        config.spellsData = assert(Codec.EncodeSpells({ e = choices }))
        module:Refresh()
    end
    local function Combat(on)
        if on then Fire("PLAYER_REGEN_DISABLED") end
        combat = on
        if not on then Fire("PLAYER_REGEN_ENABLED") end
    end
    local entry = assert(C.entries.b14)
    local plain, wanted = entry.icon.tex.tex, 700
    local function Shows(label)
        assert(entry == C.entries.b14 and entry.ov.icon == wanted, label .. ": fixture, the choice was not resolved")
        assert(entry.icon.tex.tex == wanted, label .. ": the icon keeps its old picture " .. tostring(entry.icon.tex.tex))
        assert(Registered("UPDATE_SHAPESHIFT_FORM"), label .. ": the form rule is not watched")
    end
    for _, short in ipairs({ false, true }) do
        Save({})
        Frames(3)
        assert(entry.icon.tex.tex == plain, "fixture: the choice did not go")
        wanted = wanted + 1
        Save({ b14 = { icon = wanted, formRule = 1 } })
        Combat(true)
        if short then
            Begin()
            assert(entry.ov.icon ~= wanted, "fixture: the build landed within the pull")
            Combat(false)
            Frames(3)
            Shows("after a short pull")
        else
            Frames(5)
            Shows("in combat")
            -- A later build in the same fight refreshes only what changed.
            local touched
            local build = C.Resolve.Build
            C.Resolve.Build = function(...)
                local plans, any = build(...)
                if plans then touched = #C.Resolve.touched end
                return plans, any
            end
            C.Flush.dirty.resolve = true
            C.Schedule()
            Frames(5)
            C.Resolve.Build = build
            assert(touched == 0, "a build without new choices refreshed " .. tostring(touched) .. " entries")
            Combat(false)
            Frames(5)
            Shows("after the fight")
        end
    end
end)() end
]=]

local globals = {}
for key, value in pairs(_G) do globals[key] = value end
for _, client in ipairs({ { "Mainline", 120200 }, { "Forever", 16002 } }) do
    for key in pairs(_G) do if globals[key] == nil then _G[key] = nil end end
    for key, value in pairs(globals) do _G[key] = value end
    GetBuildInfo = function() return "", "", "", client[2] end
    support.Run("suite_cooldown_manager_contract.lua", CHECKS, "------------------------------------------------------------------ enable: capture")
    print(client[1] .. ": a choice saved at the pull reaches its icon")
end
