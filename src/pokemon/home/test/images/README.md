# Pokémon HOME captures, redacted

Console B's captures (2026-11-24/25), console A's boxes 6 and 46, its "?" warning and its
saving banner (2026-12-05), HOME boxes 296-300 (2026-12-09) and 61-69 (2026-12-10), each redacted by
`dev/reader_fixtures/redact_frame.py` to the boxes its readers probe; everything
else is flat mid-grey. The spec is `write_probe_spec.exe`'s (run from `src/`),
each command in place (IN and OUT the same file). What each capture keeps:

- main-menu: HOME's orange main-menu button with its title (寶可夢, "Pokémon")
  and the edges of the white row under it; the row's deposited count is grey
  (the reader counts the orange only). The bottom banner strip, empty.

      redact_frame.py SPEC '^home\.(main_menu|banner)' --grey 1180,326,330,46 main-menu.png

- logging-in, loading-blank-banner: the bottom banner strip and its two text
  lines (HOME's own messages; the blank one empty).

      redact_frame.py SPEC '^home\.banner' IN IN

- game-select-cursor-on-bdsp: the game list's tile frame edges (the cursor's
  on BDSP's tile) and one whole tile, PLZA's icon beside it: it shows that the
  console holds Legends: Z-A.

      redact_frame.py SPEC '^home\.(game_list_page|game_frame|game_icon\.1\.1$)' IN IN

- boxes-152-before-bank-cursor-0-0, boxes-152-after-bank, boxes-158-left-paged,
  boxes-159-left-paged, boxes-164-left-paged, boxes-167-left-paged,
  boxes-6-one-digit and boxes-46-two-digits (console A, a one- and a
  two-digit box; their box titles and box 46's tooltip greyed) and
  boxes-saving: the box counter ("152/300" and so on), each slot's box (an
  empty slot as it is; a slot holding a Pokémon a checkerboard in the slot's
  own mean colour, which a reader still reads as occupied but which shows no
  Pokémon), and in each cursor box only the cursor's green arrow (the pixels
  its probe counts; no sliver of the Pokémon behind it). boxes-saving keeps
  its two "saving, do not close HOME" lines too.

      redact_frame.py SPEC '^home\.(box\.|slot\.|cursor\.)' --pattern-busy '^home\.slot\.' --line-test '^home\.cursor\.' IN IN
      (boxes-saving: '^home\.(box\.|slot\.|cursor\.|banner)', the same options)

  When the slots' boxes moved to the measured grid (2026-12-09: rows 112 px
  apart, not 121), each slot's kept patch in these captures was moved, as cut,
  from its old box to its new one, and the cursor boxes' arrow pixels pasted
  again on top: the originals are gone, so the patches stay what each slot
  read then.

- boxes-296-scarlet ... boxes-300-scarlet (HOME boxes 296-300
  connected to Scarlet, 2026-12-09; the cursor on HOME's first slot): as the
  boxes above, plus each slot's no-entry mark box as captured (the mark's
  pink and whatever icon lies under it). Box 300 shows the mark on every
  Pokémon; 296-299 on none, with red, pink and white Pokémon among them.

      redact_frame.py SPEC '^home\.(box\.|slot\.|cursor\.|no_entry\.)' --pattern-busy '^home\.slot\.' --line-test '^home\.cursor\.' IN OUT

- boxes-61-shields, boxes-61-shields-cursor, boxes-63-shield-and-mark, boxes-65,
  boxes-67-green-badge, boxes-69 (console A, HOME boxes 61-69 connected to Scarlet,
  2026-12-10, the green multi-select view): each slot's two no-entry badge boxes as
  captured, everything else grey. Box 61 shows the purple shield on rows 1 columns 3 and 4
  and row 4 column 5 (Pokémon Scarlet refuses; HOME draws no 🚫 there), the cursor on
  the first of them in the -cursor capture; box 63 a shield on row 1 column 6 beside
  🚫 marks; box 67 a green round badge in the same corner (row 1 column 5); 65 and 69
  marks or plain Pokémon only.

      redact_frame.py SPEC '^home\.no_entry(_shield)?\.' IN OUT

- game-24-question-badge (console A, run 2026-12-05-01-dex-sync-testing-5's failure.png,
  the full frame of boxes-question-mark-warning): the game's box 24 under the warning's
  dimming, in the boxes of the shield probes the test spec moves onto the game's box (a
  blue '?' badge on row 3 column 3, plain Pokémon elsewhere).

      redact_frame.py SPEC '^home\.no_entry_shield_game\.' IN OUT

- icons-box-1, -3, -5, -7, -9, -261, -277, -297, -300 (HOME boxes connected to Scarlet,
  2026-12-09, the cursor on HOME's first slot; icon_match's test, by
  `regen_icon_fixture.sh` with `write_icon_probe_spec.exe`'s spec): the box counter, and
  each slot's box and icon window as captured, the Pokémon's icon in it. Boxes 1-9 are the
  living dex (National Dex 1-150, the templates), 261 and 277 the dex-sync layout's, 297
  and 300 spare boxes.

      redact_frame.py SPEC '^home\.(box\.|slot\.|icon\.)' IN OUT

- boxes-question-mark-warning (console A, run 2026-12-05-01-dex-sync-testing-5's failure.png:
  HOME 284 dropped into the game's box 24, a "?" Drowzee among them): the bottom banner strip and
  its two text lines (HOME's warning that Pokémon marked "?" reach fewer games once saved), and in
  the message arrow's box only its teal ▼ (the pixels the probe counts). The dimmed boxes are grey.

      redact_frame.py SPEC '^home\.(banner|message_arrow|message_refusal)' --line-test '^home\.message_arrow' IN OUT

  Redacted again from that failure.png (2026-12-10) to keep the refusal probe's box too (the
  line's first five characters).

- message-refusal-group, message-refusal-one (console A, 2026-12-10, full frames): HOME's
  refusal of a dropped group holding a Pokémon Scarlet can't take (含有無法送到此軟體的寶可夢！)
  and of one such Pokémon (無法將此寶可夢送到此軟體！). Other messages, each a 640x360 frame
  scaled up to 1920x1080 with lanczos: message-question-warning-frame-134 (run
  2026-12-05-01-dex-sync-testing-5's frame 134, the "?" warning), message-saved-frame-152 (run
  2026-12-09-01-dex-sync-testing-2's frame 152, 已確實儲存紀錄了！), message-saved-start-frame-183
  (run 2026-12-05-01-dex-sync-testing-10's frame 183, its first characters), logging-in-frame-24
  and linking-frame-41 (run 2026-12-10-01-dex-sync-testing-1's frames 24 and 41). Each keeps the
  banner, its two lines, the refusal probe's box, and in the message arrow's box only its teal.

      redact_frame.py SPEC '^home\.(banner|message_arrow|message_refusal)' --line-test '^home\.message_arrow' IN OUT

- saving-spinner (console A, run 2026-12-05-01-dex-sync-testing-7's failure.png, the full frame),
  saving-frame-176 and saving-frame-187 (that run's 640x360 frames 176 and 187, scaled up to
  1920x1080 with lanczos): the saving banner, its two lines, and in the message arrow's box only
  the teal of its loading ball (the spinner's shape the run took for the warning's arrow).

      redact_frame.py SPEC '^home\.(banner|message_arrow)' --line-test '^home\.message_arrow' IN IN

- switch-home-cursor-on-pokemon-home, switch-home-pokemon-home-third,
  switch-home-cursor-on-za-home-fifth-cut: the Switch's HOME title row (the
  selected game's name: Pokémon HOME, Brilliant Diamond and Legends: Z-A, so
  which games the console holds) and HOME's tile where the reader finds it
  (none on the cut one). No profile icon, clock or other tile.

      redact_frame.py SPEC '^home\.(app_title|app_tile0)' switch-home-cursor-on-pokemon-home.png
      redact_frame.py SPEC '^home\.(app_title|app_tile2)' switch-home-pokemon-home-third.png
      redact_frame.py SPEC '^home\.app_title' switch-home-cursor-on-za-home-fifth-cut.png
