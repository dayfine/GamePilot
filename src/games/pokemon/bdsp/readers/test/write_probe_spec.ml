(* Prints the [subscribe] params for the daemon's offline [probe_images] tool
   (regen_fixture.sh): the battle HUD's probes, the action menu cursor among
   them, the Bag's medicine recipient prompt and the post-battle EXP panel, on
   the whole frame. With [--medicine], the in-battle Medicine list's probes
   instead ({!Bdsp_readers.Medicine_list}), each icon template named by its
   file in assets/, which the script copies beside the spec. With [--moves],
   the battle move list's probes ({!Bdsp_readers.Battle_move_list}). With
   [--balls], the X-button ball carousel's ({!Bdsp_readers.Ball_carousel}),
   each icon template named by its file in assets/ as for [--medicine]. With
   [--receive], the caught Pokémon's screen's
   ({!Bdsp_readers.Receive_pokemon_screen}). *)

open Bdsp_readers

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let medicine_icons =
  List.filter_map
    (fun name ->
      Option.map
        (fun path -> (name, Filename.basename path))
        (Medicine_list.icon_asset name))
    [ "Full Restore"; "Max Potion" ]

let ball_icons =
  List.map
    (fun (name, path) -> (name, Filename.basename path))
    Ball_carousel.icon_assets

let probes () =
  if Array.mem "--balls" Sys.argv then
    Ball_carousel.probes ~picture:native ~icons:ball_icons
  else if Array.mem "--medicine" Sys.argv then
    Medicine_list.probes ~picture:native ~icons:medicine_icons
  else if Array.mem "--moves" Sys.argv then
    Battle_move_list.probes ~picture:native
  else if Array.mem "--receive" Sys.argv then
    Receive_pokemon_screen.probes ~picture:native
  else
    Battle_hud.all_battle_probes ~picture:native
    @ Bag_pocket_reader.medicine_target_probes ~picture:native

let () =
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe (probes ()) })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))
