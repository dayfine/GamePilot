(* Prints the [subscribe] params of SV's new-game readers' probes on the native
   viewport, for the daemon's offline [probe_images] tool (regen_fixture.sh):
   Violet's HOME title ({!Sv_readers.Violet_home_tile}), the language list
   with the label of the tag given as the only argument
   ({!Sv_readers.Language_list}), the look picker and the ready screen
   ({!Sv_readers.New_game_screens}) and the name keyboard
   ({!Switch.Keyboard_typing}); or, given [settings ROW VALUE], 01.01-options'
   readers (Main_menu, Options_menu with that row and value searched, Yes_no,
   Dialog_box); or, given [map-tutorial], 002-map-tutorial's (Main_menu,
   Yes_no, Dialog_box, Overworld, White_a_button, Map_screen). Given [radar], the minimap's N
   ({!Sv_readers.Radar_north}). Given [starter], 01.03-pick-starter's
   tutorial card, menu highlight and dialog box ({!Sv_readers.Tutorial_card},
   {!Sv_readers.Menu_highlight}, {!Sv_readers.Dialog_box}). Each template is named by its file, which the script copies
   beside the spec. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let base name = Filename.basename name

let settings_probes row value =
  let open Sv_readers in
  Main_menu.probes ~picture:native
  @ Options_menu.screen_probes ~picture:native
  @ Options_menu.target_probes ~picture:native
      ~row:(base (Options_menu.row_template row))
      ~value:(Some (base (Options_menu.value_template value)))
  @ Yes_no.probes ~picture:native
  @ Dialog_box.probes ~picture:native

let map_tutorial_probes () =
  let open Sv_readers in
  Main_menu.probes ~picture:native
  @ Yes_no.probes ~picture:native
  @ Dialog_box.probes ~picture:native
  @ Overworld.probes ~picture:native
  @ White_a_button.probes ~picture:native
      ~template:(base White_a_button.template)
  @ Map_screen.probes ~picture:native
      ~exit:(base Map_screen.exit_template)
      ~rotate:(base Map_screen.rotate_template)

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let () =
  match Sys.argv with
  | [| _; "radar" |] ->
      print
        (Sv_readers.Radar_north.probes ~picture:native
           ~template:(Filename.basename Sv_readers.Radar_north.template))
  | [| _; "starter" |] ->
      print
        (Sv_readers.Tutorial_card.probes ~picture:native
        @ Sv_readers.Menu_highlight.probes ~picture:native
        @ Sv_readers.Dialog_box.probes ~picture:native)
  | [| _; "settings"; row; value |] -> print (settings_probes row value)
  | [| _; "map-tutorial" |] -> print (map_tutorial_probes ())
  | [| _; tag |] ->
      let open Sv_readers in
      let probes =
        Violet_home_tile.probes
          ~title:(Filename.basename Violet_home_tile.title_template)
        @ Language_list.probes ~picture:native
            ~label:(Filename.basename (Language_list.label_template tag))
        @ New_game_screens.probes ~picture:native
        @ Switch.Keyboard_typing.probes
      in
      print probes
  | _ ->
      prerr_endline
        "usage: write_probe_spec TAG | settings ROW VALUE | map-tutorial | \
         radar"
