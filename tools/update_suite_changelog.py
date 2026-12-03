"""Build the Suite-owned in-game release history from CHANGELOG.md.

Run without arguments after editing the changelog, or use --check in gates.
"""

import argparse
import hashlib
import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "CHANGELOG.md"
# The release history loads with the options addon, not at login; MSUF reads it
# through the Suite API once its menu (and with it MSUF_Suite_Options) is open.
OUTPUT = ROOT / "MSUF_Suite_Options" / "Menu" / "ChangelogData.lua"
ARCHIVE = OUTPUT.with_name("ChangelogArchive.lua")
ARCHIVE_START = "0.1.14 Alpha"
TOC = ROOT / "MSUF_Suite" / "MSUF_Suite_Mainline.toc"
LINK_FIELDS = ("pageKey", "sectionId", "controlId", "settingKey", "prepareKind", "prepareValue", "label",
               "client", "fallbackSectionId")


def lua_string(value):
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def parse_link(line):
    marker = re.fullmatch(r"<!-- msuf-menu-link: (.+) -->", line)
    if not marker:
        raise ValueError(f"Invalid Suite menu link: {line}")
    link = json.loads(marker.group(1))
    if not isinstance(link, dict) or any(
        field not in LINK_FIELDS or not isinstance(value, str) or not value.strip()
        for field, value in link.items()
    ) or not {"pageKey", "sectionId", "label"} <= link.keys():
        raise ValueError(f"Invalid Suite menu link fields: {line}")
    if ("client" in link or "fallbackSectionId" in link) and (
        link.get("client") not in ("forever", "retail") or "fallbackSectionId" not in link
    ):
        raise ValueError(f"A client-specific Suite link needs a fallback section: {line}")
    return link


def parse(source):
    entries = []
    previous_bullet = None
    for line in source.splitlines():
        marker = line.lstrip()
        if marker.startswith("<!-- msuf-menu-link"):
            if previous_bullet is None:
                raise ValueError("A Suite menu link must immediately follow its bullet")
            previous_bullet["link"] = parse_link(marker)
            previous_bullet = None
            continue
        previous_bullet = None
        release = re.fullmatch(r"##\s+(.+?)\s+-\s+(\d{4}-\d{2}-\d{2})\s*", line)
        if release:
            entries.append({"version": release.group(1), "date": release.group(2), "sections": []})
            continue
        if line.startswith("## "):
            raise ValueError(f"Invalid release heading: {line}")
        if not entries:
            continue
        section = re.fullmatch(r"###\s+(.+?)\s*", line)
        if section:
            entries[-1]["sections"].append({"title": section.group(1), "bullets": []})
            continue
        if line.startswith("- "):
            sections = entries[-1]["sections"]
            if not sections:
                sections.append({"title": "Changes", "bullets": []})
            previous_bullet = {"text": line[2:].strip()}
            sections[-1]["bullets"].append(previous_bullet)
    if not entries or any(not section["bullets"] for entry in entries for section in entry["sections"]):
        raise ValueError("Suite changelog needs releases with nonempty sections")
    if any(not entry["sections"] for entry in entries):
        raise ValueError("Every Suite release needs at least one bullet")
    versions = [entry["version"] for entry in entries]
    if len(versions) != len(set(versions)):
        raise ValueError("Duplicate Suite release version")
    if "Unreleased" in versions and versions[0] != "Unreleased":
        raise ValueError("Place the Unreleased Suite entry first")
    if versions[0] == "Unreleased" and any(
        "link" not in bullet for section in entries[0]["sections"] for bullet in section["bullets"]
    ):
        raise ValueError("Every Unreleased Suite changelog bullet needs a menu link")
    return entries


def link_target(link):
    target = {key: value for key, value in link.items() if key not in ("client", "fallbackSectionId")}
    if "controlId" not in target or "client" in link:
        # The MSUF changelog requires a control ID. Suite Options resolves this
        # ID to a setting or section through the host's existing search API.
        target["controlId"] = "|".join(("msufsuite.changelog", link.get("client", ""),
                                       link.get("fallbackSectionId", ""), link.get("controlId", "")))
    return target


def render_bullet(bullet):
    text = lua_string(bullet["text"])
    link = bullet.get("link")
    if not link:
        return f"                    {text},"
    target = link_target(link)
    fields = [f"{field} = {lua_string(target[field])}" for field in LINK_FIELDS if field in target]
    return f'                    {{ text = {text}, link = {{ {", ".join(fields)} }} }},'


def archive_bullet(bullet):
    line = render_bullet(bullet)[8:]
    if len(line) <= 150:
        return [line]
    # Historical text remains byte-for-byte identical when Lua joins these literal fragments.
    text = bullet["text"]
    chunks = []
    while len(lua_string(text)) > 125:
        split = text.rfind(" ", 0, 110) + 1
        if not split:
            split = min(90, len(text))
        chunks.append(text[:split])
        text = text[split:]
    chunks.append(text)
    link = bullet.get("link")
    prefix = "            { text = " if link else "            "
    values = [prefix + lua_string(chunks[0])]
    for chunk in chunks[1:]:
        values[-1] += " .."
        values.append("                " + lua_string(chunk))
    if link:
        source_fields = link_target(link)
        values[-1] += ", link = {"
        values.extend("                " + key + " = " + lua_string(source_fields[key]) + ","
                      for key in LINK_FIELDS if key in source_fields)
        values.append("            } },")
    else:
        values[-1] += ","
    return values


def version_matches(toc_version, entries):
    def normalize(version):
        return re.sub(r"[^a-z0-9]", "", version.lower())

    candidates = entries[1:] if entries[0]["version"] == "Unreleased" else entries[:1]
    return any(normalize(toc_version) == normalize(entry["version"]) for entry in candidates)


def render(source):
    entries = parse(source)
    toc = TOC.read_text(encoding="utf-8-sig")
    version = re.search(r"^## Version:\s*(\S+)\s*$", toc, re.MULTILINE)
    if not version or not version_matches(version.group(1), entries):
        raise ValueError("The Suite changelog must include the core TOC version")
    digest = hashlib.sha256(source.encode("utf-8")).hexdigest().upper()
    header = "-- Generated by tools/update_suite_changelog.py from CHANGELOG.md. Do not edit directly."
    start = next((index for index, entry in enumerate(entries) if entry["version"] == ARCHIVE_START), None)
    if start is None:
        raise ValueError(f"Missing archived release {ARCHIVE_START}")
    recent = [header, "local _, P = ...", *render_groups(entries[:start], archived=False),
              "function P.CreateChangelog()", "    local entries = {}",
              "    for _, append in ipairs(groups) do append(entries) end", "    return {",
              f"        sourceSha256 = {lua_string(digest)},",
              f"        currentVersion = {lua_string(entries[0]['version'])},",
              "        entries = entries,", "    }", "end", ""]
    archive = [header, "local _, P = ...", "local recent, cached = P.CreateChangelog, P.Suite.ReadChangelog",
               "P.CreateChangelog = nil", *render_groups(entries[start:], archived=True),
               "function P.Suite.ReadChangelog()", "    local data = recent()",
               "    for _, append in ipairs(groups) do append(data.entries) end",
               "    P.Suite.Changelog, P.Suite.ReadChangelog = data, cached", "    return data", "end", ""]
    return {OUTPUT: "\n".join(recent), ARCHIVE: "\n".join(archive)}


def render_groups(entries, *, archived):
    # Keep whole sections together in small constructors. The options addon registers
    # them when it loads; only the first actual request constructs the release history.
    blocks = []
    for entry in entries:
        blocks.append([f"entries[#entries + 1] = {{ version = {lua_string(entry['version'])}, "
                       f"date = {lua_string(entry['date'])}, sections = {{}} }}"])
        for section in entry["sections"]:
            block = ["local sections = entries[#entries].sections",
                     f"sections[#sections + 1] = {{ title = {lua_string(section['title'])}, bullets = {{"]
            for bullet in section["bullets"]:
                if archived:
                    block.extend(line[8:] for line in archive_bullet(bullet))
                else:
                    block.append("    " + render_bullet(bullet).lstrip())
            blocks.append([*block, "} }"])

    lines = ["local groups = {"]
    count = 0
    for block in blocks:
        if count and count + len(block) > 65:
            lines.append("    end,")
            count = 0
        if not count:
            lines.append("    function(entries)")
        lines.extend("        " + line for line in block)
        count += len(block)
    lines.extend(["    end,", "}"])
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Fail when the bundled Lua is stale")
    args = parser.parse_args()
    source = SOURCE.read_text(encoding="utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")
    for path, expected in render(source).items():
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != expected:
                parser.error(f"{path.relative_to(ROOT)} is stale; run tools/update_suite_changelog.py")
        else:
            path.write_text(expected, encoding="utf-8", newline="\n")
            print(f"Updated {path.relative_to(ROOT)}")
    if args.check:
        print("Suite changelog is current")


if __name__ == "__main__":
    main()
