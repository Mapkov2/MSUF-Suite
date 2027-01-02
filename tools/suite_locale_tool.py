"""Suite locale tool: finds every English UI string of the Suite that reaches
translation, reports what a locale file lacks, merges translations into the
locale files and checks them.

The Suite shows English source text through MSUF's locale table (MSUF.L, the
key is the English text): P.Tr / M.Tr in the options pages, Suite.Text in the
core and the module addons, Menu2 widgets that translate their own labels,
and the catalog (labels, section titles, choices, help). The extractor reads
the Lua sources with a small data-flow pass: a helper whose parameter reaches
a translation (P.Text, P.Button, P.RuleSection, a page's local Row(...)) is a
translation sink itself, and so are table fields (label, title, help, ...)
and lists (choice labels) that reach one.

Usage (from the Suite root; Python 3.12, no third-party packages):
  python tools/suite_locale_tool.py extract [--out PATH] [--tsv -]
      Sorted TSV of the strings: id, class (chrome|help, +pending while a
      delta pass is due), english (\\n \\t \\\\ escaped), msuf (locales whose
      MSUF packs already translate it on both hosts), proper (1: names and
      abbreviations only), used (sink and file:line).
      Default output: _local_workflows/locale/suite_strings.tsv.
  python tools/suite_locale_tool.py missing --locale deDE|all [--format tsv|json] [--class chrome|help]
      Strings a Suite locale file still lacks (MSUF's packs cover the rest).
  python tools/suite_locale_tool.py apply --locale deDE --input FILE [--replace]
      Merges translations into MSUF_Suite/Locales/<locale>.lua. FILE is TSV
      (id<TAB>translation, `\\n` for a line break) or the JSON of `missing`
      with a "translation" field per entry (a string, or {locale: text}).
      Every entry is checked first; strings MSUF's packs cover are skipped.
  python tools/suite_locale_tool.py verify [--quiet]
      Every locale file: valid UTF-8, each key once, keys exist in the
      extraction, format specifiers, lone % signs, escape sequences and a
      trailing space match the English, scripts fit the language, coverage
      100% chrome / 100% help. English sources hold no |h without a link.
  python tools/suite_locale_tool.py dynamic [--all]   text built at runtime, which cannot translate
  python tools/suite_locale_tool.py orphans      English-looking literals no sink reaches (review aid)
  python tools/suite_locale_tool.py sinks        every discovered sink and what made it one (debug aid)
  python tools/suite_locale_tool.py glossary TERM...   how MSUF's packs translate a term

Delta pass (new strings from other work):
  1. python tools/suite_locale_tool.py missing --locale all --format json > C:/tmp/delta.json
  2. translate: add "translation": {"deDE": "...", ...} to each entry, or
     write one TSV per locale with id<TAB>translation
  3. python tools/suite_locale_tool.py apply --locale deDE --input C:/tmp/delta.json   (per locale)
  4. remove the file from DELTA_PENDING below once its strings are translated
  5. python tools/suite_locale_tool.py verify && python tools/run_suite_tests.py locale
"""

import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

# Field and parameter inference can keep generating new projections for a cycle;
# Extractor.admits stops such growth cycles. Bound retained states anyway and
# fail before any command can emit a partial result.
MAX_PROJECTIONS = 750_000
MAX_PROJECTION_ROUNDS = 41


class ProjectionLimitError(ValueError):
    """The scan stopped before it could establish a complete result."""


ROOT = Path(__file__).resolve().parents[1]
BRANCH = ROOT.parent
HOST_CLASSIC = BRANCH / "MidnightSimpleUnitFrames-7.0"
HOST_MAIN = BRANCH / "_repo_backups" / "6.22"
LOCALE_DIR = ROOT / "MSUF_Suite" / "Locales"
DEFAULT_OUT = ROOT / "_local_workflows" / "locale" / "suite_strings.tsv"
LOCALES = ("deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW")
CORE = "MSUF_Suite"
# Files whose strings wait for a delta pass: they are extracted and listed by
# `missing`, but do not count against the coverage gate yet. Remove a file
# once its strings are translated.
# The skin's English table (skin_strings): German is complete, the other
# packs wait for their delta pass.
SKIN_STRINGS = "MSUF_Suite_Skin/Locales/enUS.lua"
DELTA_PENDING = ()

CHROME_MIN, HELP_MIN = 1.0, 1.0

# ---------------------------------------------------------------- Lua lexer
KEYWORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function", "if", "in",
            "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"}
NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
NUMBER = re.compile(r"0[xX][0-9a-fA-F]+|(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?")
LONG_OPEN = re.compile(r"\[(=*)\[")
OPERATORS = ("...", "..", "==", "~=", "<=", ">=")
ESCAPES = {"a": "\a", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t", "v": "\v",
           "\\": "\\", '"': '"', "'": "'", "\n": "\n"}
BLOCK_OPEN = ("function", "if", "do", "repeat")
BLOCK_CLOSE = ("end", "until")


class Token:
    __slots__ = ("kind", "value", "line")

    def __init__(self, kind, value, line):
        self.kind, self.value, self.line = kind, value, line

    def op(self, *values):
        return self.kind == "op" and self.value in values

    def kw(self, *values):
        return self.kind == "kw" and self.value in values

    def __repr__(self):
        return "%s:%r@%d" % (self.kind, self.value, self.line)


def decode_bytes(text):
    """Latin-1 text (one char per source byte) to the UTF-8 string it holds."""
    return text.encode("latin-1").decode("utf-8", errors="replace")


def lex(source):
    """Tokens of Lua 5.1 source given as latin-1 text (a char per byte).
    String tokens carry their runtime value, decoded from UTF-8."""
    tokens, i, n, line = [], 0, len(source), 1
    while i < n:
        c = source[i]
        if c == "\n":
            line += 1
            i += 1
            continue
        if c in " \t\r\f\v":
            i += 1
            continue
        if source.startswith("--", i):
            long = LONG_OPEN.match(source, i + 2)
            if long:
                end = source.find("]" + long.group(1) + "]", long.end())
                end = n if end < 0 else end + len(long.group(1)) + 2
            else:
                end = source.find("\n", i)
                end = n if end < 0 else end
            line += source.count("\n", i, end)
            i = end
            continue
        if c in "\"'":
            j, out, start = i + 1, [], line
            while j < n and source[j] != c:
                ch = source[j]
                if ch == "\n":
                    raise SyntaxError("unfinished string at line %d" % line)
                if ch == "\\":
                    nxt = source[j + 1]
                    if nxt.isdigit():
                        digits = re.match(r"\d{1,3}", source[j + 1:j + 4]).group(0)
                        out.append(chr(int(digits)))
                        j += 1 + len(digits)
                        continue
                    if nxt == "\n":
                        line += 1
                    out.append(ESCAPES.get(nxt, nxt))
                    j += 2
                    continue
                out.append(ch)
                j += 1
            tokens.append(Token("str", decode_bytes("".join(out)), start))
            i = j + 1
            continue
        if c == "[":
            long = LONG_OPEN.match(source, i)
            if long:
                end = source.find("]" + long.group(1) + "]", long.end())
                body = source[long.end():end]
                if body.startswith("\r\n"):
                    body = body[2:]
                elif body.startswith("\n"):
                    body = body[1:]
                # Lua 5.1 normalizes all source newline spellings inside long literals.
                body = re.sub(r"\r\n|\n\r|\r", "\n", body)
                tokens.append(Token("str", decode_bytes(body), line))
                line += source.count("\n", i, end)
                i = end + len(long.group(1)) + 2
                continue
        match = NAME.match(source, i)
        if match:
            word = match.group(0)
            tokens.append(Token("kw" if word in KEYWORDS else "name", word, line))
            i = match.end()
            continue
        match = NUMBER.match(source, i)
        if match and (c.isdigit() or c == "."):
            tokens.append(Token("num", match.group(0), line))
            i = match.end()
            continue
        for op in OPERATORS:
            if source.startswith(op, i):
                tokens.append(Token("op", op, line))
                i += len(op)
                break
        else:
            tokens.append(Token("op", c, line))
            i += 1
    tokens.append(Token("eof", None, line))
    return tokens


def read_source(path):
    return path.read_bytes().decode("latin-1")


# ---------------------------------------------------------------- file model
BINARY = {"+", "-", "*", "/", "%", "^", "..", "==", "~=", "<", "<=", ">", ">="}


class FuncDef:
    __slots__ = ("name", "local", "params", "start", "end", "parent", "file", "scope", "returns")

    def __repr__(self):
        return "<def %s %s:%d>" % (self.name, self.file.rel, self.file.tokens[self.start].line)


class Scope:
    """Names declared directly in one function body (or the main chunk):
    parameters, loop values (for _, v in ipairs(X)), assigned values (a
    range, or (start, end, n) for the n-th result of a call) and values
    stored into a local table (X[k] = v)."""
    __slots__ = ("params", "loops", "locals", "declared", "elements", "shadowed_params")

    def __init__(self):
        self.params, self.loops, self.locals, self.declared, self.elements = {}, {}, {}, set(), {}
        self.shadowed_params = set()


class Call:
    __slots__ = ("callee", "resolved", "args", "owner", "open", "method")


class LuaFile:
    def __init__(self, root, path):
        self.path = path
        self.rel = path.relative_to(root).as_posix()
        self.addon = self.rel.split("/")[0]
        self.tokens = lex(read_source(path))
        self.pair, self.open_of, self.block_end, self.inside = {}, {}, {}, []
        self.defs, self.calls, self.fields = [], [], []
        # (field, value range, owner) of `a.b.field[k] = value`, and the second
        # value of `return false, reason` / `return nil, reason`.
        self.field_elements, self.reasons = [], []
        self.table_exports = {}
        self.call_at = {}
        self.main = Scope()
        self._match()
        self._functions()
        self._declarations()
        self._calls()
        self._fields()
        self._private_table_fields()
        self._schema_fields()
        # Token ownership and enclosure are only needed while building the index.
        del self.owner, self.inside

    # brackets and blocks
    def _match(self):
        stack, blocks, inside = [], [], []
        opened = []   # innermost open bracket or block per token
        for k, t in enumerate(self.tokens):
            inside.append(opened[-1] if opened else None)
            if t.op("(", "{", "["):
                stack.append(k)
                opened.append(("bracket", k))
            elif t.op(")", "}", "]"):
                open_ = stack.pop()
                self.pair[open_], self.open_of[k] = k, open_
                opened.pop()
            elif t.kw(*BLOCK_OPEN):
                blocks.append(k)
                opened.append(("block", k))
            elif t.kw(*BLOCK_CLOSE):
                self.block_end[blocks.pop()] = k
                opened.pop()
        self.inside = inside

    def skip(self, k):
        """Index after the bracket or block starting at k (else k + 1)."""
        if k in self.pair:
            return self.pair[k] + 1
        if k in self.block_end:
            return self.block_end[k] + 1
        return k + 1

    def split(self, start, end, separators):
        """Top-level pieces of tokens[start:end], split at `separators`
        (operator or keyword values)."""
        pieces, k, first = [], start, start
        while k < end:
            t = self.tokens[k]
            if t.kind in ("op", "kw") and t.value in separators:
                pieces.append((first, k))
                first = k + 1
                k += 1
                continue
            k = self.skip(k)
        pieces.append((first, end))
        return pieces

    def has_top(self, start, end, values):
        k = start
        while k < end:
            t = self.tokens[k]
            if t.kind in ("op", "kw") and t.value in values:
                return True
            k = self.skip(k)
        return False

    def text(self, start, end):
        return " ".join(repr(t.value) if t.kind == "str" else str(t.value) for t in self.tokens[start:end])

    def expression_end(self, k):
        """Index after the expression starting at token k."""
        tokens = self.tokens
        while True:
            while tokens[k].op("-", "#") or tokens[k].kw("not"):
                k += 1
            t = tokens[k]
            if t.kind in ("str", "num") or t.kw("nil", "true", "false") or t.op("..."):
                k += 1
            elif t.kw("function"):
                k = self.block_end[k] + 1
            elif t.op("{"):
                k = self.pair[k] + 1
            elif t.op("(") or t.kind == "name":
                k = self.pair[k] + 1 if t.op("(") else k + 1
                while True:
                    s = tokens[k]
                    if s.op(".") and tokens[k + 1].kind == "name":
                        k += 2
                    elif s.op(":") and tokens[k + 1].kind == "name":
                        k += 2
                    elif s.op("(", "[", "{"):
                        k = self.pair[k] + 1
                    elif s.kind == "str":
                        k += 1
                    else:
                        break
            else:
                return k
            t = tokens[k]
            if (t.kind == "op" and t.value in BINARY) or t.kw("and", "or"):
                k += 1
                continue
            return k

    def expression_list(self, k):
        values = []
        while True:
            end = self.expression_end(k)
            values.append((k, end))
            if self.tokens[end].op(","):
                k = end + 1
                continue
            return values

    # function definitions
    def _functions(self):
        tokens = self.tokens
        for k, t in enumerate(tokens):
            if not t.kw("function"):
                continue
            j, name, local = k + 1, None, bool(k and tokens[k - 1].kw("local"))
            if tokens[j].kind == "name":
                parts = [tokens[j].value]
                j += 1
                while tokens[j].op(".", ":") and tokens[j + 1].kind == "name":
                    parts.append(tokens[j].value + tokens[j + 1].value)
                    j += 2
                name = "".join(parts)
            elif k >= 2 and tokens[k - 1].op("=") and tokens[k - 2].kind == "name":
                # NAME = function, local NAME = function, a.b = function, field = function
                m, parts = k - 2, [tokens[k - 2].value]
                while m >= 2 and tokens[m - 1].op(".") and tokens[m - 2].kind == "name":
                    parts.insert(0, tokens[m - 2].value + ".")
                    m -= 2
                name = "".join(parts)
                local = bool(m >= 1 and tokens[m - 1].kw("local"))
            if not tokens[j].op("("):
                continue
            close = self.pair[j]
            d = FuncDef()
            d.name, d.local, d.start, d.end, d.file = name, local, k, self.block_end[k], self
            d.params = [tok.value for tok in tokens[j + 1:close] if tok.kind == "name"]
            if ":" in (name or ""):
                d.params.insert(0, "self")
            d.scope, d.returns = Scope(), []
            for index, param in enumerate(d.params):
                d.scope.params[param] = index
                d.scope.declared.add(param)
            self.defs.append(d)
        owner = [None] * len(tokens)
        stack = []
        for d in sorted(self.defs, key=lambda d: d.start):
            while stack and stack[-1].end < d.start:
                stack.pop()
            d.parent = stack[-1] if stack else None
            stack.append(d)
            for k in range(d.start, d.end + 1):
                owner[k] = d
        self.owner = owner

    def scope_of(self, owner):
        return owner.scope if owner is not None else self.main

    def names(self, j):
        names = []
        while self.tokens[j].kind == "name":
            names.append(self.tokens[j].value)
            if self.tokens[j + 1].op(","):
                j += 2
            else:
                return names, j + 1
        return names, j

    # locals, loops and assignments
    def _declarations(self):
        tokens = self.tokens
        assigns = []
        for k, t in enumerate(tokens):
            if t.kw("for") and tokens[k + 1].kind == "name":
                names, j = self.names(k + 1)
                scope = self.scope_of(self.owner[k])
                scope.shadowed_params.update(n for n in names if n in scope.params)
                scope.declared.update(names)
                if tokens[j].kw("in") and tokens[j + 1].kind == "name" and tokens[j + 1].value in ("ipairs", "pairs") \
                        and tokens[j + 2].op("(") and len(names) >= 2:
                    body = self.pair[j + 2] + 1
                    end = self.block_end.get(body, len(tokens) - 1) if tokens[body].kw("do") else len(tokens) - 1
                    scope.loops.setdefault(names[1], []).append(((j + 3, self.pair[j + 2]), body, end))
            elif t.kw("local") and tokens[k + 1].kw("function") and tokens[k + 2].kind == "name":
                scope, name = self.scope_of(self.owner[k]), tokens[k + 2].value
                if name in scope.params:
                    scope.shadowed_params.add(name)
                scope.declared.add(name)
            elif t.kw("local") and tokens[k + 1].kind == "name":
                names, j = self.names(k + 1)
                scope = self.scope_of(self.owner[k])
                scope.shadowed_params.update(n for n in names if n in scope.params)
                scope.declared.update(names)
                if not tokens[j].op("="):
                    continue
                values = self.bind(len(names), self.expression_list(j + 1))
                for index, name in enumerate(names):
                    if index < len(values):
                        scope.locals.setdefault(name, []).append(values[index])
            elif t.kw("return") and self.owner[k] is not None and not tokens[k + 1].kw("end", "else", "elseif") \
                    and not tokens[k + 1].op(";"):
                values = self.expression_list(k + 1)
                self.owner[k].returns.append(values)
                if len(values) >= 2 and values[0][1] - values[0][0] == 1 and tokens[values[0][0]].kw("false", "nil"):
                    self.reasons.append((values[1], self.owner[k]))
            elif t.op("=") and (self.inside[k] is None or self.inside[k][0] == "block"):
                targets, before = self.targets_before(k)
                if not targets or tokens[before].kw("local", "for"):
                    continue
                values = self.bind(len(targets), self.expression_list(k + 1))
                for index, (start, end) in enumerate(targets):
                    if index >= len(values):
                        break
                    value = values[index]
                    if end - start == 1 and tokens[start].kind == "name":
                        assigns.append((start, tokens[start].value, value, False))
                    elif tokens[end - 1].kind == "name" and tokens[end - 2].op("."):
                        self.fields.append((tokens[end - 1].value, value, self.owner[k]))
                        if self.owner[k] is None and len(value) == 2 and value[1] == value[0] + 1:
                            rhs = tokens[value[0]]
                            if rhs.kind == "name" and all(t.kind == "name" or t.op(".") for t in tokens[start:end]):
                                export = "".join(t.value for t in tokens[start:end])
                                self.table_exports.setdefault(rhs.value, []).append(export)
                    elif tokens[end - 1].op("]") and tokens[end - 2].kind == "str" and tokens[end - 3].op("["):
                        self.fields.append((tokens[end - 2].value, value, self.owner[k]))
                    elif tokens[end - 1].op("]"):
                        # X[k] = value / a.b.X[k] = value: an element of a table.
                        base_end = self.open_of[end - 1]
                        if base_end - start == 1 and tokens[start].kind == "name":
                            assigns.append((start, tokens[start].value, value, True))
                        elif tokens[base_end - 1].kind == "name" and tokens[base_end - 2].op("."):
                            self.field_elements.append((tokens[base_end - 1].value, value, self.owner[k]))
        # NAME = value belongs to the scope that declared NAME.
        for k, name, value, element in assigns:
            owner = self.owner[k]
            while True:
                scope = self.scope_of(owner)
                if name in scope.declared or owner is None:
                    (scope.elements if element else scope.locals).setdefault(name, []).append(value)
                    break
                owner = owner.parent

    def bind(self, count, values):
        """Value ranges for `count` targets: a call in last place fills the
        remaining targets with its further results, as (start, end, n)."""
        if len(values) < count and values:
            start, end = values[-1]
            if self.tokens[end - 1].op(")"):
                values = list(values) + [(start, end, n) for n in range(1, count - len(values) + 1)]
        return values

    def targets_before(self, equals):
        """The assignment targets ending at token `equals` (an `=`), as token
        ranges, and the index of the token before the first target."""
        tokens, targets, j = self.tokens, [], equals - 1
        while j >= 0:
            end = j + 1
            while j >= 0:
                t = tokens[j]
                if t.op(")", "]"):
                    j = self.open_of[j] - 1
                    continue
                if t.kind == "name":
                    if j >= 1 and tokens[j - 1].op(".", ":"):
                        j -= 2
                        continue
                    j -= 1
                break
            if j + 1 >= end:
                return [], j
            targets.insert(0, (j + 1, end))
            if j >= 0 and tokens[j].op(","):
                j -= 1
                continue
            break
        return targets, max(j, 0)

    def local_table(self, name, owner):
        """A concrete local table, rather than an opaque namespace alias."""
        while True:
            scope = self.scope_of(owner)
            if name in scope.params or name in scope.loops:
                return False
            if name in scope.locals:
                return (owner, name) in self.table_locals
            if name in scope.declared or owner is None:
                return False
            owner = owner.parent

    def _private_table_fields(self):
        """Private containers are read through their own FIELD shape. Do not
        broadcast their constructor fields to unrelated tables of that name.
        An alias, argument, return, indexed read or closure capture may escape;
        those containers keep the conservative addon-wide field fallback.
        """
        scopes = [(None, self.main)] + [(d, d.scope) for d in self.defs]
        targets, declarations = {}, {}
        for k, token in enumerate(self.tokens):
            owner = self.owner[k]
            if token.kw("local"):
                names, end = self.names(k + 1)
                for name in names:
                    declarations.setdefault((owner, name), []).append(k)
                targets.setdefault(owner, set()).update(
                    p for p in range(k + 1, end) if self.tokens[p].kind == "name")
            elif token.op("="):
                assignments, _ = self.targets_before(k)
                targets.setdefault(owner, set()).update(
                    a for a, b in assignments if b - a == 1 and self.tokens[a].kind == "name")
        self.table_locals, private = set(), []
        for owner, scope in scopes:
            for name, values in scope.locals.items():
                tables = [value for value in values if len(value) == 2 and self.tokens[value[0]].op("{")]
                if not tables:
                    continue
                declared = declarations.get((owner, name), ())
                body = ("block", owner.start) if owner is not None else None
                if len(declared) != 1 or self.inside[declared[0]] != body:
                    continue  # Shadowed or block-local names retain the existing fallback.
                self.table_locals.add((owner, name))
                escaped = False
                for k, token in enumerate(self.tokens[:-1]):
                    if token.kind != "name" or token.value != name:
                        continue
                    current = self.owner[k]
                    while current is not None and current is not owner:
                        current = current.parent
                    if current is not owner:
                        continue
                    if self.owner[k] is not owner:
                        escaped = True
                    elif k not in targets.get(owner, ()) and not self.tokens[k + 1].op(".") \
                            and not (k and (self.tokens[k - 1].op(".", ":") or self.tokens[k - 1].kw("not"))):
                        escaped = True
                    if escaped:
                        break
                if not escaped:
                    private.extend((owner, a, b) for a, b in tables)
        self.fields = [(key, rng, owner) for key, rng, owner in self.fields
                       if not any(owner is table_owner and self.inside[rng[0]] == ("bracket", a)
                                  for table_owner, a, _ in private)]

    def _schema_fields(self):
        """Keep private layout and routing data out of addon-wide field inference.
        Only the named declaration owns these columns. Its other columns and
        direct calls to translators still go through the ordinary scanner."""
        rules = SCHEMA_TABLES.get(self.rel)
        if not rules:
            return
        spans = []
        for name, columns in rules.items():
            for rng in self.main.locals.get(name, ()):
                spans.append((rng[0], rng[1], columns))
            for field, rng, owner in self.fields:
                if owner is None and field == name:
                    spans.append((rng[0], rng[1], columns))
        self.fields = [(key, rng, owner) for key, rng, owner in self.fields
                       if not any(start <= rng[0] < end and (columns is None or key in columns)
                                  for start, end, columns in spans)]

    # calls
    def _calls(self):
        tokens = self.tokens
        for k, t in enumerate(tokens):
            if not t.op("("):
                continue
            callee = callee_before(tokens, k)
            if not callee or callee == "<def>":
                continue
            call = Call()
            call.callee, call.open = callee, k
            call.method = ":" in callee.split(".")[-1]
            call.owner = self.owner[k]
            close = self.pair[k]
            call.args = [] if close == k + 1 else self.split(k + 1, close, (",",))
            call.resolved = self.resolve_path(callee, call.owner)
            if self.addon == "MSUF_Suite_Tooltips" and callee == "<expr>.Text":
                opening = self.open_of.get(k - 3)
                if opening == k - 4 and callee_before(tokens, opening) == "NS.SuiteCore":
                    call.resolved = "Suite.Text"
            self.calls.append(call)
            self.call_at[k] = call

    def resolve_path(self, path, owner):
        """A call or value path with local aliases replaced (Tr -> P.Tr,
        B.Bool -> NS.CatalogBuild.Bool)."""
        for _ in range(6):
            head = re.match(r"[A-Za-z_]\w*", path)
            if not head:
                return path
            name = head.group(0)
            value = self.alias(name, owner)
            if value is None or value == name or value.startswith(name + "."):
                return path
            path = value + path[len(name):]
        return path

    def alias(self, name, owner):
        while True:
            scope = self.scope_of(owner)
            if name in scope.params or name in scope.loops:
                return None
            if name in scope.locals:
                values = scope.locals[name]
                if len(values) != 1 or len(values[0]) != 2:
                    return None
                start, end = values[0]
                # Resolve only the complete receiver-producing call. Another arm
                # of an "or" expression can return a different implementation.
                if end > start and self.tokens[end - 1].op(")"):
                    opening = self.open_of[end - 1]
                    callee = callee_before(self.tokens, opening) if opening > start else None
                    parts = [t.value for t in self.tokens[start:opening]]
                    if callee == "NS.CatalogBuild.ForAddon" and parts == ["NS", ".", "CatalogBuild", ".", "ForAddon"]:
                        return "NS.CatalogBuild"
                    if callee == "HostBridge.IconSkins" and parts in (["HostBridge", ".", "IconSkins"],
                            ["look", "and", "HostBridge", ".", "IconSkins"]):
                        return "ExternalIconSkins"
                if end > start and all(t.kind == "name" or t.op(".") for t in self.tokens[start:end]):
                    return "".join(str(t.value) for t in self.tokens[start:end])
                return None
            if name in scope.declared or owner is None:
                return None
            owner = owner.parent

    # table constructor fields (assigned fields come from _declarations)
    def _fields(self):
        tokens = self.tokens
        for k in range(1, len(tokens) - 1):
            t = tokens[k]
            if not tokens[k + 1].op("="):
                continue
            around = self.inside[k]
            if around is None or around[0] != "bracket" or not tokens[around[1]].op("{"):
                continue
            if t.kind == "name" and tokens[k - 1].op("{", ",", ";"):
                self.fields.append((t.value, (k + 2, self.expression_end(k + 2)), self.owner[k]))
            elif t.op("]") and tokens[k - 1].kind == "str" and tokens[k - 2].op("[") \
                    and tokens[k - 3].op("{", ",", ";"):
                self.fields.append((tokens[k - 1].value, (k + 2, self.expression_end(k + 2)), self.owner[k]))


def callee_before(tokens, index):
    """The dotted name ending right before tokens[index] (a call's '('),
    '<expr>' for a call on an expression, '<def>' for a definition's
    parameter list, or None when the bracket is no call."""
    j = index - 1
    if j < 0:
        return None
    t = tokens[j]
    if t.kind == "name":
        parts = [t.value]
        j -= 1
        while j >= 1 and tokens[j].op(".", ":") and tokens[j - 1].kind == "name":
            parts.insert(0, tokens[j - 1].value + tokens[j].value)
            j -= 2
        if j >= 1 and tokens[j].op(".", ":") and tokens[j - 1].op(")", "]"):
            parts.insert(0, "<expr>" + tokens[j].value)
            j -= 1
        elif j >= 1 and tokens[j].op(".", ":") and tokens[j - 1].kind == "str":
            parts.insert(0, "<str>" + tokens[j].value)
        if j >= 0 and tokens[j].kw("function"):
            return "<def>"
        return "".join(parts)
    if t.op(")", "]") or t.kind == "str":
        return "<expr>"
    return None


# ---------------------------------------------------------------- sinks
STR = ("s",)


def LIST(shape):
    return ("l", shape)


def FIELD(name, shape):
    return ("f", name, shape)


def IDX(n, shape):
    return ("i", n, shape)


def RET(n, shape):
    """Result n of a function value (a callback passed as a parameter)."""
    return ("r", n, shape)


# Only string literals: the argument of a SetText that translates.
LIT = ("t",)


def levels(shape):
    """A shape's levels, outermost first (("l",), ("f", name), ...), and its base."""
    out = []
    while len(shape) > 1:
        out.append(shape[:-1])
        shape = shape[-1]
    return out, shape


def grows(shape, held):
    """True when `shape` keeps every level of `held` in order and adds more
    (held I:3/s, shape L/I:2/L/I:3/s): a pass wrapped or inserted levels."""
    outer, base = levels(shape)
    inner, held_base = levels(held)
    if base != held_base or len(inner) >= len(outer):
        return False
    rest = iter(outer)
    return all(level in rest for level in inner)


# Translation sinks outside the Suite's own helpers: (resolved callee
# pattern, translated argument indexes). Menu2 widgets translate the labels
# they are given (MSUF's Menu2: T.Font's SetText, W.Dropdown, the accordion
# title, M.AddTooltip, M.ShowStatusFeedback, the search metadata label).
BASE_SINKS = [
    # Catalog color/texture labels reach the same translated rule widgets.
    (CORE, re.compile(r"^(?:B|Build)\.(?:Color|Texture)$"), {1: "s"}),
    # Both authored help fields reach Menu2: the summary in the form, details on demand.
    ("MSUF_Suite_Options", re.compile(r"^P\.Help$"), {0: "s", 1: "s"}),
    (None, re.compile(r"(?:^|\.)Tr$"), {0: "s"}),
    (None, re.compile(r"^(?:Suite|NS|S|P\.Suite|P\.S|NS\.Suite|Private\.NS|Private\.Suite|MSUFSuite)\.Text$"), {0: "s"}),
    (CORE, re.compile(r"^(?:Suite|NS)\.ProfileWorkbenchBridge\.Checkpoint$"), {0: "s"}),
    (None, re.compile(r"^(?:Suite|NS|P\.Suite)\.StatusText$"), {0: "s"}),
    (None, re.compile(r"(?:^|\.)FormatStatus$"), {0: "s"}),
    (None, re.compile(r"(?:^|\.)T\.Font$"), {2: "s"}),
    (None, re.compile(r"(?:^|\.)T\.Button$"), {1: "s"}),
    (None, re.compile(r"(?:^|\.)W\.TopButton$"), {1: "s"}),
    (None, re.compile(r"(?:^|\.)W\.Dropdown$"), {1: "s"}),
    (None, re.compile(r"(?:^|\.)W\.SectionSwitch$"), {1: "s", 2: "s"}),
    (None, re.compile(r"(?:^|\.)W\.SwitchAt$"), {1: "s"}),
    (None, re.compile(r"(?:^|\.)W\.TextInput$"), {1: "s"}),
    (None, re.compile(r"(?:^|\.)M\.AddTooltip$"), {1: "s", 2: "s"}),
    (None, re.compile(r"(?:^|\.)M\.ShowStatusFeedback$"), {0: "s"}),
    (None, re.compile(r"(?:^|\.)M\.BindTextInputAt$"), {2: "s"}),
    (None, re.compile(r"(?:^|\.)M\.BindDropdownAt$"), {2: "s"}),
    (None, re.compile(r"(?:^|\.)M\.RegisterControlMetadata$"), {2: "s"}),
    (None, re.compile(r"(?:^|\.)M\.RunWithHistory$"), {0: "s"}),
    (None, re.compile(r":CollapsibleSection$"), {1: "s"}),
    # MSUF's shared Copy To popup translates its run button label.
    (None, re.compile(r"(?:^|\.)MakeScopeCopyPopup$"), {1: ("f", "runLabel", STR)}),
    # Menu2 font strings (T.Font) translate what SetText gives them; only
    # literals count, so runtime values are never followed.
    ("MSUF_Suite_Options", re.compile(r":SetText$"), {0: "t"}),
]
# Owner-local fields that hold setting suffixes, native art, encoded profiles
# or part symbols. None marks a table used only for lookups, including its keys.
SCHEMA_TABLES = {
    "MSUF_Suite/Core/ShapeArt.lua": {"BORDER_PLACES": None},
    "MSUF_Suite/Core/NameplateAuraDisplay.lua": {"NativeFields": {"style"}, "ToolFields": {"style"}},
    "MSUF_Suite/Core/Catalog/Shapes.lua": {"ShapeTargets": {"legacy"}},
    "MSUF_Suite/Core/ForeverFrames.lua": {"ForeverFactoryFramesCompact": None},
    "MSUF_Suite/Core/ClassicFramesFactory.lua": {"ClassicFactoryFramesCompact": None},
    "MSUF_Suite_CooldownManager/Const.lua": {"CATEGORY_ICONS": None},
    "MSUF_Suite_Options/Pages/ActionBars/ActionBars.lua": {"COPY_GROUPS": {"layout"}},
    "MSUF_Suite_Options/Pages/Nameplates/NameplatesHomesData.lua": {"homes": {"parts"}, "symbols": None},
}

# These declarations carry an identifier beside the corresponding visible label.
# A fuzzy method/field match must not reinterpret their saved setting or section keys.
IDENTIFIER_PARAMETERS = {
    ("MSUF_Suite_Options/Menu/ElementList.lua", "List.Fold"): {"text"},
    ("MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifeCatalog.lua", "Subgroup"): {"keys"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesHostOptions.lua", "Set"): {"value"},
    ("MSUF_Suite/Core/Catalog/CooldownManager.lua", "BorderTexture"): {"default"},
    # PublicText validates the media key here, just as it validates UI titles elsewhere.
    ("MSUF_Suite/Core/Platform.lua", "Suite.ResolveTexture"): {"key"},
    ("MSUF_Suite_Options/Menu/Bridge.lua", "P.Meta"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.RuleRow"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/AnchorGrid.lua", "P.RuleRow"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/Appearance/TooltipsAdapter.lua", "P.RuleRow"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/CooldownManager/CooldownManager.lua", "LayoutButtons"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Colors.lua", "P.EditorColorsNote"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.RuleSection"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "ModuleSwitch"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.RuleRows"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/CooldownManager/CooldownManager.lua", "RuleGrid"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.LazySection"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/EditorNav.lua", "SwitchKind"): {"kind"},
    ("MSUF_Suite_Options/Menu/SearchActions.lua", "Add"): {"sectionId"},
    ("MSUF_Suite_Options/Menu/ToolRouting.lua", "RememberLegacyAction"): {"section"},
    ("MSUF_Suite_Options/Menu/ToolRouting.lua", "RelocatedTarget"): {"section"},
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.SkinSearchRow"): {"section"},
    ("MSUF_Suite_Options/Pages/ToolIntegration.lua", "P.Suite.Menu.FocusSection"): {"section"},
    ("MSUF_Suite_Options/Pages/ActionBars/ActionBarsAdapter.lua", "TriggerPageData"): {"section"},
    ("MSUF_Suite_Options/Pages/Appearance/AppearanceTooltipPositions.lua", "NewDetailHandle"): {"name"},
    ("MSUF_Suite_Options/Pages/Appearance/TooltipsRegistryData.lua", "Line"): {"key"},
    ("MSUF_Suite_Options/Pages/DataTexts/DataTextsShellChips.lua", "Action"): {"meta"},
    ("MSUF_Suite_Options/Pages/DataTexts/DataTextsShellEditors.lua", "PositionData"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/DataTexts/DataTextsShellEditors.lua", "Editors.OwnStyleRow"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/DataTexts/DataTextsWorkspace.lua", "OpenMenuTarget"): {"section"},
    ("MSUF_Suite_Options/Pages/Minimap/MinimapPreview.lua", "Target"): {"key"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesElements.lua", "Stored"): {"name"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesElements.lua", "Bool"): {"key"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesEditor.lua", "Editor:Bind"): {"id", "section"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSectionsLayout.lua", "Layout.TextShortcuts"): {"sectionId"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSectionsLayout.lua", "Tab"): {"keys"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSectionsLayout.lua", "TextTab"): {"appearance", "position"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSectionsLayout.lua", "CastCard"): {"colors"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSize.lua", "Stored"): {"name"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSize.lua", "FontKey"): {"name", "enableName"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesSize.lua", "SizeField"): {"key"},
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesStatus.lua", "Own"): {"name"},
    ("MSUF_Suite_Tooltips/ItemTooltipCard.lua", "AddView"): {"titleName"},
    ("MSUF_Suite/Core/SuiteCatalog.lua", "Build.Add"): {"section"},
    ("MSUF_Suite/Core/SuiteCatalog.lua", "Build.Section"): {"section"},
    ("MSUF_Suite/Core/SuiteCatalog.lua", "Build.TextStyle"): {"section"},
    ("MSUF_Suite/Core/PreviewKit.lua", "Host:Paint"): {"reason"},
    ("MSUF_Suite_Options/Pages/DamageMeter/DamageMeterPreviewEditor.lua", "E.Handle"): {"controlKey"},
    ("MSUF_Suite_Options/Pages/Minimap/MinimapSections.lua", "BuildMinimapGroup"): {"sources"},
    ("MSUF_Suite/Core/ProfileIO.lua", "IO.EncodeNameplateProfile"): {"settings", "native", "shared", "options"},
}
# Dropdown option tuples carry an internal value followed by the rendered
# caption. Their value-returning callbacks do not display the value as prose.
PARAMETER_PROJECTIONS = {
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesHostOptions.lua", "Choice", "options"): LIST(IDX(2, STR)),
}
# AppearanceKit.Values maps these native enums through CHOICE_LABELS before
# the dropdown translates them. Follow that mapping at its values argument.
DISPLAY_ENUM_LABELS = {
    ("MSUF_Suite_Options/Pages/Appearance/" + page, "ConfigRow#7"): {
        "HORIZONTAL": "Horizontal", "VERTICAL": "Vertical",
    } for page in ("Appearance.lua", "AppearanceKit.lua")
}
# These helpers preserve the complete value shape. Walking the recursive
# copier's memo table instead invents an additional list level each round.
# Keep the contract tied to its owning definition, not other Copy methods.
VALUE_COPY_RESULTS = {
    ("MSUF_Suite/Core/Database.lua", "Copy"): 0,
    ("MSUF_Suite/Core/Database.lua", "CopyTable"): 0,
    # Translation scans the original text at the call. Non-strings pass through.
    ("MSUF_Suite_Options/Menu/Bridge.lua", "P.Tr"): 0,
}
# These getters return one input field. Project each invocation's key onto
# its own table, so callers selecting nested tables do not repeatedly add
# wildcard levels to every other invocation's first parameter.
VALUE_LOOKUP_RESULTS = {
    ("MSUF_Suite_AdventurePlanner/PlanningTools.lua", "Plan.Table"): (0, 1),
    ("MSUF_Suite/Core/DevQuestTurnIn.lua", "Field"): (0, 1),
    ("MSUF_Suite/Core/HostBridgeMenu.lua", "AppearanceAction"): (0, 1),
}
# The options use summary both for prose and a numeric display rank.
# This function returns the rank, so it cannot introduce text paths.
NON_TEXT_RESULTS = {
    # Home navigation maps old routes to part/group IDs, and presets return encoded settings.
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesRegistry.lua", "LegacyTable"),
    ("MSUF_Suite/Core/Presets.lua", "Presets.Layout"),
    # NameKey builds a stored aura setting key. Its value is read by Display.CustomName.
    ("MSUF_Suite_Options/Pages/Nameplates/NameplatesRegistry.lua", "NameKey"),
    # Native font flags, border keys and resolved texture paths are consumed by rendering.
    ("MSUF_Suite/Core/NameplatePortableText.lua", "Portable.Resolve"),
    ("MSUF_Suite/Core/Catalog/HUD.lua", "NS.HUDTextArgs"),
    ("MSUF_Suite_CooldownManager/Settings.lua", "BorderTexture"),
    ("MSUF_Suite/Core/Platform.lua", "Suite.ResolveTexture"),
    ("MSUF_Suite_Options/Menu/Controls.lua", "P.SummaryPriority"),
    # Four geometry values (size, anchor enum, x, y), consumed by native layout.
    ("MSUF_Suite/Core/NameplateAuraDisplay.lua", "Display.Text"),
    # Saved host settings contain numeric values and native identifiers.
    ("MSUF_Suite/Core/NameplateProfiles.lua", "DefaultTypography"),
    ("MSUF_Suite/Core/NameplateProfiles.lua", "DefaultInterrupts"),
    # MSUF's saved interface scale: a preset key and a number.
    ("MSUF_Suite/Core/HostBridgeScale.lua", "HostBridge.CurrentGlobalScale"),
}
SHAPES = {"s": ("s",), "t": ("t",)}
# Menu2 and other external namespaces: calls through them never match a
# Suite helper of the same name.
EXTERNAL = re.compile(r"^(?:P\.M|P\.T|P\.W|MSUF2|ExternalIconSkins|_G|GameTooltip|MenuUtil|C_\w+|string|table|math)[.:]")
# The Suite's own functions that look like sinks by name but are not.
NOT_SINKS = {"Suite.Text", "Suite.StatusText", "Suite.FormatStatus", "P.Suite.NameplateAuraDisplay.Text"}
TRANSLATORS = re.compile(
    r"^(?:Suite|NS|S|P\.Suite|P\.S|NS\.Suite|Private\.NS|Private\.Suite|MSUFSuite)\.Text$"
)
# Fields that hold keys or runtime data. A label falls back to one of them
# (CATEGORY_LABELS[id] or id), which must not make every `id = "..."` a label.
FIELD_NOT_SINKS = {"L", "id", "key", "keys", "value", "kind", "type", "PAGE", "ID", "name", "previewKey", "anchor",
                   "default", "min", "max", "step", "color", "scale"}
OPTIONS = "MSUF_Suite_Options"
RUNTIME = "MSUF_Suite_Modules"
# Status fields a module addon writes into its S.states record and the
# core's S.Status returns to Suite.StatusText: a sink there is a sink in
# every addon (S.states.actionbars.reloadRequired = AB.RELOAD_MESSAGE).
SHARED_STATE_FIELDS = {"reloadRequired"}


def is_translatable(text):
    """Text with words in it: two letters after color codes and format
    specifiers are removed; paths, media files and separators are not."""
    if "\\" in text or re.search(r"\.(?:tga|blp|ttf|otf|png|ogg|mp3)$", text, re.I):
        return False
    # An inline native icon and a substituted currency name contain no authored words.
    plain = re.sub(r"\|T[^|]*\|t|\|A[^|]*\|a", "", text)
    stripped = re.sub(r"\|c[0-9a-fA-F]{0,8}|\|r|%[-+ #0]*\d*(?:\.\d+)?[sdifgxXcq%]", "", plain)
    return sum(1 for ch in stripped if ch.isalpha()) >= 2


def identifier_like(text):
    """A key, token or macro rather than prose: no space and either
    snake/camel case, ALL_CAPS with underscores, or brackets."""
    if " " in text:
        return bool(re.match(r"^\[", text))
    return bool(re.fullmatch(r"[a-z]+[A-Z]\w*|\w*_\w*|[A-Z][a-z]+(?:[A-Z][a-z0-9]+)+|[a-z0-9]+(?:-[a-z0-9]+)*"
                             r"|[0-9a-fA-F]{6}", text))


# The editor pages' data tables (registry rows, preview metadata, legacy
# section maps, search words) share field names with displayed text, and a
# registry key falls back to a label, so the data flow reaches their keys too.
# not_text() names what never reads as prose:
# - a wildcard key (*Alpha, point:*CountPoint) or a key path without spaces
#   (skin:color.accent, nameplates.fontKey, slots[#].label, mode=2, bar1);
# - WoW's anchor points and class file tokens;
# - a lowercase word handed straight to a Suite helper (Bool("alchemy", ...),
#   Tab("clicks")): the helper's key; words reach a translator or Menu2 widget;
# - lowercase text in a data field: legacy section maps ("actionBar look"),
#   English search words (QoL aliases, Elements.WORDS), key lists;
# - an ALL-CAPS hint id or profile prefix (hint = "WINDOW", "MSUFM1:");
# - preview metadata (Pages/*/<Page>PreviewMeta.lua) apart from its labels:
#   maintainer notes for the preview tools;
# - NOT_TEXT: frame, atlas, saved-variable and part names, search-only keywords.
WILDCARD_KEY = re.compile(r"\*[A-Za-z]")
KEY_PATH = re.compile(r"[A-Za-z_\]][.:=\[][A-Za-z0-9_*#<%]|^[a-z]+\d\w*$")
NATIVE_TOKENS = {"TOP", "BOTTOM", "LEFT", "RIGHT", "CENTER", "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT",
                 "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK",
                 "MONK", "DRUID", "DEMONHUNTER", "EVOKER"}
NOT_TEXT = {"<custom tab id>", "<secret>", "BuffFrameTooltipTextLeft1", "GameTooltipTextLeft1", "CastShield",
            "LFDMicroButton", "LeftEndcap", "RightEndcap", "MapkoSkinDB", "Power PowerText", "RAIDsettingsEnabled",
            "RXPV2GuideWindow", "GarrLanding-MinimapIcon-Alliance-Up", "UI-HUD-Minimap-CraftingOrder-Up", "SCT"}
PREVIEW_META_TEXT = {"field:label", "field:title", "field:text"}


def not_text(text, sink, rel):
    if text.startswith("\x1f") or re.fullmatch(r"/[a-z][a-z0-9]*", text) or re.fullmatch(r"GameFont[A-Za-z]+", text):
        return True
    if rel.endswith(("/ChangelogData.lua", "/ChangelogArchive.lua")) and re.fullmatch(r"\d+(?:\.\d+)* (?:Alpha|Beta)(?: \d+)?", text):
        return True  # The host uses the literal release version as its selection and search identity.
    if (sink == "field:fontFlags" and rel == "MSUF_Suite_CooldownManager/Settings.lua"
            and text in {"OUTLINE", "THICKOUTLINE"}):
        return True  # Native SetFont flags passed through the cooldown manager's rendering state.
    if ((sink == "NS.PrefixedTextArgs#2"
         or (rel == "MSUF_Suite/Core/NameplateStyle.lua" and sink in {"field:Outline", "field:target"})
         or (rel == "MSUF_Suite/Core/SuiteCatalog.lua" and sink == "Font#3"))
            and all(flag in {"OUTLINE", "THICKOUTLINE", "MONOCHROME", "SLUG"} for flag in text.split(","))):
        return True  # SetFont arguments. The captions are separate, including OutlineLabels.
    if sink == "field:file" and text == "<dynamic-or-native>":
        return True  # Dev trace marker, not a caption.
    if rel.endswith("/Core/Presets.lua") and sink.startswith("Theme#") and re.fullmatch(r"[a-fA-F0-9]{6}", text):
        return True  # Theme palette, not its name.
    if sink == "B.String#2" and re.fullmatch(r"(?:\{\w+\}\s*)+", text):
        return True  # A saved template containing only variable names, without translatable text.
    if sink == "B.String#2" and rel.endswith("/Catalog/Chat.lua") and re.fullmatch(r"\[(?:%[HIMS]|:)+\]", text):
        return True  # strftime format stored as the default. The label is separately translated.
    if sink == "field:placeholder" and not re.search(r"[A-Za-z]", re.sub(r"%[A-Za-z]", "", text)):
        return True
    if sink == "field:shared" and rel.endswith("/NameplatesRegistryData2.lua"):
        return True  # Space-separated part keys that share this control.
    if sink == "SlotText#4" and rel.endswith("/BagsPreviewMeta.lua"):
        return True  # Source location for the drag contract, never displayed.
    if sink == "Sort#0" and rel.endswith("/CooldownManagerPopoverFields.lua") and all(
        re.fullmatch(r"[a-z][A-Za-z0-9]*", key) for key in text.split()
    ):
        return True  # Sort receives section records. Their keys list uses catalog identifiers.
    if sink == "field:fontKey" and rel.endswith("/NameplateProfiles.lua"):
        return True
    if sink == "field:tooltipLayout" and text in {"HORIZONTAL", "VERTICAL"}:
        return True
    if sink == "field:text" and rel.endswith("/ActionBars.lua") and re.fullmatch(r"(?:Keybind|Macro|Count|Cooldown)[XY]", text):
        return True  # COPY_GROUPS.text lists saved coordinate suffixes. Its caption belongs to COPY_CATEGORIES.
    if sink == "field:background" and rel.endswith("/ActionBars.lua") and (identifier_like(text) or re.fullmatch(r"Background(?:Padding)?[XY]", text)):
        return True
    if WILDCARD_KEY.search(text) or text in NATIVE_TOKENS or text in NOT_TEXT:
        return True
    plain = re.sub(r"%[-+ #0]*\d*(?:\.\d+)?[a-zA-Z%]", "", text)
    if not re.search(r"\s", text) and KEY_PATH.search(plain):
        return True
    if re.fullmatch(r"[a-z]+", text) and not translator_sink(sink):
        return True
    field = sink.startswith("field:")
    if field and (re.match(r"[a-z]", text) or rel.endswith("PreviewMeta.lua") and sink not in PREVIEW_META_TEXT):
        return True
    return sink in ("field:hint", "field:prefix") and bool(re.fullmatch(r"[A-Z][A-Z0-9]+:?", text))


# The options index also reads structured editor metadata. It carries storage keys and
# geometry in the same nested arrays as labels. Only the identifier-shaped entries in
# these specific producers are non-text; a human caption in any of them still counts.
SCHEMA_DYNAMIC_FIELDS = {
    "Core/CDMInspection.lua": {"target"},
    "Core/Catalog/Minimap.lua": {"disabledBy"},
    "Core/Catalog/Shapes.lua": {"page"},
    "Menu/EditorHomesList.lua": {"scope", "group"},
    "Menu/OutlineOverview.lua": {"outline"},

    "Core/Catalog/ActionBarConditions.lua": {"disabledBy"},
    "Core/Catalog/ActionBars.lua": {"section", "custom"},
    "Core/Catalog/DataTexts.lua": {"prefix", "section", "sectionTitle"},
    "Core/Catalog/LootRolls.lua": {"sizeKey"},
    "Core/Catalog/NameplateAuras.lua": {"fixed", "visible"},
    "Core/Catalog/NameplateExtras.lua": {"disabledBy"},
    "Menu/Colors.lua": {"rows"},
    "Menu/SearchSpells.lua": {"prepareValue"},
    "Nameplates/NameplatesSize.lua": {"size"},
    "Core/Catalog/Tooltips.lua": {"mode", "direction", "side", "point"},
    "Core/NameplateAuraDisplay.lua": {"prefix", "all", "anyFilter", "filter"},
    "Menu/EditorOverlay.lua": {"current"},
    "Menu/EditorRegistry.lua": {"page", "plan"},
    "Menu/EditorSettingRows.lua": {"plan"},
    "Menu/GraphicsPerformance.lua": {"plan"},
    "Appearance/SkinningRegistryData.lua": {"presence"},
    "Appearance/TooltipsRegistryData.lua": {"TooltipsRegistryData", "presence", "control"},
    "Appearance/AppearanceTooltipRows.lua": {"basicsSection"},
    "CharacterPanel/CharacterPanelRegistryData.lua": {"characterPanel"},
    "Chat/ChatPreviewPositions.lua": {"control", "prefix"},
    "Chat/ChatPreviewExtras.lua": {"control"},
    "Chat/ChatRegistryData.lua": {"ChatRegistryData"},
    "DataTexts/DataTextsRegistry.lua": {"scopes"},
    "DataTexts/DataTextsShell.lua": {"scope", "target"},
    "Nameplates/Nameplates.lua": {"tabs", "colors"},
    "Nameplates/NameplatesElements.lua": {"textHandle", "LIST"},
    "Nameplates/NameplatesInspector.lua": {"layer"},
    "Nameplates/NameplatesPreview.lua": {"size", "x", "y", "enabledKey"},
    "Nameplates/NameplatesSectionsLayout.lua": {"tabs", "enabledKey", "switch"},
    "Nameplates/NameplatesStatus.lua": {"mode"},
    "QualityOfLife/QualityOfLifeOwners.lua": {"prepareValue"},
}


# Helper arguments used as a rule lookup, distinct from the label of the resolved rule.
# File-scoped because helpers such as Add and Get have unrelated definitions elsewhere.
SCHEMA_KEY_ARGS = {
    "Catalog/HUD.lua": {"B.String#0"},
    "Core/CharacterTabs.lua": {"styles.Apply#0"},
    "Core/ShapeArt.lua": {"Art.RoundedMaterial#0", "Art.RoundedMaterial#1"},
    "ActionBars/ActionBarsLooks.lua": {"BindBar#2"},
    "ActionBars/ActionBarsPreview.lua": {"Target#2"},
    "DataTexts/DataTextsPlaces.lua": {"P.Set#1"},
    "Nameplates/NameplatesSettingEditors.lua": {"P.NameplatesNav.Reveal#0"},
    "Catalog/DataTexts.lua": {"B.String#0"},
    "Catalog/NameplateExtensions.lua": {"Enabled#1"},
    "Catalog/Nameplates.lua": {"Add#1"},
    "MSUF_Suite_Bags/InventoryControls.lua": {"S.Set#1"},
    "MSUF_Suite_DataTexts/Movers.lua": {"S.Set#1"},
    "Menu/OutlineOverview.lua": {"Add#4", "Add#5"},
    "ActionBars/ActionBars.lua": {"P.ActionBarsScopeLabel#0"},
    "ActionBars/ActionBarsAdapter.lua": {"P.ActionBarsScopeLabel#0", "mod.registry.Setting#0", "Adapter.OnTab#0"},
    "ActionBars/ActionBarsPaging.lua": {"P.Set#1"},
    "ActionBars/ActionBarsPreviewDrag.lua": {"Live#0"},
    "Appearance/Appearance.lua": {"Row#2"},
    "Appearance/AppearanceAddons.lua": {"Kit.Row#2"},
    "Appearance/AppearanceKit.lua": {"Row#2", "TrackSetting#1"},
    "Appearance/AppearanceTooltipPositions.lua": {"registry.Setting#0"},
    "Appearance/AppearanceTooltipRows.lua": {"Kit.Row#2"},
    "Appearance/TooltipsAdapter.lua": {"mod.registry.Setting#0"},
    "Appearance/TooltipsPreviewGrips.lua": {"card.Setting#0"},
    "CharacterPanel/CharacterPanelBindings.lua": {"Button#2"},
    "DataTexts/DataTextsShellEditors.lua": {"P.Set#1", "P.ChoiceEdits#1", "P.MapDropdown#3"},
    "DataTexts/DataTextsSourcePicker.lua": {"P.Set#1"},
    "DataTexts/DataTextsWorkspace.lua": {"P.Set#1"},
    "Nameplates/NameplateBarTextures.lua": {"Link#7"},
    "Nameplates/NameplatesAdvancedAuras.lua": {"P.NameplateFonts.OpenColors#0"},
    "Nameplates/NameplatesEditorLayers.lua": {"OpenSetting#0"},
    "Nameplates/NameplatesLayerRows.lua": {"Stored#1"},
    "Nameplates/NameplatesPreview.lua": {"Get#1", "NativeToggle#1"},
    "Nameplates/NameplatesPreviewDecor.lua": {"Get#1", "State.Setting#1"},
    "Nameplates/NameplatesPreviewExtras.lua": {"Get#1"},
    "Nameplates/NameplatesPreviewLayout.lua": {"Get#1"},
    "Nameplates/NameplatesSectionsLayout.lua": {"CastCard#1"},
    "Nameplates/NameplatesSize.lua": {"OpenSetting#0"},
    "Nameplates/NameplatesStatus.lua": {"P.NameplateFonts.OpenColors#0"},
    "Nameplates/NameplatesWorkspace.lua": {"P.Suite.NameplateKinds.Key#1"},
    "QualityOfLife/QoLLayerEditor.lua": {"P.Set#1"},
}


def schema_identifier(f, sink, literals):
    if not literals or any(not re.fullmatch(r"[a-zA-Z0-9_.*:|]+", value) for value in literals):
        return False
    if sink in SCHEMA_KEY_ARGS.get("/".join(f.rel.rsplit("/", 2)[-2:]), ()):
        return True
    # These concatenations build lookup keys. The editor translates the rule's label separately.
    if sink == "field:ChoiceKeys":
        # These callbacks choose the saved rule to read. Its label is translated separately.
        return (f.rel == "MSUF_Suite_Options/Pages/ActionBars/ActionBars.lua" and literals == ["Visibility"]
                or f.rel == "MSUF_Suite_Options/Pages/DamageMeter/DamageMeter.lua" and literals == ["Outline"])
    if sink == "model.On#2":
        return (f.rel.endswith("/ActionBarsAdapter.lua") and literals == [":enabled"]
                or f.rel.endswith("/CharacterPanelEditors.lua") and literals == ["tabVisible."])
    if sink == "field:rows" and f.rel.endswith("/NameplatesSettingEditors.lua") and literals == ["every."]:
        return True
    if sink.startswith("field:"):
        field = sink[6:]
        if field == "settingKey" and literals[0].startswith(("msufsuite.", "suite.")):
            return True
        if field == "section" and literals[0].startswith("_") and f.rel.startswith("MSUF_Suite_Options/Pages/"):
            return True  # PAGE .. "_..." constructs an internal route.
        if field == "sectionId" or f.rel.endswith("PreviewMeta.lua") and sink not in PREVIEW_META_TEXT:
            return True
        return any(f.rel.endswith("/" + suffix) and field in fields for suffix, fields in SCHEMA_DYNAMIC_FIELDS.items())
    # These functions return or register editor lookup identities. Some return false
    # and a key, which a source-only scan otherwise interprets as a refusal message.
    if sink == "reason":
        return f.rel.endswith(("/NameplateKinds.lua", "/ActionBarsAdapter.lua", "/CharacterPanelEditors.lua", "/MinimapPreviewLayers.lua"))
    return False


def translator_sink(sink):
    """A sink that translates its argument itself (Tr, Suite.Text, a Menu2
    widget), not the parameter of a Suite helper."""
    callee = sink.rsplit("#", 1)[0]
    return any(pattern.search(callee) for _, pattern, _ in BASE_SINKS)


class Extractor:
    def __init__(self, root):
        self.root = root
        self.files = [LuaFile(root, path) for path in source_files(root)]
        self.defs_by_name, self.defs_by_last, self.call_targets = {}, {}, {}
        self.core_exports = {self.core_path(export) for f in self.files if f.addon == CORE
                             for exports in f.table_exports.values() for export in exports}
        for f in self.files:
            for d in f.defs:
                if d.name:
                    self.defs_by_name.setdefault(d.name, []).append(d)
                    receiver = re.match(r"(\w+)([.:].+)", d.name)
                    if receiver:
                        for export in f.table_exports.get(receiver[1], ()):
                            public_name = f.resolve_path(export, None) + receiver[2]
                            self.defs_by_name.setdefault(public_name, []).append(d)
                    if "." in d.name or ":" in d.name:
                        self.defs_by_last.setdefault(re.split(r"[.:]", d.name)[-1], []).append(d)
        # A local function exported as a field (Page.Button = Button) answers
        # calls through that field name too.
        for f in self.files:
            for field, rng, _ in f.fields:
                start, end = rng[0], rng[1]
                if len(rng) == 2 and end - start == 1 and f.tokens[start].kind == "name":
                    for d in f.defs:
                        if d.local and d.name == f.tokens[start].value and d not in self.defs_by_last.get(field, ()):
                            self.defs_by_last.setdefault(field, []).append(d)
        self.param_sinks = {}      # FuncDef -> {index: set(shape)}
        # CDM translates each aura group's name. Most name fields are private identifiers.
        self.field_sinks = {CORE: {"AURA_GROUPS": {LIST(FIELD("name", STR))}}}
        self.why = {}              # sink -> first place that made it one
        self.found = {}            # text -> list of (rel, line, sink)
        self.dynamic = []          # (rel, line, sink, expression)
        self.changed = False
        self.seen = set()
        self.active_call_projections = set()
        self.current = None
        # Growth cycles (admits): the sink shape run() projects now and its
        # resolved sink, which sinks each sink's projections reached, and the
        # groups of sinks that feed each other.
        self.projecting = None
        self.projecting_sink = None
        self.sink_edges = {}
        self.sink_group = {}
        self.cycles = 0
        # Return flows in progress: (definition, result index, id(call)) -> shapes.
        self.returning = {}
        # Local reads in progress: (file, scope owner, name, token) -> shapes.
        self.resolving = {}

    # registration
    @staticmethod
    def core_path(path):
        return re.sub(r"^(?:P\.NS|Private\.NS|Suite|NS|MSUFSuite)(?=\.|$)", "NS", path)

    def add_param_sink(self, d, index, shape):
        if d.params[index] in IDENTIFIER_PARAMETERS.get((d.file.rel, d.name), ()):
            return
        shape = PARAMETER_PROJECTIONS.get((d.file.rel, d.name, d.params[index]), shape)
        slot = self.param_sinks.setdefault(d, {}).setdefault(index, set())
        if self.admits(("param", d, index), shape, slot):
            slot.add(shape)
            self.changed = True
            self.why.setdefault(("param", d.name, index, shape), self.current)

    def add_field_sink(self, addon, field, shape):
        # x.L[key] reads a translation table; its keys are English already.
        if field in FIELD_NOT_SINKS:
            return
        # The options pages render the core's catalog, so their fields reach
        # the core too; a module addon's fields stay in that addon.
        for scope in {addon, CORE} if addon == OPTIONS else {addon}:
            slot = self.field_sinks.setdefault(scope, {}).setdefault(field, set())
            if self.admits(("field", scope, field), shape, slot):
                slot.add(shape)
                self.changed = True
                self.why.setdefault(("field", scope, field, shape), self.current)

    def admits(self, sink, shape, slot):
        """True when `shape` is new to the sink's slot and no growth cycle.
        Sinks feed each other: a recursive walk passes an element of its
        parameter back to itself (Copy(item) in a pairs loop over value), and
        same-named fields pass a value around (selected -> region -> view ->
        selected). Each pass wraps or inserts a list, index or field level, so
        such a group of sinks never reaches a fixed point. Inside a group, a
        sink takes no shape that holds one of its shapes plus more levels; its
        shapes then never contain each other, which bounds them (Higman's
        lemma) and lets the scan finish."""
        source = self.source_sink()
        if source is not None:
            self.sink_edges.setdefault(source, set()).add(sink)
        if shape in slot:
            return False
        group = self.sink_group.get(sink)
        if source is not None and (source == sink or group is not None and group == self.sink_group.get(source)):
            if any(grows(shape, held) for held in slot):
                self.cycles += 1
                return False
        return True

    def source_sink(self):
        """The parameter or field whose shape run() projects now; None for a
        fixed sink (a translator, Menu2 widget or refusal reason)."""
        if self.projecting_sink is None:
            self.projecting_sink = self.resolve_source() or ()
        return self.projecting_sink or None

    def resolve_source(self):
        source = self.projecting
        if source is None:
            return None
        if source[0] == "field":
            _, addon, field, shape = source
            # The addon's own field, the shared module runtime's, then the core's.
            for scope in (addon, RUNTIME, CORE):
                if shape in self.field_sinks.get(scope, {}).get(field, ()):
                    return "field", scope, field
            return None
        _, f, call, index, shape = source
        if shape in self.base_call_sinks(f, call).get(index, ()):
            return None
        shift = 1 if call.method else 0
        for d in self.call_targets_of(f, call):
            if shape in self.param_sinks.get(d, {}).get(index + shift, ()):
                return "param", d, index + shift
        return None

    def group_sinks(self):
        """Groups of sinks that reach each other through sink_edges: the
        strongly connected components (Tarjan, iterative). A sink outside
        every loop gets no group."""
        order, low, stack, on_stack, group = {}, {}, [], set(), {}
        for start in list(self.sink_edges):
            if start in order:
                continue
            order[start] = low[start] = len(order)
            stack.append(start)
            on_stack.add(start)
            work = [(start, iter(self.sink_edges.get(start, ())))]
            while work:
                node, targets = work[-1]
                for target in targets:
                    if target not in order:
                        order[target] = low[target] = len(order)
                        stack.append(target)
                        on_stack.add(target)
                        work.append((target, iter(self.sink_edges.get(target, ()))))
                        break
                    if target in on_stack:
                        low[node] = min(low[node], order[target])
                else:
                    work.pop()
                    if work:
                        parent = work[-1][0]
                        low[parent] = min(low[parent], low[node])
                    if low[node] == order[node]:
                        members = []
                        while True:
                            member = stack.pop()
                            on_stack.discard(member)
                            members.append(member)
                            if member == node:
                                break
                        if len(members) > 1:
                            for member in members:
                                group[member] = node
        self.sink_group = group

    def collect(self, f, k, sink, direct, text=None):
        if text is None:
            text = f.tokens[k].value
        text = DISPLAY_ENUM_LABELS.get((f.rel, sink), {}).get(text, text)
        # A homes page's section names carry a style mark (+ title, ~ caption) that EditorHomes.Parse drops before
        # translating the name.
        section = sink == "field:sections" or (
            sink == "Home#4" and f.rel == "MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerHomesData.lua")
        if section and re.match(r"[+~]\S", text):
            text = text[1:]
        if not is_translatable(text):
            return
        # A plain lowercase word from a list that goes straight into a
        # translation call (SIDES "below", "above") is a word, not a key.
        wording = re.fullmatch(r"[a-z]+", text) and re.search(r"(?:^|[.:])(?:Tr|Text)#0$", sink)
        if not direct and identifier_like(text) and not wording:
            return
        # Keys never read as prose, even when passed straight to a sink.
        if re.fullmatch(r"[a-z]+[A-Z]\w*|\w*_\w*|[a-z0-9]+(?:-[a-z0-9]+)+", text) or not_text(text, sink, f.rel):
            return
        entry = (f.rel, f.tokens[k].line, sink)
        uses = self.found.setdefault(text, [])
        if entry not in uses:
            uses.append(entry)

    # call targets
    def call_sinks(self, f, call):
        sinks = self.base_call_sinks(f, call)
        # Parameter p of a definition is argument p of a `.` call and
        # argument p - 1 of a `:` call (self comes first).
        shift = 1 if call.method else 0
        for d in self.call_targets_of(f, call):
            for index, shapes in self.param_sinks.get(d, {}).items():
                sinks.setdefault(index - shift, set()).update(shapes)
        if self.catalog_rule(f, call):
            sinks.pop(0, None)
        if call.resolved == "NS.Presets.Layout":
            return {}  # Both arguments form the name of a compressed preset.
        if (f.rel == "MSUF_Suite/Core/Catalog/QualityOfLifeIndicators.lua"
                and call.resolved == "NS.CatalogBuild.String" and call.args
                and f.tokens[call.args[0][0]].value == "borderTexture"):
            sinks.pop(2, None)  # Saved border style. The label is argument 1.
        # Editor adapters assign callbacks to fields. Name matching alone also finds
        # unrelated Register/Add/Bind methods: read the actual interface at these calls.
        if f.addon == OPTIONS:
            name = call.callee
            # The CDM wrapper forwards to T.Button. The unrelated DataTexts Page.Button takes its label one slot later.
            if call.resolved == "P.CDMPage.Button":
                return {1: {STR}}
            if call.resolved == "P.CDMPage.Label":
                return {2: {STR}}  # T.Font(parent, template, text, color)
            if (f.rel == "MSUF_Suite_Options/Pages/Appearance/SkinningPreviewSamples.lua"
                    and call.resolved == "skin.Safety.Field"):
                return {}  # Safety.Field takes a table and a field key, including global frame names.
            if (f.rel in ("MSUF_Suite_Options/Pages/Appearance/SkinningColorFocus.lua",
                          "MSUF_Suite_Options/Pages/Appearance/SkinningPreviewSamples.lua")
                    and call.resolved in ("skin.Safety.Read", "active.skin.Safety.Read", "safe.Read")):
                return {}  # Safety.Read takes a region and a method name.
            # OpenBarMenu passes MenuItem(index, value, text) into BarTools.
            if (name == "item" and call.owner and call.owner.name == "Page.BarTools"
                    and f.rel == "MSUF_Suite_Options/Pages/CooldownManager/CooldownManagerTools.lua"):
                sinks[2] = {STR}
            elif name == "panel.model.Register":
                sinks.pop(1, None)  # widget, control identity, caption
                sinks[2] = {STR}
            elif name == "sink:Layer":
                sinks[0] = {FIELD("label", STR)}  # descriptor.id is its stable route
            elif name == "mod.overlay.Open":
                sinks.pop(3, None)  # bound Impl.Open(ui, overlay, part, scope)
            elif name == "mod.adapter.SetScope":
                sinks.pop(0, None)  # bar and plate scope identifiers
            elif name == "ui.handles:Add":
                sinks.pop(0, None)  # Handles:Add(key, region, read, write, info)
            elif name == "ui.addHandle" and "/Pages/Chat/" in f.rel:
                sinks[2] = {FIELD("label", STR)}
            elif name == "editor:Bind" and "/Pages/Nameplates/" in f.rel:
                sinks.pop(1, None)  # Editor:Bind(handle, id, label, keyX, keyY, section, opts)
                sinks.pop(5, None)
                sinks[2] = {STR}
        return sinks

    def base_call_sinks(self, f, call):
        """The fixed sinks of a call: catalog builders, Menu2 and translators."""
        sinks = {}
        resolved = call.resolved
        if f.rel.startswith("MSUF_Suite/Core/Catalog/") and call.callee in ("Color", "Texture"):
            sinks[1] = {STR}
        for addon, pattern, indexes in BASE_SINKS:
            if addon and addon != f.addon:
                continue
            if pattern.search(resolved) or pattern.search(call.callee):
                for index, shape in indexes.items():
                    sinks.setdefault(index, set()).add(SHAPES.get(shape, shape))
        if self.catalog_rule(f, call):
            sinks.pop(0, None)
            sinks.setdefault(1, set()).add(STR)
        return sinks

    @staticmethod
    def catalog_rule(f, call):
        """Catalog rules take a saved key and then the visible label. An unqualified
        constructor is an alias of the local catalog builder in these files."""
        if not f.rel.startswith("MSUF_Suite/Core/Catalog/"):
            return False
        return any(re.fullmatch(r"(?:B|Build|NS\.CatalogBuild)\.(?:Bool|Choice|Number|Color|Texture|Font)", name)
                   for name in (call.resolved, call.callee))

    def targets(self, f, call):
        """Suite functions a call may reach."""
        callee, resolved = call.callee, call.resolved
        if "<" in callee:
            return []
        if "." not in callee and ":" not in callee:
            owner = call.owner
            while True:
                found = [d for d in f.defs if d.name == callee and d.local and d.parent is owner]
                if found:
                    return found
                if owner is None:
                    break
                owner = owner.parent
        if (EXTERNAL.match(resolved) or TRANSLATORS.match(resolved) or TRANSLATORS.match(callee) or resolved in NOT_SINKS
                or ("." not in resolved and ":" not in resolved)):
            return []
        # Exact names reach the addon and the core; a match by the last name
        # part (B.Bool -> Build.Bool) stays inside the calling addon.
        # Auras and Model both point to the core display. The adapter's own
        # CustomName takes a part and scope, not the stored configuration key.
        if resolved == "P.Suite.NameplateAuraDisplay.CustomName":
            return [d for d in self.defs_by_name.get("Display.CustomName", [])
                    if d.file.rel == "MSUF_Suite/Core/NameplateAuraDisplay.lua"]
        candidates = [d for d in self.defs_by_name.get(resolved, []) if self.visible(f, d)]
        if not candidates and resolved != callee and ("." in callee or ":" in callee):
            candidates = [d for d in self.defs_by_name.get(callee, []) if self.visible(f, d)]
        if not candidates:
            last = re.split(r"[.:]", resolved)[-1]
            candidates = [d for d in self.defs_by_last.get(last, []) if d.file.addon == f.addon]
        return candidates

    @staticmethod
    def visible(f, d):
        """Every addon sees the core; the module addons also share the
        runtime of MSUF_Suite_Modules (S.BlizzardText, S.RegisterOwnedMover)."""
        if d.file.addon in (f.addon, CORE) or f.addon == CORE:
            return True
        return d.file.addon == RUNTIME and f.addon not in (OPTIONS,)

    def remember_projection(self, key):
        if key in self.seen:
            return False
        if len(self.seen) >= MAX_PROJECTIONS:
            rel, line, sink = self.current
            raise ProjectionLimitError(f"Suite locale extraction exceeded {MAX_PROJECTIONS:,} projections "
                                       f"while following {sink} at {rel}:{line}")
        self.seen.add(key)
        return True

    # applying a shape to an expression
    def apply(self, shape, f, rng, owner, sink, direct=True):
        if len(rng) == 3:
            # apply_result memoizes the indexed result at the call site.
            self.apply_result(shape, f, (rng[0], rng[1]), rng[2], sink)
            return
        start, end = rng
        tokens = f.tokens
        # A scalar cannot supply a field, element or callback result. Reject
        # impossible paths before charging the projection budget. Keep names
        # and visible literals in the memo for cycles and source attribution.
        if end == start + 1 and tokens[start].kind != "name":
            if tokens[start].kind != "str" or shape not in (STR, LIT):
                return
        if not self.remember_projection((f.rel, rng, shape)):
            return
        while end - start >= 2 and tokens[start].op("(") and f.pair.get(start) == end - 1:
            start, end = start + 1, end - 1
        if end <= start:
            return
        for part in f.split(start, end, ("or",)):
            pieces = f.split(part[0], part[1], ("and",))
            piece = pieces[-1]
            self.apply_piece(shape, f, piece, owner, sink, direct)

    def apply_piece(self, shape, f, rng, owner, sink, direct):
        start, end = rng
        tokens = f.tokens
        while end - start >= 2 and tokens[start].op("(") and f.pair.get(start) == end - 1:
            start, end = start + 1, end - 1
        if end <= start or tokens[start].kw("not"):
            return
        if (start, end) != rng and f.has_top(start, end, ("or", "and")):
            self.apply(shape, f, (start, end), owner, sink, direct)
            return
        if f.has_top(start, end, ("==", "~=", "<", ">", "<=", ">=", "+", "-", "*", "/", "%", "#")):
            return
        if f.has_top(start, end, ("..",)):
            pieces = f.split(start, end, ("..",))
            if shape in (STR, LIT) and all(b - a == 1 and tokens[a].kind == "str" for a, b in pieces):
                self.collect(f, start, sink, direct, "".join(tokens[a].value for a, _ in pieces))
                return
            # A dynamic concatenation cannot translate as a whole; report English
            # literal parts that are left outside a translation.
            if shape in (STR, LIT):
                literals = [tokens[a].value for a, b in pieces if b - a == 1 and tokens[a].kind == "str"]
                if schema_identifier(f, sink, literals):
                    return
                kind = None
                for piece in f.split(start, end, ("..",)):
                    first_token = tokens[piece[0]]
                    if piece[1] - piece[0] == 1 and first_token.kind == "str":
                        if is_translatable(first_token.value):
                            kind = "literal"
                            break
                    elif shape == STR and not re.search(r"\b(?:Tr|Text|BlizzardText|StatusText)\s*\(",
                                                        f.text(piece[0], piece[1])):
                        kind = kind or "variable"
                if kind:
                    self.dynamic.append((f.rel, tokens[start].line, sink, f.text(start, end), kind))
            return
        first = tokens[start]
        if end - start == 1 and first.kind == "str":
            if shape in (STR, LIT):
                self.collect(f, start, sink, direct)
            return
        if shape == LIT:
            return
        if end - start == 1:
            if first.kind == "name":
                self.resolve_name(shape, f, first.value, owner, sink, start)
            return
        if first.op("{") and f.pair.get(start) == end - 1:
            self.apply_table(shape, f, start, owner, sink)
            return
        if first.kw("function"):
            # A callback whose results reach a sink: EditLists(function() ... end)
            if shape[0] == "r":
                for d in f.defs:
                    if d.start == start:
                        self.apply_returns(d, shape[1], shape[2], sink)
            return
        if first.kind != "name" and not first.op("("):
            return
        # A postfix expression: name { .field | [index] | :method(args) | (args) }
        suffixes, k = [], start + 1
        if first.op("("):
            k = f.pair[start] + 1
        while k < end:
            t = tokens[k]
            if t.op(".") and tokens[k + 1].kind == "name":
                suffixes.append((".", tokens[k + 1].value))
                k += 2
            elif t.op("["):
                suffixes.append(("[", (k + 1, f.pair[k])))
                k = f.pair[k] + 1
            elif t.op(":") and tokens[k + 1].kind == "name":
                suffixes.append((":", tokens[k + 1].value))
                k += 2
            elif t.op("("):
                suffixes.append(("(", k))
                k = f.pair[k] + 1
            elif t.kind == "str" or t.op("{"):
                suffixes.append(("(", None))
                k = f.skip(k)
            else:
                return
        if suffixes and suffixes[-1][0] == "(":
            # ("x"):format(...) builds text at runtime; it cannot translate.
            if len(suffixes) >= 2 and suffixes[-2] == (":", "format"):
                if first.op("(") and shape == STR and tokens[start + 1].kind == "str" \
                        and is_translatable(tokens[start + 1].value):
                    self.dynamic.append((f.rel, first.line, sink, f.text(start, end), "format"))
                return
            # Any other call: what its function returns.
            if suffixes[-1][1] is not None:
                self.apply_result(shape, f, (start, end), 0, sink)
            return
        if first.op("("):
            return
        self.apply_path(shape, f, first.value, suffixes, owner, sink, start)

    def apply_result(self, shape, f, rng, index, sink):
        """Apply a shape to result `index` of the call ending at rng."""
        close = rng[1] - 1
        if not f.tokens[close].op(")"):
            return
        call = f.call_at.get(f.open_of[close])
        if call is None:
            return
        if not self.remember_projection(("result", f.rel, rng, index, shape)):
            return
        targets = self.call_targets_of(f, call)
        if not targets and re.fullmatch(r"[A-Za-z_]\w*", call.callee):
            # A local such as bar = bar() can otherwise grow a return projection
            # on every revisit to this call site, evading the shape-based memo.
            projection = (f.rel, call.open, index)
            if projection in self.active_call_projections:
                return
            self.active_call_projections.add(projection)
            try:
                self.resolve_name(RET(index, shape), f, call.callee, call.owner, sink, call.open)
            finally:
                self.active_call_projections.remove(projection)
        for d in targets:
            self.apply_returns(d, index, shape, sink, f, call)

    def apply_returns(self, d, index, shape, sink, caller=None, call=None):
        # The validated setting is data. The second return is a translatable error.
        if index == 0 and (d.file.rel, d.name) == ("MSUF_Suite/Core/Suite.lua", "CheckedValue"):
            return
        if (d.file.rel, d.name) in NON_TEXT_RESULTS:
            return
        # A recursive return flow: a function's result reaches the same call
        # of that function again, one level deeper each pass (Presence returns
        # keys[1] of mod.rows.Presence(...), whose last name also names
        # model.Presence, which returns Presence(...)). The shape-keyed memo
        # never repeats, so follow such a flow once: refuse a shape that grows
        # one this result of this call is already following. Other calls of the
        # function stay open (Field(Field(root, "child"), "label")).
        active = self.returning.setdefault((d, index, id(call)), [])
        if any(grows(shape, held) for held in active):
            self.cycles += 1
            return
        active.append(shape)
        try:
            self.follow_returns(d, index, shape, sink, caller, call)
        finally:
            active.pop()

    def follow_returns(self, d, index, shape, sink, caller, call):
        copy_arg = VALUE_COPY_RESULTS.get((d.file.rel, d.name))
        if index == 0 and copy_arg is not None and call is not None:
            argument = copy_arg - int(call.method)
            if 0 <= argument < len(call.args):
                self.apply(shape, caller, call.args[argument], call.owner, sink, direct=False)
            return
        lookup = VALUE_LOOKUP_RESULTS.get((d.file.rel, d.name))
        if index == 0 and lookup is not None and call is not None:
            table, key = (argument - int(call.method) for argument in lookup)
            if 0 <= table < len(call.args) and 0 <= key < len(call.args):
                start, end = call.args[key]
                token = caller.tokens[start]
                projection = LIST(shape)
                if end == start + 1 and token.kind == "str":
                    projection = FIELD(token.value, shape)
                elif end == start + 1 and token.kind == "num":
                    projection = IDX(int(float(token.value)), shape)
                self.apply(projection, caller, call.args[table], call.owner, sink, direct=False)
            return
        for values in d.returns:
            if index >= len(values):
                continue
            value = values[index]
            if call is not None and len(value) == 2 and value[1] == value[0] + 1:
                token = d.file.tokens[value[0]]
                if (token.kind == "name" and token.value in d.scope.params and
                        token.value not in d.scope.locals and token.value not in d.scope.shadowed_params):
                    # An identity wrapper passes this invocation's argument through.
                    # Other callers can supply unrelated identifiers to the same parameter.
                    arg = d.scope.params[token.value] - int(call.method)
                    if 0 <= arg < len(call.args):
                        self.apply(shape, caller, call.args[arg], call.owner, sink, direct=False)
                        continue
            self.apply(shape, d.file, value, d, sink, direct=False)

    def call_targets_of(self, f, call):
        targets = self.call_targets.get(id(call))
        if targets is None:
            targets = self.call_targets[id(call)] = self.targets(f, call)
        return targets

    def apply_path(self, shape, f, name, suffixes, owner, sink, at):
        if not suffixes:
            self.resolve_name(shape, f, name, owner, sink, at)
            return
        kind, value = suffixes[-1]
        if kind == "." and value == "category" and len(suffixes) == 1:
            # Report categories are display labels. Other models use category for IDs.
            for (a, b), first, last in f.scope_of(owner).loops.get(name, ()):
                collection = "".join(str(t.value) for t in f.tokens[a:b])
                if first <= at < last and f.resolve_path(collection, owner) == "P.Suite.CharacterTabs.Sources":
                    self.resolve_name(FIELD(value, shape), f, name, owner, sink, at)
                    return
        if kind == "." and len(suffixes) == 1 and f.local_table(name, owner):
            if value not in FIELD_NOT_SINKS:
                self.resolve_name(FIELD(value, shape), f, name, owner, sink, at)
            # Mixed opaque assignments and transferred fields keep the fallback.
        if kind == ".":
            # rule.label, spec.title, NS.AnchorLabels: every table field and
            # assignment of that name in the addon is a sink.
            addon = f.addon
            if all(kind == "." for kind, _ in suffixes):
                path = self.core_path(f.resolve_path(name, owner) + "".join("." + key for _, key in suffixes))
                if any(path.startswith(export + ".") for export in self.core_exports):
                    addon = CORE
            self.add_field_sink(addon, value, shape)
            return
        if kind == "[":
            index_tokens = f.tokens[value[0]:value[1]]
            # TabBar walks the alternating tab IDs and captions in steps of two.
            if (f.rel == "MSUF_Suite_Options/Pages/Chat/Chat.lua" and owner and owner.name == "TabBar"
                    and name == "TABS" and not suffixes[:-1] and [t.value for t in index_tokens] == ["index", "+", "1"]):
                for a, b in f.main.locals.get(name, ()):
                    for item in f.split(a + 1, b - 1, (",", ";"))[1::2]:
                        self.apply(shape, f, item, None, sink, direct=False)
                return
            if len(index_tokens) == 1 and index_tokens[0].kind == "num":
                inner = IDX(int(float(index_tokens[0].value)), shape)
            elif len(index_tokens) == 1 and index_tokens[0].kind == "str":
                inner = FIELD(index_tokens[0].value, shape)
            else:
                inner = LIST(shape)
            self.apply_path(inner, f, name, suffixes[:-1], owner, sink, at)

    def resolve_name(self, shape, f, name, owner, sink, at):
        scope_owner = owner
        while True:
            scope = f.scope_of(scope_owner)
            if name in scope.params and scope_owner is not None:
                self.add_param_sink(scope_owner, scope.params[name], shape)
                return
            if name in scope.loops or name in scope.locals or name in scope.elements:
                # A local that reads itself one level deeper (value = value[part]
                # walking a path) feeds its own binding a wrapped shape on every
                # pass, so the shape-keyed memo never repeats. Follow such a flow
                # once: refuse a shape that grows one this read of the binding
                # already follows. Other reads stay open (bar = bar() reaches
                # bar again at the call; apply_result bounds that one).
                active = self.resolving.setdefault((f.rel, scope_owner, name, at), [])
                if any(grows(shape, held) for held in active):
                    self.cycles += 1
                    return
                active.append(shape)
                try:
                    self.follow_local(shape, f, name, scope, scope_owner, sink, at)
                finally:
                    active.pop()
                return
            if shape[0] == "r":
                found = [d for d in f.defs if d.local and d.name == name and d.parent is scope_owner]
                for d in found:
                    self.apply_returns(d, shape[1], shape[2], sink)
                if found:
                    return
            if name in scope.declared or scope_owner is None:
                return
            scope_owner = scope_owner.parent

    def follow_local(self, shape, f, name, scope, scope_owner, sink, at):
        if name in scope.loops:
            loops = scope.loops[name]
            around = [loop for loop in loops if loop[1] <= at <= loop[2]] or loops
            for expression, _, _ in around:
                self.apply(LIST(shape), f, expression, scope_owner, sink, direct=False)
            return
        if (name == "OUTLINES" and scope_owner is None and sink == "field:outline"
                and f.rel == "MSUF_Suite_Options/Pages/ActionBars/ActionBarsPreview.lua"):
            return  # Native SetFont flags.
        for value in scope.locals.get(name, ()):
            self.apply(shape, f, value, scope_owner, sink, direct=False)
        if shape[0] == "l":
            for value in scope.elements.get(name, ()):
                self.apply(shape[1], f, value, scope_owner, sink, direct=False)

    def apply_table(self, shape, f, open_, owner, sink):
        if shape == STR:
            return
        close = f.pair[open_]
        items = f.split(open_ + 1, close, (",", ";"))
        position = 0
        tokens = f.tokens
        for start, end in items:
            if end <= start:
                continue
            keyed = None
            if tokens[start].kind == "name" and tokens[start + 1].op("="):
                keyed, start = tokens[start].value, start + 2
            elif tokens[start].op("[") and tokens[f.pair[start] + 1].op("="):
                key_tokens = tokens[start + 1:f.pair[start]]
                keyed = key_tokens[0].value if len(key_tokens) == 1 and key_tokens[0].kind == "str" else "[]"
                start = f.pair[start] + 2
            else:
                position += 1
            # Wildcard reads of editor records also reach their private search words,
            # copy suffixes and media IDs. Keep the title, label and text projections.
            if (sink == "field:QualityOfLifeSearchFeatures" and keyed in ("aliases", "keywords")
                    and f.rel == "MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifeCatalog.lua"):
                continue
            if (sink == "field:homes" and keyed == "parts"
                    and f.rel == "MSUF_Suite_Options/Pages/Nameplates/NameplatesHomesData.lua"):
                continue
            if (sink == "field:CATEGORIES" and keyed == "suffixes"
                    and f.rel == "MSUF_Suite_Options/Pages/DamageMeter/DamageMeterWindows.lua"):
                continue
            if (sink == "field:values" and keyed == "value" and owner and owner.name == "BorderStyleValues"
                    and f.rel == "MSUF_Suite_Options/Menu/MediaValues.lua"):
                continue
            kind = shape[0]
            if kind == "l":
                # Preserve the storage-key identity when a wildcard read reaches a color picker row.
                field_sink = sink
                if (sink in ("field:rows", "field:meta") and keyed in ("settingKey", "sourceSettingKey")
                        and f.rel == "MSUF_Suite_Options/Menu/Controls.lua"):
                    field_sink = "field:settingKey"
                self.apply(shape[1], f, (start, end), owner, field_sink, direct=False)
            elif kind == "i" and keyed is None and position == shape[1]:
                self.apply(shape[2], f, (start, end), owner, sink, direct=False)
            elif kind == "f" and keyed == shape[1]:
                self.apply(shape[2], f, (start, end), owner, sink, direct=False)

    # the fixed point
    def project(self, source):
        """Starts a projection of a sink shape: a call argument, a field or a reason."""
        self.projecting, self.projecting_sink = source, None

    def run(self):
        # HUDPage splits the action factories' rows between buttons and overflow. Both use the first column.
        for f in self.files:
            if f.rel == "MSUF_Suite_Options/Pages/HUD/HUD.lua":
                for rng in f.main.locals.get("ACTIONS", ()):
                    self.current = (f.rel, f.tokens[rng[0]].line, "HUD action")
                    self.apply(LIST(RET(0, LIST(IDX(1, STR)))), f, rng, None, "HUD action")
        for _ in range(MAX_PROJECTION_ROUNDS):
            self.changed = False
            self.group_sinks()
            for f in self.files:
                for call in f.calls:
                    sinks = self.call_sinks(f, call)
                    for index, shapes in sinks.items():
                        if 0 <= index < len(call.args):
                            sink = "%s#%d" % (call.callee, index)
                            self.current = (f.rel, f.tokens[call.open].line, sink)
                            # Sorted: refusing a growth cycle depends on what a
                            # slot holds, so keep the order free of string hashing.
                            for shape in sorted(shapes):
                                self.project(("call", f, call, index, shape))
                                self.apply(shape, f, call.args[index], call.owner, sink)
                table = self.field_sinks.get(f.addon, {})
                if f.addon not in (OPTIONS, CORE, RUNTIME) and RUNTIME in self.field_sinks:
                    # The shared module runtime reads its callers' tables
                    # (S.RegisterOwnedMover specs, S.Text(rule.label)).
                    merged = {k: set(v) for k, v in table.items()}
                    for k, v in self.field_sinks[RUNTIME].items():
                        merged.setdefault(k, set()).update(v)
                    table = merged
                core = self.field_sinks.get(CORE, {})
                if f.addon != CORE and any(field in core for field in SHARED_STATE_FIELDS):
                    merged = {k: set(v) for k, v in table.items()}
                    for field in SHARED_STATE_FIELDS:
                        merged.setdefault(field, set()).update(core.get(field, ()))
                    table = merged
                for field, rng, owner in f.fields:
                    if (field == "nameFormat" and owner and owner.name == "DefaultTypography"
                            and f.rel == "MSUF_Suite/Core/NameplateProfiles.lua"):
                        continue  # The host's stored name-format enum.
                    if field == "summary" and f.rel.startswith("MSUF_Suite/Core/Catalog/"):
                        continue  # Catalog summary ranks setting keys; it is not displayed prose.
                    if field == "label" and f.rel == "MSUF_Suite/Core/AddonSkinCatalog.lua":
                        continue  # Addon product names retain their authors' spelling in every locale.
                    self.current = (f.rel, f.tokens[rng[0]].line, "field:" + field)
                    for shape in sorted(table.get(field, ())):
                        self.project(("field", f.addon, field, shape))
                        self.apply(shape, f, rng, owner, "field:" + field, direct=False)
                for field, rng, owner in f.field_elements:
                    self.current = (f.rel, f.tokens[rng[0]].line, "field:" + field)
                    for shape in sorted(table.get(field, ())):
                        if shape[0] == "l":
                            self.project(("field", f.addon, field, shape))
                            self.apply(shape[1], f, rng, owner, "field:" + field, direct=False)
                # `return false, reason`: refusal reasons are shown translated
                # (Suite.StatusText) wherever a caller displays them.
                for rng, owner in f.reasons:
                    self.current = (f.rel, f.tokens[rng[0]].line, "reason")
                    self.project(None)
                    self.apply(STR, f, rng, owner, "reason", direct=False)
            if not self.changed:
                return self
        raise ProjectionLimitError(f"Suite locale extraction did not converge in {MAX_PROJECTION_ROUNDS} rounds")


# Written by tools/search_words/build_search_words.py: ids, words players type and their vectors, never shown.
SEARCH_WORDS = "MSUF_Suite_Options/Menu/SearchWords.lua"


def source_files(root):
    """Suite Lua sources that can show text through MSUF's locale table. The
    skin reads its text by key from its English table (skin_strings)."""
    for folder in sorted(root.glob("MSUF_Suite*")):
        if not folder.is_dir() or folder.name.startswith("MSUF_Suite_Skin"):
            continue
        for path in sorted(folder.rglob("*.lua")):
            parts = path.relative_to(root).parts
            if "Locales" in parts or "Libs" in parts or "/".join(parts) == SEARCH_WORDS:
                continue
            yield path


def skin_strings(root):
    """The skin's English text with its line: the values of its enUS table.
    The skin reads every string by key there and shows the English text
    through MSUF's locale table (MSUF_Suite_Skin/Locales/Localization.lua)."""
    path = root / SKIN_STRINGS
    if not path.is_file():
        return []
    tokens, out = lex(read_source(path)), []
    for k in range(len(tokens) - 2):
        if tokens[k].op("=") and tokens[k + 1].kind == "str" and tokens[k + 2].op(",", "}"):
            out.append((tokens[k + 1].value, tokens[k + 1].line))
    return out


# Rows whose label the data flow cannot follow (a registry function stored in
# a per-tab table, a label looked up by key for a Menu2 SetText): (glob, sink,
# shape). "part": a registry part row { id, "Label", group, scope, ... } (a
# dropped-setting row has string keys where a part row has its scope);
# "group": a tooltip content group { id, "Label", { fields } }.
ROW_LABELS = (
    ("MSUF_Suite_Options/Pages/*/*RegistryData*.lua", "registry part", "part"),
    ("MSUF_Suite/Core/TooltipContent.lua", "content group", "group"),
)


def row_labels(root):
    """(label, rel, line, sink) of the ROW_LABELS rows."""
    out = []
    for pattern, sink, shape in ROW_LABELS:
        for path in sorted(root.glob(pattern)):
            tokens, rel = lex(read_source(path)), path.relative_to(root).as_posix()
            for k in range(len(tokens) - 8):
                a, c1, b, c2, c, c3, d = tokens[k + 1:k + 8]
                if not (tokens[k].op("{") and a.kind == "str" and c1.op(",") and b.kind == "str" and c2.op(",")):
                    continue
                part = shape == "part" and c.kind == "str" and c3.op(",") and d.kind != "str" and not d.op("{")
                if part or shape == "group" and c.op("{"):
                    out.append((b.value, rel, b.line, sink))
    return out


# ---------------------------------------------------------------- records
def editor_text(root):
    """Recover displayed editor data that flows through registry tables or sample lists."""
    out = []
    for path in sorted(root.glob("MSUF_Suite_Options/Pages/**/*Registry*.lua")):
        rel, tokens = path.relative_to(root).as_posix(), lex(read_source(path))
        for i in range(len(tokens) - 8):
            row = tokens[i:i + 8]
            if (row[0].op("{") and row[1].kind == "str" and re.fullmatch(r"[A-Z][0-9]+", row[1].value)
                    and row[2].op(",") and row[3].kind == "str" and " " in row[3].value):
                text, j = row[3].value, i + 4
                while j + 1 < len(tokens) and tokens[j].op("..") and tokens[j + 1].kind == "str":
                    text += tokens[j + 1].value
                    j += 2
                out.append((text, rel, row[3].line, "dropped-setting reason"))
            elif (row[0].value == "kind" and row[1].op("=") and row[2].kind == "str" and row[3].op(",")
                  and row[4].value == "text" and row[5].op("=") and row[6].kind == "str"):
                out.append((row[6].value, rel, row[6].line, "registry hint"))
    rel = "MSUF_Suite_Options/Pages/HUD/HUDPreviewSamples.lua"
    path = root / rel
    if path.is_file():
        for number, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
            for label in re.findall(r'\{\s*"[a-zA-Z]+"\s*,\s*"([A-Z][A-Z0-9 +\'\-]+)"\s*\}', line):
                out.append((label, rel, number, "HUD sample"))
    # Menu2 also translates older entries when the user expands them. Keep
    # their existing translations while those bullets are still bundled.
    rel = "MSUF_Suite_Options/Menu/ChangelogData.lua"
    path = root / rel
    if path.is_file():
        translated = set()
        for pack in (root / "MSUF_Suite/Locales").glob("*.lua"):
            translated.update(re.findall(r'^T\(("(?:[^"\\]|\\.)*"),', read_source(pack), re.M))
        release = 0
        for number, line in enumerate(read_source(path).splitlines(), 1):
            if line.strip().startswith("entries[#entries + 1] = "):
                release += 1
            bullet = line.strip().removeprefix("{ text = ")
            if release and bullet.startswith('"'):
                text = lex(bullet)[0].value
                if release == 1 or lua_quote(text) in translated:
                    out.append((text, rel, number, "release note"))
    return out


def string_id(english):
    return hashlib.sha1(english.encode("utf-8")).hexdigest()[:10]


def classify_text(english):
    """help: explanatory sentences; chrome: titles, labels, buttons, short
    statuses."""
    if len(english) >= 60:
        return "help"
    if len(english) > 30 and (english.endswith(".") or re.search(r"[.!?]\s", english)):
        return "help"
    return "chrome"


def escape_field(text):
    return text.replace("\\", "\\\\").replace("\t", "\\t").replace("\r", "\\r").replace("\n", "\\n")


def unescape_field(text):
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t", "r": "\r", "\\": "\\"}.get(m.group(1), "\\" + m.group(1)), text)


class Record:
    __slots__ = ("id", "english", "cls", "uses", "pending", "msuf")

    def used(self, limit=3):
        return "; ".join("%s %s:%d" % (sink, rel, line) for rel, line, sink in self.uses[:limit])


def legacy_tooltip_label(root):
    """The Suite's shared locale table fills a dropdown missing from the
    frozen host packs. Read the label from the owning call, as for Suite UI."""
    if not (root / "MSUF_Suite/Core/Platform.lua").is_file():
        return []
    rel = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Pages/MSUF_Menu2_GlobalMisc.lua"
    source = host_file_source("main", rel)
    if not source:
        return []
    tokens = lex(source)
    for i, t in enumerate(tokens):
        if t.kind == "name" and t.value == "tooltipModifier" and i + 8 < len(tokens):
            args = tokens[i + 1:i + 9]
            if ([v.value for v in args[:5]] == ["=", "BindMiscDropdown", "(", "tooltips", ","]
                    and args[5].kind == "str" and args[6].op(",") and args[7].value == "TOOLTIP_MODIFIERS"):
                return [(args[5].value, "../_repo_backups/6.22/" + rel, args[5].line, "BindMiscDropdown#1")]
    return []


def extract(root=ROOT):
    """Records sorted by English text, plus the extractor for reports."""
    ex = Extractor(root).run()
    for text, line in skin_strings(root):
        if is_translatable(text):
            uses = ex.found.setdefault(text, [])
            if (SKIN_STRINGS, line, "skin") not in uses:
                uses.append((SKIN_STRINGS, line, "skin"))
    for text, rel, line, sink in row_labels(root) + editor_text(root) + legacy_tooltip_label(root):
        # Addon names in CamelCase (BugSack, RareScanner) stay as they are.
        if is_translatable(text) and not identifier_like(text):
            uses = ex.found.setdefault(text, [])
            if (rel, line, sink) not in uses:
                uses.append((rel, line, sink))
    coverage = msuf_coverage()
    records = []
    for english in sorted(ex.found):
        r = Record()
        r.english, r.id, r.cls = english, string_id(english), classify_text(english)
        r.uses = sorted(ex.found[english])
        r.pending = all(rel in DELTA_PENDING for rel, _, _ in r.uses)
        r.msuf = [loc for loc in LOCALES if english in coverage[loc]]
        records.append(r)
    return records, ex


# ---------------------------------------------------------------- MSUF packs
def pack_keys(source):
    """English keys a host locale pack defines: L["key"] = "value"."""
    tokens, keys = lex(source), set()
    for k in range(len(tokens) - 5):
        t = tokens[k]
        if t.kind == "name" and t.value == "L" and tokens[k + 1].op("[") and tokens[k + 2].kind == "str" \
                and tokens[k + 3].op("]") and tokens[k + 4].op("=") and tokens[k + 5].kind == "str":
            keys.add(tokens[k + 2].value)
    return keys


def pack_entries(source):
    tokens, entries = lex(source), {}
    for k in range(len(tokens) - 5):
        t = tokens[k]
        if t.kind == "name" and t.value == "L" and tokens[k + 1].op("[") and tokens[k + 2].kind == "str" \
                and tokens[k + 3].op("]") and tokens[k + 4].op("=") and tokens[k + 5].kind == "str":
            entries[tokens[k + 2].value] = tokens[k + 5].value
    return entries


def host_pack_source(host, locale):
    """A host pack as latin-1 text: the Classic checkout's file, or the Main
    (frozen 6.22) repository's committed file, read with `git show` only."""
    return host_file_source(host, "MidnightSimpleUnitFrames/Locales/%s.lua" % locale)


def host_file_source(host, rel):
    if host == "classic":
        path = HOST_CLASSIC / rel
        return path.read_bytes().decode("latin-1") if path.is_file() else None
    if not (HOST_MAIN / ".git").exists():
        return None
    commit = subprocess.run(["git", "-C", str(HOST_MAIN), "rev-parse", "--verify", "HEAD"],
                            check=True, capture_output=True).stdout.decode("ascii").strip()
    # The frozen checkout can borrow objects from a production checkout that has moved.
    # Both local repositories share its history; always resolve the same frozen commit.
    for repository in (HOST_MAIN, HOST_CLASSIC):
        if not (repository / ".git").exists():
            continue
        run = subprocess.run(["git", "-C", str(repository), "show", commit + ":" + rel], capture_output=True)
        if run.returncode == 0:
            return run.stdout.decode("latin-1")
    raise RuntimeError(f"Cannot read frozen input {rel} at {commit} from {HOST_MAIN} or {HOST_CLASSIC}")


_COVERAGE = {}


def msuf_coverage():
    """{locale: keys MSUF translates on both hosts}. A key only one host has
    stays the Suite's to translate. Real host translations retain precedence."""
    if _COVERAGE:
        return _COVERAGE
    for locale in LOCALES:
        sets = []
        for host in ("classic", "main"):
            source = host_pack_source(host, locale)
            sets.append({key for key, value in pack_entries(source).items()
                         if value != key or proper_noun_like(key)} if source is not None else set())
        _COVERAGE[locale] = set.intersection(*sets) if sets else set()
    return _COVERAGE


def msuf_translations(locale):
    source = host_pack_source("classic", locale)
    return pack_entries(source) if source else {}


# ---------------------------------------------------------------- Suite locale files
HEADER = """-- MSUF Suite: {name} ({locale}) text for the Suite's English UI strings.
-- Maintained with tools/suite_locale_tool.py (missing / apply / verify);
-- one T(english, translation) line per string, sorted by the English text.
local MSUF = _G.MSUF_NS or _G.MSUF
if not MSUF or MSUF.LOCALE ~= "{locale}" then return end
local L = MSUF.RegisterLocale and MSUF.RegisterLocale("{locale}") or MSUF.L
if type(L) ~= "table" then return end
-- Keep MSUF's translated wording; replace absent or English fallback entries.
local function T(english, text)
    local current = rawget(L, english)
    if current == nil or current == english then L[english] = text end
end

"""
LOCALE_NAMES = {"deDE": "German", "esES": "Spanish (EU)", "esMX": "Spanish (Latin America)", "frFR": "French",
                "itIT": "Italian", "koKR": "Korean", "ptBR": "Portuguese (Brazil)", "ruRU": "Russian",
                "zhCN": "Simplified Chinese", "zhTW": "Traditional Chinese"}


def locale_path(locale):
    return LOCALE_DIR / ("%s.lua" % locale)


def locale_pairs(source):
    """(english, translation, line) of every T(...) entry, in file order."""
    tokens, pairs = lex(source), []
    for k in range(len(tokens) - 5):
        if tokens[k].kind == "name" and tokens[k].value == "T" and tokens[k + 1].op("(") \
                and tokens[k + 2].kind == "str" and tokens[k + 3].op(",") and tokens[k + 4].kind == "str" \
                and tokens[k + 5].op(")"):
            pairs.append((tokens[k + 2].value, tokens[k + 4].value, tokens[k].line))
    return pairs


def read_locale(locale):
    """{english: translation} of a Suite locale file (empty when absent).
    Like the runtime's T(), the first entry of a key wins."""
    path = locale_path(locale)
    if not path.is_file():
        return {}
    entries = {}
    for english, text, _ in locale_pairs(read_source(path)):
        entries.setdefault(english, text)
    return entries


def lua_quote(text):
    out = ['"']
    for ch in text:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif ord(ch) < 32 or ord(ch) == 127:
            out.append("\\%03d" % ord(ch))
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def write_locale(locale, entries):
    path = locale_path(locale)
    lines = [HEADER.format(name=LOCALE_NAMES[locale], locale=locale)]
    # Keep locale-specific forms and search terms read with rawget alongside T() entries.
    if path.is_file():
        fields = pack_entries(read_source(path))
        action = fields.get("msufsuite.nameplates.resetAction")
        if action is not None:
            lines.append(f'L["msufsuite.nameplates.resetAction"] = {lua_quote(action)}\n\n')
        metadata = [(key, value) for key, value in fields.items() if key.startswith("msufsuite.search.")]
        if metadata:
            lines.append("-- Search-only terms for unspaced questions. Semicolons divide required concepts.\n")
            for key, value in metadata:
                lines.append(f"L[{lua_quote(key)}] = {lua_quote(value)}\n")
            lines.append("\n")
    for english in sorted(entries):
        lines.append("T(%s, %s)\n" % (lua_quote(english), lua_quote(entries[english])))
    data = "".join(lines).encode("utf-8")
    if path.is_file() and b"\r\n" in path.read_bytes():
        data = data.replace(b"\n", b"\r\n")
    LOCALE_DIR.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


# ---------------------------------------------------------------- checks
SPECIFIER = re.compile(r"%(?:%|[-+ #0]*\d*(?:\.\d+)?[a-zA-Z])")
CJK = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\u3000-\u303f\uff00-\uffef]")
HAN = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]")
HANGUL = re.compile(r"[\uac00-\ud7af\u1100-\u11ff\u3130-\u318f]")
CYRILLIC = re.compile(r"[\u0400-\u04ff]")
LATIN_LOCALES = ("deDE", "esES", "esMX", "frFR", "itIT", "ptBR")
# Words that stay as they are in every language: product and addon names,
# Blizzard's own English acronyms, units. English made only of these (plus
# numbers, ALL-CAPS abbreviations and punctuation) is proper-noun-like.
PROPER_WORDS = {
    "mapkotwo", "msuf", "suite", "forever", "midnight", "blue", "dark", "modern", "elvui", "bartender4", "dominos",
    "ellesmereuiactionbars", "arkinventory", "bagnon", "baganator", "adibags", "inventorian", "details",
    "skada", "recount", "prat", "chattynator", "sexymap", "basicminimap", "minimapbuttonbag", "mapzeroth",
    "midnightcooldownmanager", "cooldownmanagercentered", "mapkoskin", "mapko", "midnightskin", "jundies", "candies", "slug",
    "px", "ctrl", "shift", "alt", "wow", "blizzard", "edit", "mode", "datatexts", "antique", "footer",
}
# Other addons the Skinning page lists by their own names (SkinningRegistryData.lua).
ADDON_NAMES = {
    "Altoholic", "AtlasLoot Continued", "Auctionator", "Camping Kit", "Dialogue UI", "Enhance QoL", "Forever Fishing",
    "Forever Leveling BiS", "High Fidelity World Map", "Journey Guides", "Keep or Toss", "Kerzo Classic Quest Log",
    "Kerzo Quest Expansion", "Leatrix Plus", "Mastercraft", "Pawn", "Polestar", "Questie", "RestedXP",
    "Shortest Path Forever", "Spoken", "Total RP 3",
}


def specifiers(text):
    formats = []
    for match in SPECIFIER.finditer(text):
        value = match.group(0)
        # A displayed percent followed by prose is not a space-flag format.
        if value.startswith("% ") and re.match(r"[A-Za-z]", text[match.end():]):
            continue
        if value != "%%":
            formats.append(value)
    return formats + ["%%"] * text.count("%%")


# One token per percent use: "%%", a specifier, or a lone "%". Text with a
# specifier goes through string.format, where a lone "%" raises; plain labels
# may show a percent sign as it is.
PERCENT = re.compile(r"%%|%[-+ #0]*\d*(?:\.\d+)?[a-zA-Z]|%")
# WoW escape sequences; || shows a pipe. A pipe before one of the escape
# letters that is no complete sequence is stray: the client reads |h as a
# link end and |r as a color reset, so "tank|healer" shows "tankealer".
ESCAPE = re.compile(r"\|\||\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t|\|A[^|]*\|a|\|H[^|]*\|h[^|]*\|h|\|n|\|K[^|]*\|k|\|")
COMPLETE_ESCAPE = re.compile(r"\|\||\|c[0-9a-fA-F]{8}|\|T[^|]*\|t|\|A[^|]*\|a|\|H[^|]*\|h[^|]*\|h|\|n|\|K[^|]*\|k")
ESCAPE_LETTERS = "cCrRhHtTaAkKn"
FULL_WIDTH_END = ("\uff1a", "\u3002", "\uff0c", "\uff01", "\uff1f")


def lone_percents(text):
    return sum(1 for token in PERCENT.findall(text) if token == "%")


def escape_kinds(text):
    """The escape sequences of a text by kind; a stray pipe is kind '|'."""
    kinds = []
    for token in ESCAPE.findall(text):
        kinds.append(token[:2] if len(token) > 1 else "|")
    return sorted(kinds)


def stray_pipes(text):
    """Pipes the client would read as an escape the text does not mean: one
    before an escape letter that starts no complete sequence, and a color
    reset without a color."""
    stray, index, colors = 0, text.find("|"), 0
    while index >= 0:
        match = COMPLETE_ESCAPE.match(text, index)
        if match:
            colors += match.group(0).startswith("|c")
            index = text.find("|", match.end())
            continue
        following = text[index + 1:index + 2]
        if following in ("r", "R") and colors > 0:
            colors -= 1
        elif following and following in ESCAPE_LETTERS:
            stray += 1
        index = text.find("|", index + 1)
    return stray


def english_problems(english):
    """Problems of an English source string itself."""
    problems = []
    if stray_pipes(english):
        problems.append("a pipe the client reads as an escape (|h ends a link, |r resets color; || shows a pipe)")
    if specifiers(english) and lone_percents(english):
        problems.append("a lone % in a format string breaks string.format (write %%)")
    return problems


def proper_noun_like(english):
    # Player names in the chat, tooltip and ranked meter samples, the addon
    # list, a literal copy shortcut and latency samples may retain their spelling.
    if english in {"Elara", "Kaelith", "Lyria", "Thrynn", "2. Jainara", "3. Sylvia", "4. Thrynn",
                   "Ace, Spoken, RestedXP", "Ctrl+C"} or re.fullmatch(r"[0-9]+(?: / [0-9]+)? ms", english):
        return True
    # Exact profile names stay stable across locales, including the legacy name.
    if english in {"MSUF Forever Glass", "ModernUI2010", "MSUF Smooth v2", "Visibility State Driver", "Pre-Midnight",
                   "Modern Raid UI", "Centered UI", "Steam Deck", "Portrait Focused Glow", "Cinematic", "Yulu Style", "Sha Season 1"} \
            or english in ADDON_NAMES:
        return True
    stripped = re.sub(r"\|c[0-9a-fA-F]{8}|\|r|%[-+ #0]*\d*(?:\.\d+)?[a-zA-Z%]", " ", english)
    for word in re.findall(r"[A-Za-z][A-Za-z0-9']*", stripped):
        if word.lower() in PROPER_WORDS or re.fullmatch(r"[A-Z0-9]{2,}s?", word):
            continue
        return False
    return True


def check_entry(locale, english, text):
    """Problems of one translation (empty list when fine)."""
    problems = []
    if not text.strip():
        return ["empty translation"]
    if specifiers(english) != specifiers(text):
        problems.append("format specifiers %s differ from the English %s" % (specifiers(text), specifiers(english)))
    if re.search(r"%\d+\$", text):
        problems.append("positional specifiers (%1$s) do not exist in Lua 5.1")
    if text.count("|r") != english.count("|r") or len(re.findall(r"\|c[0-9a-fA-F]{8}", text)) != \
            len(re.findall(r"\|c[0-9a-fA-F]{8}", english)):
        problems.append("color codes differ from the English")
    if re.findall(r"\|T[^|]*\|t", text) != re.findall(r"\|T[^|]*\|t", english):
        problems.append("icon escapes differ from the English")
    if specifiers(english) and lone_percents(text):
        problems.append("a lone % in a format string breaks string.format (write %%)")
    if escape_kinds(text) != escape_kinds(english) or stray_pipes(text) != stray_pipes(english):
        problems.append("escape sequences or pipes differ from the English (|| shows a pipe)")
    if english.endswith(" ") and not text.endswith(" ") and not text.endswith(FULL_WIDTH_END):
        problems.append("the English ends with a space that joins the next text; the translation does not")
    if locale in LATIN_LOCALES:
        if CJK.search(text) or HANGUL.search(text) or CYRILLIC.search(text):
            problems.append("CJK, Hangul or Cyrillic characters in a Latin-script locale")
        if text == english and len(english.split()) >= 3 and not proper_noun_like(english):
            problems.append("identical to the English text")
    elif locale == "ruRU":
        if CJK.search(text) or HANGUL.search(text):
            problems.append("CJK or Hangul characters in Russian")
        if not CYRILLIC.search(text) and not proper_noun_like(english):
            problems.append("no Cyrillic text although the English is no proper name")
    elif locale == "koKR":
        if CYRILLIC.search(text):
            problems.append("Cyrillic characters in Korean")
        if not HANGUL.search(text) and not proper_noun_like(english):
            problems.append("no Hangul text although the English is no proper name")
    else:
        if CYRILLIC.search(text) or HANGUL.search(text):
            problems.append("Cyrillic or Hangul characters in Chinese")
        if not HAN.search(text) and not proper_noun_like(english):
            problems.append("no Chinese text although the English is no proper name")
    return problems


def coverage(records, locale, entries):
    """(chrome covered, chrome total, help covered, help total) over the
    strings that are not waiting for a delta pass."""
    counts = {"chrome": [0, 0], "help": [0, 0]}
    for r in records:
        if r.pending:
            continue
        slot = counts[r.cls]
        slot[1] += 1
        if locale in r.msuf or r.english in entries:
            slot[0] += 1
    return counts["chrome"][0], counts["chrome"][1], counts["help"][0], counts["help"][1]


def verify(records, quiet=False):
    problems = []
    english_set = {r.english for r in records}
    for r in records:
        for problem in english_problems(r.english):
            problems.append("English %r (%s): %s" % (r.english, r.used(1), problem))
    for locale in LOCALES:
        path = locale_path(locale)
        if not path.is_file():
            problems.append("%s: MSUF_Suite/Locales/%s.lua is missing" % (locale, locale))
            continue
        raw = path.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            problems.append("%s: the file starts with a byte order mark" % locale)
        try:
            raw.decode("utf-8")
        except UnicodeDecodeError as error:
            problems.append("%s: invalid UTF-8 at byte %d" % (locale, error.start))
        seen = {}
        for english, _, line in locale_pairs(read_source(path)):
            if english in seen:
                problems.append("%s:%d: %r is listed again (line %d); the runtime keeps the first"
                                % (locale, line, english, seen[english]))
            else:
                seen[english] = line
        head = HEADER.format(name=LOCALE_NAMES[locale], locale=locale).encode("utf-8")
        if not raw.replace(b"\r\n", b"\n").startswith(head):
            problems.append("%s: the header (namespace, locale guard, T helper) differs from the tool's" % locale)
        entries = read_locale(locale)
        for english, text in sorted(entries.items()):
            if english not in english_set:
                problems.append("%s: %r is no current Suite string (removed or renamed?)" % (locale, english))
                continue
            for problem in check_entry(locale, english, text):
                problems.append("%s: %r: %s" % (locale, english, problem))
        chrome, chrome_total, help_, help_total = coverage(records, locale, entries)
        if chrome_total and chrome / chrome_total < CHROME_MIN:
            problems.append("%s: chrome coverage %d/%d (%.1f%%) is below %d%%"
                            % (locale, chrome, chrome_total, 100.0 * chrome / chrome_total, CHROME_MIN * 100))
        if help_total and help_ / help_total < HELP_MIN:
            problems.append("%s: help coverage %d/%d (%.1f%%) is below %d%%"
                            % (locale, help_, help_total, 100.0 * help_ / help_total, HELP_MIN * 100))
        if not quiet:
            shadowed = sum(1 for r in records if locale in r.msuf and r.english in entries)
            pending = sum(1 for r in records if r.pending and locale not in r.msuf and r.english not in entries)
            print("%s: %d entries; chrome %d/%d, help %d/%d; %d waiting for a delta pass; %d shadowed by MSUF's pack"
                  % (locale, len(entries), chrome, chrome_total, help_, help_total, pending, shadowed))
    return problems


# ---------------------------------------------------------------- commands
def write_tsv(records, stream):
    """Columns: id, class (+pending while a delta pass is due), english
    (\\n, \\t and \\\\ escaped), msuf (locales MSUF's packs already cover),
    proper (1: proper names and abbreviations only, may stay Latin), used."""
    stream.write("id\tclass\tenglish\tmsuf\tproper\tused\n")
    for r in records:
        cls = r.cls + ("+pending" if r.pending else "")
        stream.write("%s\t%s\t%s\t%s\t%d\t%s\n" % (r.id, cls, escape_field(r.english), ",".join(r.msuf),
                                                 1 if proper_noun_like(r.english) else 0, r.used()))


def option(args, name, default=None):
    if name in args:
        index = args.index(name)
        if index + 1 < len(args):
            return args[index + 1]
    return default


def cmd_extract(args):
    records, _ = extract()
    target = option(args, "--tsv") or option(args, "--out")
    if target == "-":
        write_tsv(records, sys.stdout)
        return 0
    path = Path(target) if target else DEFAULT_OUT
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as stream:
        write_tsv(records, stream)
    chrome = sum(1 for r in records if r.cls == "chrome")
    print("%d strings (%d chrome, %d help, %d waiting for a delta pass) -> %s"
          % (len(records), chrome, len(records) - chrome, sum(1 for r in records if r.pending), path))
    return 0


def missing_entries(records, locale, wanted_class=None):
    entries = read_locale(locale)
    out = []
    for r in records:
        if locale in r.msuf or r.english in entries:
            continue
        if wanted_class and r.cls != wanted_class:
            continue
        out.append(r)
    return out


def cmd_missing(args):
    records, _ = extract()
    locale = option(args, "--locale", "all")
    locales = LOCALES if locale == "all" else (locale,)
    if any(loc not in LOCALES for loc in locales):
        print("unknown locale %s; use one of %s or all" % (locale, ", ".join(LOCALES)))
        return 2
    fmt, wanted = option(args, "--format", "tsv"), option(args, "--class")
    per = {loc: missing_entries(records, loc, wanted) for loc in locales}
    if fmt == "json":
        merged = {}
        for loc in locales:
            for r in per[loc]:
                entry = merged.setdefault(r.id, {"id": r.id, "class": r.cls, "english": r.english,
                                                 "pending": r.pending, "used": r.used(), "locales": []})
                entry["locales"].append(loc)
        json.dump({"locales": list(locales), "strings": list(merged.values())}, sys.stdout, ensure_ascii=False, indent=1)
        sys.stdout.write("\n")
        return 0
    sys.stdout.write("locale\tid\tclass\tenglish\tused\n")
    for loc in locales:
        for r in per[loc]:
            sys.stdout.write("%s\t%s\t%s\t%s\t%s\n" % (loc, r.id, r.cls, escape_field(r.english), r.used()))
    return 0


def read_batch(path, locale):
    """{id: translation} from a TSV (id<TAB>translation) or the JSON of
    `missing` with a translation per entry (a string, or {locale: text})."""
    text = Path(path).read_text(encoding="utf-8-sig")
    out = {}
    if text.lstrip().startswith("{") or text.lstrip().startswith("["):
        data = json.loads(text)
        items = data["strings"] if isinstance(data, dict) else data
        for item in items:
            value = item.get("translation")
            if isinstance(value, dict):
                value = value.get(locale)
            if isinstance(value, str):
                out[item["id"]] = value
        return out
    for line in text.splitlines():
        if not line.strip() or line.startswith("#") or line.startswith("id\t"):
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            raise ValueError("line without a tab: %r" % line)
        out[parts[0].strip()] = unescape_field(parts[-1])
    return out


def cmd_apply(args):
    locale, source = option(args, "--locale"), option(args, "--input")
    if locale not in LOCALES or not source:
        print("usage: apply --locale <%s> --input FILE [--replace]" % "|".join(LOCALES))
        return 2
    records, _ = extract()
    by_id = {r.id: r for r in records}
    batch = read_batch(source, locale)
    entries = read_locale(locale)
    replace = "--replace" in args
    problems, added, replaced, skipped, msuf = [], 0, 0, 0, 0
    for sid, text in batch.items():
        r = by_id.get(sid)
        if r is None:
            problems.append("%s: unknown id (re-run `missing`)" % sid)
            continue
        if locale in r.msuf:
            # MSUF's own packs translate it; the pack never redefines their keys.
            msuf += 1
            continue
        found = check_entry(locale, r.english, text)
        if found:
            problems.extend("%s %r: %s" % (sid, r.english, p) for p in found)
            continue
        if r.english in entries and entries[r.english] != text:
            if not replace:
                skipped += 1
                continue
            replaced += 1
        elif r.english not in entries:
            added += 1
        entries[r.english] = text
    for problem in problems:
        print("REJECTED " + problem)
    write_locale(locale, entries)
    print("%s: %d added, %d replaced, %d kept (use --replace), %d left to MSUF's pack, %d rejected; %d entries"
          % (locale, added, replaced, skipped, msuf, len(problems), len(entries)))
    return 1 if problems else 0


def cmd_verify(args):
    records, _ = extract()
    problems = verify(records, quiet="--quiet" in args)
    for problem in problems:
        print("FAIL " + problem)
    print("suite locales: %d strings, %d locale files, %d problems" % (len(records), len(LOCALES), len(problems)))
    return 1 if problems else 0


def cmd_dynamic(args):
    """Text built at runtime that reaches a translation as a whole: `literal`
    has English parts outside a translation (make it a format key),
    `variable` joins values that may be untranslated, `format` formats an
    English literal before translating it. Use --all for `variable` too."""
    _, ex = extract()
    seen = set()
    for rel, line, sink, expression, kind in sorted(ex.dynamic):
        if (rel, line, expression) in seen or (kind == "variable" and "--all" not in args):
            continue
        seen.add((rel, line, expression))
        print("%s:%d\t%s\t%s\t%s" % (rel, line, kind, sink, expression))
    return 0


NON_UI_CALLS = re.compile(
    r"(?:SetScript|HookScript|GetScript|SetPoint|CreateFrame|CreateTexture|CreateFontString|RegisterEvent|"
    r"UnregisterEvent|hooksecurefunc|RegisterForClicks|SetAttribute|GetAttribute|SetCVar|GetCVar|assert|error|"
    r"SetTexture|SetAtlas|CreateAnimation|IsAddOnLoaded|AddOnEnabled|LoadAddOn|:match|:find|:gsub|:sub|"
    r"P\.Get|P\.Set|P\.Meta|S\.Config|SectionRules|ResetPrefix|OpenEditMode|MoveOnScreen|Property|Tuple|"
    r"SetFont|SetJustify\w|SetDrawLayer|SetBlendMode|RegisterUnitEvent|Frame|Global|Install)", re.I)


def cmd_orphans(args):
    """English-looking literals that no sink reaches, for review."""
    records, ex = extract()
    known = {r.english for r in records}
    for f in ex.files:
        inner = {}
        for call in f.calls:
            for index, (start, end) in enumerate(call.args):
                for k in range(start, end):
                    inner[k] = "%s#%d" % (call.callee, index)
        for k, t in enumerate(f.tokens):
            if t.kind != "str" or t.value in known or not is_translatable(t.value) or identifier_like(t.value):
                continue
            if not (" " in t.value or re.match(r"[A-Z][a-z]", t.value)):
                continue
            prev, nxt = f.tokens[k - 1], f.tokens[k + 1]
            if prev.op("==", "~=", "[") or nxt.op("==", "~="):
                continue
            context = inner.get(k, "-")
            if NON_UI_CALLS.search(context):
                continue
            print("%s:%d\t%s\t%r" % (f.rel, t.line, context, t.value))
    return 0


def cmd_sinks(args):
    """Every discovered sink with the place that made it one (debug aid)."""
    _, ex = extract()
    for key, where in sorted(ex.why.items(), key=str):
        print("%s\t%s" % (key, where))
    return 0


def cmd_glossary(args):
    terms = [a for a in args if not a.startswith("--")]
    packs = {loc: msuf_translations(loc) for loc in LOCALES}
    for term in terms:
        print("== %s" % term)
        for loc in LOCALES:
            pack = packs[loc]
            exact = pack.get(term)
            if exact is not None:
                print("  %s  %s" % (loc, exact))
                continue
            near = [(k, v) for k, v in pack.items() if re.search(r"\b%s\b" % re.escape(term), k, re.I)][:3]
            print("  %s  ~ %s" % (loc, " | ".join("%s = %s" % kv for kv in near)))
    return 0


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8", newline="\n")
    if not argv:
        print(__doc__)
        return 2
    commands = {"extract": cmd_extract, "missing": cmd_missing, "apply": cmd_apply, "verify": cmd_verify,
                "dynamic": cmd_dynamic, "orphans": cmd_orphans, "glossary": cmd_glossary, "sinks": cmd_sinks}
    command = commands.get(argv[0])
    if not command:
        print(__doc__)
        return 2
    try:
        return command(argv[1:])
    except ProjectionLimitError as exc:
        print(f"FAIL {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
