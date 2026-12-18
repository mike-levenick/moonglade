# SwingHider

A tiny World of Warcraft Forever (Interface 16001) addon for druids: choose, for
each form, what the swing timer does:

- **show**: the game's built-in swing timer, in combat.
- **hide**: no swing timer.
- **fun**: a deliberately horrible swing timer of its own, in combat (see below).

Out of the box, Bear Form is *show* and every other form is *hide*. Settings are
saved across reloads. Other classes are untouched.

The built-in timer is three separate Edit Mode windows (Main Hand, Off Hand,
Ranged); SwingHider applies the rule to all three. It hides them by opacity, so
your Edit Mode position, size and Opacity setting are kept, and in Edit Mode the
bars always show so you can still move them.

## Use

- Turn the swing timer on in Edit Mode (Show Swing Timer) and set its
  Visibility to **Always** or **In Combat**. *Hidden* stays hidden.
- `/swh show`, `/swh hide` or `/swh fun` sets the mode for the form you're in.
- Add a form name to set a different one, e.g. `/swh fun cat` or
  `/swh show bear`. Forms: `caster`, `cat`, `bear`, `moonkin`, `tree`,
  `travel`, `aquatic`, `flight`, `other`. Or use `all`, e.g. `/swh hide all`.
- `/swinghider` (or `/swh`) lists every form's mode and prints what the addon
  sees: form, combat, the fun bar, and each of the three built-in bars.

## Mana HUD

While you're in a form that costs mana (Cat, Bear and so on), a small mana bar
shows whether you can drop out, heal, and shift straight back:

- The bar is your mana, in the stock mana blue. The label underneath says what
  you can afford and still shift back: **Rejuv**, **Rejuv or Touch**, or
  **Rejuv + Touch**.
- Gold notches mark where each of those starts.
- If you can't afford even Rejuvenation plus the form, the bar dims to slate
  and the label says **Stay in form** in red.
 Costs come from the game,
so they follow your spell ranks and talents. It ignores mana regen, so it errs
on the safe side.

- `/swh hud` turns it on or off (on by default).
- `/swh hud move` lets you drag it (out of combat); `/swh hud scale 1.2`
  resizes it (0.5 to 3); `/swh hud reset` puts back its position and size.

It's styled and sized like the stock player mana bar (rounded bronze frame,
label underneath), so it sits neatly under your player frame. It works in
combat, when the game hides your exact mana from addons.

## Fun mode

On every swing you get a rainbow bar with an uneven border, your form's icon
spinning, a countdown to the millisecond that goes negative when the swing is
late, a combo counter that changes font every hit, confetti, pop-up words,
shaking, a full-screen color flash, a random alert sound on the Master
channel, and a ticker of insults aimed at good design.

- `/swh preview` runs a 10-second demo in any form, in or out of combat.
- `/swh move` unlocks the bar so you can drag it (out of combat only); type it
  again to lock it. The spot is saved. Starting combat locks it automatically.
  `/swh move reset` puts it back at the default spot, above screen center.

It's a separate frame from Blizzard's bars and ignores the mouse except while
you're moving it (which only works out of combat), so it can't block clicks or
break the action bars. The flash is capped at about 3 per second and drawn
under the rest of the UI.

## Install (dev)

```
ln -s "$(pwd)/SwingHider" "/Applications/World of Warcraft/_forever_/Interface/AddOns/SwingHider"
```

Fully restart the game once (new addon folders are only discovered at launch).
After that, `/reload` picks up Lua changes.

## Releasing

Push a `vX.Y.Z` tag on `main`; `.github/workflows/release.yml` builds the zip,
creates a GitHub release and uploads to CurseForge. Full steps, including the
one-time CurseForge setup: [docs/notes/curseforge-release.md](docs/notes/curseforge-release.md).
