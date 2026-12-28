"""Build the tracked Suite addons and Alpha upload metadata without publishing."""

import argparse
import base64
import hashlib
import json
import posixpath
import re
import subprocess
import xml.etree.ElementTree as ET
import zipfile
import zlib
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def tracked_files(root):
    result = subprocess.run(["git", "ls-files", "-z"], cwd=root, check=True, capture_output=True)
    return sorted(path.decode("utf-8") for path in result.stdout.split(b"\0") if path)


def uncommitted_changes(root):
    """Tracked files that differ from HEAD: the ZIP packs their working-tree bytes while the tag points at HEAD."""
    result = subprocess.run(["git", "status", "--porcelain", "--untracked-files=no"], cwd=root, check=True,
                            capture_output=True)
    return [line[3:] for line in result.stdout.decode("utf-8").splitlines()]


def field(content, name):
    values = re.findall(r"^## " + re.escape(name) + r":\s*([^\r\n]+)", content, re.MULTILINE)
    if len(values) != 1:
        raise ValueError(f"Expected one TOC {name} field")
    return values[0].strip()


def validate_addons(root, files, version):
    addons = sorted({path.split("/")[0] for path in files if path.startswith("MSUF_Suite/")
                     or path.startswith("MSUF_Suite_")})
    dependencies = {}
    for addon in addons:
        tocs = [path for path in files if path.startswith(addon + "/") and path.endswith(".toc")]
        if tocs != [f"{addon}/{addon}_Mainline.toc"]:
            raise ValueError(f"Unexpected client manifests for {addon}: {tocs}")
        content = (root / tocs[0]).read_text(encoding="utf-8-sig")
        if field(content, "Version") != version:
            raise ValueError(f"Mixed release version in {tocs[0]}")
        dependencies[addon] = [value.strip() for value in field(content, "Dependencies").split(",")]
        if addon == "MSUF_Suite_Options" and "MSUF_Suite_EditorContent" not in addons:
            entries = {line.strip().replace("\\", "/") for line in content.splitlines()}
            if "Menu/EditorContent.lua" in entries:
                raise ValueError("Suite Options declares its native editor loader but MSUF_Suite_EditorContent is missing")
        interfaces = {value.strip() for value in field(content, "Interface").split(",")}
        missing = {"120105", "120107", "120200", "16001", "16002"} - interfaces
        if missing:
            raise ValueError(f"Missing release interfaces in {tocs[0]}: {', '.join(sorted(missing))}")
    if dependencies.get("MSUF_Suite") != ["MidnightSimpleUnitFrames"]:
        raise ValueError("MSUF must be the Suite core's required dependency")
    if "MidnightSimpleUnitFrames_Options" not in dependencies.get("MSUF_Suite_Options", []):
        raise ValueError("Suite Options must require MSUF Options")
    external = {"MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options"}
    unknown = {name for required in dependencies.values() for name in required} - dependencies.keys() - external
    if unknown:
        raise ValueError(f"Missing required addon dependencies: {sorted(unknown)}")
    visiting, resolved = set(), {name: name == "MidnightSimpleUnitFrames" for name in external}

    def reaches_host(addon):
        if addon in visiting:
            raise ValueError(f"Required addon dependency cycle includes {addon}")
        if addon not in resolved:
            visiting.add(addon)
            # Visit the ordinary dependencies even after finding a path to MSUF.
            required = [reaches_host(name) for name in dependencies[addon]]
            visiting.remove(addon)
            resolved[addon] = any(required)
        return resolved[addon]

    for addon in addons:
        if not reaches_host(addon):
            raise ValueError(f"{addon} can load without the required MSUF host")
    # One optional language addon carries every canonical, locale-guarded catalog.
    addon = "MSUF_Suite_Locales"
    manifest = f"{addon}/{addon}_Mainline.toc"
    if any(name.startswith("MSUF_Suite_Locale_") for name in addons):
        raise ValueError("Individual Suite language addons must not be packaged")
    if manifest not in files or dependencies.get(addon) != ["MidnightSimpleUnitFrames"]:
        raise ValueError("Missing or unsafe Suite Locales addon")
    locales = ("deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW")
    for locale in locales:
        if f"MSUF_Suite/Locales/{locale}.lua" not in files:
            raise ValueError(f"Missing canonical Suite locale catalog: {locale}")
    content = (root / manifest).read_text(encoding="utf-8-sig")
    entries = [line.strip() for line in content.splitlines() if line.strip() and not line.startswith("#")]
    expected = [f"..\\MSUF_Suite\\Locales\\{locale}.lua" for locale in locales]
    if field(content, "LoadOnDemand") != "1" or entries != expected:
        raise ValueError("Suite Locales must load exactly the ten canonical catalogs on demand")
    return addons


_PRESET = re.compile(rb"^Suite\.(\w+Compact)\s*=\s*(.*?)(?=^Suite\.|\Z)", re.MULTILINE | re.DOTALL)
_PRESET_PREFIXES = (b"MSUFM1:MSUF3:", b"MSKIN1:", b"MSUF3:")
_ADDON_MEDIA = "interface/addons/"
_MEDIA_SUFFIXES = {".tga", ".blp", ".png", ".jpg", ".jpeg", ".ttf", ".otf", ".ogg", ".wav", ".mp3"}
_HOST_ADDONS = {"midnightsimpleunitframes", "midnightsimpleunitframes_options"}


def _require_preset_asset(payload, origin, path):
    path = path.replace("\\", "/")
    if Path(path).suffix.lower() not in _MEDIA_SUFFIXES:
        return
    if re.match(r"^(?:[A-Za-z]:/|//)", path):
        raise ValueError(f"Preset contains a local media path: {origin}")
    if not path.lower().startswith(_ADDON_MEDIA):
        return
    relative = path[len(_ADDON_MEDIA):]
    parts = relative.split("/")
    if not all(parts) or any(part in (".", "..") for part in parts):
        raise ValueError(f"Invalid preset media path: {origin} -> {path}")
    if parts[0].lower() not in _HOST_ADDONS and relative not in payload:
        raise ValueError(f"Missing packaged preset media: {origin} -> {relative}")


def validate_preset_media(payload):
    """Validate actual paths decoded from all the bundled profile variants."""
    import cbor2

    for path, content in payload.items():
        # The standard factories load with the core; the optional layouts are
        # the load-on-demand setup presets addon.
        if not path.startswith(("MSUF_Suite/Core/", "MSUF_Suite_Presets/")) or not path.endswith(".lua"):
            continue
        for name, literal in _PRESET.findall(content):
            compact = b"".join(re.findall(rb"\[\[(.*?)\]\]", literal, re.DOTALL))
            prefix = next((value for value in _PRESET_PREFIXES if compact.startswith(value)), None)
            if prefix is None:
                continue
            origin = f"{path}:{name.decode('ascii')}"
            remaining = [cbor2.loads(zlib.decompress(base64.b64decode(compact[len(prefix):]), -15))]
            while remaining:
                value = remaining.pop()
                if isinstance(value, dict):
                    remaining.extend(value.values())
                elif isinstance(value, (list, tuple)):
                    remaining.extend(value)
                elif isinstance(value, bytes):
                    _require_preset_asset(payload, origin, value.decode("utf-8", errors="replace"))
                elif isinstance(value, str):
                    _require_preset_asset(payload, origin, value)
    # Static art used by the bundled preset features.
    preset_renderers = (
        "MSUF_Suite/Core/InstallerGallery.lua",
        "MSUF_Suite/Core/InstallerStart.lua",
        "MSUF_Suite/Core/Compass.lua",
        "MSUF_Suite/Core/AnnouncementArt.lua",
        "MSUF_Suite/Core/QoLCardPalette.lua",
        "MSUF_Suite/Core/Catalog/ActionBars.lua",
        "MSUF_Suite_HUD/ObjectivesVoice.lua",
        "MSUF_Suite/Core/ShapeArt.lua",
    )
    addon_path = r"Interface\\\\AddOns\\\\[^\"\r\n]+"
    for path in preset_renderers:
        content = payload.get(path, b"").decode("utf-8")
        for asset in re.findall(r'"(' + addon_path + r')"', content):
            _require_preset_asset(payload, path, asset.replace("\\\\", "/"))
        for name, directory in re.findall(r'(?m)^local (\w+) = "(' + addon_path + r')"', content):
            pattern = rf'\b{name}\s*\.\.\s*"([^"]+)"'
            for filename in re.findall(pattern, content):
                _require_preset_asset(payload, path, directory.replace("\\\\", "/") + filename)


def validate_payload(payload):
    extensions = {".lua", ".xml", ".toc", ".tga", ".blp", ".png", ".jpg", ".jpeg", ".ttf", ".otf", ".ogg", ".wav", ".mp3"}
    notices = {"LICENSE.txt", "THIRD_PARTY_NOTICES.txt"}
    for path in payload:
        parts = Path(path).parts
        if any(part.startswith(".") or part.lower() in {"tests", "tools", "savedvariables", "perfy", "dist"} for part in parts):
            raise ValueError(f"Local or private artifact in addon payload: {path}")
        if Path(path).suffix.lower() not in extensions and Path(path).name not in notices and path != "MSUF_Suite/README.md":
            raise ValueError(f"Unreviewed release payload type: {path}")
        if Path(path).name.lower() in {"perfy.lua", "!!!perfy.lua"}:
            raise ValueError(f"Local diagnostic artifact in addon payload: {path}")
    for path, content in payload.items():
        if path.endswith(".toc"):
            references = [line.strip() for line in content.decode("utf-8-sig").splitlines()
                          if line.strip() and not line.lstrip().startswith("#")]
        elif path.endswith(".xml"):
            document = ET.fromstring(content)
            references = [node.attrib["file"] for node in document.iter()
                          if node.tag.rsplit("}", 1)[-1] in {"Script", "Include"} and "file" in node.attrib]
        else:
            continue
        for reference in references:
            target = posixpath.normpath(posixpath.join(posixpath.dirname(path), reference.replace("\\", "/")))
            if target not in payload:
                raise ValueError(f"Missing packaged load reference: {path} -> {reference}")
    validate_preset_media(payload)


def build(root, output, curseforge_client_beta=False, release_channel="alpha"):
    if release_channel not in ("alpha", "beta"):
        raise ValueError("Unsupported release channel")
    if curseforge_client_beta and release_channel != "alpha":
        raise ValueError("Use the normal Beta package for publishing to all platforms")
    release_type = "beta" if curseforge_client_beta else release_channel
    targets = ["curseforge"] if curseforge_client_beta else ["github", "curseforge", "wago"]
    existing_manifest = output / "RELEASE_MANIFEST.json"
    if existing_manifest.exists():
        previous = json.loads(existing_manifest.read_text(encoding="utf-8"))
        if previous["curseforgeReleaseType"] != release_type or previous["publishTargets"] != targets:
            raise ValueError("Use separate output directories for the Alpha and CurseForge client Beta packages")
    if curseforge_client_beta and (output / "WAGO_METADATA.json").exists():
        raise ValueError("Refusing a client Beta output directory containing Wago upload metadata")
    files = tracked_files(root)
    core_toc = (root / "MSUF_Suite/MSUF_Suite_Mainline.toc").read_text(encoding="utf-8-sig")
    version = field(core_toc, "Version")
    match = re.fullmatch(r"(\d+(?:\.\d+)+)-(alpha|beta)(?:([1-9]\d*))?", version)
    if not match:
        raise ValueError("This publisher accepts Alpha or Beta versions only")
    channel_label = match[2].title()
    release_name = f"{match[1]} {channel_label}" + (f" {match[3]}" if match[3] else "")
    title = "MSUF Suite " + release_name
    addons = validate_addons(root, files, version)
    changelog = (root / "CHANGELOG.md").read_text(encoding="utf-8-sig").replace("\r\n", "\n")
    entry = changelog.split("\n## ", 1)[1].split("\n## ", 1)[0].strip()
    heading = entry.split(" - ", 1)[0]
    if heading != release_name:
        raise ValueError("Latest changelog does not match the release version")
    requirements = (f"**{channel_label} build. Requires Midnight Simple Unit Frames (MSUF) 7.0+. "
                    "CurseForge installs MSUF as a required dependency.**\n\n"
                    "Supported clients: WoW Retail 12.1.5, 12.1.7 and 12.2.0, and WoW Forever 1.60.1.\n")
    notes = "# " + title + "\n\n" + requirements + "\n## " + entry + "\n"
    output.mkdir(parents=True, exist_ok=True)
    payload = {path: (root / path).read_bytes() for path in files if path.split("/")[0] in addons}
    payload["MSUF_Suite/LICENSE.txt"] = (root / "LICENSE.txt").read_bytes()
    if curseforge_client_beta or release_channel == "beta":
        payload["MSUF_Suite/README.md"] = (root / "README.md").read_bytes()
    validate_payload(payload)
    suffix = "-curseforge-client" if curseforge_client_beta else ""
    archive = output / f"MSUF-Suite-{version}{suffix}.zip"
    with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as package:
        for path, content in sorted(payload.items()):
            info = zipfile.ZipInfo(path, date_time=(2026, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            package.writestr(info, content)
    metadata = {
        "CURSEFORGE_METADATA.json": {
            "displayName": title + (" (CurseForge Client)" if curseforge_client_beta else ""),
            "releaseType": release_type, "changelogType": "markdown", "changelog": notes,
            "gameVersionNames": ["12.1.5", "12.1.7", "12.2.0", "1.60.1"],
            "relations": {"projects": [{"slug": "midnightsimpleunitframes", "projectID": 1384660,
                                         "type": "requiredDependency"}]},
        },
        "WAGO_METADATA.json": {
            "label": title, "stability": release_channel, "changelog": notes,
            "supported_retail_patches": ["12.1.5", "12.1.7", "12.2.0"], "supported_forever_patches": ["1.60.1"],
        },
        "RELEASE_MANIFEST.json": {
            "version": version, "tag": "v" + version, "title": title, "githubPrerelease": False,
            "curseforgeReleaseType": release_type,
            "publishTargets": targets,
            "wagoStability": release_channel, "requiredHost": "MSUF 7.0",
            "addons": addons, "archive": archive.name, "bytes": archive.stat().st_size,
            "projects": {"curseforge": field(core_toc, "X-Curse-Project-ID"), "wago": field(core_toc, "X-Wago-ID")},
            "sha256": hashlib.sha256(archive.read_bytes()).hexdigest(),
            "files": {path: hashlib.sha256(content).hexdigest() for path, content in sorted(payload.items())},
        },
    }
    if curseforge_client_beta:
        del metadata["WAGO_METADATA.json"]
    for name, value in metadata.items():
        (output / name).write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    (output / "RELEASE_NOTES.md").write_text(notes, encoding="utf-8", newline="\n")
    (output / "PROJECT_DESCRIPTION.md").write_bytes((root / "README.md").read_bytes())
    channel = "CurseForge client Beta" if curseforge_client_beta else "CurseForge/Wago " + release_channel.title()
    print(f"Built {archive.name}: {len(addons)} addons, {len(payload)} files; {channel}, MSUF required")
    return archive


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--curseforge-client-beta", action="store_true",
                        help="Additional CurseForge Beta file for initial client listing; Suite version remains Alpha")
    parser.add_argument("--release-channel", choices=("alpha", "beta"), default="alpha",
                        help="Distribution channel; the Suite Alpha version name is retained")
    args = parser.parse_args()
    dirty = uncommitted_changes(ROOT)
    if dirty:
        raise SystemExit("Refusing to package uncommitted changes (the tag points at HEAD): "
                         + ", ".join(dirty[:5]) + (" ..." if len(dirty) > 5 else ""))
    output = args.output or ROOT / "dist" / ("curseforge-client" if args.curseforge_client_beta else args.release_channel)
    build(ROOT, output, args.curseforge_client_beta, args.release_channel)


if __name__ == "__main__":
    main()
