"""Inherit the MSUF face when building a setup preset. Keep each text role's metrics."""


def inherit_frame_fonts(envelope):
    for frame in (envelope, envelope.get(b"msuf6", {})):
        db = frame.get(b"payload")
        if not db:
            continue
        general = db[b"general"]
        general[b"menuFontKey"] = b"GLOBAL"
        for key in general:
            if key.endswith((b"SpellNameFont", b"TimeFont", b"TargetNameFont")):
                general[key] = b"GLOBAL"
        for key, scope in db.items():
            if key != b"general" and isinstance(scope, dict):
                scope.pop(b"fontKey", None)
    return envelope


def inherit_module_fonts(envelope):
    profile = envelope[b"profile"]
    for config in profile[b"suite"][b"modules"].values():
        for key, value in config.items():
            if isinstance(value, bytes) and (key == b"font" or key.endswith(b"Font") or key.startswith(b"bubbleFont")):
                config[key] = b""
    # The host merges a portable Nameplate snapshot over the current settings.
    # An omitted key alone would leave the previous face pinned in that scope.
    shared = profile.get(b"nameplateShared")
    if shared and b"nameplates" in shared:
        shared[b"nameplates"][b"fontOverride"] = False
        shared[b"nameplates"].pop(b"fontKey", None)
        clear = shared.setdefault(b"clear", [])
        if b"nameplates.fontKey" not in clear:
            clear.append(b"nameplates.fontKey")
    return envelope


def inherit_skin_fonts(envelope):
    typography = envelope[b"payload"].get(b"typography")
    if typography is not None:
        typography[b"followMSUF"] = True
    return envelope
