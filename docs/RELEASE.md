# Suite Alpha publication

The Suite is a separate addon package for Retail and WoW Forever. It requires
Midnight Simple Unit Frames (MSUF) 7.0.
Classic Era, TBC and Mists are not Suite upload targets.

Run the full local gate, then build the tracked addon files:

```text
python tools/run_suite_tests.py
python tools/build_suite_release.py
```

`dist/alpha` contains the ZIP, public project description, release notes,
CurseForge and Wago upload metadata, and the package file/hash manifest.
Local instructions, private planning, tests, profiling files, SavedVariables
and the MSUF host are excluded from the ZIP.

| Platform | Version / channel | Required MSUF dependency |
| --- | --- | --- |
| GitHub | Regular release, tag and title from `RELEASE_MANIFEST.json` | State that MSUF 7.0 must be installed separately |
| CurseForge | Beta | `midnightsimpleunitframes`, project `1384660`, **Required Dependency**, installed automatically by the client |
| Wago | Beta | Required by the addon TOC; public info links the MSUF project `XKq9aoKy` |

Use `PROJECT_DESCRIPTION.md` as the normal project info text and
`RELEASE_NOTES.md` for this version. The Alpha designation remains visible in
the title, tag, addon version and description even though GitHub uses a regular
release. Do not mark a CurseForge file as Release or the Wago version as Stable.

For Suite 0.8 Alpha, use the same verified ZIP on all three platforms.
For API uploads using the default Alpha build, set `releaseType` in
`CURSEFORGE_METADATA.json` and `stability` in `WAGO_METADATA.json` to `beta`.
For browser uploads, select Beta on both platforms.

The Suite upload destinations are CurseForge project **1743628**
([project](https://www.curseforge.com/wow/addons/msuf-suite)) and Wago project
**YK9xrV6L** ([project](https://addons.wago.io/addons/msuf-suite)).
Never use the MSUF host project ID as the Suite upload destination.
Tokens belong in GitHub secrets or the local environment, never in source or
release assets. API automation needs platform tokens; browser uploads use the
existing developer sign-in. Both project IDs are declared in the core TOC.

Players install the Suite through the Beta channel in either client. CurseForge
installs the MSUF project as a dependency. Wago users install MSUF separately.
Both clients require a 7.0 build of MSUF. CurseForge accepts the generated
`CURSEFORGE_METADATA.json` as the `metadata` multipart field and the ZIP as
`file`; authenticate using `X-Api-Token` at
`https://wow.curseforge.com/api/projects/1743628/upload-file`.
Wago accepts `WAGO_METADATA.json` and the ZIP at its Suite project version URL,
`https://addons.wago.io/api/projects/YK9xrV6L/version`, with Bearer authentication.
Wago's documented version upload metadata does not
include a dependency field, and the current project/version forms offer none.
The addon TOC enforces the required host; the public info states it explicitly.

After upload, verify the public version, Beta channel, required dependency,
client targeting and ZIP hash. An accepted upload awaiting moderation is not
yet a visible download.

API references: [CurseForge Upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api),
[Wago Addons API](https://docs.wago.io/), [Wago game versions](https://addons.wago.io/api/data/game).

The builder also supports a normal Beta package for both platforms:

```text
python tools/build_suite_release.py --release-channel beta --output dist/beta
```

Use the channel and destinations in that package's generated metadata consistently.
Do not combine its files with `dist/alpha` or the CurseForge-only client variant.
A successful package build performs no upload. Publication requires a separate
release instruction.
