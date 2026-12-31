(* SV's readers as Cross_reader_negatives runs them: each reader's
   screen-level reading, the image folders its own tests cover, and every
   reader's probes for the sample's fixture (write_cross_probe_spec). A new
   reader adds its entry here and its whole frames to cross_sample.txt. *)
open Sv_readers
module C = Cross_reader_negatives

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let shown yes = if yes then Some "shown" else None
let row = Option.map (Printf.sprintf "row %d")
let count name = function [] -> None | l -> Some (name (List.length l))
let reader name own reads : C.reader = { name; own; reads }

let screens : C.reader list =
  [
    reader "Academy_place_list"
      [ "academy-place-list"; "academy-place-list-violet" ] (fun m ->
        shown (Academy_place_list.shown m));
    reader "Bag_menu" [] (fun m -> shown (Bag_menu.read m <> Closed));
    reader "Bag_screen" [ "dex-rewards" ] (fun m ->
        shown (Bag_screen.read m <> Bag_screen.closed));
    reader "Box_screen" [ "box-screen" ] (fun m -> shown (Box_screen.shown m));
    reader "Dialog_box"
      [
        "dialog-box";
        "options";
        "main_menu";
        "map-tutorial";
        "overworld";
        "starter";
        "ride";
        "summary";
        "remember-moves";
        "evolution";
        "battle-blackout";
        "dex-rewards";
      ] (fun m ->
        match Dialog_box.read m with
        | No_dialog -> None
        | Printing -> Some "printing"
        | Finished -> Some "finished");
    reader "Esp_training_screen" [ "esp-training" ] (fun m ->
        shown (Esp_training_screen.bubble_shown m));
    reader "Evolution_scene" [ "evolution" ] (fun m ->
        match Evolution_scene.read m with
        | Not_shown -> None
        | Before -> Some "before"
        | Lit -> Some "lit");
    reader "Home_tile" [ "new-game" ] (fun m ->
        shown (Home_tile.on_tile Scarlet m || Home_tile.on_tile Violet m));
    reader "Language_list" [ "new-game" ] (fun m ->
        row (Language_list.highlighted_row m));
    reader "New_game_screens" [ "new-game" ] (fun m ->
        if New_game_screens.look_picker_shown m then Some "look picker"
        else row (New_game_screens.ready_row m));
    reader "Options_menu" [ "options" ] (fun m -> shown (Options_menu.shown m));
    reader "Pokedex_screen" [ "dex-rewards" ] (fun m ->
        shown (Pokedex_screen.read m <> Not_shown));
    reader "Tutorial_card" [ "overworld"; "starter" ] (fun m ->
        shown (Tutorial_card.shown m));
    reader "White_a_button" [ "map-tutorial" ] (fun m ->
        shown (White_a_button.shown m));
    reader "White_triangle" [ "white-triangle" ] (fun m ->
        shown (White_triangle.shown m));
    reader "Yes_no"
      [
        "options";
        "map-tutorial";
        "summary";
        "remember-moves";
        "evolution";
        "dex-rewards";
      ] (fun m -> shown (Yes_no.read m <> Not_shown));
  ]

let menu_folders = [ "main_menu"; "main-menu"; "options" ]

let menus : C.reader list =
  [
    reader "Main_menu" (menu_folders @ [ "map-tutorial" ]) (fun m ->
        match Main_menu.cursor m with
        | Some r -> row (Some r)
        | None ->
            Option.map (Printf.sprintf "party %d") (Main_menu.party_cursor m));
    reader "Menu_highlight"
      [
        "main_menu";
        "main-menu";
        "overworld";
        "starter";
        "summary";
        "remember-moves";
      ] (fun m -> shown (Menu_highlight.shown m));
    reader "Menu_rows" [ "main_menu"; "main-menu"; "dex-rewards" ] (fun m ->
        shown (Menu_rows.read m <> None));
    reader "Ride_indicator" [ "main_menu"; "ride" ] (fun m ->
        match Ride_indicator.read m with
        | None -> None
        | Some On_foot -> Some "on foot"
        | Some Riding -> Some "riding");
    reader "Summary_moves" [ "summary"; "remember-moves" ] (fun m ->
        shown (Summary_moves.read m <> None));
    reader "Move_list" [ "summary"; "remember-moves" ] (fun m ->
        shown (Move_list.read m <> None));
    reader "Move_learn_choice" [ "summary"; "remember-moves" ] (fun m ->
        shown (Move_learn_choice.read m <> Not_shown));
    reader "Mart_screens" [ "mart" ] (fun m ->
        if Mart_screens.clerk_on_buy m then Some "clerk on buy"
        else row (Mart_screens.list_row m));
    reader "Talk_menu" [ "talk-menu"; "mart" ] (fun m ->
        shown (Talk_menu.on_top_row m));
  ]

let battle_folders =
  [ "battle-menu"; "battle-move-pp"; "battle-blackout"; "evolution" ]

let battles : C.reader list =
  [
    reader "Battle_bag" [ "battle-bag"; "battle-bag-party"; "battle-bag-icons" ]
      (fun m -> shown (Battle_bag.read m <> Closed));
    reader "Battle_intro_arrow" [] (fun m -> shown (Battle_intro_arrow.shown m));
    reader "Battle_menu" battle_folders (fun m -> row (Battle_menu.read m));
    reader "Battle_move_menu" battle_folders (fun m ->
        row (Battle_move_menu.shown_with_pp m));
    reader "Battle_party_menu" [ "battle-blackout"; "evolution" ] (fun m ->
        row (Battle_party_menu.read m));
    reader "Battle_status_card" [] (fun m ->
        shown (Battle_status_card.is_open m));
    reader "Next_pokemon_prompt" [ "next-pokemon-prompt" ] (fun m ->
        row (Next_pokemon_prompt.read m));
    reader "Wild_ball_button" [ "wild-ball" ] (fun m ->
        shown (Wild_ball_button.shown m));
  ]

let icons n = Printf.sprintf "%d found" n

let fields : C.reader list =
  [
    reader "Alert_mark" [ "overworld"; "alert-mark-shade" ] (fun m ->
        count icons (Alert_mark.marks m));
    reader "Standout_cave" [ "cave-pokemon" ] (fun m ->
        count icons (Standout_pokemon.sightings Standout_cave.area m));
    reader "Standout_pokemon" [ "standout-pokemon" ] (fun m ->
        count icons (Standout_pokemon.sightings Standout_lawn.area m));
    reader "Lock_plate" [] (fun m -> shown (Lock_plate.pill m <> None));
    reader "Olive_detector" [] (fun m -> shown (Olive_detector.read m <> None));
    reader "Orthworm_in_sight" [ "overworld" ] (fun m ->
        shown (Orthworm_in_sight.shown m));
    reader "Overworld" [ "map-tutorial"; "evolution"; "dex-rewards" ] (fun m ->
        shown (Overworld.shown m));
    reader "Radar_north" [ "radar"; "player-arrow" ] (fun m ->
        shown (Radar_north.read m <> None));
    reader "Player_arrow" [ "player-arrow" ] (fun m ->
        shown (Player_arrow.read m <> None));
    reader "Minimap_destination_marker" [ "minimap-destination-marker" ]
      (fun m -> shown (Minimap_destination_marker.present m));
    reader "Minimap_gym_icon" [ "minimap-gym-icon" ] (fun m ->
        shown (Minimap_gym_icon.read m <> None));
    reader "Minimap_objective_marker" [ "minimap-objective-marker" ] (fun m ->
        shown (Minimap_objective_marker.read m <> None));
    reader "Map_screen" [ "map_app"; "map-tutorial" ] (fun m ->
        shown (Map_screen.read m <> Not_shown));
    reader "Map_region" [ "map_app" ] (fun m ->
        shown (Map_region.read m <> None));
    reader "Map_place_menu" [ "map_app" ] (fun m ->
        shown (Map_place_menu.read m <> No_menu));
    reader "Map_pokecenter_icons" [ "map_app" ] (fun m ->
        count icons (Map_pokecenter_icons.read m));
    reader "Map_fast_travel_icons" [ "map_app" ] (fun m ->
        count icons (Map_fast_travel_icons.read_away_from_centres m));
  ]

let readers = screens @ menus @ battles @ fields

(* Readers left out: each reads a value on a screen another reader finds, or
   needs a reference map, a second frame or a backend. *)
let not_run =
  [
    ("Battle_bag_icons", "read only while Battle_bag shows the Bag");
    ("Battle_slot_menu", "the layout Battle_menu and its kin read through");
    ( "Grass_edge",
      "the row where grass ends, on any picture of it: a map's green land too"
    );
    ( "Station_huts",
      "its probe needs the grass edge of the same picture: a second pass" );
    ( "Lawn_edge",
      "how far the lawn goes in each direction, on any picture with grass" );
    ("Grass_ahead", "shares of grass by direction, not a yes or no");
    ( "Beyond_grass",
      "any dark or light faintly blue thing, asked for only on a known leg" );
    ("Bare_patch", "any wide pale brown thing, asked for only outdoors");
    ("Lone_tree", "any tree, asked for only where one is expected");
    ("Floor_underfoot", "which floor the player is on, read in the overworld");
    ("Digit_shapes", "digits in a box another reader places");
    ("Gray_pgm", "a file format");
    ("Map_ground", "reads a reference map, not a frame");
    ("Menu_colors", "colour tests other readers apply");
    ("Minimap_icons", "a mask for Minimap_position's match");
    ("Type_icon", "an icon's colour, in a slot another reader places");
    ("Battle_hp", "read only at Battle_menu's action menu");
    ("Battle_status", "read only at Battle_menu's action menu");
    ("Battle_party_health", "read only on Battle_party_menu's list");
    ("Left_stick_prompt", "needs a backend and holds state over frames");
    ("Map_position", "a position on a reference map, not a yes or no");
    ("Minimap_corridor", "its 62 line probes cost 77 KB a frame in the fixture");
    ("Map_shift", "compares two frames");
    ("Minimap_position", "a position on a reference map, not a yes or no");
    ("Minimap_heading", "an angle on a reference map, not a yes or no");
    ( "Walkable_ground",
      "walkable-ground shares and hazard flags per sector, not a yes or no" );
  ]

(* The boxes Box_screen.shown reads, of the screen's 250 probes. *)
let bars =
  List.filter (fun (p : Wire.probe_spec) ->
      String.ends_with ~suffix:"_bar" p.id)

let options_targets =
  [
    ("en", "text-speed", "fast");
    ("en", "skip-cutscenes", "on");
    ("en", "show-nicknames", "dont-show");
    ("zh-Hant", "text-speed", "fast");
    ("zh-Hant", "skip-move-learning", "on");
    ("zh-Hant", "send-to-boxes", "automatic");
    ("zh-Hant", "give-nicknames", "off");
    ("zh-Hant", "vertical-camera-controls", "regular");
    ("zh-Hant", "horizontal-camera-controls", "regular");
    ("zh-Hant", "camera-support", "off");
    ("zh-Hant", "camera-interpolation", "normal");
    ("zh-Hant", "camera-distance", "close");
    ("zh-Hant", "autosave", "off");
    ("zh-Hant", "show-nicknames", "dont-show");
    ("zh-Hant", "skip-cutscenes", "on");
    ("zh-Hant", "controller-rumble", "on");
    ("zh-Hant", "helping-functions", "off");
  ]

let options_target_probes ~picture ~file =
  List.concat_map
    (fun (language, row, value) ->
      let rename (p : Wire.probe_spec) =
        if p.id = "sv.options_row" then
          { p with id = Printf.sprintf "sv.options_row.%s.%s" language row }
        else if p.id = "sv.options_value" then
          { p with id = Printf.sprintf "sv.options_value.%s.%s" language value }
        else p
      in
      List.map rename
        (Options_menu.target_probes ~picture
           ~row:(file (Options_menu.row_template ~language row))
           ~value:(Some (file (Options_menu.value_template ~language value)))))
    options_targets

(* Every reader's probes on the native viewport, each id once and none of raw
   pixels (the digits no screen-level reading needs); a template is its file's
   path under [root], the repo's root. *)
let probes ~root =
  let file path = Filename.concat root path in
  let picture = native in
  let all =
    List.concat
      [
        Academy_place_list.probes ~picture
          ~description:(file Academy_place_list.schoolyard_template);
        Alert_mark.probes ~picture;
        Bag_menu.probes ~picture;
        Bag_screen.probes ~picture;
        Battle_bag.probes ~picture;
        Battle_intro_arrow.probes ~picture;
        Battle_menu.probes ~picture;
        Battle_move_menu.probes ~picture;
        Battle_party_menu.probes ~picture;
        Battle_status_card.probes ~picture ~targets:[];
        bars (Box_screen.probes ~picture);
        Standout_pokemon.probes Standout_cave.area ~picture;
        Dialog_box.probes ~picture;
        Esp_training_screen.probes ~picture;
        Evolution_scene.probes ~picture;
        Switch.Home_screen.probes ~picture (Home_tile.tile_color Scarlet);
        Home_tile.probes Scarlet ~art:(file (Home_tile.art_template Scarlet));
        Home_tile.probes Violet ~art:(file (Home_tile.art_template Violet));
        Language_list.probes ~picture
          ~label:(file (Language_list.label_template "en"));
        Lock_plate.probes ~picture;
        Main_menu.probes ~picture;
        Map_fast_travel_icons.probes ~picture
          ~template:(file Map_fast_travel_icons.template);
        Map_place_menu.probes ~picture;
        Map_pokecenter_icons.probes ~picture
          ~template:(file Map_pokecenter_icons.template);
        Map_region.probes ~picture;
        Map_screen.probes ~picture
          ~exit:(file Map_screen.exit_template)
          ~rotate:(file (Map_screen.rotate_template ~language:"en"));
        List.filter_map
          (fun (p : Wire.probe_spec) ->
            if p.id = "sv.map_rotate" then
              Some { p with id = "sv.map_rotate.zh-Hant" }
            else None)
          (Map_screen.probes ~picture
             ~exit:(file Map_screen.exit_template)
             ~rotate:(file (Map_screen.rotate_template ~language:"zh-Hant")));
        Mart_screens.probes ~picture;
        Menu_highlight.probes ~picture;
        Menu_rows.probes ~picture;
        Minimap_destination_marker.probes ~picture
          ~template:(file Minimap_destination_marker.template)
          ~yellow_template:(file Minimap_destination_marker.yellow_template);
        Minimap_gym_icon.probes ~picture
          ~template:(file Minimap_gym_icon.template);
        Minimap_objective_marker.probes ~picture
          ~template:(file Minimap_objective_marker.template);
        Move_learn_choice.probes ~picture;
        Move_list.probes ~picture;
        New_game_screens.probes ~picture;
        Next_pokemon_prompt.probes ~picture;
        Olive_detector.probes ~picture;
        Options_menu.screen_probes ~picture;
        options_target_probes ~picture ~file;
        Orthworm_in_sight.probes ~picture;
        Overworld.probes ~picture;
        Player_arrow.probes ~picture;
        Pokedex_screen.probes ~picture;
        Radar_north.probes ~picture ~template:(file Radar_north.template);
        Ride_indicator.probes ~picture;
        Standout_pokemon.probes Standout_lawn.area ~picture;
        Summary_moves.probes ~picture;
        Talk_menu.probes ~picture;
        Tutorial_card.probes ~picture;
        White_a_button.probes ~picture ~template:(file White_a_button.template);
        White_triangle.probes ~picture ~template:(file White_triangle.template);
        Wild_ball_button.probes ~picture
          ~template:(file Wild_ball_button.template);
        Yes_no.probes ~picture;
      ]
  in
  let pixels =
    (Wire.gray_pixels_probe ~id:"" ~box:native ~delivery:Every).kind
  in
  C.each_id_once
    (List.filter (fun (p : Wire.probe_spec) -> p.kind <> pixels) all)
