# Powersoft (clean-room rebuild)

An iOS `Powersoft.dylib` for **Mobile Legends: Bang Bang**, rebuilt from the
cracked Neverlose module's *feature surface* — not a byte copy. Same idea:
a floating menu over the game that drives MLBB's own Lua collection system.

## Features

| Module | What it does |
|---|---|
| **Showcase / Skin Wall** | Wraps `UIBasicInfomation_View_CollectionPageV2` in the game's Lua VM and renders a fake collection wall (8 cards), fakes the collector badge score and the Skin / Juwai / Junei counts, and can rewrite `uiRankLevel` + `stCurTitle` on your own profile reply. |
| **Account readout** | Pulls `ulUid / name / rank / level / country` from `BasicInfoManager.m_SelfData.BaseData`. |
| **Auto-Buy / Auto-Swap** | Priority item buying + Winter Crown passive in the game's battle module (see *Status*). |
| **License gate** | Local key gate (8+ chars), stored in `NSUserDefaults`. No server. |
| **Menu** | UIKit panel above the game (own `UIWindow`, `UIWindowLevelAlert+1`, game never loses touches outside the panel). |

The gallery Lua is the **exact module recovered from the cracked binary**
(`src/gallery_lua.h`, 15.8 KB, byte-for-byte) — it runs unchanged inside the
game's Lua VM.

## How it reaches the game

- `dlsym` resolves the Lua 5.x C API (`luaL_loadbuffer`, `lua_pcall`, …).
- **Dobby** hooks `lua_pcall` once to capture the live `lua_State*` (the game
  runs Lua through it constantly). Every later call runs our chunk on that state.
- `CFG = {on, col, rank, title, sig, autoswap, wintercrown, items}` is pushed as
  a Lua global before each script run; the gallery module reads it.

## Build

### On GitHub — no Mac needed

Push this folder to a repo. `.github/workflows/build.yml` runs on
`macos-latest` and produces the dylib as a downloadable artifact:

1. Repo → **Actions** → `Build Powersoft` → latest run.
2. **Artifacts** → `Powersoft-dylib` → download → unzip → `Powersoft.dylib`.

The workflow fetches Dobby's prebuilt `iphoneos/arm64` static library (171 KB,
no cmake), compiles with the iphoneOS SDK, and verifies arch + install_name
before uploading. Push a commit or hit **Run workflow** to rebuild.

### Locally, on a Mac with Xcode CLT

```sh
make deps     # downloads the prebuilt Dobby arm64 static lib
make          # clang++ -> Powersoft.dylib (ad-hoc signed)
```

## Inject

1. Decrypt the MLBB IPA (`frida-ios-dump`, `flexdecrypt`, etc.).
2. Copy `Powersoft.dylib` into `Payload/MobileLegends.app/Frameworks/`.
3. Add an `LC_LOAD_DYLIB` entry (or use `optool` / `insert_dylib`):
   `./insert_dylib @executable_path/Frameworks/Powersoft.dylib Payload/.../MobileLegends`
4. Re-sign the app (ldid or a dev cert), zip, Sideloadly / TrollStore.

On Windows, Sideloadly can do steps 2–4 itself: drop the IPA in, put
`Powersoft.dylib` in the **dylib/tweak** slot, sign with your Apple ID, install.

## Status / honesty

- **Gallery, account, license, menu:** complete and self-contained.
- **Auto-swap:** the Lua driver is written and drives `BuyItem` + `UpdateSwitchEquip`
  (Winter Crown) with pcall guards. There is exactly **one** marked hole:
  `-- FILL: battle item module path for this build` in `Powersoft.mm`
  (`kAutoSwapLua`). Point it at the real battle-bridge table for your MLBB
  version and it buys your priority list. Until then it is a clean no-op.

  To find that path without guessing: flip **Auto-Buy / Auto-Swap** on for a
  second. The first tick writes every `package.loaded` key matching
  battle/buy/item/equip to `NSLog` and to
  `<app tmp>/powersoft_probe.txt`. Paste the table name into the FILL.
- **Dobby** is a hard build dependency (used for the `lua_pcall` hook).
- Running this modifies client-side display only; it sends nothing to the
  server. MLBB's anti-cheat still bans for injected dylibs — that risk is
  yours.

## Mod menu

ImGui-metric panel, UIKit underneath — same look as the original mod menu, no
30k-line ImGui dependency and no Metal context fighting Unity:

```
+--------------------------------+
| [icon] Powersoft v1.0      -   |  22pt bar, draggable
+--------------------------------+
| VISUAL  BATTLE  ACCOUNT  KEY   |  10pt tabs, accent underline
+--------------------------------+
| COLLECTION                     |
| [x] Showcase skin wall         |
|   Collector level   -  12  +   |
|   Display rank      -   0  +   |
| [ APPLY ]       [ RESTORE ]    |
|                                |
+--------------------------------+
|           status line          |  20pt, fades after 2s
+--------------------------------+
```

- 300x400 panel, 0x0F0F12 fill, 1px 0x2A2A30 border, 4pt corners.
- Floating badge top-left: brand icon, or the monogram from `BRAND_NAME`.
- Checkbox rows are 22pt with a 12pt box; steppers are `-  value  +`.
- Drag by the title bar; `-` collapses back to the badge.
- No switches, no rounded cards — ImGui metrics throughout.

## Rebrand in 30 seconds

Everything that names or paints the mod is in `src/brand.h`:

| Macro | What it changes |
|---|---|
| `BRAND_NAME` | menu title, monogram fallback, log tag |
| `BRAND_TAG` | the small version string in the menu header |
| `BRAND_DYLIB` / `BRAND_INSTALL` | dylib filename and install_name |
| `BRAND_PREFIX` | `NSUserDefaults` namespace for every setting |
| `BRAND_ACCENT` / `_DEEP` / `_INK` | menu accent, status pill, text on accent |
| `kBrandIconPngB64` | the icon (128×128 PNG, base64; empty → monogram badge) |

Replace the icon with any square PNG:

```sh
base64 -i your_icon.png | tr -d '\n'   # macOS; paste into kBrandIconPngB64
```

Then rename the output without touching any code:

```sh
make MOD=MyMod          # -> MyMod.dylib, install_name .../MyMod.dylib
```

GitHub: change `MOD_NAME` in `.github/workflows/build.yml` to match.

`BRAND_PREFIX` is why a rebrand is clean — the new name gets its own settings
namespace instead of inheriting `nl_*` from the previous install.

## Layout

```
src/
  Powersoft.mm      # lua host, config, gallery, account, autoswap, menu, auth
  brand.h           # name, version, palette, embedded icon  <- edit to rebrand
  gallery_lua.h     # recovered gallery/collection module (exact)
assets/
  icon.png          # source of the embedded mark (128x128)
Makefile
.github/workflows/build.yml
```
