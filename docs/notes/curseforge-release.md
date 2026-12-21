# Releasing Moonglade to CurseForge

How it works: pushing a tag like `v1.2.0` runs `.github/workflows/release.yml`,
which uses BigWigsMods/packager to build `Moonglade-v1.2.0-forever.zip`, create a
GitHub release, and upload the zip to CurseForge. The TOC's `## Interface: 16001`
tells the packager it's a WoW Forever addon, so CurseForge tags it with the
Forever game version automatically.

Never paste the CurseForge API token into chat or into any file. It only goes
into the GitHub secret (step 4).

## Steps

- ✅ **Release setup in the repo**: packager config (`.pkgmeta`), `CHANGELOG.md`,
  release workflow, version token in the TOC.
- ✅ **1. Dry run the build** (GitHub: Actions → Release → Run workflow). The
  zip is a single `Moonglade/` folder with the TOC, the Lua files, `LICENSE`
  and `CHANGELOG.md`, and the packager detected WoW Forever 1.60.1.
- ⏳ **2. Create the CurseForge project** (you, in a browser):
  1. Go to https://authors.curseforge.com and sign in.
  2. Create a new project: game **World of Warcraft**, class **Addons**.
  3. Name: **Moonglade** (it was free on 2026-12-20; if it's taken now, tell Claude).
  4. Summary and description: paste from `docs/curseforge-description.md`.
  5. Category: **Combat**, plus the Druid class category if it's offered.
  6. License: **MIT**. Source/issues link:
     https://github.com/mike-levenick/moonglade
  7. Optional: a project logo and a screenshot or GIF of fun mode
     (`/mg preview`). Screenshots sell it.
  8. Submit. New projects may wait in CurseForge moderation before going live.
- ⏸ **3. Get the project ID.** It's in the "About Project" box on the project
  page. Tell Claude the number; it's not secret.
- ⏸ **4. Create an API token and store it on GitHub** (you):
  1. Create a token at https://authors.curseforge.com/#/settings/api-tokens
     (name it something like `moonglade-github`).
  2. In the Claude Code prompt, run:
     `! gh secret set CF_API_TOKEN -R mike-levenick/moonglade`
     and paste the token when asked. It isn't shown or saved anywhere else.
- ⏸ **5. Add the project ID to the TOC.** Claude adds
  `## X-Curse-Project-ID: <id>` through a PR.
- ⏸ **6. Tag the release.** Claude pushes the annotated tag `v1.2.0`. The
  workflow builds, creates the GitHub release and uploads to CurseForge.
- ⏸ **7. Check it.** Confirm the file shows on CurseForge with game version
  WoW Forever 1.60.x, and install it through the CurseForge app once to be sure.

## Later releases

1. Add a section to `CHANGELOG.md` for the new version.
2. Merge to `main` through a PR.
3. Tag `vX.Y.Z` on `main` and push the tag. The rest is automatic.
