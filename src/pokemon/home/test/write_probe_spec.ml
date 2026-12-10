(* Prints the [subscribe] params for the daemon's offline [probe_images] tool
   (regen_fixture.sh): every Pokémon HOME reader's probes on the whole frame,
   the templates named by the files beside the spec (the assets' names), the
   cursor arrow's probes over the slots the steps read it on, and the no-entry
   badges' over HOME's box, the refusal's text; and, for the test only, the shield's over the
   game's box, where a '?' badge sits in the same corner. *)

open Pokemon_home

let digits = List.init 10 Fun.id

let templates : Box_view.templates =
  {
    slash = "box-counter-slash-300.png";
    digits = List.map (fun d -> (d, Printf.sprintf "box-digit-%d.png" d)) digits;
  }

let cursor_slots : Box_view.slot list =
  [
    { pane = Home_box; row = 0; col = 0 };
    { pane = Home_box; row = 0; col = 1 };
    { pane = Home_box; row = 3; col = 5 };
    { pane = Home_box; row = 2; col = 5 };
    { pane = Game_box; row = 0; col = 0 };
    { pane = Game_box; row = 0; col = 1 };
  ]

(* The shield's probe moved from HOME's box to the game's, as far apart as
   the panes' slot centres (Box_view: x 144 and 1081). *)
let game_pane_dx = 937

let game_shield_probe (s : Box_view.slot) =
  match
    No_entry_mark.probes ~mark:"box-no-entry-mark.png"
      ~shield:"box-no-entry-shield.png"
    |> List.find_opt (fun (p : Wire.probe_spec) ->
           p.id = Printf.sprintf "home.no_entry_shield.%d.%d" s.row s.col)
  with
  | Some p ->
      [
        {
          p with
          id = Printf.sprintf "home.no_entry_shield_game.%d.%d" s.row s.col;
          box =
            { p.box with x = p.box.x +. (float_of_int game_pane_dx /. 1920.) };
        };
      ]
  | None -> []

let () =
  let probes =
    Home_menus.probes ~game_icon:"home-game-icon.png"
    @ Home_tile.probes ~art:"switch-home-tile.png"
        ~title:"switch-home-title-pokemon-home.png"
    @ Box_view.probes templates
    @ No_entry_mark.probes ~mark:"box-no-entry-mark.png"
        ~shield:"box-no-entry-shield.png"
    @ List.concat_map game_shield_probe (Box_view.all_slots Home_box)
    @ Home_message.probes "message-cannot.png"
    @ List.concat_map Box_view.cursor_probes cursor_slots
  in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))
