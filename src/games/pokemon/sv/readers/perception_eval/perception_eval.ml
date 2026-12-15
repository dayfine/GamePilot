(* Scratch (untracked): Sv_readers.Meadow_pokemon and Sv_readers.Ground_ahead
   applied to probe_images output, one JSON line per image, for the offline
   perception score.

   perception_eval spec            the two readers' probes, as subscribe params
   perception_eval read FILE.jsonl each image's sightings (with Wide_berth's
                                   ground position), the ground grid and
                                   Ground_lanes' turn from the line *)

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let spec () =
  let probes =
    Sv_readers.Meadow_pokemon.probes ~picture:native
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
  let sightings = Sv_readers.Meadow_pokemon.sightings m in
  let ground = Sv_readers.Ground_ahead.read m in
  let pokemon =
    List.filter_map Sv_walk.Wide_berth.ground_position sightings
  in
  `Assoc
    [
      ("image", `String image);
      ("sightings", `List (List.map sighting_json sightings));
      ("near", floats ground.near);
      ("far", floats ground.far);
      ( "lanes_turn",
        `Float
          (Sv_walk.Ground_lanes.turn Sv_walk.Wide_berth.on_line ~rim:0.
             ~held:0. ground) );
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

let () =
  match Sys.argv with
  | [| _; "spec" |] -> spec ()
  | [| _; "read"; path |] -> read path
  | _ ->
      prerr_endline "usage: perception_eval spec | read FILE.jsonl";
      exit 2
