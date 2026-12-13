"""Apply the Suite's local Chat and Flight Route presets to installer profiles."""
from build_modern_dark_factory import put


def apply_travel_presets(suite, classic):
    modules = suite[b"modules"]
    for key in (b"chat", b"flightTimer"):
        suite.get(b"moduleLooks", {}).pop(key, None)
    panel = "100f0d" if classic else "21170f"
    gold = "ffd15d" if classic else "efbd65"
    put(modules[b"chat"], look=10 if classic else 9,
        panelColor=panel, panelAlpha=75 if classic else 78,
        borderColor="ad8448" if classic else "997541", borderSize=1, borderAlpha=90, insetBorder=True,
        accentColor=gold, accentAlpha=92, tabActiveColor=gold, tabInactiveColor="d8ccad" if classic else "d6c6ab",
        tabPanel=False, hideTabArt=True, tabClassColor=False, tabAccent=True, tabHeight=24,
        tabPadding=10 if classic else 6, tabGap=3, tabPanelGap=0, tabIndividualPanels=False,
        sidebarPanel=False, sidebarWidth=28, headerToolbar=not classic, toolbarHoverOnly=False,
        minimalChrome=False, panelGradient=False, padding=4, inputPanel=True, inputColor=panel, inputAlpha=92,
        idleFadeDuration=0, messageFading=False, coloredUnreadTabs=False, idleSeconds=0, idleAlpha=20,
        animateInput=False, font="", tabFont="", fontSize=16 if classic else 12, tabFontSize=16 if classic else 0,
        fontOutline=1, fontRendering=1, fontShadow=2, fontShadowOpacity=100, fontShadowDistance=1)
    if not classic:
        # Wayfarer uses the compact header and a quieter version of the local Modern RPG look.
        put(modules[b"chat"], separateHeader=True, panelColor="21160e", panelAlpha=68, inputColor="21160e",
            accentColor="efb452", tabActiveColor="ffca70", tabInactiveColor="c6ad89", borderColor="83633a",
            borderAlpha=78, padding=10, tabHeight=20, tabPadding=6, tabGap=3, fontSize=12, tabFontSize=11,
            allTimestamps=True, timestampFormat="%H:%M", windowX=28, windowY=76, windowWidth=332, windowHeight=96,
            inputTop=False, inputHeight=20, inputY=0, hideNativeButtons=True, tabY=0, tabX=0)
    put(modules.setdefault(b"flightTimer", {}), enabled=True, displayStyle=4 if classic else 3,
        width=432 if classic else 400, fontSize=12, showStops=True, barHeight=5, barSpark=True,
        routePreview=True, hideDisplay=False, classColor=False, replaceXPBar=False)
