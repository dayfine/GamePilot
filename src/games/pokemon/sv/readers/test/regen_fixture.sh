#!/bin/sh
# Remakes fixtures/new-game.<tag>.probes.jsonl for tag en and zh-Hant: every
# frame in images/new-game (console A's Violet new game of 2026-11-30, JPEG
# quality 80 at 1080p) probed by the daemon's probe_images on the native viewport with SV's
# new-game readers' probes (write_probe_spec.exe TAG), the templates copied
# from assets/new-game beside the spec. And fixtures/options.shifted.probes.jsonl: every frame in
# scenes/options (English and Traditional Chinese Options screens) shifted 9
# ways and probed with write_probe_spec.exe options, the templates copied from
# assets/options beside the spec (unshifted scenes/options frames are probed
# into fixtures/scenes.probes.jsonl). And
# fixtures/map-tutorial-zh-Hant.probes.jsonl: images/map-tutorial-zh-Hant
# (Scarlet's map in Traditional Chinese, rotating and fixed, console A,
# 2026-11-30) probed with the zh-Hant rotate hint. And
# fixtures/map-tutorial.probes.jsonl and its .shifted.probes.jsonl: the
# remaining non-map, non-overworld frames in images/map-tutorial (console A's
# 01.02-map-tutorial screens, English, 2026-11-30) probed with
# 01.02-map-tutorial's readers (write_probe_spec.exe map-tutorial), the map and
# dialog templates copied beside the spec, the same way. And
# fixtures/starter.probes.jsonl and its .shifted.probes.jsonl: the remaining
# non-overworld, non-main-menu frame in images/starter (Clavell's dialog,
# English, 2026-11-30) probed with 01.03-pick-starter's readers
# (write_probe_spec.exe starter), the same way. And
# fixtures/radar.probes.jsonl:
# every frame in images/radar (console A's Violet outside the player's house,
# 2026-11-30, the camera turned by the right stick between frames, and one
# frame with no minimap; each redacted to the radar's box by
# dev/reader_fixtures/redact_frame.py) probed with Radar_north's probe
# (write_probe_spec.exe radar), its template copied beside the spec; and
# fixtures/radar.shifted.probes.jsonl: every such frame again with its colors
# shifted as another capture card might show them, by
# dev/reader_fixtures/shift_frame.py (brightness times 0.9 and 1.1, one channel
# plus or minus 12, 10% toward mid-grey), named <shift>/<image>. shift_frame.py
# needs Pillow ($SHIFT_PYTHON, default python3; e.g. "uv run --with pillow
# python3"). And fixtures/map-region.probes.jsonl and its .shifted.probes.jsonl:
# images/map-region (console A's Violet map, English, 2026-12-05: right after R
# into Paldea and into Kitakami, Blueberry's map, and Kitakami's map at Mossui
# Town with a fly prompt) probed with Map_region's patches
# (write_probe_spec.exe map-region), shifted the same way. And
# fixtures/ride.probes.jsonl and its .shifted.probes.jsonl: images/ride
# (console A's main menu on foot, right after a fly and riding, Scarlet in
# Traditional Chinese and Violet in English, on foot also at night, at dusk and
# over snow, grass, a village and a city; the Blueberry bridge's overworld
# and its "no ride here" dialog, and dusk ground and a green floor with no menu,
# 2026-12-02 to 12-14; PNG, each redacted to the probed
# boxes by redact_frame.py with KEEP 'sv\.(ride_indicator|dialog)') and
# scenes/map_app's clear-destination-zh-Hant, probed
# with Ride_indicator's strip and Dialog_box (write_probe_spec.exe ride),
# shifted the same way. And fixtures/dex-rewards.probes.jsonl and its
# .shifted.probes.jsonl: images/dex-rewards (console A's Pokédex, main menu
# and Bag as the Pokédex rewards and Exp. Candies are taken, Scarlet in
# Traditional Chinese and Violet in English, 2026-12-05; one frame per screen
# state and language, each redacted to the probed boxes by redact_frame.py
# with KEEP 'sv\.' and saved as optimized JPEG quality 75) probed with that
# program's colour readers (write_probe_spec.exe dex-rewards), each frame
# shifted one way (shift_frame.py --one, into the work folder only). The counts'
# grey pixels in fixtures/dex-counts are not remade here: they are the
# daemon's core.gray_pixels@1 of the unredacted captures (write_probe_spec.exe
# dex-counts), each written as a PGM. And
# images/map-place-menu (Violet's Area Zero run frames of 2026-12-29, 1280x720:
# a river's light grey bed, and no menu) is probed into
# fixtures/cross.probes.jsonl and the two fixtures of floor-underfoot below,
# and, shifted 9 ways, into fixtures/map-place-menu.shifted.probes.jsonl
# (write_probe_spec.exe map-place-menu). And
# fixtures/summary.shifted.probes.jsonl: every frame in scenes/summary (the
# summary's info and moves pages, the moves page's menu, the remember list at
# its top and scrolled, its Yes/No and message, the forget prompt, the forget
# list and its Yes/No, the messages after, the moves page with the move
# learned, and Violet's evolution forget list and English remember Yes/No)
# shifted 9 ways and probed with write_probe_spec.exe summary (unshifted
# scenes/summary frames are probed into fixtures/scenes.probes.jsonl). And
# fixtures/remember-moves.probes.jsonl and its .shifted.probes.jsonl: the
# remaining non-summary, non-main-menu frames in images/remember-moves
# (evolution's move offer and forget-or-keep choices, Yes/No on No and Yes,
# and the nurse's menu on Cancel) probed with write_probe_spec.exe
# remember-moves, shifted as the radar's. And
# fixtures/battle-menu.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-menu (console A's battle menus over South Province (Area
# Three)'s orange sand, the two 1080p failure frames of 99.91 testing-48 and
# 49, 2026-12-06, and 640-wide run frames: Scarlet's menu in the Olive Roll
# arena and on its rainy ground, Violet's in Cortondo's gym and a field, and
# no menu over Katy's floor and the sand, and two 1080p failure frames of
# 2026-12-07: Scarlet's move menu over the sand (04.01 testing-5) and
# Violet's action menu by Klawf's road whose Run row lies over the Pokémon's
# outline (03.03 testing-3), and Scarlet's move menu in Clive's battle with
# the cursor on a move with 0 PP (05.01 testing-3), and two 1080p failure frames of
# 2026-12-14 over Area Zero's overworld, whose rows read green over blue: the
# cursor on Run (20.03 testing-2) and on Battle; PNG, each redacted to the probed
# boxes by redact_frame.py with KEEP 'sv\.battle_') probed with Battle_menu's
# and Battle_move_menu's rows and PP pills (write_probe_spec.exe battle-menu), shifted as
# the radar's. And fixtures/evolution.probes.jsonl and its
# .shifted.probes.jsonl: images/evolution (console A's captures of the Exp.
# Candy evolutions of 2026-12-05, Scarlet in Traditional Chinese and Violet in
# English, and one cyan-sky cutscene run frame upscaled from 640x360; each
# redacted to the probed boxes by redact_frame.py with KEEP 'sv\.' and saved as
# optimized JPEG quality 75) probed with the evolution scene's readers
# (write_probe_spec.exe evolution), shifted as the radar's. And
# fixtures/white-triangle.probes.jsonl and its .shifted.probes.jsonl:
# images/white-triangle (console A's Violet at the Levincia gym, 2026-12-07:
# Clavell's hide-and-seek portrait with the triangle, and the screens before
# it: Iono's stream logo and dialog, Clavell's dialog, the loading black, the
# street, the GYM TEST cards; PNG, each redacted to the probed box by
# redact_frame.py with KEEP 'sv\.white_triangle') probed with
# White_triangle's box (write_probe_spec.exe white-triangle), its template
# beside the spec, shifted as the radar's. And
# fixtures/player-arrow.probes.jsonl and its .shifted.probes.jsonl:
# images/player-arrow (console A's failure frames of 2026-12-01 to 12-08 and
# two captures of 12-08, the player's arrow at 13 angles beside the minimap's
# dot, one hidden under an icon, a field and the map app; PNG, each redacted to
# the probed boxes by redact_frame.py with KEEP 'sv\.(player_arrow|radar_north)')
# probed with Radar_north's and Player_arrow's boxes (write_probe_spec.exe
# player-arrow), the N's template beside the spec, shifted as the radar's. And
# fixtures/battle-status.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-status (console A's run frames, 640 wide, at the action menu
# of Atticus's battle, 2026-12-09: Scarlet in Traditional Chinese (05.21) and
# Violet in English (99.81), the lead poisoned at green, orange and red HP,
# and with no status or no card; PNG, each redacted to the probed boxes by
# redact_frame.py with KEEP 'sv\.battle_') probed with Battle_status's badge and Battle_hp's
# tip (write_probe_spec.exe battle-status), shifted as the radar's. And
# fixtures/battle-bag.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-bag (console A's Scarlet at Atticus's battle, 05.21 runs of
# 2026-12-09: 640-wide run frames of the battle's Bag with row 0 lit, the
# Use box on rows 0 and 2, the box fading in, Cancel chosen, and no Bag: the
# action menu, the field, the party's submenu; PNG, each redacted to the
# probed boxes by redact_frame.py with KEEP 'sv\.battle_bag')
# probed with Battle_bag's boxes (write_probe_spec.exe battle-bag), shifted
# as the radar's.
# And fixtures/overworld.shifted.probes.jsonl: every frame in scenes/overworld
# (Area Zero overworld alert-mark frames, 05.17-orthworm-chase frames, and
# overworld/stairs/bedroom frames from starter, map-tutorial and settings)
# shifted 9 ways and probed with write_probe_spec.exe overworld (unshifted
# scenes/overworld frames are probed into fixtures/scenes.probes.jsonl). And
# fixtures/main-menu.probes.jsonl and its .shifted.probes.jsonl:
# images/main-menu (Violet's main menu on console A: the cursor on the party
# column's third card, the 1080p failure frame of 05.19 testing-10 and a
# 640-wide frame of 05.18 testing-5, 2026-12-09; on the lead's card, 02.17
# testing-2, 2026-12-06; on the list's Bag after one Right, 2026-12-09; and the
# overworld with no menu: 05.18 testing-5's failure frame at night, a yellow
# sign and a yellow stripe where the party cards would be, 2026-12-06; and
# Scarlet over a Pokémon Center's yellow floor, 640 wide, the menu on the
# lead's card and shut, 01.12 testing-7 and testing-3, 2026-12-02; and
# yellow that is no card, 640 wide: the Options list's highlighted row
# (2026-11-30), sand under the lead's card (04.01 testing-5), a summary's
# Remember Moves row and a gym's yellow and red banner, 2026-12-07; and
# 640-wide run frames of 2026-12-02 to 12-09: Scarlet in Traditional Chinese
# with the menu on the lead's card, its HP bar orange (02.05 testing-10),
# over sand (04.01 testing-5) and the lead's icon over its name (99.89
# testing-3), and no menu over a sunset sky (05.01 testing-9), Violet's
# orange rocks (03.03 testing-5), a Team Star banner (05.21 testing-10) and
# the Mart's buying list (99.94 testing-5); PNG,
# each redacted to the probed boxes by redact_frame.py with KEEP
# 'sv\.(main_menu|menu_)') probed with Main_menu's, Menu_highlight's and
# Menu_rows' strips (write_probe_spec.exe main-menu), shifted as the radar's.
# And fixtures/main_menu.shifted.probes.jsonl: every frame in scenes/main_menu
# (the whole Main Menu frames from settings, starter and remember-moves)
# shifted 9 ways and probed with write_probe_spec.exe main_menu (unshifted
# scenes/main_menu frames are probed into fixtures/scenes.probes.jsonl).
# And fixtures/wild-ball.probes.jsonl and its .shifted.probes.jsonl:
# images/wild-ball (console A's 1080p failure frames of 2026-12-01 to 12-09:
# wild-* are wild battles' action menus, Scarlet in Traditional Chinese and
# Violet in English, day, dusk and night, over grass, forest, rock, sand and
# the player's own Pokémon; the others are a trainer's, Katy's, two Titans'
# and the academy's double battle menus, move lists in a wild and a Team Star
# battle, a move's effect in Nemona's battle, the Bag and an evolution from
# the Pokédex rewards captures of 2026-12-05, three overworlds and a dialog;
# PNG, each redacted to the probed box by redact_frame.py with KEEP
# 'sv\.wild_ball_button') probed with Wild_ball_button's search
# (write_probe_spec.exe wild-ball), the X's template beside the spec, shifted
# as the radar's.
# And fixtures/battle-bag-icons.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-bag-icons (console A's Scarlet battle Bag in Traditional
# Chinese, 640-wide run frames of 2026-12-09; Violet's overworld Bag in
# English, a 640-wide frame of 2026-12-09; both games' overworld Bag, 1080p
# captures of 2026-12-05, Medicine and Other Items; Violet's Medicine pocket
# with an Antidote, 640-wide battle frames and 1080p overworld captures of
# 2026-12-09; PNG, each redacted by
# redact_frame.py with KEEP 'sv\.battle_bag') probed with Battle_bag's boxes
# and Battle_bag_icons' cells (write_probe_spec.exe battle-bag-icons), shifted
# as the radar's.
#
# And fixtures/battle-hp.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-hp (console A's 1080p action menus: Scarlet in Traditional
# Chinese in Kofu's battle, 07.07 of 2026-12-09, at 136, 96, 88, 48 and 28 of
# 136 HP and the dialog after it, and failure frames of 2026-12-03 to 12-07 at
# 9/38, 81/108, 122/130 and 126/126, each named by the HP its digits show; PNG,
# each redacted to the probed box by redact_frame.py with KEEP
# 'sv\.battle_hp_bar') probed with Battle_hp's bar (write_probe_spec.exe
# battle-hp), shifted as the radar's. And
# fixtures/battle-hp-double.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-hp-double (console A's 640-wide run frames of Ryme's double
# at the action menu, 10.03 testing runs of 2026-12-10, both cards' HP read
# off their digits and named in the file, one with the left side fainted and
# one with the right card empty; PNG, each redacted to the probed boxes by
# redact_frame.py with KEEP 'sv\.battle_hp') probed with both cards' bars
# (write_probe_spec.exe battle-hp-double), shifted as the radar's. And
# fixtures/battle-bag-party.probes.jsonl and its .shifted.probes.jsonl:
# images/battle-bag-party (console A's 640-wide run frames of 2026-12-09 and
# 12-10, Scarlet and Violet: the Bag's party column with its cursor on row 0
# as a heal asks "Which Pokémon", and frames with no cursor: the Bag's list,
# its Use box, the prompt fading in, the field and the action menu; PNG, each
# redacted to the probed boxes by redact_frame.py with KEEP 'sv\.battle_bag')
# probed with Battle_bag's boxes and its party cursor
# (write_probe_spec.exe battle-bag-party), shifted as the radar's.
#
# And fixtures/mart.probes.jsonl and its .shifted.probes.jsonl: images/mart
# (console A's Violet at the Area Three Pokécenter's Mart, 2026-12-09: the
# clerk's menu, the buying list with its quantity box and pay prompt, the
# screens around them, a Star barrage and its bell's Yes/No prompt upscaled
# from 640x360; PNG, each redacted to the probed boxes by
# redact_frame.py with KEEP 'sv\.mart') probed with Mart_screens' boxes
# (write_probe_spec.exe mart), shifted as the radar's. And
# fixtures/talk-menu.probes.jsonl and its .shifted.probes.jsonl:
# images/talk-menu (console A's Scarlet in Traditional Chinese at the
# Glaseado Gym test's staff after a lost Snow Slope Run, 2026-12-11: the
# staff's menu with its cursor on the top row, the post-run talk's lines (one
# mid-fade), the overworld beside the staff and the question before the menu;
# PNG, each redacted to the probed boxes by redact_frame.py with KEEP
# 'sv\.talk_menu') probed with Talk_menu's rows (write_probe_spec.exe
# talk-menu), shifted as the radar's.
#
# And fixtures/next-pokemon-prompt.probes.jsonl and its .shifted.probes.jsonl:
# images/next-pokemon-prompt (console A's run frames of 2026-12-03 to 12-10:
# the faint prompt of two wild battles in Traditional Chinese, each at 1080p
# from its run's failure.png and twice 640 wide; the trainer's switch prompt
# with either row lit, Scarlet in English and Traditional Chinese and Violet
# in English, 640 wide; and screens that are not the prompt: the battle menu,
# the moments before the prompt, a snowy overworld, a meal's servings menu,
# the Pokémon Center's list, the save prompt's Yes/No at 1080p, a yellow wall,
# an explosion, a flame, a Star barrage and a trainer's intro; PNG, each
# redacted to the probed boxes by redact_frame.py with KEEP
# 'sv\.next_pokemon_prompt') probed with Next_pokemon_prompt's strips
# (write_probe_spec.exe next-pokemon-prompt), shifted as the radar's. And
# fixtures/dialog-box.probes.jsonl and its .shifted.probes.jsonl:
# images/dialog-box (console A's run frames of 2026-12-08 to 12-10: a
# person's grey box printing and finished, in English and Traditional
# Chinese, and bright blue-white ground under the band: Montenevera's snow,
# one frame the 1080p failure.png of the run that read it as a box, and a
# stage floor; 640 wide but that one; PNG, each redacted to the probed boxes
# by redact_frame.py with KEEP 'sv\.dialog'; and whole frames of Area Zero,
# JPEG at 1280x720: boxes, and an Altaria that fills the band) probed with Dialog_box
# (write_probe_spec.exe dialog-box), shifted as the radar's. And
# fixtures/destination-marker.probes.jsonl and its .shifted.probes.jsonl:
# images/minimap-destination-marker (console A's and B's run frames of
# 2026-12-05 to 12-10 with the destination marker or the story's objective
# marker on the minimap: five 1080p failure.png, four 640-wide frames; PNG,
# each redacted to the probed box by redact_frame.py with KEEP
# 'sv\.minimap_destination') probed with Minimap_destination_marker
# (write_probe_spec.exe destination-marker), the two templates beside the
# spec, shifted as the radar's. And fixtures/battle-move-pp.probes.jsonl and
# its .shifted.probes.jsonl: images/battle-move-pp (console A's run frames of
# 2026-12-03 to 12-11: move menus, Scarlet in Traditional Chinese at 1080p on
# a court and Violet in English, at 1080p on a plain and 640 wide on grass,
# Iono's stage, Montenevera's gym and Ryme's double, the cursor on slots 0 to
# 2 and on a move with no PP; action menus with the cursor on Battle, four at
# 1080p from failure.png or a capture (Ryme's double, the Olive Roll arena, a
# Team Star base, a field at night), and Ryme's target screen; PNG, each
# redacted to the probed boxes by redact_frame.py with KEEP 'sv\.battle_')
# probed with Battle_menu's and Battle_move_menu's rows and PP pills
# (write_probe_spec.exe battle-menu), shifted as the radar's.
# And fixtures/overworld-pokemon.probes.jsonl and its .shifted.probes.jsonl:
# images/overworld-pokemon (console A's hand drive across Area Zero's overworld to
# Station 1, Scarlet, 2026-12-14, padbridge frames scaled to 960x540, JPEG
# quality 90: ten with the herd's Pokemon in view, thirteen with none)
# probed with Overworld_pokemon's probe (write_probe_spec.exe overworld-pokemon),
# shifted as the radar's.
# And fixtures/cave-pokemon.probes.jsonl and its .shifted.probes.jsonl:
# images/cave-pokemon (console A's walks through Area Zero's cave, Scarlet,
# 2026-12-28, kept frames at 1280x720, and four smaller, older frames) probed
# with Standout_cave's probe (write_probe_spec.exe cave-pokemon), shifted as the
# radar's.
# fixtures/battle-move-pp-wire.probes.jsonl is not remade here: it holds
# readings console A's daemon measured in Ryme's double (10.03 testing-4 to
# 19, 2026-12-10), cut from the runs' wire logs, each frame's battle-menu
# probes: the 30 move menus (cursor on slot 0, 2 or 3) whose pills 2 and 3
# are least textured and the 30 action menus whose are most.
# And fixtures/battle-blackout.probes.jsonl and
# its .shifted.probes.jsonl: images/battle-blackout (console A's run frames
# of 2026-12-06 to 12-10, 640 wide: the loss's line on black, printing and
# finished, in English and Traditional Chinese, and what is no loss: the
# battle, its fade, black with and without the Center's compass, the nurse at
# the Center, a won battle's banner and talk; PNG, each redacted to the probed
# boxes by redact_frame.py with KEEP
# 'sv\.(battle_party_menu|battle_menu|dialog)') probed with Battle_blackout's
# boxes (write_probe_spec.exe blackout), shifted as the radar's. The actions'
# test_battle_blackout reads them. And fixtures/gym-icon.probes.jsonl and its
# .shifted.probes.jsonl: images/minimap-gym-icon (1080p failure.png of console
# A's 09.09 and 11.01 Glaseado runs of 2026-12-10 and 12-11 with the Gym's icon
# on the minimap, and what must not read: Ice and Water Tera raid crystals on a
# minimap, a battle's opening flash, a 640-wide scene flash; PNG, each
# redacted to the probed box by redact_frame.py with KEEP 'sv\.minimap_gym')
# with images/minimap-destination-marker's frames, probed with
# Minimap_gym_icon (write_probe_spec.exe gym-icon), the template beside the
# spec, shifted as the radar's. The template is gym-se-near.png's crop at
# (1765, 921), 33x34.
# And fixtures/esp-training.probes.jsonl and its .shifted.probes.jsonl:
# images/esp-training (console A's Scarlet in Traditional Chinese, the
# Alfornada Gym test's ESP training of 2026-12-12, 640-wide run frames: three
# of each emotion, one with its answer pressed, and nine others: the
# overworld, three dialogs, two battle frames, the test's title card, black
# and a dark fade; PNG, each redacted to the probed boxes by redact_frame.py
# with KEEP 'sv\.esp') probed with Esp_training_screen's boxes
# (write_probe_spec.exe esp-training), shifted as the radar's.
# And fixtures/objective-marker.probes.jsonl and its .shifted.probes.jsonl:
# images/minimap-objective-marker (console A's 16.0x Great Tusk and 17.0x Dondozo
# Titan runs of 2026-12-12 and 12-13: 1080p failure.png with the objective's
# hexagon on the minimap, the hexagon shrunk at the rim and the destination
# flag alone over sand and sea; 640-wide run frames with the hexagon or the
# flag alone; PNG, each redacted to the
# probed box by redact_frame.py with KEEP 'sv\.minimap_objective') with
# images/minimap-destination-marker's and images/minimap-gym-icon's frames,
# probed with Minimap_objective_marker (write_probe_spec.exe objective-marker), the
# template beside the spec, shifted as the radar's.
# And fixtures/box-screen.probes.jsonl and its .shifted.probes.jsonl:
# images/box-screen (console A's team move between Violet in English and
# Scarlet in Traditional Chinese, 2026-12-13, 1080p: the box screen with its
# cursor on party cards and box slots, carrying a Pokémon, a Pokémon's action
# menu open, a name's tooltip, boxes 1 and 32, a team scattered over
# Scarlet's box 1 carried card by card; box_deposit's failure frame (Scarlet,
# box 31, Skeledirge carried over Annihilape in cell 0,0); and screens that
# are not it:
# the main menu, the close-software dialog, Pokémon HOME's menu and boxes,
# Scarlet's title; PNG, each redacted to the probed boxes by redact_frame.py
# with KEEP 'sv\.box_screen' and --pattern-busy
# 'sv\.box_screen_(party|cell)\d+_body') probed with Box_screen's boxes
# (write_probe_spec.exe box-screen), shifted as the radar's.
# And fixtures/corridor.probes.jsonl and its .shifted.probes.jsonl:
# images/minimap-corridor (console A's Scarlet 19.03 valley rides and walks of
# 2026-12-13, testing-11 and -12, 640-wide run frames: the player left, right
# and on the centre line of the valley's green band, and the main menu and a
# wild battle's start, which hide the minimap; PNG, each redacted to the probed
# rows by redact_frame.py with KEEP 'sv\.minimap_corridor') probed with
# Minimap_corridor's rows (write_probe_spec.exe corridor), shifted as the
# radar's.
# And fixtures/academy-place-list.probes.jsonl and its .shifted.probes.jsonl:
# images/academy-place-list (console A's Scarlet in Traditional Chinese at
# the Academy dorm room's door, 2026-12-14: the place list with 操場
# highlighted on two rows of the scrolled list, by hand at 1080p and in two
# 640-wide run frames, and with six other places highlighted: the entrance
# hall, the art room (whose description starts as 操場's), the principal's
# office, the infirmary and 1-D either side of 操場, and the dorm room; PNG,
# each redacted to the probed boxes by redact_frame.py with KEEP
# 'sv\.academy_place_list'), with images/talk-menu's, images/dialog-box's,
# images/main-menu's and images/box-screen's frames as screens that are not
# the list, probed with Academy_place_list (write_probe_spec.exe
# academy-place-list: 操場's search and 校長室's under its own id), the
# templates beside the spec, shifted as the radar's. And
# fixtures/academy-place-list-violet.probes.jsonl and its
# .shifted.probes.jsonl: images/academy-place-list-violet (console A's Violet
# in English at the same door, 2026-12-15, the list purple: Schoolyard
# highlighted, and the Entrance Hall, the Staff Room, the Director's Office,
# the Nurse's Office and Classroom 1-A; by hand at 1080p, redacted the same
# way) with the same four folders of other screens, probed with the two
# English descriptions (write_probe_spec.exe academy-place-list-violet).
# And fixtures/curious-mark.probes.jsonl and its .shifted.probes.jsonl:
# images/curious-mark (console A's Scarlet in Area Zero's overworld, run frames
# of 2026-12-15 and 16 at 960x540 as the runs saved them: fifteen with a "?"
# over a wild Pokémon, sixteen with none) probed with Curious_mark's probe
# (write_probe_spec.exe curious-mark), shifted as the radar's; and
# fixtures/curious-mark.alert-mark.probes.jsonl: scenes/overworld's Area Zero
# overworld frames (alert-* and none-*) probed with the same probe.
# And fixtures/item-beam.probes.jsonl and its .shifted.probes.jsonl:
# images/item-beam (console A's Scarlet in Area Zero, 2026-12-15, 1080p, JPEG
# quality 75: near beams by the waypoint's rock, far beams from a hand drive,
# frames with none) probed with Item_beam's probe (write_probe_spec.exe
# item-beam), shifted as the radar's; and fixtures/item-beam.others.probes.jsonl:
# scenes/overworld's Area Zero overworld frames (alert-* and none-*) and
# images/overworld-pokemon with the same probe.
# And fixtures/cross.probes.jsonl, the cross-reader negatives' sample: the
# images cross_sample.txt lists (every whole frame under images/, one that
# dev/reader_fixtures/redact_frame.py has not greyed outside a reader's boxes)
# probed with every reader's probes (write_cross_probe_spec.exe ROOT), the
# templates read from the repo by path; PROBE_IMAGES must be absolute. A new
# whole frame is added to cross_sample.txt, a new reader to
# sv_cross_readers.ml, and what the test then reports is listed in
# test_cross_reader_negatives.ml as a true overlap or a known defect.
#
#   sh games/pokemon/sv/readers/test/regen_fixture.sh   (from src/)
#
# And fixtures/home-tile.probes.jsonl and its .shifted.probes.jsonl:
# images/home-tile (HOME in English and in Traditional Chinese, 2026-12-17,
# 1080p and 640x360 (640-*), each greyed outside y 264 to 496 of
# 1080: the cursor's strip and the tiles' art) probed with the HOME reader's and
# Home_tile's probes (write_probe_spec.exe home-tile), the art templates copied
# from assets/new-game beside the spec, shifted as the radar's.
#
# And fixtures/walkable-ground.probes.jsonl and its .shifted.probes.jsonl:
# images/walkable-ground (console A's Area Zero overworld frames, Scarlet and
# Violet, 640x360: open grass, shaded slope, sunlit meadow, rock trail, and
# rock walls, boulders, and cliffs ahead/to the sides; and the cave past
# Station 3, no grass in view; and dark grass as a scene fades in) probed with
# Walkable_ground's probes (write_probe_spec.exe walkable-ground), shifted as
# the radar's.
#
# And fixtures/standout-pokemon.probes.jsonl and its .shifted.probes.jsonl:
# images/standout-pokemon (console A's Area Zero runs of 2026-12-22 to 31 and
# hand drives of 2026-12-14: wild Pokémon in shade and sun, and companions,
# trees, flowers, sparkles and station walls) probed with Standout_pokemon's
# probe (write_probe_spec.exe standout-pokemon), the same way.
# And fixtures/grass-edge.probes.jsonl and its .shifted.probes.jsonl: the
# pictures listed below (the other readers' whole frames of Area Zero, menus, a
# dialog and battles, and images/grass-edge: a shaded cliff, a battle menu and
# Research Station 2 from two places in Area Zero) probed with Grass_edge's
# line_probes (write_probe_spec.exe grass-edge), the same way.
# And fixtures/station-huts.probes.jsonl and its .shifted.probes.jsonl: the
# pictures listed below (the other readers' whole frames, and
# images/station-huts: the huts of Research Stations 2 and 3, also with a near
# rock before their lawn, a pale cliff foot, pale cliff behind a fence, rocks,
# boulders and mist, in Area Zero runs of 2026-12-26 to 2026-12-31) probed twice:
# for the edge of the grass, then with Station_huts's probe near the edge found
# in that picture (write_probe_spec.exe station-huts [RESULTS IMAGE]), shifted
# the same way.
# And fixtures/grass-ahead.probes.jsonl and its .shifted.probes.jsonl:
# images/grass-ahead (Violet's Area Zero run frames of 2026-12-27, 1280x720:
# grass, gravel and rock) and the pictures listed below probed with
# Grass_ahead's probes (write_probe_spec.exe grass-ahead), the same way.
# And fixtures/lawn-edge.probes.jsonl: images/lawn-edge (Violet's Area Zero run
# frames of 2026-12-26 to 2026-12-29, 1280x720: the lawn after the first bend)
# probed with Lawn_edge's probes (write_probe_spec.exe lawn-edge); three of them
# in shifted colours, .shifted.probes.jsonl.
# And fixtures/lone-tree.probes.jsonl and its .shifted.probes.jsonl:
# images/lone-tree (Violet's Area Zero run frames of 2026-12-27, 2026-12-28 and
# 2026-12-30, 1280x720: one tree far and near, and lawn beyond a river) and the pictures listed below probed with
# Lone_tree's probes (write_probe_spec.exe lone-tree), the same way.
# And fixtures/bare-patch.probes.jsonl and its .shifted.probes.jsonl:
# images/bare-patch (Violet's Area Zero run frames of 2026-12-27 and 2026-12-28,
# 1280x720: the dip at the lawn's end) and the pictures listed below probed with
# Bare_patch's probes (write_probe_spec.exe bare-patch), the same way.
# And fixtures/floor-underfoot.probes.jsonl and its .shifted.probes.jsonl:
# images/floor-underfoot (both consoles' Area Zero run frames of 2026-12-27 to
# 2026-12-29, 1280x720: grass, gravel, a river's bed, a boulder's face, the cave
# and the stations) and the pictures listed below probed with Floor_underfoot's probes
# (write_probe_spec.exe floor-underfoot), the same way.
# And fixtures/alert-mark-shade.probes.jsonl and its .shifted.probes.jsonl:
# images/alert-mark-shade (console A's and Violet's Area Zero run frames of
# 2026-12-15 to 2026-12-23, 640x360: a "!" in the shade or against dark rock,
# and the player's red pack and Penny's red hair in the cave) probed with
# Alert_mark's probe (write_probe_spec.exe alert-mark), shifted as the radar's.
#
# PROBE_IMAGES: the daemon's tool (default ../daemon/build/probe_images).
set -eu
here=games/pokemon/sv/readers/test
tool=${PROBE_IMAGES:-../daemon/build/probe_images}
shift_python=${SHIFT_PYTHON:-python3}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
dune build "./$here/write_probe_spec.exe"
mkdir -p "$here/fixtures"

ng="$work/new-game"
mkdir -p "$ng"
cp games/pokemon/sv/assets/new-game/*.png "$ng"
cp "$here"/images/new-game/*.jpg "$ng"
for tag in en zh-Hant; do
  "_build/default/$here/write_probe_spec.exe" "$tag" > "$ng/spec.json"
  (cd "$ng" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
    > "$here/fixtures/new-game.$tag.probes.jsonl"
done

op="$work/options"
mkdir -p "$op/shifted"
for lang in en zh-Hant; do
  for f in "games/pokemon/sv/assets/options/$lang"/*.png; do
    cp "$f" "$op/shifted/$lang-$(basename "$f")"
  done
done
"_build/default/$here/write_probe_spec.exe" options > "$op/shifted/spec.json"
(cd "$here/scenes/options" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$op/shifted" $(ls *.jpg))
(cd "$op/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/options.shifted.probes.jsonl"

mt="$work/map-tutorial"
mkdir -p "$mt/shifted"
for dir in "$mt" "$mt/shifted"; do
  cp games/pokemon/sv/assets/map/*.png games/pokemon/sv/assets/map/en/*.png \
    games/pokemon/sv/assets/dialog/*.png "$dir"
  "_build/default/$here/write_probe_spec.exe" map-tutorial > "$dir/spec.json"
done
cp "$here"/images/map-tutorial/*.jpg "$mt"
(cd "$mt" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/map-tutorial.probes.jsonl"
(cd "$here/images/map-tutorial" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mt/shifted" $(ls *.jpg))
(cd "$mt/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/map-tutorial.shifted.probes.jsonl"

ma="$work/map_app"
mkdir -p "$ma/shifted"
cp games/pokemon/sv/assets/map/exit.png "$ma/shifted"
cp games/pokemon/sv/assets/map/en/rotate-hint.png "$ma/shifted/rotate-hint-en.png"
cp games/pokemon/sv/assets/map/zh-Hant/rotate-hint.png "$ma/shifted/rotate-hint-zh-Hant.png"
cp games/pokemon/sv/assets/templates/pokecenter_icon.png "$ma/shifted"
cp games/pokemon/sv/assets/templates/fast_travel_icon.png "$ma/shifted"
"_build/default/$here/write_probe_spec.exe" map-app > "$ma/shifted/spec.json"
(cd "$here/scenes/map_app" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ma/shifted" $(ls *.jpg))
(cd "$ma/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/map_app.shifted.probes.jsonl"

sr="$work/starter"
mkdir -p "$sr/shifted"
for dir in "$sr" "$sr/shifted"; do
  "_build/default/$here/write_probe_spec.exe" starter > "$dir/spec.json"
done
cp "$here"/images/starter/*.jpg "$sr"
(cd "$sr" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/starter.probes.jsonl"
(cd "$here/images/starter" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$sr/shifted" $(ls *.jpg))
(cd "$sr/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/starter.shifted.probes.jsonl"

rd="$work/radar"
mkdir -p "$rd/shifted"
for dir in "$rd" "$rd/shifted"; do
  cp games/pokemon/sv/assets/templates/direction_north.png "$dir"
  "_build/default/$here/write_probe_spec.exe" radar > "$dir/spec.json"
done
cp "$here"/images/radar/*.jpg "$rd"
(cd "$rd" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/radar.probes.jsonl"
(cd "$here/images/radar" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$rd/shifted" $(ls *.jpg))
(cd "$rd/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/radar.shifted.probes.jsonl"

rf="$work/ride"
mkdir -p "$rf/shifted"
for dir in "$rf" "$rf/shifted"; do
  "_build/default/$here/write_probe_spec.exe" ride > "$dir/spec.json"
done
cp "$here"/images/ride/*.png "$here/scenes/map_app/clear-destination-zh-Hant.jpg" "$rf"
(cd "$rf" && "$tool" --spec spec.json --viewport native $(ls *.png *.jpg)) \
  > "$here/fixtures/ride.probes.jsonl"
(cd "$rf" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$rf/shifted" $(ls *.png *.jpg))
(cd "$rf/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png */*.jpg)) \
  > "$here/fixtures/ride.shifted.probes.jsonl"

dr="$work/dex-rewards"
mkdir -p "$dr/shifted"
for dir in "$dr" "$dr/shifted"; do
  "_build/default/$here/write_probe_spec.exe" dex-rewards > "$dir/spec.json"
done
cp "$here"/images/dex-rewards/*.jpg "$dr"
(cd "$dr" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/dex-rewards.probes.jsonl"
(cd "$here/images/dex-rewards" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  --one "$dr/shifted" $(ls *.jpg))
(cd "$dr/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/dex-rewards.shifted.probes.jsonl"

# fixtures/pokecenter-icons-wire.probes.jsonl is not remade here: it holds
# the readings console A's daemon took live at a fly's first snap read (12.01,
# 11.01, 11.03 and 10.01 runs of 2026-12-10 and 12-11), cut from the runs' wire
# logs, as test_map_pokecenter_icons.ml lists them.

sm="$work/summary"
mkdir -p "$sm/shifted"
"_build/default/$here/write_probe_spec.exe" summary > "$sm/shifted/spec.json"
(cd "$here/scenes/summary" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$sm/shifted" $(ls *.jpg))
(cd "$sm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/summary.shifted.probes.jsonl"

rm_dir="$work/remember-moves"
mkdir -p "$rm_dir/shifted"
for dir in "$rm_dir" "$rm_dir/shifted"; do
  "_build/default/$here/write_probe_spec.exe" remember-moves > "$dir/spec.json"
done
cp "$here"/images/remember-moves/*.jpg "$rm_dir"
(cd "$rm_dir" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/remember-moves.probes.jsonl"
(cd "$here/images/remember-moves" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$rm_dir/shifted" $(ls *.jpg))
(cd "$rm_dir/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/remember-moves.shifted.probes.jsonl"

bm="$work/battle-menu"
mkdir -p "$bm/shifted"
for dir in "$bm" "$bm/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-menu > "$dir/spec.json"
done
cp "$here"/images/battle-menu/*.png "$bm"
(cd "$bm" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-menu.probes.jsonl"
(cd "$here/images/battle-menu" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bm/shifted" $(ls *.png))
(cd "$bm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-menu.shifted.probes.jsonl"

mp="$work/overworld-pokemon"
mkdir -p "$mp/shifted"
for dir in "$mp" "$mp/shifted"; do
  "_build/default/$here/write_probe_spec.exe" overworld-pokemon > "$dir/spec.json"
done
cp "$here"/images/overworld-pokemon/*.jpg "$mp"
(cd "$mp" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/overworld-pokemon.probes.jsonl"
(cd "$here/images/overworld-pokemon" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mp/shifted" $(ls *.jpg))
(cd "$mp/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/overworld-pokemon.shifted.probes.jsonl"

cp_dir="$work/cave-pokemon"
mkdir -p "$cp_dir/shifted"
for dir in "$cp_dir" "$cp_dir/shifted"; do
  "_build/default/$here/write_probe_spec.exe" cave-pokemon > "$dir/spec.json"
done
cp "$here"/images/cave-pokemon/*.jpg "$cp_dir"
(cd "$cp_dir" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/cave-pokemon.probes.jsonl"
(cd "$here/images/cave-pokemon" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$cp_dir/shifted" $(ls *.jpg))
(cd "$cp_dir/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/cave-pokemon.shifted.probes.jsonl"

sp_dir="$work/standout-pokemon"
mkdir -p "$sp_dir/shifted"
for dir in "$sp_dir" "$sp_dir/shifted"; do
  "_build/default/$here/write_probe_spec.exe" standout-pokemon > "$dir/spec.json"
done
cp "$here"/images/standout-pokemon/*.jpg "$sp_dir"
(cd "$sp_dir" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/standout-pokemon.probes.jsonl"
(cd "$here/images/standout-pokemon" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$sp_dir/shifted" $(ls *.jpg))
(cd "$sp_dir/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/standout-pokemon.shifted.probes.jsonl"

am_dir="$work/alert-mark-shade"
mkdir -p "$am_dir/shifted"
for dir in "$am_dir" "$am_dir/shifted"; do
  "_build/default/$here/write_probe_spec.exe" alert-mark > "$dir/spec.json"
done
cp "$here"/images/alert-mark-shade/*.jpg "$am_dir"
(cd "$am_dir" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/alert-mark-shade.probes.jsonl"
(cd "$here/images/alert-mark-shade" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$am_dir/shifted" $(ls *.jpg))
(cd "$am_dir/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/alert-mark-shade.shifted.probes.jsonl"

wg_dir="$work/walkable-ground"
mkdir -p "$wg_dir/shifted"
for dir in "$wg_dir" "$wg_dir/shifted"; do
  "_build/default/$here/write_probe_spec.exe" walkable-ground > "$dir/spec.json"
done
cp "$here"/images/walkable-ground/*.jpg "$wg_dir"
(cd "$wg_dir" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/walkable-ground.probes.jsonl"
(cd "$here/images/walkable-ground" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$wg_dir/shifted" $(ls *.jpg))
(cd "$wg_dir/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/walkable-ground.shifted.probes.jsonl"

ge_dir="$work/grass-edge"
mkdir -p "$ge_dir/shifted"
"_build/default/$here/write_probe_spec.exe" grass-edge > "$ge_dir/spec.json"
ge_images="
  images/curious-mark/none-battle-hp.jpg
  images/curious-mark/q-cliff-grey.jpg
  images/curious-mark/q-dark-rock.jpg
  images/grass-edge/battle-menu.jpg
  images/grass-edge/shaded-cliff.jpg
  images/grass-edge/station-2-from-lawn.jpg
  images/grass-edge/station-2-from-terrace.jpg
  images/map-tutorial/clavell-outside-printing.jpg
  images/remember-moves/nurse-menu-cancel.jpg
  images/standout-pokemon/girafarig-low-in-sun.jpg
  images/standout-pokemon/none-river.jpg
  images/standout-pokemon/none-station-door-from-lawn.jpg
  images/standout-pokemon/none-station-hall.jpg
  images/standout-pokemon/none-white-flowers.jpg
  images/standout-pokemon/raichu-downhill.jpg
  images/standout-pokemon/raichu-far-shade.jpg
  images/standout-pokemon/two-venomoths-by-waterfall.jpg
  images/standout-pokemon/venomoth-and-arven-leaping.jpg
  images/standout-pokemon/venomoth-and-chansey.jpg
  images/standout-pokemon/venomoth-before-station.jpg
  images/walkable-ground/cave-wall-ahead.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
  images/walkable-ground/violet-level-meadow.jpg
  scenes/main_menu/auto-heal-card-page-2.jpg
  scenes/map_app/at-sea-small.jpg
  scenes/options/autosave-on-zh-Hant.jpg
  scenes/overworld/none-run-pack-arm-up.jpg
  scenes/summary/evolution-forget-list.jpg
"
(cd "$here" && "$tool" --spec "$ge_dir/spec.json" --viewport native $ge_images) \
  > "$here/fixtures/grass-edge.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ge_dir/shifted" $ge_images)
(cd "$ge_dir/shifted" && "$tool" --spec "$ge_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/grass-edge.shifted.probes.jsonl"

sh_dir="$work/station-huts"
mkdir -p "$sh_dir/shifted"
write_spec="$PWD/_build/default/$here/write_probe_spec.exe"
"$write_spec" station-huts > "$sh_dir/edge.json"
sh_images="
  images/curious-mark/q-cliff-grey.jpg
  images/curious-mark/q-dark-rock.jpg
  images/grass-edge/battle-menu.jpg
  images/grass-edge/shaded-cliff.jpg
  images/grass-edge/station-2-from-lawn.jpg
  images/grass-edge/station-2-from-terrace.jpg
  images/remember-moves/nurse-menu-cancel.jpg
  images/standout-pokemon/girafarig-low-in-sun.jpg
  images/standout-pokemon/none-nemona-near-shoes.jpg
  images/standout-pokemon/none-river.jpg
  images/standout-pokemon/none-station-door-from-lawn.jpg
  images/standout-pokemon/none-station-wall-from-lawn.jpg
  images/standout-pokemon/none-white-flowers.jpg
  images/standout-pokemon/raichu-downhill.jpg
  images/standout-pokemon/raichu-far-shade.jpg
  images/standout-pokemon/two-venomoths-by-waterfall.jpg
  images/standout-pokemon/venomoth-and-arven-leaping.jpg
  images/standout-pokemon/venomoth-and-chansey.jpg
  images/standout-pokemon/venomoth-before-station.jpg
  images/station-huts/at-cliff-foot.jpg
  images/station-huts/beside-tree.jpg
  images/station-huts/close-from-below.jpg
  images/station-huts/far-over-dark-ridge.jpg
  images/station-huts/none-boulder-and-bush.jpg
  images/station-huts/none-boulders-by-waterfall.jpg
  images/station-huts/none-cliff-behind-fence.jpg
  images/station-huts/none-cliff-close-behind-fence.jpg
  images/station-huts/none-pale-cliff-foot.jpg
  images/station-huts/none-rocks-across-river.jpg
  images/station-huts/none-shaded-cliff-over-lawn.jpg
  images/station-huts/none-waterfall-mist.jpg
  images/station-huts/over-shaded-lawn.jpg
  images/station-huts/rock-beside-lawn-before-huts.jpg
  images/station-huts/rock-hides-lawn-before-huts.jpg
  images/station-huts/station-2-near.jpg
  images/station-huts/station-2-over-sunlit-lawn.jpg
  images/station-huts/station-3-past-the-tree.jpg
  images/walkable-ground/boulder-center.jpg
  images/walkable-ground/cave-wall-ahead.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/river-rock-wall.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
  images/walkable-ground/violet-level-meadow.jpg
  scenes/overworld/none-run-pack-arm-up.jpg
"
# In the current folder: each image's edge first, then all its probes.
probe_huts() {
  "$tool" --spec "$sh_dir/edge.json" --viewport native "$@" > "$sh_dir/edges.jsonl"
  for image in "$@"; do
    "$write_spec" station-huts "$sh_dir/edges.jsonl" "$image" > "$sh_dir/spec.json"
    "$tool" --spec "$sh_dir/spec.json" --viewport native "$image"
  done
}
(cd "$here" && probe_huts $sh_images) > "$here/fixtures/station-huts.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$sh_dir/shifted" $sh_images)
(cd "$sh_dir/shifted" && probe_huts $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/station-huts.shifted.probes.jsonl"

ga_dir="$work/grass-ahead"
mkdir -p "$ga_dir/shifted"
"_build/default/$here/write_probe_spec.exe" grass-ahead > "$ga_dir/spec.json"
ga_images="
  $(cd "$here" && ls images/grass-ahead/*.jpg)
  images/grass-edge/shaded-cliff.jpg
  images/standout-pokemon/none-river.jpg
  images/standout-pokemon/none-station-hall.jpg
  images/standout-pokemon/none-white-flowers.jpg
  images/standout-pokemon/raichu-downhill.jpg
  images/standout-pokemon/raichu-far-shade.jpg
  images/walkable-ground/cave-wall-ahead.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
  images/walkable-ground/violet-level-meadow.jpg
"
(cd "$here" && "$tool" --spec "$ga_dir/spec.json" --viewport native $ga_images) \
  > "$here/fixtures/grass-ahead.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ga_dir/shifted" $ga_images)
(cd "$ga_dir/shifted" && "$tool" --spec "$ga_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/grass-ahead.shifted.probes.jsonl"

bg_dir="$work/beyond-grass"
mkdir -p "$bg_dir/shifted"
"_build/default/$here/write_probe_spec.exe" beyond-grass > "$bg_dir/spec.json"
bg_images="
  $(cd "$here" && ls images/beyond-grass/*.jpg)
  images/floor-underfoot/grass-in-shade-subtitles.jpg
  images/grass-ahead/river-ahead.jpg
  images/grass-ahead/slope-in-shade.jpg
  images/lone-tree/far-from-riverbank.jpg
  images/standout-pokemon/girafarig-downhill.jpg
  images/standout-pokemon/none-white-flowers.jpg
  images/standout-pokemon/venomoth-before-shaded-rock.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
"
(cd "$here" && "$tool" --spec "$bg_dir/spec.json" --viewport native $bg_images) \
  > "$here/fixtures/beyond-grass.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bg_dir/shifted" $bg_images)
(cd "$bg_dir/shifted" && "$tool" --spec "$bg_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/beyond-grass.shifted.probes.jsonl"

bp_dir="$work/bare-patch"
mkdir -p "$bp_dir/shifted"
"_build/default/$here/write_probe_spec.exe" bare-patch > "$bp_dir/spec.json"
bp_images="
  $(cd "$here" && ls images/bare-patch/*.jpg)
  images/floor-underfoot/boulder-face.jpg
  images/floor-underfoot/river-bed-sunlit-bank.jpg
  images/grass-ahead/lawn-below-ramp.jpg
  images/grass-ahead/river-ahead.jpg
  images/grass-ahead/rocky-ramp.jpg
  images/lone-tree/whole-tree-ahead.jpg
  images/overworld-pokemon/girafarig-at-edge.jpg
  images/overworld-pokemon/girafarig-straight-ahead.jpg
  images/overworld-pokemon/none-boulder-shoulder.jpg
  images/overworld-pokemon/none-stream-subtitle.jpg
  images/standout-pokemon/girafarig-by-arven.jpg
  images/standout-pokemon/girafarig-low-in-sun.jpg
  images/standout-pokemon/raichu-before-rock.jpg
  images/standout-pokemon/talonflame-by-nemona.jpg
  images/standout-pokemon/venomoth-and-arven-leaping.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/river-rock-wall.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
  images/walkable-ground/violet-level-meadow.jpg
"
(cd "$here" && "$tool" --spec "$bp_dir/spec.json" --viewport native $bp_images) \
  > "$here/fixtures/bare-patch.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bp_dir/shifted" $bp_images)
(cd "$bp_dir/shifted" && "$tool" --spec "$bp_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/bare-patch.shifted.probes.jsonl"

le_dir="$work/lawn-edge"
mkdir -p "$le_dir/shifted"
"_build/default/$here/write_probe_spec.exe" lawn-edge > "$le_dir/spec.json"
le_images="$(cd "$here" && ls images/lawn-edge/*.jpg)"
le_shifted="
  images/lawn-edge/cliff-close-on-the-right.jpg
  images/lawn-edge/sunlit-corner-left.jpg
  images/lawn-edge/wall-ahead-river-left.jpg
"
(cd "$here" && "$tool" --spec "$le_dir/spec.json" --viewport native $le_images) \
  > "$here/fixtures/lawn-edge.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$le_dir/shifted" $le_shifted)
(cd "$le_dir/shifted" && "$tool" --spec "$le_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/lawn-edge.shifted.probes.jsonl"

lt_dir="$work/lone-tree"
mkdir -p "$lt_dir/shifted"
"_build/default/$here/write_probe_spec.exe" lone-tree > "$lt_dir/spec.json"
lt_images="
  $(cd "$here" && ls images/lone-tree/*.jpg)
  images/grass-ahead/lawn-below-ramp.jpg
  images/grass-ahead/river-ahead.jpg
  images/grass-ahead/slope-in-shade.jpg
  images/overworld-pokemon/girafarig-straight-ahead.jpg
  images/overworld-pokemon/none-ledge.jpg
  images/standout-pokemon/girafarig-by-arven.jpg
  images/standout-pokemon/none-tree-close.jpg
  images/standout-pokemon/none-white-flowers.jpg
  images/standout-pokemon/raichu-before-rock.jpg
  images/standout-pokemon/venomoth-and-item-beam.jpg
  images/walkable-ground/open-meadow.jpg
  images/walkable-ground/rock-wall-ahead.jpg
  images/walkable-ground/sunlit-meadow-open.jpg
  images/walkable-ground/violet-level-meadow.jpg
"
(cd "$here" && "$tool" --spec "$lt_dir/spec.json" --viewport native $lt_images) \
  > "$here/fixtures/lone-tree.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$lt_dir/shifted" $lt_images)
(cd "$lt_dir/shifted" && "$tool" --spec "$lt_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/lone-tree.shifted.probes.jsonl"

mp_dir="$work/map-place-menu"
mkdir -p "$mp_dir/shifted"
"_build/default/$here/write_probe_spec.exe" map-place-menu > "$mp_dir/spec.json"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mp_dir/shifted" images/map-place-menu/*.jpg)
(cd "$mp_dir/shifted" && "$tool" --spec "$mp_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/map-place-menu.shifted.probes.jsonl"

fu_dir="$work/floor-underfoot"
mkdir -p "$fu_dir/shifted"
"_build/default/$here/write_probe_spec.exe" floor-underfoot > "$fu_dir/spec.json"
fu_images="
  $(cd "$here" && ls images/floor-underfoot/*.jpg)
  images/cave-pokemon/gible-pack-dark-passage.jpg
  images/cave-pokemon/none-boulders.jpg
  images/cave-pokemon/none-hut-door.jpg
  images/grass-ahead/rocky-ramp.jpg
  images/grass-edge/battle-menu.jpg
  images/map-place-menu/river-bed-crossing.jpg
  images/map-place-menu/river-bed-low-bank.jpg
  images/standout-pokemon/girafarig-shade-alert.jpg
  images/standout-pokemon/none-companions-from-above.jpg
  images/standout-pokemon/none-river.jpg
  images/standout-pokemon/none-station-door-near.jpg
  images/standout-pokemon/none-station-hall.jpg
"
(cd "$here" && "$tool" --spec "$fu_dir/spec.json" --viewport native $fu_images) \
  > "$here/fixtures/floor-underfoot.probes.jsonl"
(cd "$here" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$fu_dir/shifted" $fu_images)
(cd "$fu_dir/shifted" && "$tool" --spec "$fu_dir/spec.json" --viewport native \
  $(find . -name '*.jpg' | sed 's|^\./||' | sort)) \
  > "$here/fixtures/floor-underfoot.shifted.probes.jsonl"

ev="$work/evolution"
mkdir -p "$ev/shifted"
for dir in "$ev" "$ev/shifted"; do
  "_build/default/$here/write_probe_spec.exe" evolution > "$dir/spec.json"
done
cp "$here"/images/evolution/*.jpg "$ev"
(cd "$ev" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/evolution.probes.jsonl"
(cd "$here/images/evolution" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ev/shifted" $(ls *.jpg))
(cd "$ev/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/evolution.shifted.probes.jsonl"

wt="$work/white-triangle"
mkdir -p "$wt/shifted"
for dir in "$wt" "$wt/shifted"; do
  cp games/pokemon/sv/assets/templates/white_triangle.png "$dir"
  "_build/default/$here/write_probe_spec.exe" white-triangle > "$dir/spec.json"
done
cp "$here"/images/white-triangle/*.png "$wt"
(cd "$wt" && "$tool" --spec spec.json --viewport native \
  $(ls *.png | grep -v '^white_triangle.png$')) \
  > "$here/fixtures/white-triangle.probes.jsonl"
(cd "$here/images/white-triangle" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$wt/shifted" $(ls *.png))
(cd "$wt/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/white-triangle.shifted.probes.jsonl"

pa="$work/player-arrow"
mkdir -p "$pa/shifted"
for dir in "$pa" "$pa/shifted"; do
  cp games/pokemon/sv/assets/templates/direction_north.png "$dir"
  "_build/default/$here/write_probe_spec.exe" player-arrow > "$dir/spec.json"
done
cp "$here"/images/player-arrow/*.png "$pa"
(cd "$pa" && "$tool" --spec spec.json --viewport native \
  $(ls *.png | grep -v '^direction_north.png$')) \
  > "$here/fixtures/player-arrow.probes.jsonl"
(cd "$here/images/player-arrow" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$pa/shifted" $(ls *.png))
(cd "$pa/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/player-arrow.shifted.probes.jsonl"

bs="$work/battle-status"
mkdir -p "$bs/shifted"
for dir in "$bs" "$bs/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-status > "$dir/spec.json"
done
cp "$here"/images/battle-status/*.png "$bs"
(cd "$bs" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-status.probes.jsonl"
(cd "$here/images/battle-status" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bs/shifted" $(ls *.png))
(cd "$bs/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-status.shifted.probes.jsonl"

bb="$work/battle-bag"
mkdir -p "$bb/shifted"
for dir in "$bb" "$bb/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-bag > "$dir/spec.json"
done
cp "$here"/images/battle-bag/*.png "$bb"
(cd "$bb" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-bag.probes.jsonl"
(cd "$here/images/battle-bag" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bb/shifted" $(ls *.png))
(cd "$bb/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-bag.shifted.probes.jsonl"

bi="$work/battle-bag-icons"
mkdir -p "$bi/shifted"
for dir in "$bi" "$bi/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-bag-icons > "$dir/spec.json"
done
cp "$here"/images/battle-bag-icons/*.png "$bi"
(cd "$bi" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-bag-icons.probes.jsonl"
(cd "$here/images/battle-bag-icons" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bi/shifted" $(ls *.png))
(cd "$bi/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-bag-icons.shifted.probes.jsonl"

ow="$work/overworld"
mkdir -p "$ow/shifted"
"_build/default/$here/write_probe_spec.exe" overworld > "$ow/shifted/spec.json"
(cd "$here/scenes/overworld" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ow/shifted" $(ls *.jpg))
(cd "$ow/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/overworld.shifted.probes.jsonl"

mm="$work/main-menu"
mkdir -p "$mm/shifted"
for dir in "$mm" "$mm/shifted"; do
  "_build/default/$here/write_probe_spec.exe" main-menu > "$dir/spec.json"
done
cp "$here"/images/main-menu/*.png "$mm"
(cd "$mm" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/main-menu.probes.jsonl"
(cd "$here/images/main-menu" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mm/shifted" $(ls *.png))
(cd "$mm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/main-menu.shifted.probes.jsonl"

mms="$work/main_menu"
mkdir -p "$mms/shifted"
"_build/default/$here/write_probe_spec.exe" main_menu > "$mms/shifted/spec.json"
(cd "$here/scenes/main_menu" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mms/shifted" $(ls *.jpg))
(cd "$mms/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/main_menu.shifted.probes.jsonl"

wb="$work/wild-ball"
mkdir -p "$wb/shifted"
for dir in "$wb" "$wb/shifted"; do
  cp games/pokemon/sv/assets/templates/wild_ball_x.png "$dir"
  "_build/default/$here/write_probe_spec.exe" wild-ball > "$dir/spec.json"
done
cp "$here"/images/wild-ball/*.png "$wb"
(cd "$wb" && "$tool" --spec spec.json --viewport native \
  $(ls *.png | grep -v '^wild_ball_x.png$')) \
  > "$here/fixtures/wild-ball.probes.jsonl"
(cd "$here/images/wild-ball" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$wb/shifted" $(ls *.png))
(cd "$wb/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/wild-ball.shifted.probes.jsonl"

mt="$work/mart"
mkdir -p "$mt/shifted"
for dir in "$mt" "$mt/shifted"; do
  "_build/default/$here/write_probe_spec.exe" mart > "$dir/spec.json"
done
cp "$here"/images/mart/*.png "$mt"
(cd "$mt" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/mart.probes.jsonl"
(cd "$here/images/mart" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$mt/shifted" $(ls *.png))
(cd "$mt/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/mart.shifted.probes.jsonl"

tm="$work/talk-menu"
mkdir -p "$tm/shifted"
for dir in "$tm" "$tm/shifted"; do
  "_build/default/$here/write_probe_spec.exe" talk-menu > "$dir/spec.json"
done
cp "$here"/images/talk-menu/*.png "$tm"
(cd "$tm" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/talk-menu.probes.jsonl"
(cd "$here/images/talk-menu" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$tm/shifted" $(ls *.png))
(cd "$tm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/talk-menu.shifted.probes.jsonl"

bh="$work/battle-hp"
mkdir -p "$bh/shifted"
for dir in "$bh" "$bh/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-hp > "$dir/spec.json"
done
cp "$here"/images/battle-hp/*.png "$bh"
(cd "$bh" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-hp.probes.jsonl"
(cd "$here/images/battle-hp" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bh/shifted" $(ls *.png))
(cd "$bh/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-hp.shifted.probes.jsonl"

bd="$work/battle-hp-double"
mkdir -p "$bd/shifted"
for dir in "$bd" "$bd/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-hp-double > "$dir/spec.json"
done
cp "$here"/images/battle-hp-double/*.png "$bd"
(cd "$bd" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-hp-double.probes.jsonl"
(cd "$here/images/battle-hp-double" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bd/shifted" $(ls *.png))
(cd "$bd/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-hp-double.shifted.probes.jsonl"

bp="$work/battle-bag-party"
mkdir -p "$bp/shifted"
for dir in "$bp" "$bp/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-bag-party > "$dir/spec.json"
done
cp "$here"/images/battle-bag-party/*.png "$bp"
(cd "$bp" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-bag-party.probes.jsonl"
(cd "$here/images/battle-bag-party" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bp/shifted" $(ls *.png))
(cd "$bp/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-bag-party.shifted.probes.jsonl"

np="$work/next-pokemon-prompt"
mkdir -p "$np/shifted"
for dir in "$np" "$np/shifted"; do
  "_build/default/$here/write_probe_spec.exe" next-pokemon-prompt > "$dir/spec.json"
done
cp "$here"/images/next-pokemon-prompt/*.png "$np"
(cd "$np" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/next-pokemon-prompt.probes.jsonl"
(cd "$here/images/next-pokemon-prompt" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$np/shifted" $(ls *.png))
(cd "$np/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/next-pokemon-prompt.shifted.probes.jsonl"

dbx="$work/dialog-box"
mkdir -p "$dbx/shifted"
for dir in "$dbx" "$dbx/shifted"; do
  "_build/default/$here/write_probe_spec.exe" dialog-box > "$dir/spec.json"
done
cp "$here"/images/dialog-box/*.png "$here"/images/dialog-box/*.jpg "$dbx"
(cd "$dbx" && "$tool" --spec spec.json --viewport native $(ls *.png *.jpg)) \
  > "$here/fixtures/dialog-box.probes.jsonl"
(cd "$here/images/dialog-box" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$dbx/shifted" $(ls *.png *.jpg))
(cd "$dbx/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png */*.jpg)) \
  > "$here/fixtures/dialog-box.shifted.probes.jsonl"

dm="$work/destination-marker"
mkdir -p "$dm/shifted"
for dir in "$dm" "$dm/shifted"; do
  cp games/pokemon/sv/assets/templates/destination_marker.png "$dir"
  cp games/pokemon/sv/assets/templates/destination_marker_yellow.png "$dir"
  "_build/default/$here/write_probe_spec.exe" destination-marker > "$dir/spec.json"
done
mkdir -p "$dm/frames"
cp "$here"/images/minimap-destination-marker/*.png "$dm/frames"
(cd "$dm" && "$tool" --spec spec.json --viewport native $(ls -d frames/*.png)) \
  > "$here/fixtures/destination-marker.probes.jsonl"
(cd "$here/images/minimap-destination-marker" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$dm/shifted" $(ls *.png))
(cd "$dm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/destination-marker.shifted.probes.jsonl"

bv="$work/battle-move-pp"
mkdir -p "$bv/shifted"
for dir in "$bv" "$bv/shifted"; do
  "_build/default/$here/write_probe_spec.exe" battle-menu > "$dir/spec.json"
done
cp "$here"/images/battle-move-pp/*.png "$bv"
(cd "$bv" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-move-pp.probes.jsonl"
(cd "$here/images/battle-move-pp" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bv/shifted" $(ls *.png))
(cd "$bv/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-move-pp.shifted.probes.jsonl"
bbo="$work/battle-blackout"
mkdir -p "$bbo/shifted"
for dir in "$bbo" "$bbo/shifted"; do
  "_build/default/$here/write_probe_spec.exe" blackout > "$dir/spec.json"
done
cp "$here"/images/battle-blackout/*.png "$bbo"
(cd "$bbo" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/battle-blackout.probes.jsonl"
(cd "$here/images/battle-blackout" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bbo/shifted" $(ls *.png))
(cd "$bbo/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/battle-blackout.shifted.probes.jsonl"

gi="$work/gym-icon"
mkdir -p "$gi/frames" "$gi/shifted"
for dir in "$gi" "$gi/shifted"; do
  cp games/pokemon/sv/assets/templates/gym_badge_ice.png "$dir"
  "_build/default/$here/write_probe_spec.exe" gym-icon > "$dir/spec.json"
done
cp "$here"/images/minimap-gym-icon/*.png "$here"/images/minimap-destination-marker/*.png \
  "$gi/frames"
(cd "$gi" && "$tool" --spec spec.json --viewport native $(ls -d frames/*.png)) \
  > "$here/fixtures/gym-icon.probes.jsonl"
(cd "$gi/frames" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$gi/shifted" $(ls *.png))
(cd "$gi/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/gym-icon.shifted.probes.jsonl"

esp="$work/esp-training"
mkdir -p "$esp/shifted"
for dir in "$esp" "$esp/shifted"; do
  "_build/default/$here/write_probe_spec.exe" esp-training > "$dir/spec.json"
done
cp "$here"/images/esp-training/*.png "$esp"
(cd "$esp" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/esp-training.probes.jsonl"
(cd "$here/images/esp-training" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$esp/shifted" $(ls *.png))
(cd "$esp/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/esp-training.shifted.probes.jsonl"

tm="$work/objective-marker"
mkdir -p "$tm/frames" "$tm/shifted"
for dir in "$tm" "$tm/shifted"; do
  cp games/pokemon/sv/assets/templates/objective_marker.png "$dir"
  "_build/default/$here/write_probe_spec.exe" objective-marker > "$dir/spec.json"
done
cp "$here"/images/minimap-objective-marker/*.png \
  "$here"/images/minimap-destination-marker/*.png \
  "$here"/images/minimap-gym-icon/*.png "$tm/frames"
(cd "$tm" && "$tool" --spec spec.json --viewport native $(ls -d frames/*.png)) \
  > "$here/fixtures/objective-marker.probes.jsonl"
(cd "$tm/frames" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$tm/shifted" $(ls *.png))
(cd "$tm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/objective-marker.shifted.probes.jsonl"

bx="$work/box-screen"
mkdir -p "$bx/shifted"
for dir in "$bx" "$bx/shifted"; do
  "_build/default/$here/write_probe_spec.exe" box-screen > "$dir/spec.json"
done
cp "$here"/images/box-screen/*.png "$bx"
(cd "$bx" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/box-screen.probes.jsonl"
(cd "$here/images/box-screen" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$bx/shifted" $(ls *.png))
(cd "$bx/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/box-screen.shifted.probes.jsonl"

co="$work/corridor"
mkdir -p "$co/shifted"
for dir in "$co" "$co/shifted"; do
  "_build/default/$here/write_probe_spec.exe" corridor > "$dir/spec.json"
done
cp "$here"/images/minimap-corridor/*.png "$co"
(cd "$co" && "$tool" --spec spec.json --viewport native $(ls *.png)) \
  > "$here/fixtures/corridor.probes.jsonl"
(cd "$here/images/minimap-corridor" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$co/shifted" $(ls *.png))
(cd "$co/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/corridor.shifted.probes.jsonl"

pl="$work/academy-place-list"
mkdir -p "$pl/frames" "$pl/shifted"
for dir in "$pl" "$pl/shifted"; do
  cp games/pokemon/sv/assets/templates/academy_place_schoolyard.png \
    games/pokemon/sv/assets/templates/academy_place_principal_office.png "$dir"
  "_build/default/$here/write_probe_spec.exe" academy-place-list > "$dir/spec.json"
done
cp "$here"/images/academy-place-list/*.png "$pl/frames"
for other in talk-menu dialog-box main-menu box-screen; do
  for f in "$here"/images/"$other"/*.png; do
    cp "$f" "$pl/frames/$other-$(basename "$f")"
  done
done
(cd "$pl" && "$tool" --spec spec.json --viewport native $(ls -d frames/*.png)) \
  > "$here/fixtures/academy-place-list.probes.jsonl"
(cd "$pl/frames" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$pl/shifted" $(ls *.png))
(cd "$pl/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/academy-place-list.shifted.probes.jsonl"

pv="$work/academy-place-list-violet"
mkdir -p "$pv/frames" "$pv/shifted"
for dir in "$pv" "$pv/shifted"; do
  cp games/pokemon/sv/assets/templates/academy_place_schoolyard_en.png \
    games/pokemon/sv/assets/templates/academy_place_principal_office_en.png "$dir"
  "_build/default/$here/write_probe_spec.exe" academy-place-list-violet > "$dir/spec.json"
done
cp "$here"/images/academy-place-list-violet/*.png "$pv/frames"
for other in talk-menu dialog-box main-menu box-screen; do
  for f in "$here"/images/"$other"/*.png; do
    cp "$f" "$pv/frames/$other-$(basename "$f")"
  done
done
(cd "$pv" && "$tool" --spec spec.json --viewport native $(ls -d frames/*.png)) \
  > "$here/fixtures/academy-place-list-violet.probes.jsonl"
(cd "$pv/frames" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$pv/shifted" $(ls *.png))
(cd "$pv/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.png)) \
  > "$here/fixtures/academy-place-list-violet.shifted.probes.jsonl"

cr="$work/cross"
mkdir -p "$cr"
dune build "./$here/write_cross_probe_spec.exe"
"_build/default/$here/write_cross_probe_spec.exe" "$(cd .. && pwd)" > "$cr/spec.json"
(cd "$here/scenes" && "$tool" --spec "$cr/spec.json" --viewport native \
  $(find . -mindepth 2 -maxdepth 2 -type f \( -name '*.jpg' -o -name '*.jpeg' -o -name '*.png' \) | sed 's|^\./||' | sort)) \
  > "$here/fixtures/scenes.probes.jsonl"
(cd "$here/images" && "$tool" --spec "$cr/spec.json" --viewport native \
  $(cat ../cross_sample.txt)) > "$here/fixtures/cross.probes.jsonl"

cm="$work/curious-mark"
mkdir -p "$cm/shifted" "$cm/alert"
for dir in "$cm" "$cm/shifted" "$cm/alert"; do
  "_build/default/$here/write_probe_spec.exe" curious-mark > "$dir/spec.json"
done
cp "$here"/images/curious-mark/*.jpg "$cm"
cp "$here"/scenes/overworld/alert-*.jpg "$here"/scenes/overworld/none-*.jpg \
  "$cm/alert"
(cd "$cm" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/curious-mark.probes.jsonl"
(cd "$cm/alert" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/curious-mark.alert-mark.probes.jsonl"
(cd "$here/images/curious-mark" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$cm/shifted" $(ls *.jpg))
(cd "$cm/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/curious-mark.shifted.probes.jsonl"
ib="$work/item-beam"
mkdir -p "$ib/shifted" "$ib/others/alert-mark" "$ib/others/overworld-pokemon"
for dir in "$ib" "$ib/shifted" "$ib/others"; do
  "_build/default/$here/write_probe_spec.exe" item-beam > "$dir/spec.json"
done
cp "$here"/images/item-beam/*.jpg "$ib"
(cd "$ib" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/item-beam.probes.jsonl"
(cd "$here/images/item-beam" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ib/shifted" $(ls *.jpg))
(cd "$ib/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/item-beam.shifted.probes.jsonl"
cp "$here"/scenes/overworld/alert-*.jpg "$here"/scenes/overworld/none-*.jpg \
  "$ib/others/alert-mark"
cp "$here"/images/overworld-pokemon/*.jpg "$ib/others/overworld-pokemon"
(cd "$ib/others" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/item-beam.others.probes.jsonl"

ht="$work/home-tile"
mkdir -p "$ht/shifted"
for dir in "$ht" "$ht/shifted"; do
  "_build/default/$here/write_probe_spec.exe" home-tile > "$dir/spec.json"
  cp games/pokemon/sv/assets/new-game/switch-home-art-*.png "$dir"
done
cp "$here"/images/home-tile/*.jpg "$ht"
(cd "$ht" && "$tool" --spec spec.json --viewport native $(ls *.jpg)) \
  > "$here/fixtures/home-tile.probes.jsonl"
(cd "$here/images/home-tile" && $shift_python "$OLDPWD/../dev/reader_fixtures/shift_frame.py" \
  "$ht/shifted" $(ls *.jpg))
(cd "$ht/shifted" && "$tool" --spec spec.json --viewport native $(ls -d */*.jpg)) \
  > "$here/fixtures/home-tile.shifted.probes.jsonl"
