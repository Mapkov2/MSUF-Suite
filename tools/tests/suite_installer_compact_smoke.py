"""Compact installer previews, switches and full installs on both supported clients."""
from pathlib import Path
import subprocess
import sys

from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_compact_factory as factory
import build_glow_factory as glow
import build_cinematic_factory as cinematic
import build_yulu_factory as yulu
import build_sha_factory as sha
from build_forever_factory_preview import decode
from build_modern_dark_factory import CORE, literal, PRESETS

CHECK = r"""
local root = arg[1]
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local fixtures = FIXTURES
do
    local ns,owner,count = {DB={suite={resetPreset={layout="deck"}}}}, {}, 0
    assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("Suite", ns)
    local frame = {}
    function frame:CreateTexture()
        count=count+1
        return {
            SetTexture=function(_,path) assert(path:match("GlowTrim%.tga$")) end,
            SetTexCoord=function(_,l,r,t,b) assert(l<r and t<b) end,
            ClearAllPoints=function(self) self.points=0 end,
            SetPoint=function(self,_,box) assert(box==frame) self.points=self.points+1 end,
            SetShown=function(self,value) self.visible=value end,
        }
    end
    ns.PaintGlowBorder(owner,frame,frame,true)
    assert(count==0)
    for _,layout in ipairs({"glow","cinematic","glow"}) do
        ns.DB.suite.resetPreset.layout=layout
        ns.PaintGlowBorder(owner,frame,frame,true)
        assert(count==8)
        for _,piece in ipairs(owner.glowEdges) do
            assert(piece.visible==(layout=="glow") and piece.points==2)
        end
    end
    ns.PaintGlowBorder(owner,frame,frame,false)
    assert(not owner.glowEdges[1].visible)
end
local function separate(a,b)
    return a.x + a.width <= b.x or b.x + b.width <= a.x
        or a.y + a.height <= b.y or b.y + b.height <= a.y
end
local function checkView(S, profile, layout, w, h)
    local frames = assert(S.HostBridge.FactoryFramePreview(layout))
    local view = {width=w,height=h}
    local scene = S.InstallerPreviewModel.Build(profile,frames,layout,nil,view)
    local function clear(a,b)
        assert(separate(assert(scene[a],a), assert(scene[b],b)),layout .. " " .. w .. " " .. a .. " meets " .. b)
    end
    for _,k in ipairs({"bar1","bar2","player","target","focus","pet","party","experience",
            "cooldowns","playerCast","minimap","quests","data1","chat","w1"}) do
        local v = assert(scene[k], layout .. " missing " .. k)
        assert(v.x>=0 and v.y>=0 and v.x+v.width<=w+1 and v.y+v.height<=h+1,layout.." offscreen "..k.." "..w)
    end
    if layout == "centered" then
        local row, buffs, debuffs = scene.buffReminders, scene.playerAuras, scene.playerDebuffs
        assert(row and row.x + row.width / 2 == w / 2, "reminders off center")
        assert(buffs and debuffs and buffs.y == scene.minimap.y, "auras not on minimap")
        assert(buffs.x + buffs.width > scene.minimap.x - 90, "double minimap offset")
        assert(debuffs.x + debuffs.width <= scene.minimap.x - 50, "debuffs over native buttons")
        clear("buffReminders","playerAuras")
        clear("playerDebuffs","playerAuras")
        clear("playerDebuffs","boss")
        assert(debuffs.y >= buffs.y + 2 * (buffs.height + buffs.config.rowSpacing))
    end
    clear("bar1","bar2")
    clear("quests","minimap")
    clear("quests","data1")
    clear("quests","experience")
    clear("player","target")
    clear("targettarget","target")
    clear("targettarget","focusCast")
    clear("targettarget","w1")
    clear("player","party")
    clear("player","bar2")
    clear("party","chat")
    clear("cooldowns","player")
    clear("minimap","w1")
    clear("minimap","data1")
    clear("playerCast","player")
    if layout == "deck" then
        assert(scene.minimap.y > h/2 and scene.chat.y < h/4)
        assert(scene.focusCast.y - scene.targettarget.y - scene.targettarget.height >= 8, "focus cast too close to ToT")
        assert(scene.focus.y - scene.focusCast.y - scene.focusCast.height >= scene.focus.config.nameFontSize + 4)
        assert(scene.buffReminders.x + scene.buffReminders.width / 2 == w / 2)
        assert(scene.playerAuras.y == scene.experience.y and scene.playerDebuffs.y > scene.playerAuras.y)
        assert(scene.playerAuras.x + scene.playerAuras.width == scene.playerDebuffs.x + scene.playerDebuffs.width)
        assert(scene.petdebuff.x == scene.pet.x and scene.petbuff.x + scene.petbuff.width == scene.pet.x + scene.pet.width)
        assert(scene.petbuff.y == scene.petdebuff.y and scene.petbuff.y > scene.pet.y + scene.pet.height)
        clear("petbuff","petdebuff")
        clear("playerDebuffs","boss")
        clear("playerAuras","experience")
        clear("playerAuras","buffReminders")
        clear("focusbuff","w1")
        clear("focusdebuff","w1")
        clear("target","quests")
        clear("bar1","party")
        clear("bar2","party")
        clear("target","minimap")
        clear("focus","minimap")
        clear("w1","bar2")
    else
        assert(scene.player.width == scene.bar1.width and scene.playerPower.width == scene.player.width)
        assert(scene.playerPower.y < scene.player.y and scene.bar2.y < scene.bar1.y)
        clear("bar1","experience")
        clear("cooldowns","experience")
        clear("resource","playerPower")
        clear("quests","w1")
        clear("w1","w2")
    end
    local off = S.InstallerPreviewModel.Build(profile,frames,layout,
        {actionbars=false, xpBar=false, cooldownManager=false, objectives=false},view)
    assert(not off.bar1 and not off.experience and not off.cooldowns and not off.quests)
    assert(profile.suite.modules.actionbars.enabled and profile.suite.modules.objectives.enabled)
end
-- Exercise the largest simultaneous loot surfaces, including the three
-- stacked personal notices and every manual choice the profile permits.
local function addLoot(scene, profile, view, S, key)
    local modules = S.CopyValue(profile.suite.modules)
    S.Presets.ApplyLayout(modules, {layout=key, width=view.width, height=view.height})
    if not view.raid and (view.width == 1024 or view.width == 1280 or view.width == 1920 or view.height == 720) then
        local candidate = S.CopyValue(profile)
        candidate.suite.modules = modules
        local ready = assert(S.ProfileIO.PrepareTable(candidate, false))
        for id, config in pairs(modules) do
            local output = assert(ready.suite.modules[id])
            for field, value in pairs(config) do
                if type(value) ~= "table" then
                    assert(output[field] == value, key .. " setting changed on import: " .. id .. "." .. field)
                end
            end
        end
    end
    local r = modules.lootRolls
    if key=="modernDark" and modules.chat.windowWidth<320 then
        assert(modules.chat.fontSize<=14 and modules.damageMeter.leftSize<=14, "oversized compact typography")
    end
    if key=="deck" then assert(r.nameSize>=14 and r.remainingSize>=14, "handheld loot text") end
    local function add(name, cfg, w, h)
        local scale, point = cfg.scale / 100, cfg.point - 1
        w, h = w * scale, h * scale
        scene[#scene+1] = {
            key = name, width = w, height = h,
            x = cfg.x * scale + (view.width - w) * (point % 3) / 2,
            y = -cfg.y * scale + (view.height - h) * math.floor(point / 3) / 2,
        }
    end
    add("lootToastFilter", modules.lootToastFilter, 258, 154)
    add("lootRolls", r, r.width, (math.max(r.rowHeight, r.fontSize+43)+r.rowGap)*r.maxRows-r.rowGap)
end
-- UI samples use a few icons. Exercise every slot and the largest available
-- row instead, including the native expand button ahead of the first buff.
local function fullRows(scene)
    for _, key in ipairs({"playerAuras","playerDebuffs","buffReminders"}) do
        local row=scene[key]
        if row then
            local c=row.config
            local width=(c.perRow or c.columns)*(row.iconWidth+row.gap)-row.gap
            if key~="buffReminders" and not c.growRight then row.x=row.x+row.width-width
            elseif c.point==2 then row.x=(scene.width-width)/2 end
            row.width=width
        end
    end
end

local function checkTooltip(S, key, config)
    assert(config and config.enabled and config.configured, key .. " missing tooltip appearance")
    local ns = {Defaults={theme=S.TooltipAppearance.defaults}, DB={theme=config}, CopyValue=S.CopyValue,
        SuiteCore=function() return S end, IsCombatLocked=function() return false end, Registry={NotifyListeners=function() end}}
    assert(loadfile(root .. "/MSUF_Suite_Tooltips/TooltipCardSettings.lua"))("Suite", ns)
    local card = ns.ItemTooltipCard
    assert(card.PresetChoice()=="custom" and card.MatchesLootSurface(), key)
    for _, kind in ipairs({"item","spell","unit","quest","loot"}) do
        assert(card.TypeStyle(kind)=="custom", key .. " " .. kind)
    end
    local get = card.Setting
    assert(get("palette") and get("tint") and get("icon") and get("iconSize")<=card.HeaderHeight()-8, key)
    for _, field in ipairs({"fillColor","endColor","titleColor","accentColor","borderColor"}) do
        assert(#get(field)==4, key .. " " .. field)
    end
    if key=="deck" then
        assert(get("iconSize")>=34 and get("unitHealthTextFormat")=="percent")
        assert(get("unitHealthHeight")>=get("unitHealthTextSize")+4)
    elseif key=="cinematic" then assert(get("height")<=38 and not get("rule"))
    elseif key=="glow" then assert(get("paletteGradient") and get("paletteDirection")=="HORIZONTAL")
    elseif key=="blizzard" then assert(get("cardSurface")=="split" and get("headerColor")[4]>0)
    end
    return card
end

local function checkPlateAuras(S, key, p)
    assert(p.enabled and p.personalAuras==2 and p.friendlyNpcDebuffs==2, key.." missing personal or friendly debuffs")
    assert(p.friendlyNamesOnly==2 and p.friendlyNPCs==5 and p.plateStackEnemy==2 and p.plateStackFriendly==2, key.." hidden or overlapping plates")
    local expected=key=="deck" and 120 or (p.nativeSize==2 and 110 or 100)
    assert(p.auraScaleMode==2 and p.auraScalePercent==expected and p.auraDebuffPadding>=5, key.." unreadable auras")
    local model = S.NameplateAuraDisplay
    S.NameplateKinds.Resolve(p)
    for _,scope in ipairs(model.Scopes) do
        local view = S.NameplateKinds.Views[scope.key]
        for _,group in ipairs(model.NativeGroups[scope.key]) do
            for _,row in ipairs(model.NativeRows) do
                if model.NativeSetting(group,row.native) then
                    local prefix=model.Prefix(scope,row)
                    assert(group=="friendlyNpc" or p[group.."AuraMode"]==2, key.." inherited "..group)
                    assert(model.NativeShown(view,group,row.native), key.." hidden "..group.." "..row.native)
                    assert(p[prefix.."Scale"]>=100 and p[prefix.."Alpha"]==100, key.." dimmed "..prefix)
                end
            end
        end
    end
end

-- Include transient surfaces in the same bounds and collision pass as the
-- persistent scene. The native edit box is clamped to the viewport.
local function checkHud(scene, forever)
    local xp = scene.experience.config
    assert(xp.look==4 and xp.separateTextColor and xp.showRested and xp.hideBlizzard, scene.layout)
    assert(not (xp.showRate or xp.showSession or xp.showETA or xp.showLevelTime or xp.showSegments), scene.layout)
    assert(xp.displayStyle==2 or xp.displayStyle==4)
    assert(xp.percentTextSize<xp.height and xp.xpTextFormat==2 and xp.percentTextFormat~=1, scene.layout)
    local chat, c = scene.chat, scene.chat.config
    local layout = scene.layout
    assert(c.inputHeight > 0 and not c.inputTop and not c.inputPushMessages, layout.." missing input slot")
    local top = chat.y + chat.height + 2 - c.inputY
    assert(top >= chat.y + chat.height + 2, layout.." input covers chat")
    local width = c.inputWidth>0 and c.inputWidth or chat.width
    scene[#scene+1] = {key="chatInput", x=chat.x+c.inputX, y=top, width=width, height=c.inputHeight}
    if layout=="cinematic" then
        assert(scene.target.config.textLeft=="PERCENT" and scene.targettarget.config.directNameWidth>=90)
    end
    if layout=="glow" then
        local t=scene.target.config
        local x=(t.width-t.directNameWidth)/2+t.directNameOffsetX
        assert(x>=t.directHealthLeftOffsetX+4*t.hpTextLeftFontSize+2)
        assert(x+t.directNameWidth<=t.width+t.levelIndicatorOffsetX-2*t.levelIndicatorSize-2)
    end
    if not forever then return end
    for _,key in ipairs({"target","focus","boss","boss2","boss3","boss4","boss5"}) do
        local r = scene[key]
        local row, boss = r.config, key:sub(1,4)=="boss"
        local anchor, dx = row.threatIndicatorAnchor, row.threatIndicatorOffsetX
        local label = layout.." "..key
        assert(row.showThreatIndicator~=false and anchor and dx, label.." uses the default threat corner")
        local width, height = row.threatIndicatorSize*6+6, row.threatIndicatorSize+4
        if anchor=="BOTTOM" then
            assert(layout=="nexus" and key=="target" and row.threatIndicatorOffsetY+height<=-2)
            scene[#scene+1] = {key=key.."Threat", x=r.x+(r.width-width)/2,
                y=r.y+r.height-row.threatIndicatorOffsetY-height, width=width, height=height}
        elseif math.abs(dx)>=r.width then
            local left = anchor=="RIGHT"
            assert(left and dx<=-r.width-5 or anchor=="LEFT" and dx>=r.width+5, label.." threat covers HP")
            local x = left and r.x+r.width+dx-width or r.x+dx
            scene[#scene+1] = {key=key.."Threat", x=x, y=r.y+r.height/2-height/2-row.threatIndicatorOffsetY,
                width=width, height=height}
        elseif layout=="preMidnight" and key=="target" then
            assert(anchor=="TOPRIGHT" and row.directNamePoint=="TOPLEFT"
                and row.directNameOffsetX+row.directNameWidth+5*row.threatIndicatorSize+6<=r.width+dx,
                "Modern Raid UI target name covers threat")
        elseif layout=="wayfarer" and key=="target" then
            assert(anchor=="LEFT" and dx>=40 and row.directHealthLeftRelativePoint=="TOPLEFT")
        elseif layout=="modernDark" and key=="target" then
            assert(anchor=="CENTER" and row.directNameWidth+4*row.hpTextLeftFontSize+24<=r.width)
            assert((r.width-width)/2+dx>=row.directHealthCenterOffsetX+6*row.hpTextCenterFontSize)
        elseif anchor=="RIGHT" then
            assert(row.directTextLayout and row.textRight=="PERCENT",label)
            if row.showPowerText then
                assert(row.powerTextRight=="PERCENT" and row.directHealthRightOffsetX+4*row.powerTextRightFontSize<row.directPowerRightOffsetX,label)
            end
            assert(row.directNameWidth>=36 and row.directNameOffsetX+row.directNameWidth<=r.width+dx-5*row.threatIndicatorSize-6,label)
            assert(dx+4*row.hpTextRightFontSize+4<=row.directHealthRightOffsetX,label)
        else
            assert(row.directTextLayout and anchor=="LEFT" and dx>=3, label)
            width = 5*row.threatIndicatorSize+4
            local center = row.textCenter~="NONE"
            local slot = center and "Center" or "Right"
            local mode = center and row.textCenter or row.textRight
            assert(row["directHealth"..slot.."Point"]=="RIGHT",label)
            local hp = (mode=="PERCENT" and 4 or 8)*row["hpText"..slot.."FontSize"]
            assert(dx+width+hp<=r.width+row["directHealth"..slot.."OffsetX"],label.." HP and threat overlap")
        end
    end
end

local function checkReadability(key,m,source)
    local q = m.objectives
    -- White terrain behind a translucent tracker, ignoring any outline.
    local function light(hex,alpha)
        local function channel(i)
            local v=tonumber(hex:sub(i,i+1),16)/255 * alpha + (1-alpha)
            return v<=.04045 and v/12.92 or ((v+.055)/1.055)^2.4
        end
        return .2126*channel(1)+.7152*channel(3)+.0722*channel(5)+.05
    end
    local panel = light(q.backgroundColor,q.backgroundOpacity/100)
    for _,field in ipairs({"titleColor","textColor","mutedColor","questsColor","completeColor"}) do
        local minimum=(field=="titleColor" or field=="textColor") and 4.5 or 3
        assert(light(q[field],1)/panel>=minimum, key.." faint "..field.." on snow")
    end
    assert(q.colorStyle==2 and q.fontOutline==2 and q.fontShadow and q.fontShadowOpacity>=85,key)
    assert(q.objectiveSize>=12 and q.entrySize>=13 and q.sectionSize>=q.entrySize,key)
    assert(m.actionbars~=source.actionbars)
    if key=="glow" or key=="cinematic" then
        assert(m.actionbars.procGlow==2 and not m.actionbars.cooldownReadyFlash, key.." duplicate flashes")
        assert(m.cooldownManager.ess_procGlow and source.actionbars.cooldownReadyFlash)
    else
        assert(m.actionbars.procGlow==source.actionbars.procGlow)
    end
end

local function checkFit(scene,key,view)
    local first=scene.w1
    local c=first.config
    local buttons=c.headerSelectors and 5 or 2
    local title=first.width-11-buttons*(c.headerIconSize+2)-(c.headerSessionShortcuts and 12 or 0)
    assert(title>=46,key.." no room for header controls")
    assert(c.nameMaxChars==0 and not c.showRealm, key.." names clipped before the value column")
    if key=="centered" then
        assert(scene.focus.x>=scene.player.x+scene.player.width+5, "focus touches central bars")
        assert(scene.focusCast.x>=scene.player.x+scene.player.width+5, "focus cast touches player")
    elseif key=="cinematic" then
        assert(first.x==scene.quests.x and first.width==scene.quests.width, "uneven sidebar")
    elseif key=="deck" or key=="nexus" then
        local rows=math.floor((first.height-c.headerHeight-2+c.barSpacing)/(c.barHeight+c.barSpacing))
        assert(rows>=3 and first.width>=180,key.." fewer than three rows")
    elseif key=="preMidnight" then
        if view.width>=1500 and view.height>=850 then
            assert(first.width>=190 and first.width==scene.w2.width and first.width==scene.w3.width)
        end
        local a,t = scene.actions,scene.target
        assert(a.x>=t.x+t.width+3 or a.y>=t.y+t.height+3 or a.y+a.height<=t.y-3, "action history touches target")
    end
end

local function checkColors(S, key, m, source)
    checkReadability(key,m,source)
    local loot, meter = m.lootToastFilter, m.damageMeter
    local palette = assert(S.QoLVisualStyles[loot.look], key)
    local b=m.buffReminders
    if key=="modernDark" or key=="blizzard" then
        assert(b.borderColor==palette.border and b.class_glowColor==palette.accent and b.class_glow==3, key.." reminder colors")
        assert(b.classReminders and b.groupBuff and b.onlyInRange and not b.consumable_showWorld)
        if S.Client.isForever then assert(b.foreverWellFed and b.foreverWeaponImbues) end
    else assert(b.borderColor==source.buffReminders.borderColor, key.." changed authored icons") end
    assert(loot.look >= 6 and loot.look == m.lootRolls.look and loot.look == m.lootWindow.look, key.." inconsistent loot")
    for _,id in ipairs({"lootWindow","lootToastFilter","lootRolls"}) do
        assert(S.SuiteCatalog[id].rules.look.choices[loot.look] == S.InstallerProfiles.LayoutName(key), key.." missing style in "..id)
        assert(m[id] ~= source[id], key.." edits cached "..id)
    end
    for _,id in ipairs({"damageMeter","chat","minimap","questProgress","objectives","announcements"}) do
        assert(m[id] ~= source[id], key.." shared "..id)
    end
    assert(meter.classColors and not meter.leftClassColor and not meter.rightClassColor, key)
    assert(meter.trackAlpha == 100 and meter.barAlpha <= 40, key.." bright class fills")
    assert(meter.barColor == palette.accent and m.questProgress.progressColor == palette.accent, key.." lost accent")
    local tabAccent = key == "wayfarer" and source.chat.accentColor or palette.accent
    assert(m.chat.accentColor == tabAccent and m.announcements.colorStyle == 2, key.." lost authored colors")
    assert(m.questProgress.completeColor == source.questProgress.completeColor or key == "nexus")
    if key=="deck" then assert(meter.leftSize>=13 and meter.rightSize>=13) end
    if key=="modernDark" then
        local copy = S.CopyValue(m)
        for _,id in ipairs({"lootToastFilter","lootRolls","lootWindow","damageMeter","xpBar"}) do
            S.SuiteLooks.ApplyToConfig(id, copy[id], "midnight")
            assert(copy[id].look == 1, id.." fixed a preset over a selected palette")
        end
    end
end

local function checkGlowBags(S)
    local mode = S.BagsBarVisibility
    local step = dofile(root .. "/tools/tests/suite_test_support.lua").MigrationStep(root, "NS.MigrateGlowBagBar")
    local function upgrade(expected, customize)
        local db = S.CopyValue(S.DB.suite)
        db.revision = step - 1
        local bags = db.modules.bags
        bags.bagBarVisibility = mode.MOUSEOVER
        if customize then customize(db, bags) end
        S.Suite.Normalize({suite=db})
        assert(bags.bagBarVisibility == expected, "Glow bag buttons migration")
        bags.bagBarVisibility = mode.MOUSEOVER
        S.Suite.Normalize({suite=db})
        assert(bags.bagBarVisibility == mode.MOUSEOVER, "later mouseover choice lost")
    end
    upgrade(mode.NEVER)
    upgrade(mode.ALWAYS, function(_, b) b.bagBarVisibility = mode.ALWAYS end)
    upgrade(mode.MOUSEOVER, function(db) db.moduleState = {bags={edited={bagBarVisibility=true}}} end)
    upgrade(mode.MOUSEOVER, function(_, b) b.bagBarHideMounted = true end)
    upgrade(mode.MOUSEOVER, function(db) db.moduleState = {bags={edited={bagBarHideMounted=true}}} end)
    upgrade(mode.MOUSEOVER, function(db) db.resetPreset = nil end)
    upgrade(mode.MOUSEOVER, function(db) db.resetPreset.layout = "cinematic" end)
    upgrade(mode.MOUSEOVER, function(db) db.resetPreset.overrides = {bags=false} end)
    upgrade(mode.MOUSEOVER, function(db) db.modules.actionbars.enabled = false end)
    upgrade(mode.MOUSEOVER, function(db) db.modules.actionbars.bar2Point = 3 end)
end
local function checkUtilities(S,key,m)
    local dark, raid = key=="modernDark", key=="preMidnight"
    local b = m.buffReminders
    assert(b.enabled, key.." missing buff reminders")
    assert(b.readyCheckIssues==(dark or raid or key=="nexus" or key=="wayfarer" or key=="glow"), key.." preparation")
    assert(m.bags.showRecent and m.bags.showRecentGains and m.bags.desaturateJunk, key.." recent loot")
    assert(m.characterPanel.currencyCaps and m.merchantQuestNeeds.enabled and m.dailyComfort.rememberMapView, key.." comfort")
    assert(m.keyAudit.enabled and m.keyAudit.onlyIssues and not m.notificationHistory.enabled, key.." tool defaults")
    if dark or key=="blizzard" then
        assert(b.classBuff and b.size==24 and b.columns==6 and b.point==3 and b.y<0, key.." reminder row")
        assert(m.objectives.groupQuestsByHeader and m.objectives.questCurrentZoneFirst and m.objectives.groupReadyQuests)
    end
    if dark then assert(m.damageMeter.inlineRecap) end
    if dark or raid then assert(m.chat.copyOnTimestamp) end
    if key=="blizzard" or key=="glow" or key=="centered" then
        local t=m.tooltipDetails
        assert(t.enabled and t.target and t.selfTarget and t.unitClassification and not t.inspectHovered and not t.spec)
    end
    if key=="glow" then assert(m.lootRolls.highlightExtremeRolls) end
    if key=="wayfarer" then assert(m.waypointLists.enabled) end
    if key=="cinematic" then assert(m.lootWindow.enabled and m.lootWindow.window and not m.lootWindow.feed) end
    local hide=key=="deck" or key=="cinematic"
    assert(m.objectives.collapseInCity==hide and m.objectives.focusQuestInCombat==(hide or key=="centered"))
    if not S.Client.isForever then
        assert(m.groupFinderExitReminder.enabled==(raid or key=="nexus"))
        if key=="centered" or dark or key=="blizzard" or key=="wayfarer" or key=="nexus" then
            local r=m.battleRes
            assert(r.enabled and r.textOnly and r.visibility==1 and r.anchorTarget==(key=="nexus" and 1 or 2))
        end
    else
        assert(not m.groupFinderExitReminder.enabled and not m.battleRes.enabled)
    end
end

-- Check full lanes, including every simultaneous healer indicator of one
-- spec. Coordinates here are local to the individual button, from below.
local function checkGroup(g, label)
    local power = g.powerBarEnabled and g.powerHeight or 0
    if g.powerBarDetached and power>0 then
        assert(g.detachedPowerBarOffsetY==power and g.detachedPowerBarHeight==power, label.." power cuts across auras")
    end
    assert(not g.screenPositionHeight and not g.screenPositionMode, label.." stale screen reference")
    assert(g.nameMaxChars>=3 and g.fontStyle.nameFormat and g.nameFormat=="CUT", label.." unbounded name")
    local top = g.height - (g.nameBarEnabled and g.nameBarHeight or g.nameFontSize + 1)
    local boxes = {}
    local function add(name, x, y, width, height, status)
        local b = {name=name, x=x, y=y, width=width, height=height}
        assert(x>=1 and y>=power+1 and x+width<g.width and y+height<(status and g.height or top),
            label.." "..name.." outside group content: "..table.concat({x,y,width,height,g.width,g.height},","))
        for _,other in ipairs(boxes) do
            assert(separate(b,other), label.." "..name.." covers "..other.name)
        end
        boxes[#boxes+1] = b
    end
    assert(g.auras.enabled~=false and not g.auras.dynamicScale and not g.autoScaleAurasOnResize, label)
    for _,key in ipairs({"buff","debuff","externals"}) do
        local lane = assert(g.auras[key])
        assert(lane.enabled~=false and lane.max>0 and lane.perRow>=lane.max, label.." missing "..key)
        assert(lane.size>=8 and lane.iconScale==100, label.." small "..key)
        assert(lane.cooldownDecimalSeconds==0, label.." decimals cover the icon")
        if lane.size<14 then
            assert(lane.showCooldown==false and lane.showCooldownSwipe, label.." minute timer wider than "..key)
        end
        if lane.showStacks~=false and lane.showCooldown~=false then
            assert(lane.cooldownAnchor=="TOP" and lane.stackAnchor=="BOTTOMRIGHT"
                and lane.cooldownSize+lane.stackSize<lane.size, label.." timer covers stacks")
        end
        local left = lane.anchor=="BOTTOMLEFT" and lane.growth=="RIGHTUP"
        assert(left or lane.anchor=="BOTTOMRIGHT" and lane.growth=="LEFTUP", label.." unexpected "..key.." anchor")
        local width = lane.max*(lane.size+lane.spacing)-lane.spacing
        add(key, left and lane.x or g.width+lane.x-width, lane.y, width, lane.size)
    end
    assert(g.nameOffsetX>=0, label.." name span starts outside frame")
    for _,key in ipairs({"raidMarker","readyCheck","resurrect","summon","phase","pvpIcon","groupNumber"}) do
        if key~="groupNumber" or g.showGroupNumber then
            local size = g[key.."Size"] or g[key.."IconSize"]
            local anchor, dx, dy = g[key.."Anchor"], g[key.."X"], g[key.."Y"]
            assert((anchor=="BOTTOMRIGHT" or anchor=="TOPRIGHT") and size>=5, label.." "..key.." "..size)
            add(key, g.width+dx-size, anchor=="TOPRIGHT" and g.height+dy-size or dy, size, size, true)
        end
    end
    if g.roleIcon then add("role",1,g.height-1-g.roleIconSize,g.roleIconSize,g.roleIconSize,true) end
    if g.leaderIcon or g.assistIcon then
        local size = g.leaderIconSize
        add("leader",g.width-1-size,g.height-1-size,size,size,true)
    end
    local base = #boxes
    local si = g.spellIndicators
    if si and si.enabled then
        assert(si.style.showCooldownSwipe and si.style.showStacks, label.." healer duration or stacks lost")
        for spec,entries in pairs(si.specs) do
            for i=#boxes,base+1,-1 do boxes[i]=nil end
            for spell,entry in pairs(entries) do
                local p = entry.placed
                if p and p.type~="none" and entry.enabled~=false then
                    assert(p.anchor=="BOTTOMLEFT" and p.size>=8, label.." "..spec.." "..spell)
                    if p.type=="icon" and si.style.showCooldownText~=false then
                        assert(p.size>=14 and si.style.cooldownSize+si.style.stackSize<p.size,
                            label.." healer timer or stacks exceed icon "..spell)
                    end
                    add(spec.." "..spell, p.x, p.y, p.size, p.size)
                end
            end
        end
    end
end

local function checkSharedFont(frames, key)
    local general = frames.general
    assert(general._fontScopeKey=="shared" and general.menuFontKey=="GLOBAL", key.." starts outside Shared")
    for unit,scope in pairs(frames) do
        if type(scope)=="table" and scope~=general then
            assert(not scope.fontOverride and not scope.fontKey, key.." owns a font on "..unit)
            for field,on in pairs(scope.fontStyle or {}) do
                assert(not on or field=="nameFormat" or field=="nameMaxChars" or field=="nameColorMode",
                    key.." blocks Shared "..unit.." "..field)
            end
        end
    end
end

local function checkGroupImports(S, key, profile, source)
    local quick = assert(S.API.GetSetupFramePreset(key), key)
    local frames = assert(fixtures[quick.compact],key).payload
    checkSharedFont(frames,key)
    for _,id in ipairs({"gf_party","gf_raid","gf_mythicraid"}) do
        checkGroup(frames[id], key.." setup "..id)
    end
    -- Verify the installed and previewed copies from full HD to 4K.
    for _,size in ipairs({{1920/1.15,1080/1.15},{1920,1080},{2560,1440},{3440,1440},{3840,2160}}) do
        local view = {width=size[1],height=size[2]}
        local compact = assert(S.HostBridge.LayoutFrameCompact(key,view))
        local installed = assert(fixtures[compact],key).payload
        checkSharedFont(installed,key)
        for _,count in ipairs({false,20,40}) do
            view.raid=count
            local scene=S.InstallerPreviewModel.Build(profile,source,key,nil,view)
            local group = assert(scene.raid or scene.party or scene.party1)
            local g = count==20 and installed.gf_mythicraid
            if not g or not g.enabled then g = count and installed.gf_raid or installed.gf_party end
            local label = key.." "..view.width.."x"..view.height.." "..tostring(count or "party")
            checkGroup(g,label)
            assert(group.config.width==g.width and group.config.height==g.height
                and group.config.offsetX==g.offsetX and group.config.offsetY==g.offsetY, label.." preview differs")
            for _,name in ipairs({"buff","debuff","externals"}) do
                local lane, authored = g.auras[name], source[count and "gf_raid" or "gf_party"].auras[name]
                assert(lane.max>=authored.max and lane.size==group.config.auras[name].size, label.." lost "..name)
            end
        end
    end
end

local function checkCatalog(S, layouts)
    local accents = {}
    for _, entry in ipairs(layouts) do
        local key = entry[1]
        local frames = assert(S.HostBridge.FactoryFramePreview(key))
        local original = assert(S.ProfileIO.PrepareProfile(S.Presets.Layout(key, "Module"), false))
        local profile = S.Presets.SetupProfile(original, key)
        checkGroupImports(S,key,profile,frames)
        local choice = {layout=key,width=1280,height=720}
        local stagedProfile = S.CopyValue(profile)
        S.Presets.ApplyLayout(stagedProfile.suite.modules,choice)
        local ready = assert(S.ProfileIO.PrepareTable(stagedProfile,false)).suite.modules
        checkUtilities(S,key,ready)
        checkColors(S, key, ready, original.suite.modules)
        for _,id in ipairs({"buffReminders","battleRes","bags","tooltipDetails","dailyComfort","merchantQuestNeeds","keyAudit"}) do
            assert(profile.suite.modules[id]~=original.suite.modules[id],key.." reused "..id)
        end
        local opted=S.CopyValue(profile.suite.modules)
        S.Presets.ApplyLayout(opted,{layout=key,width=1280,height=720,overrides={buffReminders=false,battleRes=false,keyAudit=false}})
        assert(not opted.buffReminders.enabled and not opted.battleRes.enabled and not opted.keyAudit.enabled)
        if key=="modernDark" or key=="blizzard" then assert(opted.buffReminders.x==ready.buffReminders.x) end
        for _,id in ipairs({"damageMeter","chat","minimap","lootWindow"}) do
            assert(original.suite.modules[id] ~= profile.suite.modules[id],key.." reused "..id)
        end
        checkPlateAuras(S,key,ready.nameplates)
        local map,raw = ready.minimap,original.suite.modules.minimap
        assert(map.trackingIcon>=2 and map.calendarIcon>=2, key.." missing minimap symbols")
        assert(map.showTracking==raw.showTracking and map.showCalendar==raw.showCalendar
            and map.infoCalendarDay==raw.infoCalendarDay, key.." changed minimap visibility")
        local staged = ready.tooltipAppearance
        local card = checkTooltip(S,key,staged)
        if key=="modernDark" then
            local modules = S.CopyValue(profile.suite.modules)
            S.Presets.ApplyLayout(modules,{layout=key,look="midnight"})
            local t = modules.tooltipAppearance.tooltipLayout
            assert(not t.palette and t.borderMode=="suite" and t.unitStyle=="custom")
        end
        local color = card.Setting("accentColor")
        local signature = table.concat(color, ",")
        assert(not accents[signature], key .. " reused " .. tostring(accents[signature]))
        accents[signature] = key
        profile.suite.modules.tooltipAppearance.tooltipLayout.accentColor[1] = -1
        profile = S.Presets.SetupProfile(original, key)
        assert(profile.suite.modules.tooltipAppearance.tooltipLayout.accentColor[1]>=0, key .. " shared a color")
        for _, name in ipairs({"lootRolls", "objectives", "announcements", "questProgress", "characterPanel", "xpBar", "lootToastFilter"}) do
            assert(profile.suite.modules[name].enabled, key .. " missing " .. name)
        end
        local sizes = {{1950.476196289063,1097.142822265625},{1920,1080}, {1280,800}, {1280,720}, {2560,1440}, {1366,768},
            {1536,864}, {1600,900}, {1707,960}, {2133,1200}, {3440,1440}}
        for _,size in ipairs({{1024,768},{1152,720},{1024,720},{1100,768},{1176,735},{1200,750},{1228,768},
            {1280,768},{1344,756},{1360,765},{1400,900},{1440,810},{1440,900},{1500,844},{1536,960},{1680,1050},
            {1920,1200},{1920,720},{2048,1152},{2160,1080},{2304,1296},{2560,1080},{3840,2160},
            {1024,800},{1280,960},{1280,1024},{1600,1200},{1440,1080},{1800,1200},{1920,1280},{1365,768},
            {1152,864},{2048,1536},{1728,1117},{2880,1800},{2560,1600},{2560,720},{2560,800},{1536,1024},
            {1600,1000},{1440,960},{1600,720},{1920,800},{1400,1050},{1840,840},{3440,1080},{1280,854},
            {1199,749},{1120,720},{1180,720},{1230,720},{1240,720},{1450,720},{1550,720},{1820,720},
            {1599,900},{1599,899},{1450,900},{1499,850},{1550,880}}) do
            sizes[#sizes+1] = size
        end
        if key=="sha" then sizes[#sizes+1]={1440,810} end
        if key=="yulu" then
            sizes[#sizes+1]={2558,1437}
            sizes[#sizes+1]={1085,720} -- spacing rounds up as the 16th icon approaches chat
        end
        if key=="modernDark" then
            sizes[#sizes+1]={1024,820}
            sizes[#sizes+1]={1052,900}
        end
        for _, size in ipairs(sizes) do
            for _, count in ipairs({false, 20, 40}) do
                local view = {width=size[1], height=size[2], raid=count}
                local scene = S.InstallerPreviewModel.Build(profile, frames, key, nil, view)
                local cell = assert(scene.raid or scene.party or scene.party1, key)
                checkGroup(cell.config, key.." "..view.width.."x"..view.height.." "..tostring(count or "party"))
                if key=="preMidnight" or key=="blizzard" then
                    for _, id in ipairs({"bar11", "bar12"}) do
                        local row = assert(scene[id], key.." missing "..id)
                        assert(row.count==10 and row.config[id.."Visibility"]==1, key.." class bar disabled")
                        if key=="blizzard" then
                            local main = scene.bar1
                            assert(row.x>=main.x and row.x+row.width<=main.x+main.width, id.." meets an endcap")
                            if scene.party then
                                local party = scene.party
                                assert(row.y>party.y+party.height-party.config.statusOffsetY, id.." meets the party footer")
                            end
                        end
                    end
                end
                assert(scene.focusCast and scene.boss5Cast and scene.targetCast, key.." missing castbar")
                if profile.suite.modules.playerAuras.enabled then assert(scene.playerAuras and scene.playerDebuffs) end
                if count then
                    local raid = assert(scene.raid, key .. " missing raid")
                    assert(raid.count == count and not scene.party and not scene.party1)
                    assert(raid.cellHeight >= 17 and raid.cellWidth >= 45, key .. " raid cells too small")
                    assert(raid.config.unitsPerColumn * raid.config.maxColumns >= count)
                elseif key=="wayfarer" then
                    assert(scene.party and scene.party.count==4)
                elseif key=="preMidnight" then
                    assert(scene.party1 and scene.party4 and scene.party1.x == scene.player.x + scene.party1.config.offsetX,
                        "Modern Raid UI party lost its player anchor")
                elseif key=="modernDark" or key=="blizzard" then
                    assert(scene.party and scene.party.count==5)
                end
                if key=="preMidnight" then
                    local power = assert(scene.playerPower)
                    assert(scene.player.width == 209 and scene.target.width == 209 and not scene.playerPortrait)
                    assert(power.x == scene.resource.x and power.width == scene.resource.width
                        and power.x + power.width <= scene.target.x, "Modern Raid UI power bar shifted onto target")
                end
                if key == "glow" then
                    assert(scene.target.fillColor ~= scene.player.fillColor)
                    local map,xp,q,meter=scene.minimap,scene.experience,scene.quests,scene.w1
                    assert(map.config.shape==1 and not map.config.styleGlow, "map clamp would shift the right column")
                    assert(xp.x==map.x and xp.width==map.width and xp.y+xp.height+4<=map.y, "XP must clear the top edge of the map")
                    assert(q.x==map.x and meter.x==map.x and meter.width==map.width)
                    assert(q.y>map.y+map.height and q.y+q.height<meter.y)
                    for _,key in ipairs({"playerbuff","playerdebuff","targetbuff","targetdebuff"}) do
                        assert(scene[key].iconWidth == scene[key].iconHeight, "cropped aura icon: "..key)
                    end
                    assert(scene.player.config.texLayer2Enabled and scene.target.config.texLayer2Enabled)
                    assert(scene.player.config.frameBarShape=="ROUNDED" and scene.target.config.portraitBorderArt=="FLAT")
                    local a,b=scene.playerPortrait,scene.targetPortrait
                    for _, portrait in ipairs({a, b}) do
                        local v = portrait.config
                        assert(v.texLayerEnabled and v.texLayerAnchorTarget == "PORTRAIT")
                        assert(v.texLayerWidth == v.texLayerHeight and v.texLayerWidth > portrait.width)
                    end
                    local left,right=scene.bar1,scene.bar2
                    assert(a.x+a.width/2==view.width/2 and b.x+b.width/2==view.width/2)
                    assert(a.y+a.height/2==left.y+left.height/2 and left.y==right.y)
                    assert(left.x+left.width<a.x and right.x>a.x+a.width)
                    assert(scene.player.x+scene.player.width<b.x and scene.target.x>b.x+b.width)
                    assert(scene.playerPower.y>=scene.playerCast.y+scene.playerCast.height+2)
                    assert(scene.targettarget.x+scene.targettarget.width/2==view.width/2)
                end
                if key == "cinematic" then
                    local mid = view.width / 2
                    assert(not scene.playerPortrait and not scene.targetPortrait)
                    for _,unit in ipairs({scene.player,scene.target}) do
                        local row = unit.config
                        assert(unit.width<=220 and unit.height<=24 and row.powerBarHeight<=4)
                        assert(row.directNameWidth+4*row.hpTextLeftFontSize+18<=unit.width)
                        assert(row.directNamePoint==(unit==scene.player and "LEFT" or "RIGHT"))
                        assert(not row.texLayerEnabled and row.powerBarHeight+row.nameFontSize<=unit.height)
                    end
                    local menu,map,xp,q = {},scene.minimap,scene.experience,scene.quests
                    S.Presets.FitPanelMenu(menu,S.CinematicSkinCompact,{minimap=map.config,xpBar=xp.config})
                    assert(menu.layoutWidth==xp.width and menu.layoutX==xp.config.x and xp.width==q.width)
                    assert(math.abs(map.x+map.width/2-xp.x-xp.width/2)<=1)
                    assert(menu.layoutY<=xp.config.y-xp.height-5)
                    assert(7*40*menu.scale+2*menu.padding<=menu.layoutWidth+.01)
                    assert(-menu.layoutY+2*40*menu.scale+2*menu.padding+6<=q.y)
                    assert(map.y+map.height+5<=xp.y)
                    assert(scene.playerCast.x + scene.playerCast.width / 2 == mid)
                    assert(scene.bar1.x == scene.bar2.x and scene.bar2.x == scene.bar3.x)
                    assert(scene.bar3.y < scene.bar2.y and scene.bar2.y < scene.bar1.y)
                end
                if key=="yulu" then
                    assert(scene.playerPortrait.barMask and scene.targetPortrait.barMask)
                    local buffs=scene.playerAuras
                    local left=buffs.x-(buffs.config.perRow-buffs.count)*(buffs.iconWidth+buffs.gap)
                    assert(left>=scene.chat.x+scene.chat.width+2, "full buff row covers chat")
                    assert(buffs.x+buffs.width+15+4<=scene.buffReminders.x, "buff expand button covers reminders")
                    assert(scene.playerPortrait.x < scene.player.x and scene.targetPortrait.x > scene.target.x)
                    assert(scene.targettarget.x < scene.target.x and scene.utilityCooldowns.y > scene.playerValues.y)
                    assert(scene.chat.x < 80 and scene.chat.y < 80 and scene.quests.x < 80)
                    assert(scene.bar1.panelKey=="bar1" and scene.bar5.panelKey=="bar5")
                    assert(scene.player.plate and scene.target.plate and scene.playerValues.plateLabel)
                    if scene.party then
                        assert(scene.party.barMask:find("YuluParty") and scene.party.config.nameAnchor=="TOPLEFT"
                            and scene.party.config.nameRightInset>scene.party.config.hpTextRightFontSize*4)
                    end
                    if view.width==2558 and view.height==1437 then
                        assert(math.abs(scene.playerPortrait.x-784)<2 and math.abs(scene.playerPortrait.y-1102)<2)
                        assert(math.abs(scene.targetPortrait.x-1698.5)<2 and scene.bar5.width==72,
                            ("target portrait %.2f middle button %.2f"):format(scene.targetPortrait.x,scene.bar5.width))
                        assert(math.abs(scene.bar5.x+scene.bar5.width/2-1279)<.1)
                        assert(scene.playerAuras.count==7 and math.abs(scene.playerAuras.x-1061)<2)
                        assert(math.abs(scene.playerAuras.x+scene.playerAuras.width-1414)<2)
                        assert(math.abs(scene.playerAuras.y-63)<2)
                    end
                    if view.width==1920 and view.height==1080 then
                        assert(scene.playerCast.y==893 and scene.targetCast.y==893)
                        assert(scene.bar1.x==545.5 and scene.bar1.y==991 and scene.bar5.x==933)
                        if scene.party then
                            assert(scene.party.y==492 and scene.party.cellHeight==56 and scene.party.gap==13)
                        end
                        assert(scene.playerAuras.x==797 and scene.playerAuras.y==47)
                        assert(scene.playerPortrait.x==589 and scene.playerPortrait.y==828)
                        assert(scene.player.x==651 and scene.player.y==823 and scene.player.width==186)
                    end
                end
                if key=="sha" then
                    local p, row, r = scene.player, scene.cooldowns, scene.resource
                    assert(row.count==9 and scene.utilityCooldowns.count==7 and scene.trackedBuffs.count==4)
                    assert(p.x==row.x and p.width==row.width and p.x==r.x and p.width==r.width)
                    assert(row.y+row.height<p.y and r.y+r.height<row.y)
                    local numberTop = r.y+r.height/2-r.config.classPowerTextOffsetY-r.config.classPowerFontSize/2
                    assert(scene.trackedBuffs.y+scene.trackedBuffs.height+1<=numberTop, "buffs cover resource text")
                    assert(scene.playerCast.y>p.y+p.height and scene.playerCast.y+scene.playerCast.height<scene.utilityCooldowns.y)
                    assert(scene.targetdebuff.x+scene.targetdebuff.width<scene.targetbuff.x)
                    assert(scene.actions.y+scene.actions.height<scene.w2.y and scene.w1.x+scene.w1.width<scene.w2.x)
                    if view.width==1440 and view.height==810 then
                        assert(p.x==616.5 and p.y==517 and p.width==207)
                        assert(scene.targetPortrait.x>scene.target.x+scene.target.width)
                        assert(math.abs(row.y-494)<=2 and math.abs(scene.utilityCooldowns.y-557)<=2)
                    end
                    local function fits(a,b) return a.y+a.height<=b.y or a.x+a.width<=b.x end
                    assert(fits(scene.targettarget,scene.quests) and fits(scene.targetPortrait,scene.quests))
                end
                checkHud(scene, S.Client.isForever)
                checkFit(scene,key,view)
                assert(scene.buffReminders, key.." missing preview reminders")
                local res = key~="deck" and key~="cinematic" and key~="glow" and key~="yulu" and key~="sha" and not S.Client.isForever
                assert((scene.battleRes~=nil)==res, key.." battle resurrection preview")
                fullRows(scene)
                if key=="modernDark" or key=="blizzard" then
                    local row=scene.buffReminders
                    row.height=row.height*2+row.gap
                    assert(row.x+row.width+5<=scene.experience.x and scene.experience.width>=300, key.." reminder clearance")
                end
                addLoot(scene, profile, view, S, key)
                local label = key .. " " .. view.width .. "x" .. view.height .. " " .. tostring(count or "group") .. " "
                for i, a in ipairs(scene) do
                    assert(a.x >= -1 and a.y >= -1 and a.x + a.width <= view.width + 1
                        and a.y + a.height <= view.height + 1, label .. a.key .. " outside viewport")
                    for j = i + 1, #scene do
                        local b = scene[j]
                        -- Modern Dark uses a shared background beneath its two footer labels.
                        local footer = key == "modernDark" and a.key == "data1" and (b.key == "data2" or b.key == "data3")
                        local dx = math.min(a.x + a.width, b.x + b.width) - math.max(a.x, b.x)
                        local dy = math.min(a.y + a.height, b.y + b.height) - math.max(a.y, b.y)
                        assert(footer or dx <= 2 or dy <= 2, label .. a.key .. " intersects " .. b.key)
                    end
                end
            end
        end
    end
end
for _,forever in ipairs({false,true}) do
    for _,key in ipairs({"centered","deck","glow","cinematic","yulu","sha"}) do
        _G.MapkoSkin = nil
        local S = H.Setup({root=root, forever=forever, uiWidth=1280,uiHeight=720,
            addons={MSUF_Suite_Skin=true,MSUF_Suite_Tooltips=true}})
        local writes=0
        S.HostBridge.UnitFrameTooltipAPI=function()
            return { SetUnitFrameTooltipSetting=function(field,value)
                assert(MSUF_ActiveProfile==S.InstallerProfiles.LayoutName(key))
                MSUF_DB.general[field]=value
                writes=writes+1
                return true
            end }
        end
        local copy,skin = S.CopyValue,H.FakeSkin()
        local decode,encode=MSUF_TryDecodeCompactString,MSUF_EncodeCompactTable
        MSUF_TryDecodeCompactString=function(text)
            if fixtures[text] then return copy(fixtures[text]) end
            return decode(text)
        end
        MSUF_EncodeCompactTable=function(data,prefix)
            if data.kind~="all" then return encode(data,prefix) end
            fixtures["MSUF3:fitted"]=copy(data)
            return "MSUF3:fitted"
        end
        skin.ProfileIO.PrepareProfile=function(text)
            assert(text==S.Presets.Layout(key,"Skin"))
            return copy(assert(fixtures[text]).payload)
        end
        MSUF_Profiles_ImportIntoNewProfile=function(name,text)
            MSUF_DB=copy(assert(fixtures[text]).payload)
            MSUF_ActiveProfile,MSUF_GlobalDB.profiles[name]=name,MSUF_DB
            return true
        end
        assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite",S)
        if key=="centered" then checkCatalog(S, S.InstallerProfiles.Layouts) end
        if key=="sha" then
            -- Exercise the unpublished profile only in this isolated test world.
            local picker = S.InstallerProfiles
            assert(not picker.Find(key) and not picker.Find("Sha Season 1"))
            local draft = { key, "Sha Season 1", "" }
            table.insert(picker.Layouts, draft)
            checkCatalog(S, {draft})
        end
        local before=MSUF_DB
        assert(S.Installer.Open(nil,false,key))
        local window=MSUFSuiteInstallFrame
        H.Way(window, "full")
        -- The private preset has no card, but the setup still shows and installs it.
        assert(window.layoutPreview.layoutScene.layout==key and (window[key].chosen or key=="sha"))
        local profile=assert(S.ProfileIO.PrepareProfile(S.Presets.Layout(key,"Module"),false))
        for _,size in ipairs({{1280,720},{1280,800},{1024,768},{1920,1080},{2560,1440},{3440,1440}}) do
            if key == "centered" or key == "deck" then checkView(S,profile,key,size[1],size[2]) end
        end
        assert(MSUF_DB==before)
        local ok,reason=S.Installer.Apply()
        assert(ok,reason)
        assert(MSUF_ActiveProfile==S.InstallerProfiles.LayoutName(key) and MSUF_GlobalDB.profiles.Default==before)
        assert(writes==2 and MSUF_DB.general.unitTooltipProvider=="MSUF" and MSUF_DB.general.unitTooltipAnchor=="CURSOR")
        local modules=S.DB.suite.modules
        for _,id in ipairs({"questProgress","announcements","lootRolls","lootToastFilter","objectives","characterPanel","xpBar"}) do
            assert(modules[id].enabled,key.." disabled "..id)
        end
        local micro=skin.Database.GetProfile(MSUF_ActiveProfile).icons.microMenu
        if key == "cinematic" then
            assert(micro.layoutY < modules.xpBar.y - modules.xpBar.height)
            assert(MSUF_DB.player.loadCondHideOutOfCombatNoTarget and MSUF_DB.pet.loadCondHideOutOfCombatNoTarget)
            assert(modules.chat.idleAlpha == 0 and modules.chat.idleFadeDuration > .5)
            assert(modules.chat.idleFadeIn == .3 and modules.chat.messageFading == false)
            local chat = modules.chat
            assert(chat.windowY-chat.padding-2+chat.inputY-chat.inputHeight>=6, "clamped chat input")
            if forever then
                local t = MSUF_DB.target
                assert(t.threatIndicatorAnchor=="LEFT" and t.threatIndicatorOffsetX>=t.width+5)
            end
            assert(modules.cooldownManager.ess_vis == 3 and modules.cooldownManager.ess_fadeTime > 0)
            assert(modules.hudVisibility.enabled and modules.hudVisibility.healthAlert)
            assert(modules.bags.bagBarVisibility==4 and modules.nameplates.friendlyNPCs==5)
            assert(micro.buttonsPerLine==7 and micro.visibility=="mouseover" and micro.layoutMode=="owned")
            assert(micro.iconStyle=="blizzardIcons" and micro.tint=="native" and micro.hoverStyle=="softFill")
            assert(modules.chat.accentColor=="e3ba73" and modules.objectives.titleColor=="f5dfb7")
            assert(modules.damageMeter.titleColor=="f5dfb7" and modules.minimap.borderColor=="705838")
            assert(modules.actionbars.bar2Visibility==4 and modules.actionbars.bar3Visibility==4)
            for _,i in ipairs({1,11,12}) do
                local body = S.ActionBarConditionBody(modules.actionbars, i)
                assert(body:find("combat") and body:find("target") and body:find("fade"), body)
            end
        elseif key == "glow" then
            assert(micro.layoutY < modules.xpBar.y - modules.xpBar.height)
            assert(micro.layoutWidth == modules.minimap.size)
            assert(MSUF_DB.player.portraitShape == "CIRCLE" and MSUF_DB.target.reverseFillBars)
            assert(modules.nameplates.enemyHealthTextOffsetY==0)
            assert(modules.bags.enabled and modules.actionbars.enabled)
            assert(modules.bags.bagBarVisibility==S.BagsBarVisibility.NEVER, "Glow bags overlap the action bar")
            checkGlowBags(S)
            for i=1,2 do
                local body=S.ActionBarConditionBody(modules.actionbars,i)
                assert(body:find("@target,exists",1,true) and body:find("combat") and body:find("fade"),body)
            end
            assert(MSUF_DB.target.portraitOffsetX == -MSUF_DB.target.offsetX)
            assert(MSUF_DB.player.portraitOffsetX == -MSUF_DB.player.offsetX)
        elseif key == "sha" then
            local player, b, cd = MSUF_DB.player, MSUF_DB.bars, modules.cooldownManager
            assert(micro.layoutY < modules.minimap.y - modules.minimap.size)
            assert(cd.ess_perRow==9 and cd.ess_maxIcons==9 and cd.uti_perRow==7 and cd.uti_maxIcons==7)
            assert(b.classPowerTextMode==(forever and "AUTO" or "STAGGER_PERCENT"))
            assert(cd.ess_size*9==player.width and b.classPowerWidth==player.width and player.offsetX==0)
            assert(player.showHP and not player.showName and not player.powerBarDetached and player.textRight=="CURRENT")
            assert(player.absorbAnchorMode==3 and MSUF_DB.target.absorbAnchorMode==3)
            assert(modules.damageMeter.windowCount==2 and modules.damageMeter.w1Type==1 and modules.damageMeter.w2Type==3)
            assert(modules.actionbars.bar1Rows==2 and modules.actionTracker.rows==6)
        elseif key == "yulu" then
            assert(micro.layoutY < modules.minimap.y - modules.minimap.size)
            assert(MSUF_DB.player.texLayerEnabled and MSUF_DB.target.texLayerMirrorH)
            assert(MSUF_DB.player.portraitCastSpellIcon and MSUF_DB.target.portraitCastSpellIcon)
            local cursor = modules.cursorEffects
            assert(cursor.enabled and cursor.showTrail and cursor.trailStyle == 2, "Yulu cursor trail unavailable")
            assert(cursor.look == 5 and cursor.ringShape == 4 and not cursor.showDot and not cursor.showCast)
            assert(cursor.trailColor == "ffdc83" and cursor.trailWidth == 14 and cursor.trailDuration == 150)
            assert(cursor.showGCD and cursor.gcdStyle == 2 and not cursor.gcdDetached and not cursor.gcdOutside)
            assert(modules.chat.windowY > 500 and modules.actionbars.bar5Buttons == 1)
            local ab, cd = modules.actionbars, modules.cooldownManager
            assert(ab.bar5RoundButtons and ab.bar5Background and ab.bar5BackgroundShape==5)
            assert(ab.bar1BackgroundShape==3 and ab.bar2BackgroundShape==4 and modules.chat.panelRound)
            assert(ab.pressRipple and ab.castAnimations and ab.cooldownReadyFlash)
            assert(ab.bar6FadeDuration>0 and ab.bar7FadeDuration>0)
            assert(cd.pressFeedback and cd.ess_readyPulse and cd.pulseCombat and cd.pulseSize>=32)
            assert(cd.pulseY>cd.ess_y and cd.pulseY<0)
            assert(not modules.playerAuras.growRight and modules.bags.enabled)
            assert(modules.bags.bagBarVisibility==S.BagsBarVisibility.OUT_OF_COMBAT)
            assert(modules.bags.bagBarHideMounted and modules.bags.bagBarHideInVehicle)
            local meter = modules.damageMeter
            assert(meter.enabled and meter.windowCount==1 and meter.w1HideWorld and meter.windowEntrance==2)
            assert(not meter.w1HideDungeon and not meter.w1HideRaid and not meter.w1HidePvP)
            assert(cd.animateNewIcons)
            for _, prefix in ipairs({"ess_", "uti_", "buf_"}) do
                assert(cd[prefix.."hideMounted"] and cd[prefix.."hideVehicle"] and cd[prefix.."fadeTime"] > 0)
            end
        else
            assert(micro.layoutX < modules.minimap.x - modules.minimap.size)
        end
        assert(micro.layoutPoint == (key=="deck" and "BOTTOMRIGHT" or "TOPRIGHT"))
        if key == "deck" then
            local meter = modules.damageMeter
            assert(micro.orientation == "horizontal" and micro.buttonsPerLine == 7)
            assert(micro.layoutWidth == meter.w1Width and micro.layoutX == meter.w1X)
            assert(micro.layoutY + 2 * 40 * micro.scale + 6 <= meter.w1Y)
            assert(MSUF_DB.auras3.perUnit.pet.layout.buffAnchor == "TOPRIGHT")
        end
        assert(modules.characterPanel.mode==S.CharacterPanelMode.SUITE)
        assert(modules.flightTimer.enabled==forever)
        if key == "centered" then
            assert(MSUF_DB.player.showPowerBar and MSUF_DB.player.powerBarDetached and MSUF_DB.player.showPowerText)
        end
        assert(MSUF_DB.targettarget.anchorToUnitframe=="target")
        if key ~= "glow" and key ~= "cinematic" then assert(modules.nameplates.enemyTargetStyle==10 and modules.nameplates.enemyTargetLayout==2) end
        assert(modules.questProgress.animate and modules.announcements.animateBanner)
        local buttons = key=="yulu" and 6 or 12
        assert(modules.actionbars.bar1Buttons==buttons and modules.actionbars.bar2Buttons==buttons)
        local cinematic = key == "cinematic"
        assert(modules.lootRolls.urgentTimer and modules.lootToastFilter.minQuality==(cinematic and 2 or 3))
        assert(modules.xpBar.showOnGain == (cinematic or key=="yulu" or key=="sha"))
        if cinematic then
            assert(S.QoLVisualStyles[modules.lootToastFilter.look].accent == "e3ba73")
            for _,notice in ipairs({modules.xpBar,modules.lootToastFilter}) do
                assert(notice.displaySeconds == 4 and notice.fadeIn == .25 and math.abs(notice.fadeOut - .6) < .001)
            end
        else
            assert(modules.lootToastFilter.fadeIn == 0 and modules.lootToastFilter.fadeOut == 0)
        end
        assert(S.DB.suite.resetPreset.layout==key)
        local reset=S.Presets.PageDefaults()
        assert(reset.minimap.size==modules.minimap.size and reset.actionbars.bar1Y==modules.actionbars.bar1Y)
        checkUtilities(S,key,modules)
        checkUtilities(S,key,reset)
        if key=="sha" then
            assert(reset.damageMeter.w1X==modules.damageMeter.w1X and reset.damageMeter.w2Type==3)
            assert(reset.cooldownManager.ess_y==modules.cooldownManager.ess_y)
        end
        if key=="glow" then assert(reset.bags.bagBarVisibility==S.BagsBarVisibility.NEVER) end
        if key=="yulu" then
            assert(reset.bags.bagBarVisibility==S.BagsBarVisibility.OUT_OF_COMBAT and not reset.playerAuras.growRight)
            assert(reset.damageMeter.windowEntrance==2 and reset.cooldownManager.animateNewIcons)
            local cursor = reset.cursorEffects
            assert(cursor.enabled and cursor.trailStyle == 2 and cursor.trailOpacity == 72 and cursor.gcdStyle == 2)
            assert(cursor.showGCD and not cursor.gcdDetached and not cursor.gcdOutside)
        end
        assert(reset.lootRolls.enabled and reset.lootToastFilter.enabled)
        assert(reset.lootToastFilter.look == modules.lootToastFilter.look and reset.lootRolls.look == modules.lootRolls.look)
        assert(reset.damageMeter.barColor == modules.damageMeter.barColor and reset.chat.accentColor == modules.chat.accentColor)
        assert(reset.xpBar.showOnGain == (cinematic or key=="yulu" or key=="sha") and reset.lootToastFilter.fadeOut == modules.lootToastFilter.fadeOut)
        checkPlateAuras(S,key,modules.nameplates)
        checkPlateAuras(S,key,reset.nameplates)
        assert(modules.minimap.trackingIcon==reset.minimap.trackingIcon and modules.minimap.calendarIcon==reset.minimap.calendarIcon)
        local cfg = modules.tooltipAppearance
        local card = checkTooltip(S,key,cfg)
        cfg.enabled, cfg.tooltipLayout = false, {}
        assert(card.Reset() and not cfg.enabled)
        assert(cfg.tooltipLayout.accentColor ~= reset.tooltipAppearance.tooltipLayout.accentColor)
        assert(cfg.tooltipLayout.iconSize == reset.tooltipAppearance.tooltipLayout.iconSize)
        cfg.enabled = true
        checkTooltip(S,key,cfg)
        if key == "centered" then
            local map, a, r = modules.minimap, modules.playerAuras, modules.buffReminders
            assert(a.x >= -60 and a.x <= -50 and a.y == 0 and a.debuffX == 0)
            assert(r.point == 2 and r.x == 0 and r.y == -14)
            assert(reset.playerAuras.x == a.x and reset.buffReminders.point == r.point)
            assert(micro.layoutY <= map.y - 5 * (map.elementSize + map.elementSpacing) - 6)
            assert(S.SuiteProfiles.PageSkinDefaults(skin).icons.microMenu.layoutY == micro.layoutY)
            local targetY, receipt = micro.layoutY, S.RootDB.installation
            local function old()
                receipt.centeredTopRevision, receipt.centeredMenuRevision = nil, nil
                a.iconWidth, a.iconHeight, a.debuffIconWidth, a.debuffIconHeight, a.debuffOffset = 28, 28, 32, 32, 88
                a.perRow = math.max(2, math.min(8, math.floor((S.DB.suite.resetPreset.width / 2 - map.size - 130) / 32)))
                a.x, a.y, r.point, r.x, micro.layoutY = -map.size - 30, -10, 3, 14, -64
            end
            old()
            if forever then a.x, r.x, micro.layoutY = -123, 61, -91 end
            assert(S.SuiteProfiles.SyncActive(MSUF_ActiveProfile))
            S.SuiteProfiles.EnsureCenteredTop()
            micro = skin.Database.GetProfile(MSUF_ActiveProfile).icons.microMenu
            if forever then
                assert(a.x == -123 and r.x == 61 and r.point == 3 and micro.layoutY == -91)
            else
                assert(a.x == reset.playerAuras.x and a.y == 0 and r.point == 2 and r.x == 0, "old positions remain")
                assert(a.debuffOffset == reset.playerAuras.debuffOffset and a.iconWidth == reset.playerAuras.iconWidth)
                assert(micro.layoutY == targetY, "menu not repaired")
            end
            assert(receipt.centeredTopRevision and receipt.centeredMenuRevision)
        end
        if key == "deck" then
            local a,r,m = modules.playerAuras,modules.buffReminders,modules.damageMeter
            local receipt, preset = S.RootDB.installation, S.DB.suite.resetPreset
            local db,host = MSUF_DB,S.HostBridge
            local scale = S.InstallerLayout.CompactScale(preset)
            local targetFocus, targetCast = db.focus.offsetY,db.general.castbarFocusOffsetY
            assert(S.SuiteProfiles.PageSkinDefaults(skin).icons.microMenu.layoutWidth == m.w1Width)
            receipt.deckMenuRevision,receipt.deckLayoutRevision = nil,nil
            a.x,a.y,a.iconWidth,a.iconHeight,a.debuffOffset = -math.max(258,math.floor(238*scale)+30),-10,28,28,88
            a.debuffIconWidth,a.debuffIconHeight,a.debuffX = 32,32,0
            a.perRow=math.max(2,math.min(8,math.floor((preset.width/2+a.x-100)/32)))
            r.point,r.x = 3,14
            -- Recreate the legacy width too, even when the new preset has roomier rows.
            m.w1Width = math.max(150,math.floor(222*scale))
            m.w1Y,m.w1Height = math.floor(100*scale),math.floor(126*scale)
            micro.layoutWidth,micro.orientation,micro.scale,micro.buttonsPerLine = nil,"vertical",1,forever and 14 or 13
            micro.layoutX = modules.minimap.x-modules.minimap.size-5
            db.focus.offsetY,db.general.castbarFocusOffsetY = math.floor(-239*scale+.5),math.floor(18*scale+.5)
            db.auras3.perUnit.pet = {filters={test=true}}
            host.ActiveFrameProfileName = function() return MSUF_ActiveProfile end
            host.CurrentFrameProfile = function() return db end
            host.FrameProfile = function() return db end
            host.ProfileVariantServices = function()
                return {Write=function(owner,path,v)
                    for i=1,#path-1 do owner=owner[path[i]] end
                    owner[path[#path]]=v
                end}
            end
            if forever then
                db.auras3.perUnit.pet.layout={buffGroupOffsetY=42}
                db.focus.offsetY,a.y,r.x,m.w1Y,micro.layoutY=-205,50,82,91,36
            end
            assert(S.SuiteProfiles.SyncActive(MSUF_ActiveProfile))
            assert(S.SuiteProfiles.EnsureDeckLayout())
            micro=skin.Database.GetProfile(MSUF_ActiveProfile).icons.microMenu
            assert(receipt.deckMenuRevision and receipt.deckLayoutRevision and not S.SuiteProfiles.EnsureDeckLayout())
            assert(db.auras3.perUnit.pet.filters.test)
            if forever then
                assert(db.auras3.perUnit.pet.layout.buffGroupOffsetY==42 and db.focus.offsetY==-205)
                assert(a.y==50 and r.x==82 and m.w1Y==91 and micro.layoutY==36)
            else
                assert(a.x==reset.playerAuras.x and a.y==reset.playerAuras.y and a.debuffX==-15 and r.x==0 and r.point==2)
                assert(micro.layoutX==m.w1X and micro.orientation=="horizontal" and m.w1Y==reset.damageMeter.w1Y)
                assert(m.w1Width==reset.damageMeter.w1Width and micro.layoutWidth==m.w1Width)
                assert(db.auras3.perUnit.pet.layout.buffAnchor=="TOPRIGHT")
                assert(db.focus.offsetY==targetFocus and db.general.castbarFocusOffsetY==targetCast)
            end
        end
        local opt=S.CopyValue(profile.suite.modules)
        S.Presets.SetupDefaults(opt,key)
        S.Presets.ApplyLayout(opt,{layout=key,width=1280,height=720,overrides={lootRolls=false,questProgress=false,tooltipAppearance=false,nameplates=false}})
        assert(not opt.lootRolls.enabled and not opt.questProgress.enabled and not opt.tooltipAppearance.enabled and not opt.nameplates.enabled)
        assert(S.Presets.ApplyFrameTooltips({suite={modules=opt}}))
        assert(S.Presets.ApplyFrameTooltips(S.DB,{unit="blizzard"}) and writes==2)
    end
end
print("Eleven presets, both clients, 71 shared viewports plus Sha 1440x810, Yulu 2558x1437 and 1085x720 and two narrow Modern Dark cases, party and raid layouts, installs and resets")
"""


def main():
    root = Path(sys.argv[1]).resolve()
    fixtures = {}
    unit = literal(PRESETS / "ModernDarkFactory.lua", "Suite.ModernDarkUnitFramesCompact")
    fixtures[unit] = decode(unit, "MSUF3:")
    for key in factory.LAYOUTS:
        file = PRESETS / (key + "Factory.lua")
        assert file.read_text(encoding="utf-8").strip() == factory.build(key).strip()
        for part, prefix in (("Frames", "MSUF3:"), ("Module", factory.MODULE), ("Skin", "MSKIN1:")):
            text = literal(file, "Suite." + key + part + "Compact")
            value = decode(text, prefix)
            assert b"actionBarKeys" not in value
            fixtures[text[7:] if part == "Module" else text] = value
    for key in ("Sha", "Yulu", "Cinematic", "Glow", "Nexus", "PreMidnight", "PreMidnightForever", "ModernDark", "Blizzard", "Wayfarer"):
        for part, prefix in (("Frames", "MSUF3:"), ("Module", factory.MODULE)):
            source = (CORE / (key + "Defaults.lua") if key.startswith("PreMidnight") and part == "Module"
                      else PRESETS / (key + "Factory.lua"))
            text = literal(source, "Suite." + key + part + "Compact")
            fixtures[text[7:] if part == "Module" else text] = decode(text, prefix)
    assert (PRESETS / "GlowFactory.lua").read_text(encoding="utf-8").strip() == glow.build().strip()
    assert (PRESETS / "CinematicFactory.lua").read_text(encoding="utf-8").strip() == cinematic.build().strip()
    assert (PRESETS / "YuluFactory.lua").read_text(encoding="utf-8").strip() == yulu.build().strip()
    assert (PRESETS / "ShaFactory.lua").read_text(encoding="utf-8").strip() == sha.build().strip()
    skin = literal(PRESETS / "ShaFactory.lua", "Suite.ShaSkinCompact")
    fixtures[skin] = decode(skin, "MSKIN1:")
    skin = literal(PRESETS / "YuluFactory.lua", "Suite.YuluSkinCompact")
    fixtures[skin] = decode(skin, "MSKIN1:")
    skin = literal(PRESETS / "CinematicFactory.lua", "Suite.CinematicSkinCompact")
    fixtures[skin] = decode(skin, "MSKIN1:")
    skin = literal(PRESETS / "GlowFactory.lua", "Suite.GlowSkinCompact")
    fixtures[skin] = decode(skin, "MSKIN1:")
    script = CHECK.replace("FIXTURES", lua_literal(fixtures), 1)
    return subprocess.run([LUA, "-", str(root)], input=script, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
