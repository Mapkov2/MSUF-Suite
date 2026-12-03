"""The Suite's in-game notes are generated from its own release history."""

import subprocess
import sys
from pathlib import Path


root = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(root / "tools"))
from run_suite_tests import LUA
from update_suite_changelog import parse
tool = root / "tools" / "update_suite_changelog.py"
subprocess.run([sys.executable, str(tool), "--check"], cwd=root, check=True)


def toc_files(addon):
    path = root / addon / f"{addon}_Mainline.toc"
    return [line.strip().replace("\\", "/") for line in path.read_text(encoding="utf-8-sig").splitlines()]


login = toc_files("MSUF_Suite")
options = toc_files("MSUF_Suite_Options")
editors = toc_files("MSUF_Suite_EditorContent")
history = ["Menu/ChangelogData.lua", "Menu/ChangelogArchive.lua"]
assert "## LoadOnDemand: 1" in options
for file in history:
    assert options.count(file) == 1, f"The first options window must load {file} exactly once"
    assert not any(line.endswith(file) for line in login + editors), file
assert options.index("Menu/Bridge.lua") < options.index(history[0])
assert options.index(history[1]) == options.index(history[0]) + 1
# Exercise the published getter in load order, then compare every release and bullet count.
probe = r"""
local suite = {}
local options = { Suite = suite }
local api = assert(loadfile("MSUF_Suite/Core/API.lua"))("MSUF_Suite", suite)
local cachedReader = suite.ReadChangelog
assert(api.GetChangelog() == nil)
assert(loadfile("MSUF_Suite_Options/Menu/ChangelogData.lua"))("MSUF_Suite_Options", options)
assert(loadfile("MSUF_Suite_Options/Menu/ChangelogArchive.lua"))("MSUF_Suite_Options", options)
assert(suite.Changelog == nil)
local data = assert(api.GetChangelog())
assert(api.GetChangelog() == data and suite.ReadChangelog == cachedReader)
for _, entry in ipairs(data.entries) do
    print(entry.version .. "\t" .. entry.date)
    for _, section in ipairs(entry.sections) do
        print(section.title .. "\t" .. #section.bullets)
    end
end
"""
rendered = subprocess.run([LUA, "-"], cwd=root, input=probe, capture_output=True,
                          encoding="utf-8", check=True).stdout.splitlines()
expected = []
for entry in parse((root / "CHANGELOG.md").read_text(encoding="utf-8-sig")):
    expected.append(f"{entry['version']}\t{entry['date']}")
    expected.extend(f"{section['title']}\t{len(section['bullets'])}" for section in entry["sections"])
assert rendered == expected, "Changelog selection, chapter order or entry counts drifted from source"
print("suite_changelog_contract: ok")
