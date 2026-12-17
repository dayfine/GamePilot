(* The SV readers and the steering run offline on probe_images output, one
   JSON line per image: the perception score, a drive's turns, a walk's
   replay. Commands: spec, read FILE, alert_spec, plan FILE, replay FILE DT
   [pale]; see usage below. *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let spec () =
  let probes =
    (Sv_readers.Overworld_pokemon.probes ~picture:native
    @ Sv_readers.Meadow_pale_pokemon.probes ~picture:native)
    @ Sv_readers.Ground_ahead.probes ~picture:native
  in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))

let sighting_json (s : Sv_readers.Overworld_pokemon.sighting) : Yojson.Safe.t =
  let position =
    match Sv_walk.Pokemon_dodge.ground_position s with
    | Some (p : Sv_walk.Pokemon_dodge.pokemon) ->
        [ ("ahead_s", `Float p.ahead); ("side_s", `Float p.side) ]
    | None -> []
  in
  `Assoc
    ([
       ("x", `Float s.x);
       ("y", `Float s.y);
       ("w", `Float s.w);
       ("h", `Float s.h);
       ("grass", `Float s.grass);
     ]
    @ position)

let floats a : Yojson.Safe.t =
  `List (Array.to_list (Array.map (fun v -> `Float v) a))

let image_json (image, probes) : Yojson.Safe.t =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  let sightings =
    Sv_readers.Overworld_pokemon.sightings m
    @ Sv_readers.Meadow_pale_pokemon.sightings m
  in
  let ground = Sv_readers.Ground_ahead.read m in
  let pokemon =
    List.filter_map Sv_walk.Pokemon_dodge.ground_position sightings
  in
  let lanes_turn =
    Sv_walk.Ground_lanes.turn Sv_walk.Pokemon_dodge.on_line ~rim:0. ~held:0.
      ground
  in
  let dodge_turn =
    Sv_walk.Pokemon_dodge.turn Sv_walk.Pokemon_dodge.on_line pokemon
  in
  `Assoc
    [
      ("image", `String image);
      ("sightings", `List (List.map sighting_json sightings));
      ("near", floats ground.near);
      ("far", floats ground.far);
      ("lanes_turn", `Float lanes_turn);
      ("dodge_turn", `Float dodge_turn);
    ]

let read path =
  match Wire.read_image_probes path with
  | Ok images ->
      List.iter
        (fun i -> print_endline (Yojson.Safe.to_string (image_json i)))
        images
  | Error e ->
      prerr_endline (path ^ ": " ^ e);
      exit 1

let alert_spec () =
  let probes = Sv_readers.Alert_mark.probes ~picture:native in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))

let stick_of j =
  let open Yojson.Safe.Util in
  match to_list j with [ x; y ] -> (to_number x, to_number y) | _ -> (0., 0.)

let probes_of j =
  match Wire.image_probes_of_json j with
  | Ok (_, p) -> p
  | Error e ->
      prerr_endline e;
      exit 1

(* The Pokémon read on a frame, on the ground along the stick. *)
let seen_along ~pale ~stick m =
  (Sv_readers.Overworld_pokemon.sightings m
  @ if pale then Sv_readers.Meadow_pale_pokemon.sightings m else [])
  |> List.filter_map Sv_walk.Pokemon_dodge.ground_position
  |> List.map (Sv_walk.Pokemon_dodge.along ~stick)

let seen_text seen =
  String.concat " "
    (List.map
       (fun (p : Sv_walk.Pokemon_dodge.pokemon) ->
         Printf.sprintf "%.1f/%+.1f" p.ahead p.side)
       seen)

(* One frame of a drive: Pokemon_dodge's turn from the line for the Pokémon seen
   along the stick, then Alert_escape's say, its state carried over frames. *)
let plan_frame alert line =
  let open Yojson.Safe.Util in
  let j = Yojson.Safe.from_string line in
  let t_ms = to_number (member "t_ms" j) in
  let stick = stick_of (member "stick" j) in
  let probes = probes_of j in
  let m : Effects.measurements = { seq = 1; t_ms; probes } in
  let moving = Float.hypot (fst stick) (snd stick) >= 0.2 in
  let pokemon = if moving then seen_along ~pale:true ~stick m else [] in
  let gap = Sv_walk.Pokemon_dodge.turn Sv_walk.Pokemon_dodge.on_line pokemon in
  let marks = Sv_readers.Alert_mark.marks m in
  let alert =
    Sv_walk.Alert_escape.noticed alert ~t_ms ~stick ~held:0. ~off_line:0. marks
  in
  let turn = Sv_walk.Alert_escape.turn alert ~t_ms ~held:0. ~want:gap in
  let fleeing = Sv_walk.Alert_escape.fleeing alert ~t_ms in
  `Assoc
    [
      ("t_ms", `Float t_ms);
      ("pokemon", `Int (List.length pokemon));
      ("marks", `Int (List.length marks));
      ("dodge_turn", `Float gap);
      ("fleeing", `Bool fleeing);
      ("turn", `Float turn);
    ]
  |> Yojson.Safe.to_string |> print_endline;
  alert

let plan path =
  let ic = open_in path in
  let rec lines acc =
    match In_channel.input_line ic with
    | Some l -> lines (l :: acc)
    | None -> List.rev acc
  in
  ignore (List.fold_left plan_frame Sv_walk.Alert_escape.calm (lines []))

(* A walk's frames in order, [dt_ms] apart, the stick straight ahead: what
   Pokemon_dodge remembers and asks for on each, the walk never turning (open
   loop). One line a frame: image, Pokémon seen (ahead, side), turn asked. *)
let replay ?(pale = false) path dt_ms =
  let frame gap (image, probes) =
    let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
    let seen = seen_along ~pale ~stick:(0., 1.) m in
    let gap = Sv_walk.Pokemon_dodge.moved gap ~dt_ms ~deg:0. in
    let gap = Sv_walk.Pokemon_dodge.seen gap seen in
    Printf.printf "%s\t%s\t%.0f\n" image (seen_text seen)
      (Sv_walk.Pokemon_dodge.turn gap seen);
    gap
  in
  match Wire.read_image_probes path with
  | Ok images ->
      ignore (List.fold_left frame Sv_walk.Pokemon_dodge.on_line images)
  | Error e ->
      prerr_endline (path ^ ": " ^ e);
      exit 1

let beam_spec () =
  let request =
    Wire.json_of_message
      (Request
         {
           id = 1;
           call = Subscribe (Sv_readers.Item_beam.probes ~picture:native);
         })
  in
  print_endline
    (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))

(* One line an image: the beams read, foot x and y and height. *)
let beams path =
  let frame (image, probes) =
    let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
    let text (b : Sv_readers.Item_beam.beam) =
      Printf.sprintf "%.0f,%.0f h%.0f" b.foot_x b.foot_y b.height
    in
    Printf.printf "%s\t%s\n" image
      (String.concat " " (List.map text (Sv_readers.Item_beam.beams m)))
  in
  match Wire.read_image_probes path with
  | Ok images -> List.iter frame images
  | Error e ->
      prerr_endline (path ^ ": " ^ e);
      exit 1

let () =
  match Sys.argv with
  | [| _; "beam_spec" |] -> beam_spec ()
  | [| _; "beams"; path |] -> beams path
  | [| _; "replay"; path; dt |] ->
      replay path (Option.value ~default:100. (float_of_string_opt dt))
  | [| _; "replay"; path; dt; "pale" |] ->
      replay ~pale:true path
        (Option.value ~default:100. (float_of_string_opt dt))
  | [| _; "spec" |] -> spec ()
  | [| _; "read"; path |] -> read path
  | [| _; "alert_spec" |] -> alert_spec ()
  | [| _; "plan"; path |] -> plan path
  | _ ->
      prerr_endline
        "usage: perception_eval spec | read FILE.jsonl | alert_spec | plan \
         FILE.jsonl";
      exit 2
