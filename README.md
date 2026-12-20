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

Everything below is in the options panel: **Esc > Options > AddOns >
SwingHider**, or type `/swh settings`. The slash commands do the same things.

- Turn the swing timer on in Edit Mode (Show Swing Timer) and set its
  Visibility to **Always** or **In Combat**. *Hidden* stays hidden.
- `/swh show`, `/swh hide` or `/swh fun` sets the mode for the form you're in.
- Add a form name to set a different one, e.g. `/swh fun cat` or
  `/swh show bear`. Forms: `caster`, `cat`, `bear`, `moonkin`, `tree`,
  `travel`, `aquatic`, `flight`, `other`. Or use `all`, e.g. `/swh hide all`.
- `/swinghider` (or `/swh`) lists every form's mode and prints what the addon
  sees: form, combat, the fun bar, and each of the three built-in bars.

## Mana HUD

While you're in a form that costs mana (Cat, Bear and so on), the player frame
shows whether you can drop out, heal, and shift straight back:

- In Cat and Bear Form, your mana shows as a third bar on the player frame,
  under your Energy or Rage, the way the stock frame draws an extra bar. Hover
  it for your mana numbers.
- Gold notches mark how much mana you need to drop out, cast Rejuvenation,
  Healing Touch, or both, and shift straight back.
- If you can't afford even Rejuvenation plus the form, the bar dims.
- In forms that keep mana as their power (Travel, Aquatic, Moonkin, Tree of
  Life), the notches go on the stock mana bar instead.
- `/swh hud text` adds a label saying what you can afford: **Rejuv**,
  **Rejuv or Touch**, **Rejuv + Touch**, or **Stay in form** in red. It's off
  by default. On the stock mana bar it steps aside while the game shows its
  own numbers there.

Costs come from the game, so they follow your spell ranks and talents. It
ignores mana regen, so it errs on the safe side. It works in combat, when the
game hides your exact mana from addons.

This replaces Leatrix Plus's "Show druid power bar"; turn that option off so
the two bars don't stack.

- `/swh hud` turns it on or off (on by default).
- `/swh hud text` turns the label on or off (off by default). In the options
  panel you can also put it below the bar instead of on it, and turn off the
  notches, the dimming, or the mana numbers on hover.
- `/swh hud float` takes it off the player frame and shows it as its own small
  bar (also used if there's no stock player frame, e.g. with a unit frame
  addon). Then `/swh hud move` drags it (out of combat), `/swh hud scale 1.2`
  resizes it (0.5 to 3), and `/swh hud reset` puts back its position and size.
  `/swh hud float` again puts it back on the player frame.

## Combo points

In Cat Form, while you have something to attack, five small combo point pips
sit just under your character, in the stock combo point style. At five they
glow: by default with the sparkling proc glow action buttons get, trimmed to a
circle. `/swh cp glow square` uses it unclipped, `/swh cp glow ring` uses the
round glow retail draws on druid combo points. They work in combat, when the game hides your exact
combo points from addons.

- `/swh cp` turns them on or off (on by default); `/swh cp glow` turns the
  glow on or off (on by default).
- `/swh cp move` lets you drag them (out of combat); `/swh cp scale 1.2` sets
  their UI scale (0.5 to 3; 1 is the stock size); `/swh cp reset` puts back
  their position and scale.

## Aquatic Form reminder

Swimming in any other form for a couple of seconds? A popup above your
character says **Hey dummy, go Aquatic Form!** (with one raid-warning ping).
Click it to shift. It goes away the moment you shift or leave the water, and
works in combat. Only once you've learned Aquatic Form.

- `/swh swim` turns it on or off (on by default); `/swh swim sound` the ping.
- `/swh swim test` shows it for five seconds; `/swh swim move` drags it;
  `/swh swim reset` puts it back (all out of combat).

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
