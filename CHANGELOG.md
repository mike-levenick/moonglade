# Moonglade

## v1.2.0

First public release, as Moonglade (it was called SwingHider while in
development). Slash command: `/mg` or `/moonglade`.

- Choose what the swing timer does in each druid form: `/mg show` (the built-in
  swing timer, in combat), `/mg hide`, or `/mg fun`. Add a form name or `all`
  to set another form, e.g. `/mg fun cat` or `/mg hide all`.
- Defaults: Bear Form shows the swing timer, every other form hides it.
- Fun mode: a deliberately ridiculous swing timer with rainbow colors, a
  spinning form icon, confetti, pop-up words, shaking, a screen flash and alert
  sounds. `/mg preview` demos it, `/mg move` lets you drag it.
- Mana HUD: in Cat, Bear and other forms, shows whether you can drop out, heal
  (Rejuvenation, Healing Touch, or both) and shift back, with "Stay in form"
  when you can't. In Cat and Bear it's a third mana bar on the player frame
  (replacing Leatrix Plus's druid power bar); in Travel, Moonkin and other mana
  forms it marks the stock mana bar. `/mg hud` toggles it, `/mg hud text`
  adds a label (off by default), `/mg hud float` gives it its own movable bar
  instead.
- Power bar: in Cat Form, your energy under your character with ticks at
  what Claw and Ferocious Bite cost (each turns white once you can afford
  it; the bar dims while you can't afford either), and your combo points
  below it in the same frame. The combo points turn gold at five, and the
  energy bar turns pale blue while Clearcasting makes your next ability free. `/mg bar` toggles it;
  `/mg bar ticks`, `dim`, `glow` and `clearcast` toggle the extras;
  `/mg bar move` drags it and `/mg bar scale` sizes it.
- Aquatic Form reminder: "Hey dummy, go Aquatic Form!" after a couple of
  seconds of swimming in another form; click it to shift. `/mg swim`
  toggles it.
- Options panel (Esc > Options > AddOns > Moonglade, or `/mg settings`):
  per-form swing timer modes, fun bar preview and position, and every mana HUD
  option: on/off, player frame or floating, notches, dimming, hover numbers,
  label on/off and on or below the bar, floating size and position.
- Works with Edit Mode: your swing timer's position, size and opacity are kept.
