# SwingHider

## v1.2.0

First public release.

- Choose what the swing timer does in each druid form: `/swh show` (the built-in
  swing timer, in combat), `/swh hide`, or `/swh fun`. Add a form name or `all`
  to set another form, e.g. `/swh fun cat` or `/swh hide all`.
- Defaults: Bear Form shows the swing timer, every other form hides it.
- Fun mode: a deliberately ridiculous swing timer with rainbow colors, a
  spinning form icon, confetti, pop-up words, shaking, a screen flash and alert
  sounds. `/swh preview` demos it, `/swh move` lets you drag it.
- Mana HUD: in Cat, Bear and other forms, shows whether you can drop out, heal
  (Rejuvenation, Healing Touch, or both) and shift back, with "Stay in form"
  when you can't. In Cat and Bear it's a third mana bar on the player frame
  (replacing Leatrix Plus's druid power bar); in Travel, Moonkin and other mana
  forms it marks the stock mana bar. `/swh hud` toggles it, `/swh hud text`
  adds a label (off by default), `/swh hud float` gives it its own movable bar
  instead.
- Combo points: five small pips under your character in Cat Form while you
  have something to attack, glowing at five. `/swh cp` toggles them,
  `/swh cp glow` the glow, `/swh cp move` drags them, `/swh cp scale` sizes them.
- Aquatic Form reminder: "Hey dummy, go Aquatic Form!" after a couple of
  seconds of swimming in another form; click it to shift. `/swh swim`
  toggles it.
- Options panel (Esc > Options > AddOns > SwingHider, or `/swh settings`):
  per-form swing timer modes, fun bar preview and position, and every mana HUD
  option: on/off, player frame or floating, notches, dimming, hover numbers,
  label on/off and on or below the bar, floating size and position.
- Works with Edit Mode: your swing timer's position, size and opacity are kept.
