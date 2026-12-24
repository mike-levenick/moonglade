# Moonglade

**Summary (one line, for the CurseForge "Summary" field):**

Druid toolkit: a per-form swing timer (show, hide, or ridiculous), a mana HUD for dropping out to heal, a cat energy and combo point bar, and an Aquatic Form reminder.

---

**Description (paste below this line):**

WoW Forever's built-in swing timer is great in Bear Form and noise everywhere
else. Moonglade lets you choose, for each druid form, what it does:

- **show**: the built-in swing timer, in combat
- **hide**: no swing timer
- **fun**: a swing timer so loud and ugly it should come with a warning label

Out of the box, Bear Form shows the swing timer and every other form hides it.

It also adds a **mana HUD**: in Cat or Bear Form, your mana shows as a third
bar on the player frame, under your Energy or Rage, and tells you if you can
drop out, heal and get back into form: gold notches mark the mana for Rejuv,
Healing Touch, or both, and the bar dims when you can't afford any. Want it
spelled out? `/mg hud text` adds a label ("Rejuv + Touch", "Stay in form"). It's drawn with the stock frame art, so it fits right in. No
more being stuck in caster form after a heal.

And a **power bar** right under your character in Cat Form, so your eyes can
stay on the fight: energy with ticks that light up when you can afford Claw
or Ferocious Bite (and a blue shimmer when Clearcasting makes the next one
free), and your combo points underneath, glowing gold at five. And if you forget to shift when you hit
the water: "Hey dummy, go Aquatic Form!"

## Commands

Everything is also in the options panel: Esc > Options > AddOns > Moonglade
(or `/mg settings`).

- `/mg show`, `/mg hide`, `/mg fun` set the mode for the form you're in.
- Add a form to set a different one: `/mg fun cat`, `/mg show bear`,
  `/mg hide all`. Forms: caster, cat, bear, moonkin, tree, travel, aquatic,
  flight, other.
- `/mg` lists every form's mode.
- `/mg preview` shows 10 seconds of fun mode, anywhere.
- `/mg move` lets you drag the fun bar (out of combat). `/mg move reset` puts
  it back.
- `/mg hud` turns the mana HUD on or off; `/mg hud text` adds its label;
  `/mg hud float` gives it its own
  movable bar (`/mg hud move`) instead of the player frame.
- `/mg bar` turns the power bar on or off; `/mg bar move` drags it.
- `/mg swim` turns the Aquatic Form reminder on or off; `/mg swim test` shows it.

## Fun mode

A rainbow bar with a border that's a different thickness on every side, your
form's icon spinning faster as the swing comes due, a countdown to the
millisecond that goes negative when you're late, a combo counter that changes
font every hit, confetti, giant pop-up words (BONK, NYA~, RAWR!!1), shaking, a
screen flash and an alert sound on every swing, and a ticker of insults aimed at
good design. Perfect for annoying a friend who cares about UI.

The screen flash is capped at about 3 per second and drawn under the rest of
your UI. The fun bar never takes mouse clicks in combat.

## Notes

- Druids only. Other classes are untouched.
- Turn on the swing timer in Edit Mode (Show Swing Timer) and set its
  Visibility to Always or In Combat. Moonglade keeps your Edit Mode position,
  size and opacity.
- Source and issues: https://github.com/mike-levenick/moonglade
