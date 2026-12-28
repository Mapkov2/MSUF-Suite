"""Writes MSUF_Suite_Options/Menu/SearchWords.lua (search-only words per Suite result) from this folder.

    python tools/search_words/build_search_words.py [--root <checkout>] [--check]

Sources (UTF-8, "#" starts a comment line):
  setting_words.tsv           "<key><TAB><phrases>" in English. The key is the Suite search row's setting key,
                              else "<page>|<section id>|<label>"; the phrases are what players type for that result
                              besides its name and path, comma separated.
  setting_words.<locale>.tsv  everyday words in that language, "<key>,<key>,...<TAB><words>" (the enUS words also
                              serve enGB). New settings: core's tools/search_words/new_settings.py writes them here.

A language file becomes one block that only a menu in that language reads, next to the words of setting_words.tsv. A
new language needs only its file and a new run of this script. The words of the setting keys are written the way MSUF's
word index searches them (its Rank.lists, see core's tools/search_words): one text with the keys of each list
("key,key", a comma after every key but the last), one with the lists in the same order, every word between two
spaces, a list closed by "|" and going on in the next line after "+", and one that names each word once. So the
game copies nothing per result. The few results without a setting key keep "<key><TAB><phrases>".
--check fails when the written file would differ (use it in a gate).
"""
import glob
import os
import re
import sys

import argparse

HERE = os.path.dirname(os.path.abspath(__file__))
LIMIT = 160
ALSO = {"enUS": ("enGB",)}
LOCALES = {"enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW"}

RUNTIME = """
-- The word index of MSUF's menu search files the setting lists by themselves. Its clause matcher reads the first too.
local rank = P.searchRank
for k, data in ipairs(rank and rank.lists and DATA or {}) do
    rank.lists[#rank.lists + 1] = { ids = data.ids, words = data.words, distinct = data.distinct, matched = k == 1 }
end

local keys
-- Older ranks ask each row for its words instead of accepting shared lists.
local function IndexSettings(data)
    local nextWords = data.words:gmatch("([^|]+)|")
    local words
    for id, comma in data.ids:gmatch("([^,\\n]+)(,?)") do
        if not words then words = nextWords():gsub(" %+\\n", ""):match("^%s*(.-)%s*$") end
        keys[id] = keys[id] and (words .. ", " .. keys[id]) or words
        if comma == "" then words = nil end
    end
end

--- Extra search words for hosts that request them per row.
function P.SearchWordsFor(row)
    if row.settingKey and rank and rank.lists then return end
    if not keys then
        keys = {}
        for _, data in ipairs(DATA) do
            if not (rank and rank.lists) then IndexSettings(data) end
            for key, words in data.rows:gmatch("([^\\t\\n]+)\\t([^\\n]+)") do
                keys[key] = keys[key] and (words .. ", " .. keys[key]) or words
            end
        end
        DATA = nil
    end
    if row.settingKey then return keys[row.settingKey] end
    return keys[tostring(row.pageKey) .. "|" .. tostring(row.sectionId or "") .. "|" .. tostring(row.searchSourceLabel or row.label)]
end
"""


def read(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for number, line in enumerate(f, 1):
            line = line.rstrip("\r\n")
            if not line or line.startswith("#"):
                continue
            key, sep, words = line.partition("\t")
            if not sep or not key or not words.strip() or "\t" in words:
                sys.exit(f"{path}:{number}: expected <key><TAB><phrases>")
            rows += [(one, words.strip()) for one in ([key] if "|" in key else key.split(","))]
    return rows


def wrap(items, more, end):
    """Lines "item item ..." of at most LIMIT characters; `more` closes a line that goes on, `end` the last."""
    lines, line = [], ""
    for item in items:
        if line and len(line) + len(item) + len(more) > LIMIT:
            lines.append(line + more)
            line = ""
        line += item
    return lines + [line + end]


def block(rows):
    lists, other, phrases = {}, [], {}
    for key, words in rows:
        phrases[key] = f"{phrases[key]}, {words}" if key in phrases else words
    for key, words in phrases.items():
        if "|" in key:
            other.append(f"{key}\t{words}")
            continue
        # The words as the index writes them: letters and digits between single spaces, each once.
        words = tuple(dict.fromkeys(re.findall("[0-9a-z\u0080-\U0010ffff]+", words.lower())))
        if any("\u3000" <= c <= "\u9fff" for word in words for c in word):
            sys.exit(f"{key}: Chinese and Japanese words need the character pairs of core's Rank.Spaced")
        lists.setdefault(words, []).append(key)
    ids, words = [], []
    for own, keys in lists.items():
        ids += wrap([key + "," for key in keys[:-1]] + [keys[-1]], "", "")
        words += wrap([" " + word for word in own], " +", " |")
    distinct = [line[1:] for line in wrap([" " + word for word in sorted({word for own in lists for word in own})], "", "")]
    text = "\n".join(ids), "\n".join(words), "\n".join(distinct), "\n".join(other)
    if any("]==]" in part for part in text):
        sys.exit("a phrase contains ']==]'")
    return "{ ids = [==[\n%s\n]==], words = [==[\n%s\n]==], distinct = [==[\n%s\n]==],\nrows = [==[\n%s\n]==] }" % text, len(lists), len(phrases)


def build(sources):
    by_locale = {}
    for path in sorted(glob.glob(os.path.join(sources, "setting_words*.tsv"))):
        name = os.path.basename(path)[len("setting_words"):-len(".tsv")]
        by_locale[name[1:]] = path
    if "" not in by_locale:
        sys.exit(f"missing {os.path.join(sources, 'setting_words.tsv')}")
    unknown = sorted(set(by_locale) - LOCALES - {""})
    if unknown:
        sys.exit("unknown locale files: " + ", ".join(unknown))
    out = [
        "-- Generated by tools/search_words/build_search_words.py from setting_words[.<locale>].tsv; do not edit.",
        "-- Search words: what players type for a Suite result besides its name and path (one list per result, shared by",
        "-- its folded copies), by the row's setting key (ids, words), else \"<page>|<section id>|<label>\" (rows).",
        "local _, P = ...",
        "local LOCALE = P.Suite.HostBridge.EffectiveLocale() or GetLocale()",
    ]
    summary = []
    text, n_lists, n_keys = block(read(by_locale.pop("")))
    out.append("local DATA = { " + text + " }")
    summary.append(f"{n_keys} keys, {n_lists} lists")
    for locale in sorted(by_locale):
        text, n_lists, n_keys = block(read(by_locale[locale]))
        mine = " or ".join(f'LOCALE == "{name}"' for name in (locale, *ALSO.get(locale, ())))
        out.append(f"if {mine} then DATA[2] = {text} end")
        summary.append(f"{locale} {n_keys} keys, {n_lists} lists")
    return "\n".join(out) + "\n" + RUNTIME, "; ".join(summary)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=os.path.dirname(os.path.dirname(HERE)), help="Suite checkout")
    parser.add_argument("--check", action="store_true", help="fail when the Lua file is out of date")
    opts = parser.parse_args()
    out_path = os.path.join(opts.root, "MSUF_Suite_Options", "Menu", "SearchWords.lua")
    text, summary = build(os.path.join(opts.root, "tools", "search_words"))
    if opts.check:
        with open(out_path, encoding="utf-8", newline="") as f:
            current = f.read()
        if current != text:
            sys.exit(f"{out_path} is out of date: run python tools/search_words/build_search_words.py")
        print(f"search words current ({summary})")
        return
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"{out_path}: {summary} ({os.path.getsize(out_path)} bytes)")


if __name__ == "__main__":
    main()
