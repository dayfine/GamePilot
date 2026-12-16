(* Scratch (untracked): Sv_readers.Meadow_pokemon and Sv_readers.Ground_ahead
   applied to probe_images output, one JSON line per image, for the offline
   perception score.

   perception_eval spec            the two readers' probes, as subscribe params
   perception_eval read FILE.jsonl each image's sightings (with Wide_berth's
                                   ground position), the ground grid and
                                   Ground_lanes' turn from the line
   perception_eval alert_spec      Alert_mark's probe, as subscribe params
   perception_eval plan FILE.jsonl the turn a steered walk standing on its
                                   line would ask for at each frame of a
                                   drive: probe_images lines with t_ms and
                                   stick added, in time order, the probes of
                                   both readers in each *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let spec () =
  let probes =
    (Sv_readers.Meadow_pokemon.probes ~picture:native
    @ Sv_readers.Meadow_pale_pokemon.probes ~picture:native)
    @ Sv_readers.Ground_ahead.probes ~picture:native
  in
  let request =
    Wire.json_of_message (Request { id = 1; call = Subscribe probes })
  in
  print_endline
    (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))

let sighting_json (s : Sv_readers.Meadow_pokemon.sighting) : Yojson.Safe.t =
  let position =
    match Sv_walk.Wide_berth.ground_position s with
    | Some (p : Sv_walk.Wide_berth.pokemon) ->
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
    Sv_readers.Meadow_pokemon.sightings m
    @ Sv_readers.Meadow_pale_pokemon.sightings m
  in
  let ground = Sv_readers.Ground_ahead.read m in
  let pokemon = List.filter_map Sv_walk.Wide_berth.ground_position sightings in
  `Assoc
    [
      ("image", `String image);
      ("sightings", `List (List.map sighting_json sightings));
      ("near", floats ground.near);
      ("far", floats ground.far);
      ( "lanes_turn",
        `Float
          (Sv_walk.Ground_lanes.turn Sv_walk.Wide_berth.on_line ~rim:0. ~held:0.
             ground) );
      ( "berth_turn",
        `Float (Sv_walk.Wide_berth.turn Sv_walk.Wide_berth.on_line pokemon) );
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

(* One frame of a drive: Wide_berth's turn from the line for the Pokémon seen
   along the stick, then Alert_escape's say, its state carried over frames. *)
let plan_frame alert line =
  let open Yojson.Safe.Util in
  let j = Yojson.Safe.from_string line in
  let t_ms = to_number (member "t_ms" j) in
  let stick =
    match to_list (member "stick" j) with
    | [ x; y ] -> (to_number x, to_number y)
    | _ -> (0., 0.)
  in
  let probes =
    match Wire.image_probes_of_json j with
    | Ok (_, p) -> p
    | Error e ->
        prerr_endline e;
        exit 1
  in
  let m : Effects.measurements = { seq = 1; t_ms; probes } in
  let moving = Float.hypot (fst stick) (snd stick) >= 0.2 in
  let pokemon =
    if moving then
      Sv_readers.Meadow_pokemon.sightings m
      @ Sv_readers.Meadow_pale_pokemon.sightings m
      |> List.filter_map Sv_walk.Wide_berth.ground_position
      |> List.map (Sv_walk.Wide_berth.along ~stick)
    else []
  in
  let berth = Sv_walk.Wide_berth.turn Sv_walk.Wide_berth.on_line pokemon in
  let marks = Sv_readers.Alert_mark.marks m in
  let alert =
    Sv_walk.Alert_escape.noticed alert ~t_ms ~stick ~held:0. ~off_line:0. marks
  in
  let turn = Sv_walk.Alert_escape.turn alert ~t_ms ~held:0. ~want:berth in
  print_endline
    (Yojson.Safe.to_string
       (`Assoc
          [
            ("t_ms", `Float t_ms);
            ("pokemon", `Int (List.length pokemon));
            ("marks", `Int (List.length marks));
            ("berth_turn", `Float berth);
            ("fleeing", `Bool (Sv_walk.Alert_escape.fleeing alert ~t_ms));
            ("turn", `Float turn);
          ]));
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
   Wide_berth remembers and asks for on each, the walk never turning (open
   loop). One line a frame: image, Pokémon seen (ahead, side), turn asked. *)
let replay ?(pale = false) path dt_ms =
  let frame berth (image, probes) =
    let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
    let seen =
      (Sv_readers.Meadow_pokemon.sightings m
      @ if pale then Sv_readers.Meadow_pale_pokemon.sightings m else [])
      |> List.filter_map Sv_walk.Wide_berth.ground_position
      |> List.map (Sv_walk.Wide_berth.along ~stick:(0., 1.))
    in
    let berth = Sv_walk.Wide_berth.moved berth ~dt_ms ~deg:0. in
    let berth = Sv_walk.Wide_berth.seen berth seen in
    Printf.printf "%s\t%s\t%.0f\n" image
      (String.concat " "
         (List.map
            (fun (p : Sv_walk.Wide_berth.pokemon) ->
              Printf.sprintf "%.1f/%+.1f" p.ahead p.side)
            seen))
      (Sv_walk.Wide_berth.turn berth seen);
    berth
  in
  match Wire.read_image_probes path with
  | Ok images -> ignore (List.fold_left frame Sv_walk.Wide_berth.on_line images)
  | Error e ->
      prerr_endline (path ^ ": " ^ e);
      exit 1

let () =
  match Sys.argv with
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
