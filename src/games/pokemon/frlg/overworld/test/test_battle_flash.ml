(* Battle_flash on the fade probe of real frames from a pacing step's first
   press (fixtures/*.fade.jsonl): the first sign it sees, and on which frame.
   mGBA fixtures hold one frame per game frame, where a flash before frame 36
   is the turn's; Switch ones hold capture frames about 33 ms apart. *)

open Frlg_overworld

let case name input expectation = { Table_test.name; input; expectation }
let frame_ms = 1000. /. 59.7275
let switch_frame_ms = 33.

let frames ~frame_ms file =
  List.mapi
    (fun i (_, probes) ->
      { Wire.seq = i; t_ms = float_of_int i *. frame_ms; probes })
    (Image_probe_fixtures.read_image_probes file)

let sign_name : Battle_flash.sign -> string = function
  | Flash -> "flash"
  | Going_black -> "going black"

let first_sign ?(frame_ms = frame_ms) file () =
  let watcher = Battle_flash.create () in
  let signs =
    List.filter_map
      (fun (m : Effects.measurements) ->
        Option.map (fun s -> (m.seq, s)) (Battle_flash.sign watcher m))
      (frames ~frame_ms file)
  in
  match signs with
  | [] -> "none"
  | (seq, sign) :: _ -> Printf.sprintf "%s at frame %d" (sign_name sign) seq

let cases =
  [
    (* 320 to 266 and back, twice: the fork's fifth never saw it. *)
    case "Viridian Forest: a walk's faint flash"
      (first_sign "fixtures/viridian_forest_walk_flash.fade.jsonl")
      "flash at frame 52";
    case "Viridian Forest: four steps with no battle"
      (first_sign "fixtures/viridian_forest_quiet_steps.fade.jsonl")
      "none";
    case "Route 3: a walk's flash, after the walk"
      (first_sign "fixtures/route3_walk_flash.fade.jsonl")
      "flash at frame 50";
    case "Route 3: a turn's flash, before the walk could end"
      (first_sign "fixtures/route3_turn_flash.fade.jsonl")
      "flash at frame 22";
    (* 326 to 279, back to 307 only, twice. *)
    case "Viridian Forest on the Switch: a turn's flash, barely back up"
      (first_sign ~frame_ms:switch_frame_ms
         "fixtures/viridian_forest_turn_flash_switch.fade.jsonl")
      "flash at frame 8";
  ]

let () = Table_test.run "battle flash" cases
