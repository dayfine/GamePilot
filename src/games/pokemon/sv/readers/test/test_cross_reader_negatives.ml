(* SV's readers on the whole frames among each other's test images
   (scenes/*/* probed into fixtures/scenes.probes.jsonl and cross_sample.txt
   probed into fixtures/cross.probes.jsonl): a reader reads nothing on another
   reader's frame, but for the true overlaps listed here. The known defects are
   readers that do read their target where it is not; the test prints them and
   holds each to its count. The list only shrinks, but for old misreads that
   frames new to the sample expose (R40, .agents/rules/review-rules.md). *)
open OUnit2
module C = Cross_reader_negatives
open C

let sample =
  Image_probe_fixtures.read_image_probes "fixtures/scenes.probes.jsonl"
  @ Image_probe_fixtures.read_image_probes "fixtures/cross.probes.jsonl"

let overlap reader shows folder images : overlap =
  { reader; folder; images; shows }

(* Overworld frames with no minimap: indoor/early-game frames, a black frame, a
   fall and overworld close-ups. *)
let overworld_without_minimap =
  [
    "bedroom";
    "bedroom-dressed";
    "none-black";
    "none-falling";
    "none-run-azumarill";
    "none-run-nemona";
    "none-run-pack-arm-up";
    "none-run-pack-at-edge";
    "overworld-after-swap";
    "overworld-battle-prompt";
    "stairs-walking";
    "upstairs-walking";
  ]

(* The same, and the battle's red flash that recolours the minimap. *)
let overworld_without_radar =
  "none-run-battle-flash" :: overworld_without_minimap

let orthworm_frames =
  [
    "scarlet-end-1";
    "scarlet-end-2";
    "scarlet-end-3";
    "scarlet-end-4";
    "scarlet-sunlit-ground";
    "violet-chase-field";
    "violet-missed-look";
    "violet-missed-rain-on-foot";
    "violet-missed-wall-riding";
    "violet-sunlit-sand";
  ]

let stairs = [ "stairs-below"; "stairs-climbing"; "stairs-top" ]
let path = [ "overworld-mailbox"; "overworld-path" ]

(* Area Zero with no minimap: a scene's end, a battle's and Station 3's door. *)
let area_zero_without_minimap =
  [
    "girafarig-behind-legs";
    "girafarig-beside-player";
    "girafarig-tail-over-grass";
    "none-station-door-at";
    "none-station-door-from-lawn";
    "none-station-door-near";
    "none-station-door-panel";
    "none-station-floor-paint";
    "none-station-wall-from-lawn";
    "raichu-downhill";
    "station-floor-plates";
  ]

let cave_without_minimap =
  [ "dugtrio-battle-garganacl-far"; "garganacl-under-crystals" ]

let minimap_overlaps =
  let ball = overlap "Overworld" "the minimap's yellow ball" in
  let north = overlap "Radar_north" "the minimap's N" in
  let arrow = overlap "Player_arrow" "the minimap's player arrow" in
  let flag = overlap "Minimap_destination_marker" "a destination flag" in
  let objective = overlap "Minimap_objective_marker" "an objective's hexagon" in
  let cave_walls_with_flag =
    [
      "cave-wall-ahead";
      "cave-wall-blank";
      "cave-wall-friends-both-sides";
      "cave-wall-near";
    ]
  in
  let cave_walls = "cave-wall-friend" :: cave_walls_with_flag in
  let orthworm_arrows =
    List.filter (fun n -> n <> "violet-missed-look") orthworm_frames
  in
  let non_flag_overworld =
    overworld_without_radar
    @ List.filter
        (fun n -> n <> "scarlet-end-4" && n <> "scarlet-sunlit-ground")
        orthworm_frames
    @ stairs @ path
  in
  [
    ball "overworld" (All_but overworld_without_minimap);
    ball "remember-moves"
      (Only
         [
           "evolution-forget-or-keep";
           "evolution-forget-or-keep-2";
           "evolution-learn-message";
         ]);
    ball "alert-mark-shade" (All_but [ "mark-shaded-herd" ]);
    ball "walkable-ground" (Only cave_walls);
    ball "standout-pokemon" (All_but area_zero_without_minimap);
    north "overworld" (All_but overworld_without_radar);
    north "alert-mark-shade"
      (Only
         [
           "mark-beside-boulder";
           "mark-cave-over-doduo";
           "mark-flier-over-rock";
           "mark-shaded-near-beam";
           "none-cave-pack-side";
         ]);
    north "walkable-ground" (Only cave_walls_with_flag);
    north "standout-pokemon"
      (All_but
         (area_zero_without_minimap
         @ [
             "girafarig-by-arven";
             "masquerain-beside-companion";
             "none-nemona-far-sun";
             "none-nemona-near-shoes";
             "none-penny-far-sun";
             "none-penny-running-sun";
             "raichu-and-girafarig-sun";
             "talonflame-by-nemona";
           ]));
    arrow "overworld" (Only (orthworm_arrows @ stairs @ path));
    flag "overworld" (All_but non_flag_overworld);
    flag "alert-mark-shade"
      (Only
         [
           "mark-cave-over-doduo";
           "mark-cave-over-dudunsparce";
           "none-cave-pack-running";
           "none-cave-pack-side";
           "none-cave-red-hair-near";
         ]);
    flag "walkable-ground" (Only cave_walls_with_flag);
    flag "standout-pokemon"
      (Only
         [
           "girafarig-by-arven";
           "none-nemona-far-sun";
           "none-penny-far-sun";
           "none-penny-running-sun";
           "venomoth-and-arven-leaping";
         ]);
    objective "overworld" (Only ("stairs-below" :: orthworm_frames));
    ball "cave-pokemon" (All_but cave_without_minimap);
    north "cave-pokemon"
      (All_but
         ([ "scream-tail-garganacl-dudunsparce"; "dudunsparce-near-huts" ]
         @ cave_without_minimap));
    flag "cave-pokemon" (All_but cave_without_minimap);
    ball "floor-underfoot" (All_but [ "station-counter-prompt" ]);
    north "floor-underfoot"
      (All_but [ "station-counter-prompt"; "cave-party-list" ]);
    flag "floor-underfoot"
      (Only
         [
           "cave-chansey-subtitles";
           "cave-dark-subtitles";
           "cave-mouth-subtitles";
           "cave-party-list";
           "cave-tunnel";
           "none-cave-near-black";
           "none-grass-before-cave-mouth";
         ]);
    ball "grass-edge" (All_but [ "battle-menu" ]);
    north "grass-edge" (All_but [ "battle-menu" ]);
    ball "grass-ahead" All;
    ball "beyond-grass" All;
    ball "lone-tree" All;
    ball "bare-patch" All;
    ball "map-place-menu" All;
    ball "station-huts" (All_but [ "close-from-below" ]);
    north "grass-ahead" All;
    north "beyond-grass" All;
    ball "lawn-edge" All;
    north "lawn-edge" All;
    north "lone-tree" All;
    north "bare-patch" All;
    north "map-place-menu" All;
    north "station-huts"
      (All_but [ "close-from-below"; "none-shaded-cliff-over-lawn" ]);
  ]

let alert_overlaps =
  [
    overlap "Alert_mark" "a wild Pokémon's alert mark" "standout-pokemon"
      (Only
         [
           "girafarig-behind-legs";
           "girafarig-charging";
           "girafarig-shade-alert";
           "pawmi-pack-near";
         ]);
    overlap "Alert_mark" "a wild Pokémon's alert mark" "cave-pokemon"
      (Only [ "garganacl-near-and-far" ]);
    overlap "Alert_mark" "a wild Pokémon's alert mark" "lawn-edge"
      (Only [ "river-behind-near-boulder"; "braviary-at-the-end" ]);
  ]

let battle_overlaps =
  let battle = Only [ "battle-menu" ] in
  [
    overlap "Battle_menu" "a battle's menu on Run" "grass-edge" battle;
    overlap "Battle_menu" "a battle's menu on Battle" "cave-pokemon"
      (Only [ "dugtrio-battle-garganacl-far" ]);
    overlap "Wild_ball_button" "a wild battle's ball button" "grass-edge" battle;
  ]

let menu_overlaps =
  let fly_prompt = Only [ "kitakami-fly-prompt-mossui" ] in
  [
    overlap "Tutorial_card" "the auto-heal tutorial's card over the open menu"
      "main_menu"
      (Only [ "auto-heal-card-page-2"; "auto-heal-card-page-3" ]);
    overlap "Yes_no" "the save prompt's Yes and No" "main_menu"
      (Only [ "save-prompt-on-yes"; "save-yes-no" ]);
    overlap "Tutorial_card" "a page of the map's tutorial, a cream card"
      "map_app"
      (Only
         [ "map-switch-tutorial"; "map-tutorial-page-1"; "map-tutorial-page-4" ]);
    overlap "Dialog_box" "the fly prompt's box" "map_app" fly_prompt;
    overlap "Dialog_box" "a station's prompt" "floor-underfoot"
      (Only [ "station-counter-prompt" ]);
    overlap "Yes_no" "the fly prompt's Yes and No" "map_app" fly_prompt;
  ]

let defect reader cause wrong : defect = { reader; cause; wrong }

(* Not fixed here: each is its reader's own follow-up. *)
let known_defects =
  [
    defect "Orthworm_in_sight"
      "steel-grey that is no Orthworm: a wall, a look's portrait, the alert's \
       burst"
      [
        ("dialog-box", 1);
        ("main_menu", 2);
        ("new-game", 4);
        ("remember-moves", 1);
        ("starter", 1);
      ];
    defect "Lock_plate" "a dark pill-sized patch reads as the level pill"
      [
        ("alert-mark-shade", 1);
        ("bare-patch", 1);
        ("floor-underfoot", 2);
        ("grass-ahead", 1);
        ("lawn-edge", 1);
        ("map_app", 2);
        ("overworld", 4);
        ("remember-moves", 1);
        ("standout-pokemon", 4);
        ("station-huts", 1);
        ("summary", 3);
      ];
    defect "Battle_party_menu"
      "the main menu's party column and a move list's rows read as the list"
      [ ("main_menu", 2); ("summary", 2) ];
    defect "Battle_intro_arrow"
      "any white in its box reads as the arrow: the map app, move lists, a \
       keyboard"
      [
        ("cave-pokemon", 1);
        ("dialog-box", 2);
        ("map_app", 28);
        ("new-game", 1);
        ("overworld", 1);
        ("remember-moves", 1);
        ("starter", 1);
        ("summary", 9);
      ];
    defect "Battle_bag"
      "the Options list's and the summary's headers read as the Bag's"
      [ ("options", 33); ("overworld", 1); ("summary", 14) ];
    defect "Move_learn_choice"
      "any Yes/No prompt's two rows read as the choice's"
      [ ("main_menu", 2); ("map_app", 1); ("options", 2) ];
    defect "Ride_indicator"
      "a flat dark strip with no main menu reads as on foot: grass in deep \
       shade, a black frame"
      [
        ("alert-mark-shade", 2);
        ("beyond-grass", 4);
        ("cave-pokemon", 1);
        ("lawn-edge", 4);
        ("lone-tree", 1);
        ("overworld", 1);
        ("standout-pokemon", 8);
        ("station-huts", 1);
      ];
    defect "White_triangle"
      "a white shape on a snow slope, bright sky under a tree, or a white \
       Pokémon close to the camera, reads as the triangle"
      [ ("dialog-box", 2); ("remember-moves", 1); ("station-huts", 1) ];
    defect "Map_place_menu"
      "a white Pokémon close to the camera reads as the menu"
      [ ("dialog-box", 4) ];
    defect "Tutorial_card"
      "a white Pokémon close to the camera reads as the card"
      [ ("dialog-box", 2) ];
    defect "Evolution_scene"
      "a white Pokémon that fills the screen reads as the lit scene"
      [ ("dialog-box", 1) ];
    defect "New_game_screens"
      "a white Pokémon that fills the screen reads as the look picker"
      [ ("dialog-box", 1) ];
    defect "Options_menu"
      "the summary's and move lists' header and footer read as the Options \
       list's"
      [ ("summary", 13) ];
    defect "Esp_training_screen"
      "a black or near-black frame, or a smooth grey cliff, reads as the \
       bubble's white edges"
      [
        ("bare-patch", 1);
        ("dialog-box", 2);
        ("floor-underfoot", 2);
        ("overworld", 1);
      ];
    defect "Box_screen"
      "dark flat bars read as the box screen: the map app, a new game's \
       screens, black"
      [
        ("floor-underfoot", 1);
        ("main_menu", 1);
        ("map_app", 19);
        ("new-game", 7);
        ("overworld", 2);
        ("standout-pokemon", 2);
      ];
    defect "Bag_menu"
      "the Options list's and the summary's headers read as the Bag's"
      [ ("options", 33); ("summary", 14) ];
  ]

(* Readers a program reads in one scene only, so what they read elsewhere is
   printed and not held to the bar (R40 says who may join). *)
let one_scene_readers : one_scene list =
  [
    {
      reader = "Olive_detector";
      read_in =
        "the olive_roll step of 02.07-olive-roll \
         (Live_walk_and_talk.olive_roll subscribes its probe for that step \
         alone)";
      reason = "used in a single scene of the game, a single step of the plan";
    };
    {
      reader = "Standout_cave";
      read_in =
        "the walks that dodge (Live_dodge_race subscribes its probe for each \
         batch of sticks alone, and goes by it on the cave's floor)";
      reason =
        "finds whatever is warm, pink or pale over blue stone, so a blue menu \
         or map is full of it";
    };
    {
      reader = "Standout_pokemon";
      read_in =
        "the walks that dodge (Live_dodge_race subscribes its probe for each \
         batch of sticks alone)";
      reason =
        "the lawn's finds whatever is not grass-coloured, so a menu, a map or \
         a town is full of it";
    };
  ]

let lists : C.lists =
  {
    true_overlaps =
      minimap_overlaps @ alert_overlaps @ battle_overlaps @ menu_overlaps;
    known_defects;
    one_scene_readers;
  }

let () =
  List.iter
    (fun (reader, why) -> Printf.printf "not run: %s (%s)\n" reader why)
    Sv_cross_readers.not_run;
  run_test_tt_main
    (C.suite "sv cross-reader negatives" ~readers:Sv_cross_readers.readers
       ~sample lists)
