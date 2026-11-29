(* The foe's status pill on console A's captures (images/status/, redacted to
   the pill's box): a 2026-11-29 Latios asleep, a 2026-11-27 Groudon healthy
   (its level showing), and the Latios pill recoloured as Paralysis by
   dev/reader_fixtures/bdsp_status_badge.py; each again with its colors
   shifted as another capture card might show them
   (fixtures/status.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<image>: each must read as the capture itself does.

   TODO(test): a console capture of a paralysed foe. The Paralysis pill here
   is drawn from the badge art, not captured. *)

open Bdsp_readers

let fixtures = Image_probe_fixtures.read_image_probes "status.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "status.shifted.probes.jsonl"

let text probes =
  let m : Wire.frame = { seq = 1; t_ms = 0.; probes } in
  match (Battle_hud.foe_asleep m, Battle_hud.foe_paralyzed m) with
  | Some true, Some false -> "asleep"
  | Some false, Some true -> "paralyzed"
  | Some false, Some false -> "no status"
  | Some true, Some true -> "both pills"
  | None, _ | _, None -> "no status probe"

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
  Table_test.run "status_captures"
    ([
       case "Latios asleep: the Sleep pill" "foe-slp-latios" "asleep";
       case "the same pill drawn as Paralysis" "foe-par-latios" "paralyzed";
       case "Groudon healthy: its level on the white plate"
         "foe-healthy-groudon" "no status";
     ]
    @ shifted_cases)
