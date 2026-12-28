"""Keep every Suite command off the game's key binding page."""

from pathlib import Path
import sys
from xml.etree import ElementTree


bindings_path = Path(sys.argv[1]) / "MSUF_Suite" / "Bindings.xml"
tabs = delegates = 0
for binding in ElementTree.parse(bindings_path).getroot().findall("Binding"):
    # Blizzard resolves category through _G before falling back to the literal.
    # A Suite-written BINDING_HEADER global taints that read on every binding.
    assert not (binding.get("category") or "").startswith("BINDING_HEADER_MSUFSUITE")
    name = binding.get("name")
    # A row named by an addon makes the game's key binding page slow; MSUF's Miscellaneous page sets the keys.
    # The game lists a header as a row of its own, and none of its own hidden commands has one.
    assert binding.get("hidden") == "true" and binding.get("header") is None, f"{name} still shows on the game's key binding page"
    if name.startswith("MSUFSUITE_CHARACTER_FROM_"):
        delegates += 1
        assert f'OpenBoundCharacterTab("{name}")' in binding.text
    elif name.startswith("MSUFSUITE_CHARACTER_"):
        tabs += 1
        assert binding.get("category") == "CHARACTER_BUTTON"
        assert f'OpenBoundCharacterTab("{name}")' in binding.text
assert (tabs, delegates) == (16, 3)
