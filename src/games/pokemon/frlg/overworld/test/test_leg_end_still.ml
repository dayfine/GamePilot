(* Leg_end_still on the fade probe of real frames (fixtures/*.fade.jsonl): a
   hold's frames, then the watch after it from [watch_from_ms]. mGBA frames
   come every 1/59.73 s, the Switch's capture every 33.4 ms (their mean in
   ruby-path-testing-3's wire log). *)

open Frlg_overworld

let case name input expectation = { Table_test.name; input; expectation }
let mgba_frame_ms = 1000. /. 59.7275
let switch_frame_ms = 33.4

let frames ~frame_ms file =
  List.mapi
    (fun i (_, probes) ->
      { Wire.seq = i; t_ms = float_of_int i *. frame_ms; probes })
    (Image_probe_fixtures.read_image_probes file)

(* The hold's frames shown to [see_hold], then the watch's to one [settled]
   reader: when the watch ended, from its start, or that it did not. *)
let leg ~frame_ms ~watch_from_ms file () =
  let still = Leg_end_still.create () in
  let hold, watch =
    List.partition
      (fun (m : Effects.measurements) -> m.t_ms < watch_from_ms)
      (frames ~frame_ms file)
  in
  List.iter (fun m -> ignore (Leg_end_still.see_hold still m : bool)) hold;
  let settled = Leg_end_still.settled still () in
  match List.find_opt settled watch with
  | Some m ->
      Printf.sprintf "settled %.0f ms into the watch" (m.t_ms -. watch_from_ms)
  | None -> "watched to the end"

(* Every frame a hold's: whether the leg dipped. *)
let dipped ~frame_ms file () =
  let still = Leg_end_still.create () in
  let dips = List.map (Leg_end_still.see_hold still) (frames ~frame_ms file) in
  if List.exists Fun.id dips then "dipped" else "no dip"

let cases =
  [
    (* Pressed at 0; the hold, its release and the 600 ms flash watch end at
       3.24 s; the player stood at the wall from about 2.6 s. *)
    case "Mt. Ember: a hold to a wall, then still"
      (leg ~frame_ms:switch_frame_ms ~watch_from_ms:3243.
         "fixtures/mt_ember_wall_hold.fade.jsonl")
      "settled 531 ms into the watch";
    case "Mt. Ember: a run to a wall does not dip"
      (dipped ~frame_ms:switch_frame_ms "fixtures/mt_ember_wall_hold.fade.jsonl")
      "no dip";
    case "Mt. Ember: a wild battle's flash in the hold"
      (dipped ~frame_ms:switch_frame_ms
         "fixtures/mt_ember_hold_flash.fade.jsonl")
      "dipped";
    case "Mt. Ember: a flash in the hold keeps the whole watch"
      (leg ~frame_ms:switch_frame_ms ~watch_from_ms:600.
         "fixtures/mt_ember_hold_flash.fade.jsonl")
      "watched to the end";
    case "Viridian Forest: a walk's faint flash"
      (dipped ~frame_ms:mgba_frame_ms
         "fixtures/viridian_forest_walk_flash.fade.jsonl")
      "dipped";
    case "Viridian Forest: four steps with no battle"
      (dipped ~frame_ms:mgba_frame_ms
         "fixtures/viridian_forest_quiet_steps.fade.jsonl")
      "no dip";
    case "Route 3: a walk's flash, after the walk"
      (dipped ~frame_ms:mgba_frame_ms "fixtures/route3_walk_flash.fade.jsonl")
      "dipped";
  ]

let () = Table_test.run "leg end still" cases
