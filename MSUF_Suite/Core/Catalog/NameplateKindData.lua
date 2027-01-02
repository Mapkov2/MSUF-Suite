local _, NS = ...
-- The settings that were shared by several plate types, or kept under another type's name, before every plate type
-- got its own copy (NameplateKinds.lua explains the naming). One entry per split setting: the key it had, under the
-- plate types it applies to (bit sum: enemy 1, neutral 2, friendly 4, friendly NPC 8). The step
-- Steps.NameplatePerType (SuiteMigrations.lua) moved existing profiles over; a new split setting needs a new step.
NS.NameplateKindData = {
    { 15,
        "barGeometry plateSize selectionDim selectionDimPercent barsOverride barsOverrideSaved healthChange nativeHealthFillTexture " ..
        "nativeFocusHealthFillTexture nativeHealthBackgroundTexture healthGradientEnabled healthGradientStrength " ..
        "healthGradientColor healthGradientDirLeft healthGradientDirRight healthGradientDirUp healthGradientDirDown " ..
        "healthGlossEnabled healthGlossStrength roundedHealth nameplateAbsorbMode nameplateHealAbsorbMode " ..
        "nameplateHideIncomingHeals nameFormattingEnabled nameTextUseCustomSettings levelAppearance nameplateHideMaxLevel " ..
        "nativeCastFillTexture nativeCastBackgroundTexture castOutlineSize castOutlineColor castTargetHighlightStyle castSeamLine nativeCastFillColor " ..
        "nativeCastLockedColor interruptFeedbackEnabled interruptFeedbackShared interruptFeedbackDuration " ..
        "interruptFeedbackColor interruptFeedbackFlash interruptFeedbackWho castIconCombinedHeight auraClickthrough " ..
        "labelTextEnabled labelTextOutline labelTextRendering labelTextShadow labelTextShadowOpacity labelTextShadowDistance " ..
        "auraTextRendering auraTextShadow auraTextShadowOpacity auraTextShadowDistance interruptTextColor " ..
        "auraFont auraTextOutline auraSwipe auraSwipeAlpha auraDispelHighlight auraEnrageHighlight " ..
        "auraPandemicHighlight auraPandemicColor auraHighlightSize auraLargeSpellsRetail auraLargeSpellsForever " ..
        "auraGlowSpellsRetail auraGlowSpellsForever auraPandemicSpellsRetail auraPandemicSpellsForever auraTimePoint auraTimeX " ..
        "auraTimeY auraTimeColor auraTimeSize auraTimeText auraStackPoint auraStackX auraStackY auraStackColor auraStackSize " ..
        "auraStackText enemyTargetMarker enemyTargetLockPulse enemyTargetAnchor " ..
        "enemyTargetMarkerSize enemyTargetOffsetX enemyTargetOffsetY enemyTargetPrimaryOffsetX " ..
        "enemyTargetPrimaryOffsetY enemyTargetMirrorOffsetX enemyTargetMirrorOffsetY enemyTargetStyle enemyTargetLayout " ..
        "enemyTargetLockRatio enemyTargetHeight enemyTargetGap enemyTargetOutline enemyTargetOutlineColor enemyTargetOpacity " ..
        "mouseoverMarkerEnabled mouseoverMarkerStyle mouseoverMarkerPosition mouseoverMarkerSize mouseoverMarkerColor mouseoverExcludeTarget " ..
        "mouseoverHighlightAlpha mouseoverTextureEnabled mouseoverTexture mouseoverTextureColor mouseoverTextureAlpha " ..
        "mouseoverBorderSize mouseoverBorderHideTarget " ..
        "mouseoverGlow mouseoverGlowColor mouseoverGlowSize mouseoverGlowAlpha " ..
        "mouseoverGlowStyle mouseoverGlowLines mouseoverGlowThickness mouseoverGlowSpeed " ..
        "enemyTargetDirection enemyTargetColor targetClassResource targetClassResourceWidth targetClassResourceHeight " ..
        "targetClassResourceY highlightBorderSize selectionBorder highlightPriority highlightOrder selectionTargetColor " ..
        "highlightTarget hideTargetBorder selectionFocusColor highlightFocus mouseoverHighlight mouseoverHighlightColor highlightMouseoverColor " ..
        "highlightMouseover focusScaleEnabled focusScalePercent castingScaleEnabled castingScalePercent look" },
    { 3,
        "enemyHealthWidthDelta enemyHealthHeightDelta enemyHealthOffsetX enemyHealthOffsetY enemyRoleColors " ..
        "enemyBaseFillEnabled enemyBaseFillColor enemyAggroFillEnabled enemyAggroFillColor enemyAggroPulse " ..
        "enemyHealthColorPriority enemyHealthColorOrder " ..
        "enemyUnitFrameColors enemyColorsInDungeons enemyColorsOutside enemyQuestColors enemyMeleeEnabled enemyCasterEnabled " ..
        "enemyMinibossEnabled enemyBossEnabled enemyQuestEnabled enemyTappedEnabled enemyFocusEnabled enemyNeutralEnabled " ..
        "enemyTrivialEnabled enemyMeleeColor enemyCasterColor enemyMinibossColor enemyBossColor enemyQuestColor " ..
        "enemyTappedColor enemyFocusColor enemyNeutralColor enemyTrivialColor questReactionColors questNeutralColor " ..
        "questHostileColor enemyTankMode enemyThreatLostEnabled enemyThreatWarningEnabled enemyOtherTankEnabled " ..
        "enemyThreatLostColor enemyThreatWarningColor enemyTankModeColor enemyOtherTankColor enemyThreatTransitionEnabled " ..
        "enemyThreatTransitionColor castHealthColors castHealthInterruptible castHealthLocked auraColorsEnabled auraColorsAll " ..
        "auraColorsNoneEnabled auraColorsNone auraColorsIndividual auraColorsData enemySlantedHealth slantedDirection " ..
        "enemyNameOffsetX enemyNameOffsetY enemyNameRelativeAnchor threatNameColor enemyTextEnabled enemyCustomFont " ..
        "enemyTextRendering enemyTextShadowOpacity enemyTextShadowDistance " ..
        "enemyNameStyleOverride enemyNameShorteningOverride enemyCastStyleOverride enemyHealthTextStyleOverride " ..
        "enemyHealthTextFont enemyHealthTextOutline enemyHealthTextRendering enemyHealthTextShadow enemyHealthTextShadowOpacity enemyHealthTextShadowDistance " ..
        "enemyCastTextRendering enemyCastTextShadowOpacity enemyCastTextShadowDistance " ..
        "enemyHealthTextColorEnabled enemyHealthTextColor enemyLevelTextColorEnabled enemyLevelTextColor " ..
        "enemyCastTextColorEnabled enemyCastTextColor enemyCastTimeColorEnabled enemyCastTimeColor " ..
        "enemyCastTargetColorEnabled enemyCastTargetColor " ..
        "enemyPowerTextOutline enemyPowerTextRendering enemyPowerTextShadow enemyPowerTextShadowOpacity enemyPowerTextShadowDistance " ..
        "enemyTextShadow enemyNameSize enemyTextOutline enemyNameFont enemyNameSizeOverride enemyNameVisible enemyNameMouseover " ..
        "enemyNameFadeIn enemyNameFadeOut enemyNameFormat enemyNameMaxChars enemyNameClipSide enemyNameNoEllipsis " ..
        "enemyNameDuringCast enemyNameCastAlpha enemyMirrorHeader enemyHealthTextOffsetX enemyHealthTextOffsetY " ..
        "enemyHealthTextSize enemyHealthTextSizeOverride enemyHealthTextVisible enemyHealthTextMouseover enemyHealthTextFadeIn " ..
        "enemyHealthTextFadeOut enemyLevelAnchor enemyLevelOffsetX enemyLevelOffsetY enemyLevelColor enemyLevelSize " ..
        "enemyLevelEnabled enemyLevelElite enemyCastWidthDelta enemyCastHeight enemyCastOffsetX enemyCastOffsetY " ..
        "enemyCastWidthMode enemyCastManualWidth enemyCastForeground enemyCastTextOffsetX enemyCastTextOffsetY enemyCastTextEnabled " ..
        "enemyCastCustomFont enemyCastTextShadow enemyCastSize enemyCastOutline enemyCastFont enemyCastSizeOverride " ..
        "enemyCastTimeOffsetX enemyCastTimeOffsetY enemyCastTimeFormat enemyCastTimeSize enemyCastTimeEnabled enemyCastIconSize " ..
        "enemyCastIconOffsetX enemyCastIconOffsetY enemyCastIconRelativeAnchor enemyCastIconZoom enemyCastIconBorder " ..
        "enemyCastIconBorderSize enemyCastIconBorderColor enemyCastTargetOffsetX enemyCastTargetOffsetY enemyCastShieldOffsetX " ..
        "enemyCastShieldOffsetY enemyPowerEmbed enemyPowerDetached enemyPowerDetachedWidth enemyPowerDetachedHeight " ..
        "enemyPowerDetachedLayer enemyPowerWidth enemyPowerHeight enemyPowerOffsetX enemyPowerOffsetY enemyPowerSmooth " ..
        "enemyPowerChunked enemyPowerSource enemyPowerBorder enemyPowerBorderSize enemyPowerBackgroundAlpha powerFillTexture " ..
        "powerBackgroundTexture enemyPowerBorderColor enemyPowerLossColor enemyPowerByType enemyPowerColor " ..
        "enemyPowerBackgroundColor enemyPowerTextColor enemyPowerTextVisible enemyPowerTextMouseover enemyPowerTextFadeIn " ..
        "enemyPowerTextFadeOut enemyPowerTextMode enemyPowerTextSize enemyPowerTextAnchor enemyPowerTextOffsetX " ..
        "enemyPowerTextOffsetY enemyPowerEnabled powerGradientEnabled powerGradientStrength powerGradientColor " ..
        "powerGradientDirLeft powerGradientDirRight powerGradientDirUp powerGradientDirDown powerGlossEnabled " ..
        "powerGlossStrength enemyAurasOffsetX enemyAurasOffsetY auraEnemyDebuffScale auraEnemyDebuffLayer auraEnemyDebuffAlpha " ..
        "auraEnemyDebuffClickthrough enemyBuffsOffsetX enemyBuffsOffsetY auraEnemyBuffScale auraEnemyBuffLayer " ..
        "auraEnemyBuffAlpha auraEnemyBuffClickthrough enemyControlAuraOffsetX enemyControlAuraOffsetY auraEnemyControlScale " ..
        "auraEnemyControlLayer auraEnemyControlAlpha auraEnemyControlClickthrough auraEnemyCustom1Anchor auraEnemyCustom1Growth " ..
        "auraEnemyCustom1Max auraEnemyCustom1Size auraEnemyCustom1HeightPercent auraEnemyCustom1PerRow auraEnemyCustom1Gap " ..
        "auraEnemyCustom1Layer auraEnemyCustom1OffsetX auraEnemyCustom1OffsetY auraEnemyCustom1Padding auraEnemyCustom1IconSkin " ..
        "auraEnemyCustom1Pandemic auraEnemyCustom1Zoom auraEnemyCustom1Alpha auraEnemyCustom1Dispel auraEnemyCustom1Swipe " ..
        "auraEnemyCustom1SwipeDirection auraEnemyCustom1DurationBarColor auraEnemyCustom1StackText auraEnemyCustom1StackPoint " ..
        "auraEnemyCustom1StackSize auraEnemyCustom1TimeText auraEnemyCustom1TimeDecimals auraEnemyCustom1TimePoint " ..
        "auraEnemyCustom1TimeSize auraEnemyCustom1StackX auraEnemyCustom1StackY auraEnemyCustom1TimeX auraEnemyCustom1TimeY " ..
        "auraEnemyCustom1Visible auraEnemyCustom1Missing auraEnemyCustom1MissingAlpha auraEnemyCustom1Name auraEnemyCustom1Type " ..
        "auraEnemyCustom1Display auraEnemyCustom1HideDuplicates auraEnemyCustom1Sort auraEnemyCustom1Order " ..
        "auraEnemyCustom1OnlyMine auraEnemyCustom1HidePermanent auraEnemyCustom1MaxDuration auraEnemyCustom1SpellsRetail " ..
        "auraEnemyCustom1SpellsForever auraEnemyCustom1DurationBar auraEnemyCustom1DurationBarDisplay " ..
        "auraEnemyCustom1DurationBarHeight auraEnemyCustom1DurationBarPosition auraEnemyCustom1DurationBarDirection " ..
        "auraEnemyCustom1Tooltip auraEnemyCustom1Clickthrough auraEnemyCustom2Anchor auraEnemyCustom2Growth auraEnemyCustom2Max " ..
        "auraEnemyCustom2Size auraEnemyCustom2HeightPercent auraEnemyCustom2PerRow auraEnemyCustom2Gap auraEnemyCustom2Layer " ..
        "auraEnemyCustom2OffsetX auraEnemyCustom2OffsetY auraEnemyCustom2Padding auraEnemyCustom2IconSkin " ..
        "auraEnemyCustom2Pandemic auraEnemyCustom2Zoom auraEnemyCustom2Alpha auraEnemyCustom2Dispel auraEnemyCustom2Swipe " ..
        "auraEnemyCustom2SwipeDirection auraEnemyCustom2DurationBarColor auraEnemyCustom2StackText auraEnemyCustom2StackPoint " ..
        "auraEnemyCustom2StackSize auraEnemyCustom2TimeText auraEnemyCustom2TimeDecimals auraEnemyCustom2TimePoint " ..
        "auraEnemyCustom2TimeSize auraEnemyCustom2StackX auraEnemyCustom2StackY auraEnemyCustom2TimeX auraEnemyCustom2TimeY " ..
        "auraEnemyCustom2Visible auraEnemyCustom2Missing auraEnemyCustom2MissingAlpha auraEnemyCustom2Name auraEnemyCustom2Type " ..
        "auraEnemyCustom2Display auraEnemyCustom2HideDuplicates auraEnemyCustom2Sort auraEnemyCustom2Order " ..
        "auraEnemyCustom2OnlyMine auraEnemyCustom2HidePermanent auraEnemyCustom2MaxDuration auraEnemyCustom2SpellsRetail " ..
        "auraEnemyCustom2SpellsForever auraEnemyCustom2DurationBar auraEnemyCustom2DurationBarDisplay " ..
        "auraEnemyCustom2DurationBarHeight auraEnemyCustom2DurationBarPosition auraEnemyCustom2DurationBarDirection " ..
        "auraEnemyCustom2Tooltip auraEnemyCustom2Clickthrough auraEnemyCustom3Anchor auraEnemyCustom3Growth auraEnemyCustom3Max " ..
        "auraEnemyCustom3Size auraEnemyCustom3HeightPercent auraEnemyCustom3PerRow auraEnemyCustom3Gap auraEnemyCustom3Layer " ..
        "auraEnemyCustom3OffsetX auraEnemyCustom3OffsetY auraEnemyCustom3Padding auraEnemyCustom3IconSkin " ..
        "auraEnemyCustom3Pandemic auraEnemyCustom3Zoom auraEnemyCustom3Alpha auraEnemyCustom3Dispel auraEnemyCustom3Swipe " ..
        "auraEnemyCustom3SwipeDirection auraEnemyCustom3DurationBarColor auraEnemyCustom3StackText auraEnemyCustom3StackPoint " ..
        "auraEnemyCustom3StackSize auraEnemyCustom3TimeText auraEnemyCustom3TimeDecimals auraEnemyCustom3TimePoint " ..
        "auraEnemyCustom3TimeSize auraEnemyCustom3StackX auraEnemyCustom3StackY auraEnemyCustom3TimeX auraEnemyCustom3TimeY " ..
        "auraEnemyCustom3Visible auraEnemyCustom3Missing auraEnemyCustom3MissingAlpha auraEnemyCustom3Name auraEnemyCustom3Type " ..
        "auraEnemyCustom3Display auraEnemyCustom3HideDuplicates auraEnemyCustom3Sort auraEnemyCustom3Order " ..
        "auraEnemyCustom3OnlyMine auraEnemyCustom3HidePermanent auraEnemyCustom3MaxDuration auraEnemyCustom3SpellsRetail " ..
        "auraEnemyCustom3SpellsForever auraEnemyCustom3DurationBar auraEnemyCustom3DurationBarDisplay " ..
        "auraEnemyCustom3DurationBarHeight auraEnemyCustom3DurationBarPosition auraEnemyCustom3DurationBarDirection " ..
        "auraEnemyCustom3Tooltip auraEnemyCustom3Clickthrough auraEnemyDotsAnchor auraEnemyDotsGrowth auraEnemyDotsMax " ..
        "auraEnemyDotsSize auraEnemyDotsHeightPercent auraEnemyDotsPerRow auraEnemyDotsGap auraEnemyDotsLayer " ..
        "auraEnemyDotsOffsetX auraEnemyDotsOffsetY auraEnemyDotsPadding auraEnemyDotsIconSkin auraEnemyDotsPandemic " ..
        "auraEnemyDotsZoom auraEnemyDotsAlpha auraEnemyDotsDispel auraEnemyDotsSwipe auraEnemyDotsSwipeDirection " ..
        "auraEnemyDotsDurationBarColor auraEnemyDotsStackText auraEnemyDotsStackPoint auraEnemyDotsStackSize " ..
        "auraEnemyDotsTimeText auraEnemyDotsTimeDecimals auraEnemyDotsTimePoint auraEnemyDotsTimeSize auraEnemyDotsStackX " ..
        "auraEnemyDotsStackY auraEnemyDotsTimeX auraEnemyDotsTimeY auraEnemyDotsVisible auraEnemyDotsMissing " ..
        "auraEnemyDotsMissingAlpha auraEnemyDotsType auraEnemyDotsDisplay auraEnemyDotsSource auraEnemyDotsHideDuplicates " ..
        "auraEnemyDotsSort auraEnemyDotsOrder auraEnemyDotsOnlyMine auraEnemyDotsHidePermanent auraEnemyDotsMaxDuration " ..
        "auraEnemyDotsIDsRetail auraEnemyDotsIDsForever auraSunder auraEnemyDotsDurationBar auraEnemyDotsDurationBarDisplay " ..
        "auraEnemyDotsDurationBarHeight auraEnemyDotsDurationBarPosition auraEnemyDotsDurationBarDirection auraEnemyDotsTooltip " ..
        "auraEnemyDotsClickthrough enemyRaidIconSize enemyRaidIconOffsetX enemyRaidIconOffsetY enemyRaidRelativeAnchor " ..
        "enemyRaidIcon enemyClassificationOffsetX enemyClassificationOffsetY enemyEliteMarkerAnchor enemyEliteMarkerSize " ..
        "enemyEliteOffsetX enemyEliteOffsetY enemyEliteMarker enemyQuestMarkerAnchor enemyQuestMarkerSize enemyQuestOffsetX " ..
        "enemyQuestOffsetY enemyQuestMarker enemyFocusMarkerStyle enemyFocusMarkerDirection enemyFocusMarkerSize enemyFocusMarkerX enemyFocusMarkerY " ..
        "enemyFocusMarkerColor enemyFocusMarker enemyThresholdPercent enemyThresholdWidth enemyThresholdColor " ..
        "enemyThresholdEnabled executePulseEnabled executePulsePercent executePulseAlpha executePulseColor " ..
        "enemySoftTargetOffsetX enemySoftTargetOffsetY enemyStatusDeadAnchor enemyStatusDeadOffsetX enemyStatusDeadOffsetY " ..
        "enemyStatusDeadLayer enemyStatusDeadColor enemyStatusDeadSize enemyStatusDead enemyStatusCombatSize " ..
        "enemyStatusCombatAnchor enemyStatusCombatOffsetX enemyStatusCombatOffsetY enemyStatusCombatLayer enemyStatusCombat " ..
        "enemyStatusBossNumberAnchor enemyStatusBossNumberOffsetX enemyStatusBossNumberOffsetY enemyStatusBossNumberLayer " ..
        "enemyStatusBossNumberColor enemyStatusBossNumberSize enemyStatusBossNumber enemyBackdropAlpha enemyBackdropColor " ..
        "enemyBackdropEnabled enemyBorderEnabled enemyBorderSize enemyBorderStyle enemyOutlineMode enemyNativeBorderEnabled " ..
        "enemyBorderColor threatFrameColor enemyOuterFrameSize enemyOuterFrameColor enemyOuterFrame enemyEffectSize " ..
        "enemyGlowStyle enemyGlowLines enemyGlowThickness enemyGlowSpeed " ..
        "enemyShadowEnabled enemyGlowColor enemyGlowEnabled enemyGlowMode threatFlashColorEnabled threatFlashColor " ..
        "threatHighlightColorEnabled threatHighlightColor highlightAggro highlightAggroColor highlightAggroOverride" },
    { 12,
        "friendlyHealthWidthDelta friendlyHealthHeightDelta friendlyHealthOffsetX friendlyHealthOffsetY friendlyNameOffsetX " ..
        "friendlyNameOffsetY friendlyNameRelativeAnchor friendlyNameColorEnabled friendlyNameColor friendlyTextEnabled " ..
        "friendlyTextRendering friendlyTextShadowOpacity friendlyTextShadowDistance " ..
        "friendlyNameStyleOverride friendlyNameShorteningOverride friendlyCastStyleOverride friendlyHealthTextStyleOverride " ..
        "friendlyHealthTextFont friendlyHealthTextOutline friendlyHealthTextRendering friendlyHealthTextShadow friendlyHealthTextShadowOpacity friendlyHealthTextShadowDistance " ..
        "friendlyCastTextRendering friendlyCastTextShadowOpacity friendlyCastTextShadowDistance " ..
        "friendlyHealthTextColorEnabled friendlyHealthTextColor friendlyLevelTextColorEnabled friendlyLevelTextColor " ..
        "friendlyCastTextColorEnabled friendlyCastTextColor friendlyCastTimeColorEnabled friendlyCastTimeColor " ..
        "friendlyCastTargetColorEnabled friendlyCastTargetColor " ..
        "friendlyCustomFont friendlyTextShadow friendlyNameSize friendlyTextOutline friendlyNameFont friendlyNameSizeOverride " ..
        "friendlyNameVisible friendlyNameMouseover friendlyNameFadeIn friendlyNameFadeOut friendlyNameFormat " ..
        "friendlyNameMaxChars friendlyNameClipSide friendlyNameNoEllipsis friendlyNameDuringCast friendlyNameCastAlpha " ..
        "friendlyHealthTextOffsetX friendlyHealthTextOffsetY friendlyHealthTextSize friendlyHealthTextVisible " ..
        "friendlyHealthTextMouseover friendlyHealthTextFadeIn friendlyHealthTextFadeOut friendlyLevelAnchor " ..
        "friendlyLevelOffsetX friendlyLevelOffsetY friendlyLevelSize friendlyLevelEnabled friendlyLevelElite " ..
        "friendlyCastWidthDelta friendlyCastHeight friendlyCastOffsetX friendlyCastOffsetY friendlyCastWidthMode friendlyCastManualWidth " ..
        "friendlyCastForeground friendlyCastTextOffsetX friendlyCastTextOffsetY friendlyCastTextEnabled friendlyCastCustomFont " ..
        "friendlyCastTextShadow friendlyCastSize friendlyCastOutline friendlyCastFont friendlyCastSizeOverride " ..
        "friendlyCastTimeOffsetX friendlyCastTimeOffsetY friendlyCastTimeFormat friendlyCastTimeSize friendlyCastTimeEnabled " ..
        "friendlyCastIconSize friendlyCastIconOffsetX friendlyCastIconOffsetY friendlyCastIconRelativeAnchor " ..
        "friendlyCastIconZoom friendlyCastIconBorder friendlyCastIconBorderSize friendlyCastIconBorderColor " ..
        "friendlyCastTargetOffsetX friendlyCastTargetOffsetY friendlyCastShieldOffsetX friendlyCastShieldOffsetY " ..
        "friendlyAurasOffsetX friendlyAurasOffsetY auraFriendlyDebuffScale auraFriendlyDebuffLayer auraFriendlyDebuffAlpha " ..
        "auraFriendlyDebuffClickthrough auraFriendlyCustom1Anchor auraFriendlyCustom1Growth auraFriendlyCustom1Max " ..
        "auraFriendlyCustom1Size auraFriendlyCustom1HeightPercent auraFriendlyCustom1PerRow auraFriendlyCustom1Gap " ..
        "auraFriendlyCustom1Layer auraFriendlyCustom1OffsetX auraFriendlyCustom1OffsetY auraFriendlyCustom1Padding " ..
        "auraFriendlyCustom1IconSkin auraFriendlyCustom1Pandemic auraFriendlyCustom1Zoom auraFriendlyCustom1Alpha " ..
        "auraFriendlyCustom1Dispel auraFriendlyCustom1Swipe auraFriendlyCustom1SwipeDirection " ..
        "auraFriendlyCustom1DurationBarColor auraFriendlyCustom1StackText auraFriendlyCustom1StackPoint " ..
        "auraFriendlyCustom1StackSize auraFriendlyCustom1TimeText auraFriendlyCustom1TimeDecimals auraFriendlyCustom1TimePoint " ..
        "auraFriendlyCustom1TimeSize auraFriendlyCustom1StackX auraFriendlyCustom1StackY auraFriendlyCustom1TimeX " ..
        "auraFriendlyCustom1TimeY auraFriendlyCustom1Visible auraFriendlyCustom1Missing auraFriendlyCustom1MissingAlpha " ..
        "auraFriendlyCustom1Name auraFriendlyCustom1Type auraFriendlyCustom1Display auraFriendlyCustom1HideDuplicates " ..
        "auraFriendlyCustom1Sort auraFriendlyCustom1Order auraFriendlyCustom1OnlyMine auraFriendlyCustom1HidePermanent " ..
        "auraFriendlyCustom1MaxDuration auraFriendlyCustom1SpellsRetail auraFriendlyCustom1SpellsForever " ..
        "auraFriendlyCustom1DurationBar auraFriendlyCustom1DurationBarDisplay auraFriendlyCustom1DurationBarHeight " ..
        "auraFriendlyCustom1DurationBarPosition auraFriendlyCustom1DurationBarDirection auraFriendlyCustom1Tooltip " ..
        "auraFriendlyCustom1Clickthrough auraFriendlyCustom2Anchor auraFriendlyCustom2Growth auraFriendlyCustom2Max " ..
        "auraFriendlyCustom2Size auraFriendlyCustom2HeightPercent auraFriendlyCustom2PerRow auraFriendlyCustom2Gap " ..
        "auraFriendlyCustom2Layer auraFriendlyCustom2OffsetX auraFriendlyCustom2OffsetY auraFriendlyCustom2Padding " ..
        "auraFriendlyCustom2IconSkin auraFriendlyCustom2Pandemic auraFriendlyCustom2Zoom auraFriendlyCustom2Alpha " ..
        "auraFriendlyCustom2Dispel auraFriendlyCustom2Swipe auraFriendlyCustom2SwipeDirection " ..
        "auraFriendlyCustom2DurationBarColor auraFriendlyCustom2StackText auraFriendlyCustom2StackPoint " ..
        "auraFriendlyCustom2StackSize auraFriendlyCustom2TimeText auraFriendlyCustom2TimeDecimals auraFriendlyCustom2TimePoint " ..
        "auraFriendlyCustom2TimeSize auraFriendlyCustom2StackX auraFriendlyCustom2StackY auraFriendlyCustom2TimeX " ..
        "auraFriendlyCustom2TimeY auraFriendlyCustom2Visible auraFriendlyCustom2Missing auraFriendlyCustom2MissingAlpha " ..
        "auraFriendlyCustom2Name auraFriendlyCustom2Type auraFriendlyCustom2Display auraFriendlyCustom2HideDuplicates " ..
        "auraFriendlyCustom2Sort auraFriendlyCustom2Order auraFriendlyCustom2OnlyMine auraFriendlyCustom2HidePermanent " ..
        "auraFriendlyCustom2MaxDuration auraFriendlyCustom2SpellsRetail auraFriendlyCustom2SpellsForever " ..
        "auraFriendlyCustom2DurationBar auraFriendlyCustom2DurationBarDisplay auraFriendlyCustom2DurationBarHeight " ..
        "auraFriendlyCustom2DurationBarPosition auraFriendlyCustom2DurationBarDirection auraFriendlyCustom2Tooltip " ..
        "auraFriendlyCustom2Clickthrough auraFriendlyCustom3Anchor auraFriendlyCustom3Growth auraFriendlyCustom3Max " ..
        "auraFriendlyCustom3Size auraFriendlyCustom3HeightPercent auraFriendlyCustom3PerRow auraFriendlyCustom3Gap " ..
        "auraFriendlyCustom3Layer auraFriendlyCustom3OffsetX auraFriendlyCustom3OffsetY auraFriendlyCustom3Padding " ..
        "auraFriendlyCustom3IconSkin auraFriendlyCustom3Pandemic auraFriendlyCustom3Zoom auraFriendlyCustom3Alpha " ..
        "auraFriendlyCustom3Dispel auraFriendlyCustom3Swipe auraFriendlyCustom3SwipeDirection " ..
        "auraFriendlyCustom3DurationBarColor auraFriendlyCustom3StackText auraFriendlyCustom3StackPoint " ..
        "auraFriendlyCustom3StackSize auraFriendlyCustom3TimeText auraFriendlyCustom3TimeDecimals auraFriendlyCustom3TimePoint " ..
        "auraFriendlyCustom3TimeSize auraFriendlyCustom3StackX auraFriendlyCustom3StackY auraFriendlyCustom3TimeX " ..
        "auraFriendlyCustom3TimeY auraFriendlyCustom3Visible auraFriendlyCustom3Missing auraFriendlyCustom3MissingAlpha " ..
        "auraFriendlyCustom3Name auraFriendlyCustom3Type auraFriendlyCustom3Display auraFriendlyCustom3HideDuplicates " ..
        "auraFriendlyCustom3Sort auraFriendlyCustom3Order auraFriendlyCustom3OnlyMine auraFriendlyCustom3HidePermanent " ..
        "auraFriendlyCustom3MaxDuration auraFriendlyCustom3SpellsRetail auraFriendlyCustom3SpellsForever " ..
        "auraFriendlyCustom3DurationBar auraFriendlyCustom3DurationBarDisplay auraFriendlyCustom3DurationBarHeight " ..
        "auraFriendlyCustom3DurationBarPosition auraFriendlyCustom3DurationBarDirection auraFriendlyCustom3Tooltip " ..
        "auraFriendlyCustom3Clickthrough auraFriendlyDotsAnchor auraFriendlyDotsGrowth auraFriendlyDotsMax auraFriendlyDotsSize " ..
        "auraFriendlyDotsHeightPercent auraFriendlyDotsPerRow auraFriendlyDotsGap auraFriendlyDotsLayer auraFriendlyDotsOffsetX " ..
        "auraFriendlyDotsOffsetY auraFriendlyDotsPadding auraFriendlyDotsIconSkin auraFriendlyDotsPandemic auraFriendlyDotsZoom " ..
        "auraFriendlyDotsAlpha auraFriendlyDotsDispel auraFriendlyDotsSwipe auraFriendlyDotsSwipeDirection " ..
        "auraFriendlyDotsDurationBarColor auraFriendlyDotsStackText auraFriendlyDotsStackPoint auraFriendlyDotsStackSize " ..
        "auraFriendlyDotsTimeText auraFriendlyDotsTimeDecimals auraFriendlyDotsTimePoint auraFriendlyDotsTimeSize " ..
        "auraFriendlyDotsStackX auraFriendlyDotsStackY auraFriendlyDotsTimeX auraFriendlyDotsTimeY auraFriendlyDotsVisible " ..
        "auraFriendlyDotsMissing auraFriendlyDotsMissingAlpha auraFriendlyDotsType auraFriendlyDotsDisplay " ..
        "auraFriendlyDotsHideDuplicates auraFriendlyDotsSort auraFriendlyDotsOrder auraFriendlyDotsOnlyMine " ..
        "auraFriendlyDotsHidePermanent auraFriendlyDotsMaxDuration auraFriendlyDotsIDsRetail auraFriendlyDotsIDsForever " ..
        "auraFriendlyDotsDurationBar auraFriendlyDotsDurationBarDisplay auraFriendlyDotsDurationBarHeight " ..
        "auraFriendlyDotsDurationBarPosition auraFriendlyDotsDurationBarDirection auraFriendlyDotsTooltip " ..
        "auraFriendlyDotsClickthrough friendlyRaidIconSize friendlyRaidIconOffsetX friendlyRaidIconOffsetY " ..
        "friendlyRaidRelativeAnchor friendlyRaidIcon enemyTargetHideFriendly friendlySoftTargetOffsetX " ..
        "friendlySoftTargetOffsetY friendlyStatusDeadAnchor friendlyStatusDeadOffsetX friendlyStatusDeadOffsetY " ..
        "friendlyStatusDeadLayer friendlyStatusDeadColor friendlyStatusDeadSize friendlyStatusDead friendlyStatusCombatSize " ..
        "friendlyStatusCombatAnchor friendlyStatusCombatOffsetX friendlyStatusCombatOffsetY friendlyStatusCombatLayer " ..
        "friendlyStatusCombat friendlyBackdropAlpha friendlyBackdropColor friendlyBackdropEnabled friendlyBorderEnabled " ..
        "friendlyBorderSize friendlyBorderStyle friendlyOutlineMode friendlyNativeBorderEnabled friendlyBorderColor " ..
        "friendlyOuterFrameSize friendlyOuterFrameColor friendlyOuterFrame friendlyEffectSize friendlyShadowEnabled " ..
        "friendlyGlowColor friendlyGlowEnabled friendlyGlowMode " ..
        "friendlyGlowStyle friendlyGlowLines friendlyGlowThickness friendlyGlowSpeed" },
    { 8,
        "friendlyClassificationOffsetX friendlyClassificationOffsetY friendlyEliteMarkerAnchor friendlyEliteMarkerSize " ..
        "friendlyEliteOffsetX friendlyEliteOffsetY friendlyEliteMarker friendlyQuestMarkerAnchor friendlyQuestMarkerSize " ..
        "friendlyQuestOffsetX friendlyQuestOffsetY friendlyQuestMarker" },
    { 5,
        "nameplateObjectives nameplateMarkerSize nameplateMarkerX nameplateMarkerY" },
}
