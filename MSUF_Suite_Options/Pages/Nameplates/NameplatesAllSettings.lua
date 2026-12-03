local _, P = ...
-- The Nameplates inspector's "All settings" tab: the shared editor tab
-- (Menu/EditorAllSettings.lua: the selected part's groups in registry order,
-- each collapsible, with the real controls, one panel per part built on its
-- first open). The open groups and the remembered tab stay in the menu state
-- the page always used (MSUF_Suite_NameplatesInspector).
P.NameplatesAllSettings = P.EditorAllSettings.New(P.EditorShell.Module("nameplates"))
