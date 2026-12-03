"""Where a bundled Suite profile string lives.

The standard Suite and Forever factories load with the core (MSUF_Suite/Core).
The optional setup layouts are the load-on-demand MSUF_Suite_Presets addon
(MSUF_Suite/Core/Presets.lua); its TOC is the list of those files.
"""
from pathlib import Path

PRESETS = "MSUF_Suite_Presets"


def preset_files(root):
    toc = Path(root) / PRESETS / (PRESETS + "_Mainline.toc")
    lines = toc.read_text(encoding="utf-8-sig").splitlines()
    return {line.strip() for line in lines if line.strip().endswith(".lua")}


def factory_file(root, filename):
    folder = PRESETS if filename in preset_files(root) else "MSUF_Suite/Core"
    return Path(root) / folder / filename

def default_factory_source(host):
    """The Core loader moved the frame defaults into their own shipping data file."""
    defaults = host / "MidnightSimpleUnitFrames/State/Defaults"
    data = defaults / "MSUF_Defaults_FactoryData.lua"
    return data if data.is_file() else defaults / "MSUF_Defaults_Shell.lua"
