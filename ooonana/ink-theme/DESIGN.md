# Ooonana Kindle · rounded ink

The visual targets are the approved Apps + Recents A and Library + Quick Controls previews, not the later settings audit diagrams. Use off-white cards, dark labels, subtle full borders and compact outlined icons. Keep the actions and hardware status that the sketches did not show. Aim for a reading-device interface rather than a desktop dashboard.

- Base paper: white; soft card / icon / nav tint: #F3F3EF.
- Ink: #20211F, original black for selected controls; outlines: #70716D.
- Small shapes: roughly 6–9 dp, standout Recents card: 11 dp. Use 1–2 px borders depending on density.
- Paged groups remain the existing drawable type so page boundaries can draw a matching separator. No fake loading, new animation, thumbnails, or shadow pass.
- Library gets the primary heading and a softer Continue card. Preserve user titles, saved home-card order, wallpaper opacity/dithering, metadata and compact mode.
- Apps reuses installed icons, sorting, paging, badges, search and column preferences; the icon gets a quiet rounded tile and the label stays separate.
- Recents A uses the real active task card and its existing actions. Center it with wider margins; preserve pagination, memory and Close all.
- Quick Controls keeps the original tiles, light/rotation and return actions. The screen-mode cards use left-aligned labels and the old selection actions. Settings, Bluetooth and Wi-Fi use the same rounded section and action treatment without changing their menus.
- Five-button navigation keeps its order, size, swipe logic and OS inset; use the same paper tint. VeraIME and the companion apps are byte-identical to Preview 5. Classic-only specialized screens and external apps aren't being restyled here.
