# SwingHider

A tiny World of Warcraft Forever (Interface 16001) addon for druids: the game's
built-in swing timer shows **only in Bear Form while in combat**. It is hidden
out of combat, in Cat Form, in caster form, and in every other form.

The built-in timer is three separate Edit Mode windows (Main Hand, Off Hand,
Ranged); SwingHider applies the rule to all three. It hides them by opacity, so
your Edit Mode position, size and Opacity setting are kept, and in Edit Mode the
bars always show so you can still move them. Other classes are untouched.

## Use

- Turn the swing timer on in Edit Mode (Show Swing Timer) and set its
  Visibility to **Always** or **In Combat**. *Hidden* stays hidden.
- `/swinghider` (or `/swh`) prints what the addon sees: form, combat, and each
  of the three bars.

## Fun mode

An optional, deliberately horrible swing timer that shows **only in Cat Form
while in combat**. It's off by default, and the setting is saved across reloads.

- `/swh fun` turns it on or off.
- `/swh preview` runs a 10-second demo in any form, in or out of combat.
- `/swh move` unlocks the bar so you can drag it (out of combat only); type it
  again to lock it. The spot is saved. Starting combat locks it automatically.
  `/swh move reset` puts it back at the default spot, above screen center.

On every swing you get a rainbow bar with an uneven border, a spinning cat
icon, a countdown to the millisecond that goes negative when the swing is
late, a combo counter that changes font every hit, confetti, pop-up words,
shaking, a full-screen color flash, a random alert sound on the Master
channel, and a ticker of insults aimed at good design. It's a separate frame
from Blizzard's bars and ignores the mouse except while you're moving it (which
only works out of combat), so it can't block clicks or break the action bars. The flash is capped at about 3 per second and drawn under the
rest of the UI.

## Install (dev)

```
ln -s "$(pwd)/SwingHider" "/Applications/World of Warcraft/_forever_/Interface/AddOns/SwingHider"
```

Fully restart the game once (new addon folders are only discovered at launch).
After that, `/reload` picks up Lua changes.
