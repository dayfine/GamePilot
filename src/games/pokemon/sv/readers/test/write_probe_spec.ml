(* Prints the [subscribe] params of SV's readers' probes on the native
   viewport, for the daemon's offline [probe_images] tool (regen_fixture.sh):
   given a language tag, the new-game readers: the language list with that tag's label
   ({!Sv_readers.Language_list}), the look picker and the ready screen
   ({!Sv_readers.New_game_screens}) and the name keyboard
   ({!Switch.Keyboard_typing}); given [options], the Options theme's readers
   (Main_menu, Options_menu screen and English/zh-Hant row and value searches,
   Yes_no, Dialog_box); given
   [map-tutorial], 01.02-map-tutorial's (Main_menu, Yes_no,
   Dialog_box, Overworld, White_a_button, Map_screen); given [starter],
   01.03-pick-starter's (Tutorial_card, Menu_highlight, Dialog_box); given
   [radar], the minimap's N
   ({!Sv_readers.Radar_north}); given [player-arrow], the minimap's N and
   the player's arrow at its centre ({!Sv_readers.Radar_north},
   {!Sv_readers.Player_arrow}); given [map-app], the map app theme's readers
   ({!Sv_readers.Map_screen} with both English and zh-Hant rotate hints,
   {!Sv_readers.Map_region}, {!Sv_readers.Map_place_menu},
   {!Sv_readers.Map_pokecenter_icons}, {!Sv_readers.Map_fast_travel_icons});
   given [destination-marker], the
   minimap's destination marker ({!Sv_readers.Minimap_destination_marker});
   given [gym-icon], the minimap's Gym icon ({!Sv_readers.Minimap_gym_icon});
   given [objective-marker], the minimap's objective marker
   ({!Sv_readers.Minimap_objective_marker}); given [corridor], the minimap's
   green band's rows ({!Sv_readers.Minimap_corridor});
   given [ride], the main menu's ride row ({!Sv_readers.Ride_indicator}) and the dialog box
   ({!Sv_readers.Dialog_box}); given [battle-menu], the action and move
   menus' rows ({!Sv_readers.Battle_menu}, {!Sv_readers.Battle_move_menu});
   given [dex-rewards], the readers of the
   Pokédex rewards and Exp. Candy program but the counts' grey pixels
   ({!Sv_readers.Pokedex_screen}'s colours, {!Sv_readers.Menu_rows},
   {!Sv_readers.Bag_screen}, {!Sv_readers.Dialog_box}, {!Sv_readers.Yes_no},
   {!Sv_readers.Overworld}); given [dex-counts], the counts' grey pixels
   alone; given [summary] or [remember-moves], the summary's moves page and move
   lists ({!Sv_readers.Summary_moves}, {!Sv_readers.Move_list}), the main menu's
   lead card ({!Sv_readers.Menu_highlight}), {!Sv_readers.Dialog_box},
   {!Sv_readers.Yes_no} and {!Sv_readers.Move_learn_choice}; given
   [evolution], the evolution scene's boxes ({!Sv_readers.Evolution_scene}), {!Sv_readers.Dialog_box},
   {!Sv_readers.Yes_no} and {!Sv_readers.Overworld}; given [white-triangle],
   the hide-and-seek's white triangle ({!Sv_readers.White_triangle}); given
   [battle-status], the lead card's poison badge ({!Sv_readers.Battle_status})
   with the HP bar's tip ({!Sv_readers.Battle_hp}); given [battle-hp], the
   HP bar's lit share ({!Sv_readers.Battle_hp.bar_probes}); given
   [battle-hp-double], both cards' bars in a double (with
   {!Sv_readers.Battle_hp.partner_bar_probes}); given [battle-bag], the
   battle's Bag ({!Sv_readers.Battle_bag}); given [battle-bag-icons], the
   Bag with its rows' icons ({!Sv_readers.Battle_bag_icons}); given [overworld], the overworld theme's
   readers ({!Sv_readers.Alert_mark}, {!Sv_readers.Orthworm_in_sight},
   {!Sv_readers.Tutorial_card}, {!Sv_readers.Menu_highlight},
   {!Sv_readers.Dialog_box}, {!Sv_readers.Overworld}); given [main-menu], the main menu's
   cursor on either side ({!Sv_readers.Main_menu}, {!Sv_readers.Menu_highlight},
   {!Sv_readers.Menu_rows}); given [main_menu], the main menu theme's readers
   (those plus {!Sv_readers.Ride_indicator}, {!Sv_readers.Dialog_box},
   {!Sv_readers.Yes_no} and {!Sv_readers.Tutorial_card}); given [wild-ball], the X under a wild
   battle's ball button ({!Sv_readers.Wild_ball_button}); given [mart],
   a Poké Mart's clerk menu and buying list ({!Sv_readers.Mart_screens});
   given [talk-menu], a talk's menu at the right ({!Sv_readers.Talk_menu});
   given [next-pokemon-prompt], a battle's two-row next-Pokémon prompt
   ({!Sv_readers.Next_pokemon_prompt}); given [dialog-box], the dialog box
   alone ({!Sv_readers.Dialog_box}); given [esp-training], ESP training's
   symbol, bubble and answer boxes ({!Sv_readers.Esp_training_screen});
   given [box-screen], the in-game box screen's boxes
   ({!Sv_readers.Box_screen}); given [academy-place-list], a dorm door's
   list of the Academy's places with 操場's and 校長室's descriptions searched
   ({!Sv_readers.Academy_place_list}); given [curious-mark], the "?" over a
   curious wild Pokémon ({!Sv_readers.Curious_mark}); given [item-beam], the
   pink-red pillar over an item on the ground ({!Sv_readers.Item_beam}); given
   [home-tile], HOME's tiles ({!Switch.Home_screen}) and both games' tile art
   on them ({!Sv_readers.Home_tile}); given [station-huts], the grass edge's
   strips ({!Sv_readers.Grass_edge.line_probes}) and, with their results and a
   picture's name, the huts' probe there ({!Sv_readers.Station_huts}). Each
   template is named by its file, which the script copies beside the spec. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let base name = Filename.basename name

(* The list's probes searching 操場's description, and 校長室's search beside
   them under the id ["sv.academy_place_list.description.principal_office"]. *)
let academy_place_list_probes_of ~schoolyard ~principal_office =
  let module L = Sv_readers.Academy_place_list in
  let probes template = L.probes ~picture:native ~description:(base template) in
  let principal_office =
    List.filter_map
      (fun (p : Wire.probe_spec) ->
        if p.id = "sv.academy_place_list.description" then
          Some { p with id = p.id ^ ".principal_office" }
        else None)
      (probes principal_office)
  in
  probes schoolyard @ principal_office

let academy_place_list_probes =
  let module L = Sv_readers.Academy_place_list in
  academy_place_list_probes_of ~schoolyard:L.schoolyard_template
    ~principal_office:L.principal_office_template

(* The same on Violet's list in English: the schoolyard's and the Director's
   office's English descriptions under the same two ids. *)
let academy_place_list_violet_probes =
  let module L = Sv_readers.Academy_place_list in
  academy_place_list_probes_of ~schoolyard:L.schoolyard_template_english
    ~principal_office:L.principal_office_template_english

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let settings_probes () =
  let open Sv_readers in
  Main_menu.probes ~picture:native
  @ Options_menu.screen_probes ~picture:native
  @ Yes_no.probes ~picture:native
  @ Dialog_box.probes ~picture:native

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

let each_id_once probes =
  let seen = Hashtbl.create (List.length probes) in
  List.filter
    (fun (p : Wire.probe_spec) ->
      if Hashtbl.mem seen p.id then false
      else (
        Hashtbl.add seen p.id ();
        true))
    probes

let options_probes () =
  let open Sv_readers in
  let targets =
    List.concat_map
      (fun (language, row, value) ->
        let rename (p : Wire.probe_spec) =
          if p.id = "sv.options_row" then
            { p with id = Printf.sprintf "sv.options_row.%s.%s" language row }
          else if p.id = "sv.options_value" then
            {
              p with
              id = Printf.sprintf "sv.options_value.%s.%s" language value;
            }
          else p
        in
        let tpl path = language ^ "-" ^ base path in
        List.map rename
          (Options_menu.target_probes ~picture:native
             ~row:(tpl (Options_menu.row_template ~language row))
             ~value:(Some (tpl (Options_menu.value_template ~language value)))))
      options_targets
  in
  each_id_once (settings_probes () @ targets)

let map_tutorial_probes ~language =
  let open Sv_readers in
  Main_menu.probes ~picture:native
  @ Yes_no.probes ~picture:native
  @ Dialog_box.probes ~picture:native
  @ Overworld.probes ~picture:native
  @ White_a_button.probes ~picture:native
      ~template:(base White_a_button.template)
  @ Map_screen.probes ~picture:native
      ~exit:(base Map_screen.exit_template)
      ~rotate:(base (Map_screen.rotate_template ~language))

let map_app_probes () =
  let open Sv_readers in
  let zh_hant_rotate =
    List.filter_map
      (fun (p : Wire.probe_spec) ->
        if p.id = "sv.map_rotate" then
          Some { p with id = "sv.map_rotate.zh-Hant" }
        else None)
      (Map_screen.probes ~picture:native
         ~exit:(base Map_screen.exit_template)
         ~rotate:"rotate-hint-zh-Hant.png")
  in
  Map_screen.probes ~picture:native
    ~exit:(base Map_screen.exit_template)
    ~rotate:"rotate-hint-en.png"
  @ zh_hant_rotate
  @ Map_region.probes ~picture:native
  @ Map_place_menu.probes ~picture:native
  @ Map_pokecenter_icons.probes ~picture:native
      ~template:(base Map_pokecenter_icons.template)
  @ Map_fast_travel_icons.probes ~picture:native
      ~template:(base Map_fast_travel_icons.template)

let starter_probes () =
  let open Sv_readers in
  Tutorial_card.probes ~picture:native
  @ Menu_highlight.probes ~picture:native
  @ Dialog_box.probes ~picture:native

let overworld_probes () =
  let open Sv_readers in
  each_id_once
    (Alert_mark.probes ~picture:native
    @ Orthworm_in_sight.probes ~picture:native
    @ starter_probes ()
    @ Overworld.probes ~picture:native)

let home_tile_probes () =
  let open Sv_readers in
  Switch.Home_screen.probes ~picture:native (Home_tile.tile_color Scarlet)
  @ List.concat_map
      (fun g ->
        Home_tile.probes g ~art:(Filename.basename (Home_tile.art_template g)))
      [ Home_tile.Scarlet; Violet ]

(* The grass edge's strips; given their results on a picture, also the huts'
   probe near the edge they found there. *)
let station_huts_probes ~first_pass =
  let open Sv_readers in
  let near_edge probes =
    match Grass_edge.line { seq = 1; t_ms = 0.; probes } with
    | Some line -> Station_huts.probe ~picture:native line
    | None -> []
  in
  Grass_edge.line_probes ~picture:native
  @ Option.fold ~none:[] ~some:near_edge first_pass

let new_game_probes tag =
  let open Sv_readers in
  Language_list.probes ~picture:native
    ~label:(Filename.basename (Language_list.label_template tag))
  @ New_game_screens.probes ~picture:native
  @ Switch.Keyboard_typing.probes

let gray_kind = (Wire.gray_pixels_probe ~id:"" ~box:native ~delivery:Every).kind

let dex_rewards_probes ~gray =
  let open Sv_readers in
  let screens =
    Pokedex_screen.probes ~picture:native
    @ Menu_rows.probes ~picture:native
    @ Bag_screen.probes ~picture:native
    @ Dialog_box.probes ~picture:native
    @ Yes_no.probes ~picture:native
    @ Overworld.probes ~picture:native
  in
  List.filter (fun (p : Wire.probe_spec) -> p.kind = gray_kind = gray) screens

(* The main menu's readers, the party cards' strips once. *)
let main_menu_probes () =
  let open Sv_readers in
  let party = Main_menu.party_probes ~picture:native in
  let others probes =
    List.filter (fun (p : Wire.probe_spec) -> not (List.mem p party)) probes
  in
  Main_menu.probes ~picture:native
  @ party
  @ others (Menu_highlight.probes ~picture:native)
  @ others (Menu_rows.probes ~picture:native)

let main_menu_scene_probes () =
  let open Sv_readers in
  each_id_once
    (main_menu_probes ()
    @ Ride_indicator.probes ~picture:native
    @ Dialog_box.probes ~picture:native
    @ Yes_no.probes ~picture:native
    @ Tutorial_card.probes ~picture:native)

let () =
  match Sys.argv with
  | [| _; "radar" |] ->
      print
        (Sv_readers.Radar_north.probes ~picture:native
           ~template:(Filename.basename Sv_readers.Radar_north.template))
  | [| _; "options" |] -> print (options_probes ())
  | [| _; "map-tutorial" |] -> print (map_tutorial_probes ~language:"en")
  | [| _; "map-tutorial"; language |] -> print (map_tutorial_probes ~language)
  | [| _; "starter" |] -> print (starter_probes ())
  | [| _; "player-arrow" |] ->
      print
        (Sv_readers.Radar_north.probes ~picture:native
           ~template:(Filename.basename Sv_readers.Radar_north.template)
        @ Sv_readers.Player_arrow.probes ~picture:native)
  | [| _; "map-app" |] -> print (map_app_probes ())
  | [| _; "destination-marker" |] ->
      print
        (Sv_readers.Minimap_destination_marker.probes ~picture:native
           ~template:(base Sv_readers.Minimap_destination_marker.template)
           ~yellow_template:
             (base Sv_readers.Minimap_destination_marker.yellow_template))
  | [| _; "gym-icon" |] ->
      print
        (Sv_readers.Minimap_gym_icon.probes ~picture:native
           ~template:(base Sv_readers.Minimap_gym_icon.template))
  | [| _; "objective-marker" |] ->
      print
        (Sv_readers.Minimap_objective_marker.probes ~picture:native
           ~template:(base Sv_readers.Minimap_objective_marker.template))
  | [| _; "corridor" |] ->
      print (Sv_readers.Minimap_corridor.probes ~picture:native)
  | [| _; "ride" |] ->
      print
        (Sv_readers.Ride_indicator.probes ~picture:native
        @ Sv_readers.Dialog_box.probes ~picture:native)
  | [| _; "summary" | "remember-moves" |] ->
      print
        (Sv_readers.Summary_moves.probes ~picture:native
        @ Sv_readers.Move_list.probes ~picture:native
        @ Sv_readers.Menu_highlight.probes ~picture:native
        @ Sv_readers.Dialog_box.probes ~picture:native
        @ Sv_readers.Yes_no.probes ~picture:native
        @ Sv_readers.Move_learn_choice.probes ~picture:native)
  | [| _; "battle-menu" |] ->
      print
        (Sv_readers.Battle_menu.probes ~picture:native
        @ Sv_readers.Battle_move_menu.probes ~picture:native)
  | [| _; "overworld-pokemon" |] ->
      print (Sv_readers.Overworld_pokemon.probes ~picture:native)
  | [| _; "standout-pokemon" |] ->
      print
        (Sv_readers.Standout_pokemon.probes Sv_readers.Standout_lawn.area
           ~picture:native)
  | [| _; "cave-pokemon" |] ->
      print
        (Sv_readers.Standout_pokemon.probes Sv_readers.Standout_cave.area
           ~picture:native)
  | [| _; "grass-edge" |] ->
      print (Sv_readers.Grass_edge.line_probes ~picture:native)
  | [| _; "grass-ahead" |] ->
      print (Sv_readers.Grass_ahead.probes ~picture:native)
  | [| _; "beyond-grass" |] ->
      print (Sv_readers.Beyond_grass.probes ~picture:native)
  | [| _; "map-place-menu" |] ->
      print (Sv_readers.Map_place_menu.probes ~picture:native)
  | [| _; "bare-patch" |] ->
      print (Sv_readers.Bare_patch.probes ~picture:native)
  | [| _; "lawn-edge" |] -> print (Sv_readers.Lawn_edge.probes ~picture:native)
  | [| _; "lone-tree" |] -> print (Sv_readers.Lone_tree.probes ~picture:native)
  | [| _; "floor-underfoot" |] ->
      print (Sv_readers.Floor_underfoot.probes ~picture:native)
  | [| _; "walkable-ground" |] ->
      print (Sv_readers.Walkable_ground.probes ~picture:native)
  | [| _; "evolution" |] ->
      print
        (Sv_readers.Evolution_scene.probes ~picture:native
        @ Sv_readers.Dialog_box.probes ~picture:native
        @ Sv_readers.Yes_no.probes ~picture:native
        @ Sv_readers.Overworld.probes ~picture:native)
  | [| _; "white-triangle" |] ->
      print
        (Sv_readers.White_triangle.probes ~picture:native
           ~template:(base Sv_readers.White_triangle.template))
  | [| _; "battle-status" |] ->
      print
        (Sv_readers.Battle_status.probes ~picture:native
        @ Sv_readers.Battle_hp.probes ~picture:native)
  | [| _; "battle-hp" |] ->
      print (Sv_readers.Battle_hp.bar_probes ~picture:native)
  | [| _; "battle-hp-double" |] ->
      print
        (Sv_readers.Battle_hp.bar_probes ~picture:native
        @ Sv_readers.Battle_hp.partner_bar_probes ~picture:native)
  | [| _; "battle-bag" |] ->
      print (Sv_readers.Battle_bag.probes ~picture:native)
  | [| _; "battle-bag-party" |] ->
      print
        (Sv_readers.Battle_bag.probes ~picture:native
        @ Sv_readers.Battle_bag.party_cursor_probes ~picture:native)
  | [| _; "battle-bag-icons" |] ->
      print
        (Sv_readers.Battle_bag.probes ~picture:native
        @ Sv_readers.Battle_bag_icons.probes ~picture:native)
  | [| _; "overworld" |] -> print (overworld_probes ())
  | [| _; "main-menu" |] -> print (main_menu_probes ())
  | [| _; "main_menu" |] -> print (main_menu_scene_probes ())
  | [| _; "wild-ball" |] ->
      print
        (Sv_readers.Wild_ball_button.probes ~picture:native
           ~template:(base Sv_readers.Wild_ball_button.template))
  | [| _; "mart" |] -> print (Sv_readers.Mart_screens.probes ~picture:native)
  | [| _; "talk-menu" |] -> print (Sv_readers.Talk_menu.probes ~picture:native)
  | [| _; "next-pokemon-prompt" |] ->
      print (Sv_readers.Next_pokemon_prompt.probes ~picture:native)
  | [| _; "dialog-box" |] ->
      print
        (Sv_readers.Dialog_box.probes ~picture:native
        @ Sv_readers.Dialog_box.edge_probes ~picture:native)
  | [| _; "box-screen" |] ->
      print (Sv_readers.Box_screen.probes ~picture:native)
  | [| _; "academy-place-list" |] -> print academy_place_list_probes
  | [| _; "academy-place-list-violet" |] ->
      print academy_place_list_violet_probes
  | [| _; "alert-mark" |] ->
      print (Sv_readers.Alert_mark.probes ~picture:native)
  | [| _; "curious-mark" |] ->
      print (Sv_readers.Curious_mark.probes ~picture:native)
  | [| _; "item-beam" |] -> print (Sv_readers.Item_beam.probes ~picture:native)
  | [| _; "station-huts" |] -> print (station_huts_probes ~first_pass:None)
  | [| _; "station-huts"; results; image |] ->
      let first_pass =
        List.assoc_opt image (Image_probe_fixtures.read_image_probes results)
      in
      print (station_huts_probes ~first_pass)
  | [| _; "home-tile" |] -> print (home_tile_probes ())
  | [| _; "esp-training" |] ->
      print (Sv_readers.Esp_training_screen.probes ~picture:native)
  | [| _; "blackout" |] ->
      print
        (Sv_readers.Battle_party_menu.probes ~picture:native
        @ Sv_readers.Battle_menu.probes ~picture:native
        @ Sv_readers.Dialog_box.probes ~picture:native)
  | [| _; "dex-rewards" |] -> print (dex_rewards_probes ~gray:false)
  | [| _; "dex-counts" |] -> print (dex_rewards_probes ~gray:true)
  | [| _; tag |] -> print (new_game_probes tag)
  | _ ->
      prerr_endline
        "usage: write_probe_spec TAG | options | map-tutorial [LANGUAGE] | \
         starter | radar | player-arrow | map-app | destination-marker | ride \
         | battle-menu | overworld-pokemon | dex-rewards | dex-counts | \
         summary | remember-moves | evolution | white-triangle | battle-status \
         | battle-hp | battle-hp-double | battle-bag | battle-bag-party | \
         overworld | main-menu | main_menu | wild-ball | battle-bag-icons | \
         mart | talk-menu | next-pokemon-prompt | dialog-box | blackout | \
         gym-icon | esp-training | box-screen | corridor | academy-place-list \
         | curious-mark | item-beam | home-tile | grass-edge | grass-ahead | \
         floor-underfoot | map-place-menu | station-huts [RESULTS IMAGE]"
