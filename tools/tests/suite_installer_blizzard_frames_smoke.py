"""Installer "Blizzard default" reaches every unit frame of every shipped frame factory.

InstallerFrameColors.Apply writes frame ownership only into unit tables the
payload carries. Every bundled frame layout, and MSUF 7.0's own factories that
the Suite prefers, must therefore carry each unit MSUF can draw. pettarget may
be absent: MSUF's defaults keep it disabled and Blizzard has no pet target frame.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_forever_factory_preview import decode
from build_modern_dark_factory import literal
from factory_sources import PRESETS, default_factory_source

UNITS = ("player", "target", "targettarget", "focus", "focustarget", "pet", "boss", "arena")


def frame_payload(envelope):
    # HostBridge's FrameEnvelope prefers the full snapshot of Wago exports.
    full = envelope.get(b"msuf6")
    if isinstance(full, dict) and isinstance(full.get(b"payload"), dict):
        return full[b"payload"]
    return envelope[b"payload"]


def main():
    root = Path(sys.argv[1])
    host = root.parent / "MidnightSimpleUnitFrames-7.0"
    sources = [(path, "Suite." + name) for folder in (root / "MSUF_Suite/Core", root / PRESETS)
               for path in sorted(folder.glob("*.lua"))
               for name in re.findall(r"^Suite\.(\w+FramesCompact)\s*=", path.read_text(encoding="utf-8-sig"), re.M)]
    assert len(sources) >= 8, "shipped frame factories not found"
    sources += [(default_factory_source(host), "MSUF.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT"),
                (host / "MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_ForeverFactory.lua",
                 "MSUF.MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT"),
                (host / "MidnightSimpleUnitFrames_Options/State/MSUF_Defaults_ModernDark.lua",
                 "MSUF.MSUF_MODERN_DARK_PROFILE_COMPACT")]
    for path, name in sources:
        payload = frame_payload(decode(literal(path, name), "MSUF3:"))
        missing = [unit for unit in UNITS if not isinstance(payload.get(unit.encode()), dict)]
        assert not missing, f"{name} lacks unit tables {missing}; Blizzard default would leave them on MSUF"
    print(f"installer Blizzard default: {len(sources)} shipped frame factories carry every MSUF unit frame")


if __name__ == "__main__":
    main()
