(* Prints the [subscribe] params for the daemon's offline [probe_images] tool
   (regen_fixture.sh): the battle HUD's probes, the action menu cursor among
   them, the Bag's medicine recipient prompt and the post-battle EXP panel, on
   the whole frame. *)

open Bdsp_readers

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let () =
  let probes =
    Battle_hud.all_battle_probes ~picture:native
    @ Bag_pocket_reader.medicine_target_probes ~picture:native
  in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))
