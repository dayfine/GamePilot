open Sv_readers

let ( let* ) = Result.bind

let screen_of m : Walk_and_talk.screen =
  {
    menu_open = Main_menu.cursor m <> None || Menu_highlight.shown m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
    map = Map_screen.read m;
    map_region = Map_region.read m;
    north = Radar_north.read m;
  }

let read_screen () =
  Option.fold ~none:Walk_and_talk.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let probes ~picture (t : Live_overworld.templates) =
  Main_menu.probes ~picture @ Yes_no.probes ~picture
  @ Dialog_box.probes ~picture @ Overworld.probes ~picture
  @ Map_screen.probes ~picture
      ~exit:(Effects.upload_template t.exit)
      ~rotate:(Effects.upload_template t.rotate)
  @ Radar_north.probes ~picture ~template:(Effects.upload_template t.north)
  @ Menu_highlight.probes ~picture

let holding_probes ~picture t f = Effects.with_probes (probes ~picture t) f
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
   [lost_min_score]. 02.18's console runs (2026-12-06, Scarlet, night) read
   (1963, 713) after a flee beside Cortondo West's Pokémon Center: the Center
   and fly icons inside the ring sank the local match under
   [Minimap_position.min_score], and the whole-map search took a false peak
   944 px east. Every later local search then locked on to it. Clean frames
   score 0.55 to 0.87 ({!Minimap_position.min_score}). An event's first read
   has no last position and keeps [Minimap_position.min_score]: the third run
   (same spot, mounted) found nothing at 0.45 there. *)
let lost_min_score = 0.45

let global_bar prev_opt =
  match prev_opt with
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
   is at most that far off. 02.18's fourth console run (2026-12-06, Scarlet,
   night) found the true spot, (1179, 1264) beside Cortondo West's Pokémon
   Center, at 0.26 after a flee. *)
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

let read_position_live ~log ~picture cache last_map last_pos ~map =
  let* reference = load_reference cache ~map in
  last_map := Some map;
  let frame = minimap_frame ~picture () in
  Ok (Option.bind frame (locate_in_frame ~log reference ~last_pos))

let read_battle_slot_live ~picture () =
  let frame =
    Effects.with_probes (Battle_menu.probes ~picture) (fun () ->
        Switch.Fresh_frame.read ())
  in
  Option.bind frame Battle_menu.read

let read_move_slot_live ~picture () =
  let frame =
    Effects.with_probes (Battle_move_menu.probes ~picture) (fun () ->
        Switch.Fresh_frame.read ())
  in
  Option.bind frame Battle_move_menu.read

let run ~picture ~log ~wild_battle t play =
  let cache = Hashtbl.create 4 in
  let last_pos = ref None and last_map = ref None in
  let steps : Walk_and_talk.game_steps =
    {
      read_screen;
      read_position = read_position_live ~log ~picture cache last_map last_pos;
      read_north_by_map =
        read_north_by_map_live ~picture cache last_map last_pos;
      read_battle_slot = read_battle_slot_live ~picture;
      read_move_slot = read_move_slot_live ~picture;
      wild_battle;
      submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
      race =
        (fun cs ~stop ->
          match Effects.race cs ~stop:(fun m -> stop (screen_of m)) with
          | Effects.Stopped _ -> true
          | Effects.Finished _ -> false);
      now = Effects.now;
      log;
    }
  in
  holding_probes ~picture t (fun () -> play steps)

(* A failed end save may come from a wild battle that started after the last
   walk: end it ({!Walk_wild_battle.clear}) and save once more. A save that works
   sends what it always did, so the recorded replays still match. *)
let end_save ~picture ~log ~wild_battle t () =
  let save = Sv_actions.Live_tutorial_save.run ~picture ~log in
  let clear steps =
    Walk_wild_battle.clear
      (Walk_and_talk.battle_steps steps ~name:"end save")
      ~choice:steps.Walk_and_talk.wild_battle
  in
  match save () with
  | Ok () -> Ok ()
  | Error _ as failed -> (
      match run ~picture ~log ~wild_battle t clear with
      | Ok () -> save ()
      | Error _ -> failed)
