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

let search_with_hint reference ~north_rad m prev_opt =
  let local =
    Option.bind prev_opt (fun prev ->
        Minimap_position.read
          ~around:(prev, local_search_radius)
          reference ~north_rad m)
  in
  match local with
  | Some _ -> local
  | None -> Minimap_position.read reference ~north_rad m

let locate_with_hint reference ~last_pos ~north_rad m =
  let hit = search_with_hint reference ~north_rad m !last_pos in
  Option.iter (fun p -> last_pos := Some p) hit;
  Option.map to_leg_point hit

let read_position_live ~picture cache last_pos ~map =
  let* reference = load_reference cache ~map in
  let frame =
    Effects.with_probes (Minimap_position.probes ~picture) (fun () ->
        Switch.Fresh_frame.read ())
  in
  let pos =
    match frame with
    | None -> None
    | Some m -> (
        match Radar_north.read m with
        | None -> None
        | Some north_rad -> locate_with_hint reference ~last_pos ~north_rad m)
  in
  Ok pos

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
  let last_pos = ref None in
  let steps : Walk_and_talk.game_steps =
    {
      read_screen;
      read_position = read_position_live ~picture cache last_pos;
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
