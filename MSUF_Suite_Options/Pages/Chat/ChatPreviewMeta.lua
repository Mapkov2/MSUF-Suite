local _, P = ...
-- What the Chat preview edits and animates (pattern v2), as data for the shared
-- preview tools: PreviewResize (grips + the exact size field), PreviewLayerMenu
-- (z-order) and PreviewMotion (one throttled driver). Data only; nothing runs
-- at load. Handle ids are ui.targets keys in ChatPreview.lua (R.elements
-- prefixes, the sidebar body, ChatPreviewLinks' link keys); part = the
-- registry part (ChatRegistryData.lua) the handle selects.
--
-- handles[id]:
--   move   = { x = key, y = key, gate = key, hint = code, lock = key } drag + arrow keys + exact
--            X/Y in the selection bar (ChatPreviewPositions.Write). gate: refused while that key
--            is off; hint: the registry hint shown with a "Turn on" chip. lock: the key a move
--            turns on in the same write, as MSUF Edit Mode does (the window's anchor).
--   moved  = key   set by a drag, cleared by Reset position and the part Reset (no row).
--   resize = { width = key, height = key, font = key, gate = key, hint = code, grow = point,
--              lock = key, shared = key, sharedFont = key, own = key }
--            grips write once on release (one undo step). font = text size: corner grips +
--            the selection bar's size field. lock: turned on in the same write (Edit Mode's
--            "keep the window at a fixed size"); the grips start from the drawn size while it
--            is off. own/shared/sharedFont: a bubble sizes its own width and text while its
--            "own bubble look" is on, else the shared ones. "<module>:<rule>" keys belong to that catalog module
--            (the messenger). grow: the point that stays fixed. "side" = the
--            edge next to the chat window (sidebarSide 1 = left: RIGHT fixed; 2: LEFT fixed).
--            Limits come from the catalog rule (P.catalog.chat.rules[key].min/max/step);
--            zero: what 0 means, the reset value ("native" = Blizzard's size, "auto" = the
--            width matches the chat and the height follows Blizzard); grips write real pixels.
--   layer  = nil on every handle: the Chat page has no layer setting (the layer menu
--            only lists overlapping parts for picking).
--   select = true: the handle only selects its part (no geometry of its own).
local Meta = {}
P.ChatPreviewMeta = Meta

Meta.handles = {
    window = { part = "window",
        move = { x = "windowX", y = "windowY", lock = "lockWindowPosition" },
        resize = { width = "windowWidth", height = "windowHeight", lock = "lockWindowSize", grow = "BOTTOMLEFT" } },
    messageText = { part = "messages",
        move = { x = "messageTextX", y = "messageTextY" },
        resize = { font = "fontSize", grow = "BOTTOMLEFT", growInsertTop = "TOPLEFT", zero = "native" } },
    tab = { part = "tabs",
        move = { x = "tabX", y = "tabY" },
        resize = { height = "tabHeight", font = "tabFontSize", grow = "BOTTOMLEFT", zero = "native" } },
    input = { part = "input",
        move = { x = "inputX", y = "inputY" },
        resize = { width = "inputWidth", height = "inputHeight", grow = "TOPLEFT", growInputTop = "BOTTOMLEFT",
            zero = "auto" } },
    copyButton = { part = "copy", move = { x = "copyButtonX", y = "copyButtonY", gate = "copyMessages", hint = "H4" } },
    sidebar = { part = "sidebar", select = true,
        resize = { width = "sidebarWidth", gate = "sidebarPanel", hint = "H1", grow = "side" } },
    -- Links: select only (ChatPreviewLinks.lua; toolbar buttons in Toolbar.lua's TOOLS order).
    look = { part = "chat", select = true },
    headerOpacity = { part = "tabs", select = true, reveal = "headerOpacity" },
    headerToolbar = { part = "toolbar", select = true },
    toolbarLocked = { part = "toolbar", select = true },
    copyMessages = { part = "copy", select = true },
    lockWindowSize = { part = "window", select = true },
    headerClock = { part = "clock", select = true },
    -- Other windows (ChatPreviewExtras.lua): the whisper messenger's window.
    messenger = { part = "messenger", view = "messenger",
        resize = { width = "chatMessenger:width", height = "chatMessenger:height", grow = "TOPLEFT" } },
    messengerText = { part = "messenger", view = "messenger",
        resize = { font = "chatMessenger:fontSize", grow = "TOPLEFT" } },
}
-- One speech bubble per source (the Speech bubbles view; every bubble selects the one Speech bubbles
-- part): corner grips size its text, side grips its width; both the source's own while its "own
-- bubble look" is on, else the shared "Bubble text size" / "Widest bubble text".
for _, key in ipairs({ "Nearby", "Yell", "Party", "Raid", "Creature", "Emote" }) do
    Meta.handles["bubble" .. key] = { part = "bubbles", view = "bubbles",
        resize = { width = "bubbleWidth" .. key, font = "bubbleSize" .. key, shared = "bubbleMaxWidth",
            sharedFont = "bubbleFontSize", own = "bubbleOwn" .. key, gate = "styleBubbles", grow = "TOPLEFT" } }
end
-- The five sidebar icons: their position is set here; each selects the Button sidebar part.
for index = 1, 7 do
    local prefix = "sidebarButton" .. index
    Meta.handles[prefix] = { part = "sidebar", moved = prefix .. "Moved",
        move = { x = prefix .. "X", y = prefix .. "Y", gate = "sidebarPanel", hint = "H1" } }
end

-- Samples that animate in the game. PreviewMotion runs them only while the
-- preview is visible, out of combat and while one of `keys` is on. driver:
-- "engine" = the runtime's own AnimationGroup on the sample regions; "tick" =
-- the shared throttled driver; "event" = hover/focus only, no tick. Long
-- waits (idle, message visibility) are compressed in the loop (owner
-- question); the fades themselves keep their real durations.
Meta.motion = {
    { id = "inputOpen", handles = "input", keys = "animateInput", timing = "inputAnimationDuration",
        driver = "engine", source = "MSUF_Suite_Chat/InputAnimation.lua:144-152",
        entry = "MSUF_Suite_Chat/InputAnimation.lua:218 S.ChatPreviewInputAnimation" },
    { id = "messagePush", handles = "messageText input", keys = "inputPushMessages", timing = "inputAnimationDuration",
        driver = "tick", source = "MSUF_Suite_Chat/InputAnimation.lua:48-99", requires = "inputTop=false" },
    { id = "demoLine", handles = "messageText tab", keys = "messageFading coloredUnreadTabs idleSeconds",
        driver = "tick", source = "MSUF_Suite_Chat/Fade.lua:104-108 C.ChatActivity; MSUF_Suite_Chat/Unread.lua:40-49" },
    { id = "messageFade", handles = "messageText", keys = "messageFading",
        timing = "messageTimeVisible messageFadeDuration", driver = "tick",
        source = "MSUF_Suite_Chat/Appearance.lua:101-112" },
    { id = "idleFade", handles = "window tab sidebar input", keys = "idleSeconds",
        timing = "idleSeconds idleFadeDuration idleFadeIn idleAlpha", driver = "tick",
        source = "MSUF_Suite_Chat/Fade.lua:54-76; MSUF_Suite_Chat/FadeAnimation.lua:37-54" },
    { id = "clock", handles = "headerClock", keys = "headerClock", timing = "minute boundary", driver = "tick",
        source = "MSUF_Suite_Chat/HeaderClock.lua:49-78" },
    { id = "minimalChrome", handles = "window tab", keys = "minimalChrome", driver = "tick",
        source = "MSUF_Suite_Chat/MinimalChrome.lua:47-79" },
}
-- All of them run in ChatPreviewMotion.lua (one Track on the shared driver), except
-- inputOpen and messagePush, which the runtime's preview painter plays itself.
