open Sv_readers

let ( let* ) = Result.bind
let map_asset_path map = "src/games/pokemon/sv/assets/maps/" ^ map ^ ".pgm"

let load_reference_file cache ~map =
  let path = map_asset_path map in
  let loaded =
    let* bytes = Repo_io.Repo_files.read_bytes path in
    Minimap_position.of_pgm bytes
  in
  match loaded with
  | Ok r ->
      Hashtbl.replace cache map r;
      Ok r
  | Error e ->
      Error
        (Engine_run.Failure.cause ~repeats:true "missing_map" (path ^ ": " ^ e))

let load_reference cache ~map =
  match Hashtbl.find_opt cache map with
  | Some r -> Ok r
  | None -> load_reference_file cache ~map

let local_search_radius = 80.

let to_leg_point ({ x; y } : Minimap_position.point) : Stick_walk.Map_leg.point
    =
  { x; y }

(* A whole-map search after a local miss takes a match only at
   [lost_min_score], so icons inside the ring sinking a local match cannot lock
   onto a distant false peak across the map. Clean frames score 0.55 to 0.87
   ({!Minimap_position.min_score}). An event's first read has no last position
   and keeps [Minimap_position.min_score]. *)
let lost_min_score = 0.45

let global_bar = function
  | Some (prev : Minimap_position.point) ->
      ( lost_min_score,
        Printf.sprintf "no match within %.0f px of (%.1f, %.1f)"
          local_search_radius prev.x prev.y )
  | None -> (Minimap_position.min_score, "no last position")

let take_global ~log prev_opt ({ point; score } : Minimap_position.match_result)
    =
  let bar, from = global_bar prev_opt in
  let taken = score >= bar in
  log
    (Printf.sprintf
       "SV minimap: %s; whole map best (%.1f, %.1f) scores %.2f (%s, needs \
        %.2f)."
       from point.x point.y score
       (if taken then "taken" else "dropped")
       bar);
  if taken then Some point else None

let global_search ~log reference ~north_rad m prev_opt =
  Option.bind
    (Minimap_position.read_match reference ~north_rad m)
    (take_global ~log prev_opt)

(* A match within [local_search_radius] of the last position is taken from
   [local_min_score], under {!Minimap_position.min_score}: a false peak there
   is at most that far off, and icon clutter can drop a true match near
   0.26. *)
let local_min_score = 0.20

let local_search reference ~north_rad m prev =
  match
    Minimap_position.read_match
      ~around:(prev, local_search_radius)
      reference ~north_rad m
  with
  | Some { point; score } when score >= local_min_score -> Some point
  | _ -> None

let search_with_hint ~log reference ~north_rad m prev_opt =
  match Option.bind prev_opt (local_search reference ~north_rad m) with
  | Some _ as local -> local
  | None -> global_search ~log reference ~north_rad m prev_opt

let locate_with_hint ~log reference ~last_pos ~north_rad m =
  let hit = search_with_hint ~log reference ~north_rad m !last_pos in
  Option.iter (fun p -> last_pos := Some p) hit;
  Option.map to_leg_point hit

(* The N's angle: the radar's, or, when icons hide it, the minimap matched
   against the map near the last position ({!Minimap_heading}). *)
let north_of_frame reference ~last_pos m =
  match Radar_north.read m with
  | Some _ as n -> n
  | None ->
      Option.bind !last_pos (fun around ->
          Minimap_heading.read reference ~around m)

let locate_in_frame ~log reference ~last_pos m =
  Option.bind (north_of_frame reference ~last_pos m) (fun north_rad ->
      locate_with_hint ~log reference ~last_pos ~north_rad m)

let minimap_frame ~picture () =
  Effects.with_probes (Minimap_position.probes ~picture) (fun () ->
      Switch.Fresh_frame.read ())

let read_north_by_map_live ~picture cache last_map last_pos () =
  Option.bind
    (Option.bind !last_map (Hashtbl.find_opt cache))
    (fun reference ->
      Option.bind
        (minimap_frame ~picture ())
        (north_of_frame reference ~last_pos))

(* Where a checkpoint's walks last believed the player was (a read or a
   dead-reckoned spot), on which map and when. An event's first read searches
   near it, and when that read fails takes it once, if it is on the same map
   and under [memory_ms] old: wild Pokémon icons can hide a standing player's
   minimap. *)
type memory = {
  mutable last : (string * Stick_walk.Map_leg.point * float) option;
}

let memory () = { last = None }
let memory_ms = 20_000.

let recalled memory ~map =
  match memory.last with
  | Some (m, p, t) when m = map && Effects.now () -. t < memory_ms -> Some p
  | _ -> None

let to_minimap_point ({ x; y } : Stick_walk.Map_leg.point) :
    Minimap_position.point =
  { x; y }

let remember memory ~map = function
  | Some p -> memory.last <- Some (map, p, Effects.now ())
  | None -> ()

let log_fall_back ~log (q : Stick_walk.Map_leg.point) =
  log
    (Printf.sprintf
       "SV minimap: no read at the walk's start; going on from the last walk's \
        end (%.0f, %.0f)."
       q.x q.y)

let fall_back ~log memory ~map =
  let p = recalled memory ~map in
  Option.iter (log_fall_back ~log) p;
  memory.last <- None;
  p

let read_position_live ~log ~picture ~memory cache last_map last_pos ~map ~last
    =
  let* reference = load_reference cache ~map in
  last_map := Some map;
  let start = Option.is_none last in
  let hint = if start then recalled memory ~map else last in
  Option.iter (fun p -> last_pos := Some (to_minimap_point p)) hint;
  let frame = minimap_frame ~picture () in
  let hit = Option.bind frame (locate_in_frame ~log reference ~last_pos) in
  let pos =
    match hit with None when start -> fall_back ~log memory ~map | _ -> hit
  in
  remember memory ~map (if Option.is_some pos then pos else last);
  Ok pos

let map_frame ~picture () =
  Effects.with_probes (Map_position.probes ~picture) (fun () ->
      Switch.Fresh_frame.read ())

(* The map's window against [map]'s reference, while the map is open. *)
let read_map_position_live ~log ~picture cache ~map ~around =
  match load_reference cache ~map with
  | Error (c : Engine_run.Failure.cause) ->
      log ("SV map check: " ^ c.detail);
      None
  | Ok reference ->
      Option.bind (map_frame ~picture ())
        (Map_position.read_match ~around reference)

let on_land_live cache ~map ({ x; y } : Stick_walk.Map_leg.point) =
  match load_reference cache ~map with
  | Ok reference ->
      Map_ground.on_land (Minimap_position.reference_pgm reference) ~x ~y
  | Error _ -> None
