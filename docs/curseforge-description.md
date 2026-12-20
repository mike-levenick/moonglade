# SwingHider

**Summary (one line, for the CurseForge "Summary" field):**

Druids: a per-form swing timer (show, hide, or ridiculous) and a mana HUD for dropping out to heal.

---

**Description (paste below this line):**

WoW Forever's built-in swing timer is great in Bear Form and noise everywhere
else. SwingHider lets you choose, for each druid form, what it does:

- **show**: the built-in swing timer, in combat
- **hide**: no swing timer
- **fun**: a swing timer so loud and ugly it should come with a warning label

Out of the box, Bear Form shows the swing timer and every other form hides it.

It also adds a **mana HUD**: in Cat or Bear Form, your mana shows as a third
bar on the player frame, under your Energy or Rage, and tells you if you can
drop out, heal and get back into form: gold notches mark the mana for Rejuv,
Healing Touch, or both, and the bar dims when you can't afford any. Want it
spelled out? `/swh hud text` adds a label ("Rejuv + Touch", "Stay in form"). It's drawn with the stock frame art, so it fits right in. No
more being stuck in caster form after a heal.

And a small **combo point counter** right under your character in Cat Form,
so your eyes can stay on the fight. And if you forget to shift when you hit
the water: "Hey dummy, go Aquatic Form!"

## Commands

Everything is also in the options panel: Esc > Options > AddOns > SwingHider
(or `/swh settings`).

- `/swh show`, `/swh hide`, `/swh fun` set the mode for the form you're in.
- Add a form to set a different one: `/swh fun cat`, `/swh show bear`,
  `/swh hide all`. Forms: caster, cat, bear, moonkin, tree, travel, aquatic,
  flight, other.
- `/swh` lists every form's mode.
- `/swh preview` shows 10 seconds of fun mode, anywhere.
- `/swh move` lets you drag the fun bar (out of combat). `/swh move reset` puts
  it back.
- `/swh hud` turns the mana HUD on or off; `/swh hud text` adds its label;
  `/swh hud float` gives it its own
  movable bar (`/swh hud move`) instead of the player frame.
- `/swh cp` turns the combo point counter on or off; `/swh cp move` drags it.
- `/swh swim` turns the Aquatic Form reminder on or off; `/swh swim test` shows it.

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
  Visibility to Always or In Combat. SwingHider keeps your Edit Mode position,
  size and opacity.
- Source and issues: https://github.com/mike-levenick/swinghider
