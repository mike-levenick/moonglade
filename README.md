# Moonglade

A small druid toolkit for World of Warcraft Forever (Interface 16001). It was
called SwingHider until v1.2.0, its first release.

- **Swing timer per form**: show it, hide it, or make it ridiculous.
- **[Mana HUD](#mana-hud)**: can you drop out, heal and shift back?
- **[Power bar](#power-bar)**: energy and combo points under your character in
  Cat Form.
- **[Aquatic Form reminder](#aquatic-form-reminder)** when you swim in another
  form.

Other classes are untouched. Slash command: `/mg` (or `/moonglade`).

## Swing timer

Choose, for each form, what the swing timer does:

- **show**: the game's built-in swing timer, in combat.
- **hide**: no swing timer.
- **fun**: a deliberately horrible swing timer of its own, in combat (see below).

Out of the box, Bear Form is *show* and every other form is *hide*. Settings are
saved across reloads.

The built-in timer is three separate Edit Mode windows (Main Hand, Off Hand,
Ranged); Moonglade applies the rule to all three. It hides them by opacity, so
your Edit Mode position, size and Opacity setting are kept, and in Edit Mode the
bars always show so you can still move them.

## Use

Everything below is in the options panel: **Esc > Options > AddOns >
Moonglade**, or type `/mg settings`. The slash commands do the same things.

- Turn the swing timer on in Edit Mode (Show Swing Timer) and set its
  Visibility to **Always** or **In Combat**. *Hidden* stays hidden.
- `/mg show`, `/mg hide` or `/mg fun` sets the mode for the form you're in.
- Add a form name to set a different one, e.g. `/mg fun cat` or
  `/mg show bear`. Forms: `caster`, `cat`, `bear`, `moonkin`, `tree`,
  `travel`, `aquatic`, `flight`, `other`. Or use `all`, e.g. `/mg hide all`.
- `/moonglade` (or `/mg`) lists every form's mode and prints what the addon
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
- `/mg hud text` adds a label saying what you can afford: **Rejuv**,
  **Rejuv or Touch**, **Rejuv + Touch**, or **Stay in form** in red. It's off
  by default. On the stock mana bar it steps aside while the game shows its
  own numbers there.

Costs come from the game, so they follow your spell ranks and talents. It
ignores mana regen, so it errs on the safe side. It works in combat, when the
game hides your exact mana from addons.

This replaces Leatrix Plus's "Show druid power bar"; turn that option off so
the two bars don't stack.

- `/mg hud` turns it on or off (on by default).
- `/mg hud text` turns the label on or off (off by default). In the options
  panel you can also put it below the bar instead of on it, and turn off the
  notches, the dimming, or the mana numbers on hover.
- `/mg hud float` takes it off the player frame and shows it as its own small
  bar (also used if there's no stock player frame, e.g. with a unit frame
  addon). Then `/mg hud move` drags it (out of combat), `/mg hud scale 1.2`
  resizes it (0.5 to 3), and `/mg hud reset` puts back its position and size.
  `/mg hud float` again puts it back on the player frame.

## Power bar

In Cat Form, your energy sits just under your character, in the stock energy
bar art, with your combo points in a matching frame right below it.

- **Ticks** on the energy bar mark what Claw and Ferocious Bite cost (only if
  you know them, at the cost the game reports, so talents count). A tick is
  muted gold until you have the energy, then turns white.
- **Dims** (tinted toward slate) while you can't afford even the cheaper of
  the two, like the mana HUD does.
- **Combo points** fill in five red slots. At five, a soft gold glow pulses
  around them.
- **Clearcasting**: a blue glow pulses around the energy bar, and the bar
  turns pale blue and shimmers, while your next ability is free. The ticks stay put and show white.

The gold glow is only ever around the combo points and the blue only ever
around and in the energy bar, so "five points" and "free ability" never look alike.

It works in combat, when the game hides your exact energy and combo points
from addons.

- `/mg bar` turns it on or off (on by default). `/mg bar ticks`,
  `/mg bar dim`, `/mg bar glow` and `/mg bar clearcast` turn those on or off
  (all on by default).
- `/mg bar move` lets you drag it (out of combat), showing full combo points
  so you see the glow; `/mg bar scale 1.2` sets its UI scale (0.5 to 3);
  `/mg bar reset` puts back its position and scale.

## Aquatic Form reminder

Swimming in any other form for a couple of seconds? A popup above your
character says **Hey dummy, go Aquatic Form!** (with one raid-warning ping).
Click it to shift. It goes away the moment you shift or leave the water, and
works in combat. Only once you've learned Aquatic Form.

- `/mg swim` turns it on or off (on by default); `/mg swim sound` the ping.
- `/mg swim test` shows it for five seconds; `/mg swim move` drags it;
  `/mg swim reset` puts it back (all out of combat).

## Fun mode

On every swing you get a rainbow bar with an uneven border, your form's icon
spinning, a countdown to the millisecond that goes negative when the swing is
late, a combo counter that changes font every hit, confetti, pop-up words,
shaking, a full-screen color flash, a random alert sound on the Master
channel, and a ticker of insults aimed at good design.

- `/mg preview` runs a 10-second demo in any form, in or out of combat.
- `/mg move` unlocks the bar so you can drag it (out of combat only); type it
  again to lock it. The spot is saved. Starting combat locks it automatically.
  `/mg move reset` puts it back at the default spot, above screen center.

It's a separate frame from Blizzard's bars and ignores the mouse except while
you're moving it (which only works out of combat), so it can't block clicks or
break the action bars. The flash is capped at about 3 per second and drawn
under the rest of the UI.

## Install (dev)

```
ln -s "$(pwd)/Moonglade" "/Applications/World of Warcraft/_forever_/Interface/AddOns/Moonglade"
```

Fully restart the game once (new addon folders are only discovered at launch).
After that, `/reload` picks up Lua changes.

## Tests

`lua tests/smoke.lua` from the repo root loads the addon against stubbed WoW
APIs, runs the slash commands and the options panel, and checks that nothing
protected is touched in combat. It ends with `SMOKE_OK`. CI runs it on every PR
with Lua 5.1, the game's version.

## Releasing

Push a `vX.Y.Z` tag on `main`; `.github/workflows/release.yml` builds the zip,
creates a GitHub release and uploads to CurseForge. Full steps, including the
one-time CurseForge setup: [docs/notes/curseforge-release.md](docs/notes/curseforge-release.md).
