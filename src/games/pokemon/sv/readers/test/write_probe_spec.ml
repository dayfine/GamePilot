(* Prints the [subscribe] params of SV's readers' probes on the native
   viewport, for the daemon's offline [probe_images] tool (regen_fixture.sh):
   given a language tag, the new-game readers: Violet's HOME title
   ({!Sv_readers.Violet_home_tile}), the language list with that tag's label
   ({!Sv_readers.Language_list}), the look picker and the ready screen
   ({!Sv_readers.New_game_screens}) and the name keyboard
   ({!Switch.Keyboard_typing}); given [radar], the minimap's N
   ({!Sv_readers.Radar_north}). Each template is named by its file, which the
   script copies beside the spec. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let print probes =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))

let new_game_probes tag =
  let open Sv_readers in
  Violet_home_tile.probes
    ~title:(Filename.basename Violet_home_tile.title_template)
  @ Language_list.probes ~picture:native
      ~label:(Filename.basename (Language_list.label_template tag))
  @ New_game_screens.probes ~picture:native
  @ Switch.Keyboard_typing.probes

let () =
  match Sys.argv with
  | [| _; "radar" |] ->
      print
        (Sv_readers.Radar_north.probes ~picture:native
           ~template:(Filename.basename Sv_readers.Radar_north.template))
  | [| _; tag |] -> print (new_game_probes tag)
  | _ -> prerr_endline "usage: write_probe_spec TAG | radar"
