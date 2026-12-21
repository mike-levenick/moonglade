# Rename: SwingHider → Moonglade

The addon has grown from a swing timer hider into a druid toolkit (mana HUD,
combo points, Aquatic Form reminder, swing timer modes). This renames it to
**Moonglade** before the first public release (v1.2.0), while nobody else has
it installed.

Status: ✅ done · ⏳ next · ⏸ later

## Is the name free? (checked 2026-12-20) ✅

- CurseForge: `curseforge.com/wow/addons/moonglade` is a 404, and a search for
  "moonglade" finds no project with that name. Three addons only mention
  Moonglade in their descriptions: Forever Maps 3D: Kalimdor North, plus two
  Forever druid helpers, **Naturalist** and **Dreambound**. Those two are
  worth knowing about as neighbors, but neither uses the name.
- Wago: `addons.wago.io/addons/moonglade` is a 404.
- GitHub: no WoW addon called Moonglade (one small 2024 item-ID tool's folder
  is `MoongladeGM`).
- Not checked: WoWInterface (its search didn't load).

## Plan

### 1. Land what's open ⏳
- Merge PR #9 (Aquatic Form reminder, combo glow styles, toggle fix) first,
  so the rename doesn't fight open branches.

### 2. Rename in the code (one PR) ⏸
- Folder `SwingHider/` → `Moonglade/`, `SwingHider.toc` → `Moonglade.toc`,
  `## Title: Moonglade`, new `## Notes` ("Druid toolkit: …").
- Saved settings `SwingHiderDB` → `MoongladeDB`.
- Frame names (`SwingHiderManaHud`, …), chat prefixes (`SwingHider:` →
  `Moonglade:`), options panel category and its setting IDs, fun mode's
  rainbow tag.
- Slash commands: `/moonglade` and `/mg`, keeping `/swh` as an alias for now.
- README, CHANGELOG (v1.2.0 "first release, formerly SwingHider"), CurseForge
  description, release checklist, `.pkgmeta` (`package-as: Moonglade`), CI
  paths.
- Update the test harness for the new names.

### 3. Carry your settings over (Claude, with the game closed) ⏸
- WoW stores them per addon name:
  `WTF/Account/<account>/SavedVariables/SwingHider.lua`. Copy it to
  `Moonglade.lua` and rename the variable inside to `MoongladeDB`. The game
  must be closed, since it rewrites these files when you log out.
- Swap the game's addon link: remove `AddOns/SwingHider`, add
  `AddOns/Moonglade` → the repo's `Moonglade/` folder.

### 4. GitHub ⏸
- Rename the repo `mike-levenick/swinghider` → `mike-levenick/moonglade`
  (GitHub redirects the old URL) and point the local remote at it.
- Optional: rename the local folder too. Claude's notes for this project are
  keyed on the folder path, so they'd need moving along with it.

### 5. CurseForge and release ⏸ (you)
- Create the CurseForge project as **Moonglade** (game: WoW Forever), then
  continue with `docs/notes/curseforge-release.md`: project ID into the TOC,
  `CF_API_TOKEN` secret, tag `v1.2.0`.

## Decisions to confirm
- Slash command: `/mg` + `/moonglade` (and `/swh` kept for a while)?
- Rename the local folder as well, or leave it as `swinghider`?
