(* The post-battle EXP panel on console A's 2026-11-29 Latios captures
   (images/catch/, redacted to the panel's three boxes): the panel after the
   catch, and three screens that must not read as it (the caught dialog and a
   ball shake, scaled up from 640x360 run frames, and the Electrode lead's
   action menu); each again with its colors shifted as another capture card
   might show them (fixtures/catch.shifted.probes.jsonl, regen_fixture.sh),
   named <shift>/<image>: each must read as the capture itself does.

   TODO(test): the panel with a short party (more floor, fewer cards), after
   a won battle, and in another game language. *)

open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "catch.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "catch.shifted.probes.jsonl"

let text probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  if Battle_exp_panel.shown m then "EXP panel" else "no EXP panel"

let read name () = text (List.assoc ("./" ^ name ^ ".png") fixtures)

(* "./<shift>/<image>" to "./<image>". *)
let unshifted image =
  match String.split_on_char '/' image with
  | [ "."; _; file ] -> "./" ^ file
  | _ -> failwith ("no shift in " ^ image)

let shifted_cases =
  List.map
    (fun (image, probes) : Table_test.case ->
      {
        name = "shifted: " ^ image;
        input = (fun () -> text probes);
        expectation = text (List.assoc (unshifted image) fixtures);
      })
    shifted

let case name input expectation : Table_test.case =
  { name; input = read input; expectation }

let () =
  Table_test.run "catch_captures"
    ([
       case "the party's EXP after Latios was caught" "exp-panel-latios"
         "EXP panel";
       case "the caught dialog before it" "caught-dialog-latios" "no EXP panel";
       case "a ball shaking on the field" "ball-shake-latios" "no EXP panel";
       case "the Electrode lead's action menu" "menu-electrode-latios"
         "no EXP panel";
     ]
    @ shifted_cases)
