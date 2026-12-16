(* SV's readers on the whole frames among each other's test images
   (scenes/*/* probed into fixtures/scenes.probes.jsonl and cross_sample.txt
   probed into fixtures/cross.probes.jsonl): a reader reads nothing on another
   reader's frame, but for the true overlaps listed here. The known defects are
   readers that do read their target where it is not; the test prints them and
   holds each to its count, so the list only shrinks. *)
open OUnit2
module C = Cross_reader_negatives
open C

let sample =
  Image_probe_fixtures.read_image_probes "fixtures/scenes.probes.jsonl"
  @ Image_probe_fixtures.read_image_probes "fixtures/cross.probes.jsonl"

let overlap reader shows folder images : overlap =
  { reader; folder; images; shows }

(* Area Zero's meadow frames with no minimap: a black frame, a fall and close-ups. *)
let meadow_without_minimap =
  [
    "none-black";
    "none-falling";
    "none-run-azumarill";
    "none-run-nemona";
    "none-run-pack-arm-up";
    "none-run-pack-at-edge";
  ]

(* The same, and the battle's red flash that recolours the minimap. *)
let meadow_without_radar = "none-run-battle-flash" :: meadow_without_minimap
let stairs = [ "stairs-below"; "stairs-climbing"; "stairs-top" ]
let path = [ "overworld-mailbox"; "overworld-path" ]

let main_menu_frames =
  [
    "main-menu-dark-background";
    "main-menu-on-options";
    "main-menu-on-save";
    "save-prompt-on-yes";
    "saved-message";
    "saving";
  ]

let minimap_overlaps =
  let ball = overlap "Overworld" "the minimap's yellow ball" in
  let north = overlap "Radar_north" "the minimap's N" in
  let arrow = overlap "Player_arrow" "the minimap's player arrow" in
  let flag = overlap "Minimap_destination_marker" "a destination flag" in
  let objective = overlap "Minimap_objective_marker" "an objective's hexagon" in
  [
    ball "alert-mark" (All_but meadow_without_minimap);
    ball "orthworm" All;
    ball "starter" (Only stairs);
    ball "remember-moves"
      (Only
         [
           "evolution-forget-or-keep";
           "evolution-forget-or-keep-2";
           "evolution-learn-message";
         ]);
    north "alert-mark" (All_but meadow_without_radar);
    north "orthworm" All;
    north "starter" (Only stairs);
    north "map-tutorial" (Only path);
    arrow "orthworm" (All_but [ "violet-missed-look" ]);
    arrow "starter" (Only stairs);
    arrow "map-tutorial" (Only path);
    flag "alert-mark" (All_but meadow_without_radar);
    flag "orthworm" (Only [ "scarlet-end-4"; "scarlet-sunlit-ground" ]);
    objective "orthworm" All;
    objective "starter" (Only [ "stairs-below" ]);
  ]

let menu_overlaps =
  let open_menu reader = overlap reader "the main menu, open" in
  let fly_prompt = Only [ "kitakami-fly-prompt-mossui" ] in
  [
    open_menu "Main_menu" "remember-moves" (Only [ "main-menu"; "save-yes-no" ]);
    open_menu "Main_menu" "starter" (Only [ "menu-party-card" ]);
    open_menu "Menu_highlight" "settings" (Only main_menu_frames);
    open_menu "Menu_rows" "settings" (Only main_menu_frames);
    open_menu "Menu_rows" "remember-moves" (Only [ "main-menu"; "save-yes-no" ]);
    open_menu "Menu_rows" "starter"
      (Only
         [
           "auto-heal-card-page-2";
           "auto-heal-card-page-3";
           "menu-bag-over-sky";
           "menu-party-card";
         ]);
    open_menu "Ride_indicator" "remember-moves"
      (Only [ "main-menu"; "save-yes-no" ]);
    open_menu "Ride_indicator" "settings" (Only [ "main-menu-dark-background" ]);
    overlap "Tutorial_card" "a page of the map's tutorial, a cream card"
      "map_app"
      (Only
         [ "map-switch-tutorial"; "map-tutorial-page-1"; "map-tutorial-page-4" ]);
    overlap "Dialog_box" "the fly prompt's box" "map_app" fly_prompt;
    overlap "Yes_no" "the fly prompt's Yes and No" "map_app" fly_prompt;
  ]

let defect reader cause wrong : defect = { reader; cause; wrong }

(* Not fixed here: each is its reader's own follow-up. *)
let known_defects =
  [
    defect "Map_region"
      "reads a region off the map app: the Options list, grass, snow"
      [
        ("alert-mark", 7);
        ("map-tutorial", 1);
        ("new-game", 3);
        ("remember-moves", 5);
        ("settings", 13);
        ("settings-zh-Hant", 19);
        ("starter", 5);
      ];
    defect "Orthworm_in_sight"
      "steel-grey that is no Orthworm: a wall, a look's portrait, the alert's \
       burst"
      [
        ("alert-mark", 3); ("new-game", 4); ("remember-moves", 2); ("starter", 2);
      ];
    defect "Lock_plate" "a pale pill-sized patch reads as the level pill"
      [
        ("alert-mark", 1); ("map_app", 2); ("orthworm", 3); ("remember-moves", 4);
      ];
    defect "Battle_party_menu"
      "the main menu's party column and a move list's rows read as the list"
      [ ("remember-moves", 4) ];
    defect "Battle_intro_arrow"
      "any white in its box reads as the arrow: the map app, move lists, a \
       keyboard"
      [
        ("map_app", 28);
        ("new-game", 1);
        ("remember-moves", 10);
        ("settings", 1);
        ("starter", 1);
      ];
    defect "Battle_bag"
      "the Options list's and the summary's headers read as the Bag's"
      [
        ("map-tutorial", 1);
        ("remember-moves", 14);
        ("settings", 13);
        ("settings-zh-Hant", 20);
      ];
    defect "Move_learn_choice"
      "any Yes/No prompt's two rows read as the choice's"
      [ ("map_app", 1); ("settings", 3) ];
    defect "Ride_indicator"
      "a dark strip with no main menu reads as on foot: the map app, a new \
       game's screens"
      [ ("alert-mark", 1); ("map_app", 14); ("new-game", 8); ("orthworm", 2) ];
    defect "White_triangle"
      "a white shape on a snow slope reads as the triangle"
      [ ("remember-moves", 1) ];
    defect "Tutorial_card"
      "sunlit grass at both edges reads as the card's cream"
      [ ("alert-mark", 1) ];
    defect "Options_menu"
      "the summary's and move lists' header and footer read as the Options \
       list's"
      [ ("remember-moves", 13) ];
    defect "Home_tile" "a zoomed-out map scores as HOME's title"
      [ ("map_app", 1) ];
    defect "Esp_training_screen"
      "a black frame reads as the bubble's white edges"
      [ ("alert-mark", 1) ];
    defect "Box_screen"
      "dark flat bars read as the box screen: the map app, a new game's \
       screens, black"
      [
        ("alert-mark", 1);
        ("map_app", 19);
        ("new-game", 7);
        ("orthworm", 1);
        ("settings", 1);
      ];
    defect "Bag_menu"
      "the Options list's and the summary's headers read as the Bag's"
      [ ("remember-moves", 14); ("settings", 13); ("settings-zh-Hant", 20) ];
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
  ]

let lists : C.lists =
  {
    true_overlaps = minimap_overlaps @ menu_overlaps;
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
