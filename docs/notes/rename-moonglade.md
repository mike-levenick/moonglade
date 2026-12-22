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

### 1. Land what's open ✅
- PR #9 (Aquatic Form reminder, combo glow styles, toggle fix) merged as
  `b9b2de3`.

### 2. Rename in the code (one PR) ✅
- Merged as PR #10 (`3b73729`) on 2026-12-21.
- Folder `SwingHider/` → `Moonglade/`, `SwingHider.toc` → `Moonglade.toc`,
  `## Title: Moonglade`, new `## Notes` ("Druid toolkit: …").
- Saved settings `SwingHiderDB` → `MoongladeDB`.
- Frame names (`SwingHiderManaHud`, …), chat prefixes (`SwingHider:` →
  `Moonglade:`), options panel category and its setting IDs, fun mode's
  rainbow tag.
- Slash commands: `/moonglade` and `/mg`. `/swh` goes away (nobody else has
  it installed yet).
- README, CHANGELOG (v1.2.0 "first release, formerly SwingHider"), CurseForge
  description, release checklist, `.pkgmeta` (`package-as: Moonglade`), CI
  paths.
- Commit the test harness as `tests/smoke.lua` (it loads files in TOC order)
  and run it in CI.

### 3. Carry your settings over (Claude, with the game closed) ✅
- Done 2026-12-20. `SwingHider.lua` (and its `.bak`) are left in place.
- ✅ Checked in game 2026-12-21: `/mg` works and the settings came over.
- WoW stores them per addon name:
  `WTF/Account/<account>/SavedVariables/SwingHider.lua`. Copy it to
  `Moonglade.lua` and rename the variable inside to `MoongladeDB`. The game
  must be closed, since it rewrites these files when you log out.
- Swap the game's addon link: remove `AddOns/SwingHider`, add
  `AddOns/Moonglade` → the repo's `Moonglade/` folder.

### 4. GitHub ⏳
- ✅ Repo renamed to `mike-levenick/moonglade` on 2026-12-21 (the old URL
  redirects; the local remote points at the new one).
- ⏳ Rename the local folder `~/nosync/swinghider` → `~/nosync/moonglade`, and
  move Claude's notes for this project
  (`~/.claude/projects/-Users-mlev-nosync-swinghider/`) to match. Then
  restart Claude Code from the new folder. Re-point the game's
  `AddOns/Moonglade` link at the new path at the same time. Claude does
  this at the end of a session, since the session runs from that folder.

### 5. CurseForge and release ⏸ (you)
- Create the CurseForge project as **Moonglade** (game: WoW Forever), then
  continue with `docs/notes/curseforge-release.md`: project ID into the TOC,
  `CF_API_TOKEN` secret, tag `v1.2.0`.

## Decisions (2026-12-20) ✅
- Slash commands: `/mg` and `/moonglade` only; `/swh` is dropped.
- The local folder gets renamed too (step 4).
- The smoke test is committed as `tests/smoke.lua` and runs in CI.
