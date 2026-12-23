module Battle_menu = Sv_readers.Battle_menu

let landmark_assets = "src/games/pokemon/sv/assets/landmarks/"

let template_watch ~picture (landmark : Camera_aim.landmark) =
  match Repo_io.Repo_files.read_bytes (landmark_assets ^ landmark.template) with
  | Error _ -> None
  | Ok template_png ->
      Result.to_option
        (Switch.Landmark_aim.watch ~picture ~template_png landmark)

let surface_of :
    Sv_rules.Walk_args.corridor_surface -> Sv_readers.Corridor_surface.surface =
  function
  | Grass -> Grass
  | Rock_trail -> Rock_trail
  | Cave_stone -> Cave_stone

let meadow_seen ~watch ~keyframes ~surface ~ground m : Dodge_sticks.seen =
  let pokemon =
    match surface with
    | Some Sv_readers.Corridor_surface.Cave_stone ->
        Sv_readers.Overworld_pokemon.sightings m
        @ Sv_readers.Overworld_pokemon.cave_sightings m
    | _ -> Sv_readers.Overworld_pokemon.sightings m
  in
  {
    pokemon;
    landmark =
      Option.fold ~none:[]
        ~some:(fun (w : Switch.Landmark_aim.watch) -> w.read m)
        watch;
    ground = (if ground then Some (Sv_readers.Ground_ahead.read m) else None);
    marks = Sv_readers.Alert_mark.marks m;
    curious = Sv_readers.Curious_mark.marks m;
    rocks = [];
    keyframe =
      Option.bind keyframes (fun (k : Keyframe_watch.watch) -> k.read m);
    corridor = Option.map (fun s -> Live_corridor.read_surface s m) surface;
    walkable_ground = Some (Sv_readers.Walkable_ground.read m);
  }

let meadow_probes ~picture ~watch ~keyframes ~surface ~ground =
  let lanes = if ground then Sv_readers.Ground_ahead.probes ~picture else [] in
  let corridor_ps = Live_corridor.probes ~picture ?surface () in
  let followed =
    Option.fold ~none:[]
      ~some:(fun (w : Switch.Landmark_aim.watch) -> w.probes)
      watch
  in
  let kf_ps =
    Option.fold ~none:[]
      ~some:(fun (k : Keyframe_watch.watch) -> k.probes)
      keyframes
  in
  Battle_menu.probes ~picture
  @ Sv_readers.Overworld_pokemon.probes ~picture
  @ Sv_readers.Alert_mark.probes ~picture
  @ Sv_readers.Curious_mark.probes ~picture
  @ Sv_readers.Walkable_ground.probes ~picture
  @ Visual_stall.probes ~picture
  @ followed @ kf_ps @ lanes @ corridor_ps

let record_corridor_stall ~corridor_st ~surface ~far_band ~stall_action
    (m : Effects.measurements) =
  Option.iter
    (fun cell ->
      Option.iter (fun fb -> cell := Some fb) (Sv_readers.Far_band.read m))
    far_band;
  match corridor_st with
  | Some cs_st -> (
      match Live_corridor.check_stall cs_st ?surface ~t_ms:m.t_ms m with
      | Some action -> stall_action := Some action
      | None -> ())
  | None -> ()

let finish_corridor_stall ~log ~stalled = function
  | Some (Live_corridor.Escape (held_ms, open_dir)) ->
      log
        (Printf.sprintf "SV corridor: stalled %d ms, escaping %s" held_ms
           (if open_dir >= 0. then "right" else "left"));
      ignore
        (Effects.submit (Live_corridor.escape_commands open_dir)
          : Wire.batch_done);
      Option.iter (fun r -> r := None) stalled
  | Some (Live_corridor.Abort held_ms) ->
      log (Printf.sprintf "SV corridor: stalled %d ms, aborting leg" held_ms);
      Option.iter (fun r -> r := Some held_ms) stalled
  | None -> ()

let race ~picture ~log ~screen_of ?(started = ignore) ?follow ?keyframe
    ?corridor ?corridor_state ?stalled ?far_band ~ground cs ~stop =
  let surface = Option.map surface_of corridor in
  let watch = Option.bind follow (template_watch ~picture) in
  let keyframes =
    Option.bind keyframe (fun g -> Result.to_option (Keyframe_watch.watch g))
  in
  let stall_action = ref None in
  let frame (m : Effects.measurements) : Walk_and_talk_steps.raced_frame =
    { screen = screen_of m; t_ms = m.t_ms; battle_slot = Battle_menu.read m }
  in
  let stop (m : Effects.measurements) =
    let rf = frame m in
    if rf.screen.overworld then
      record_corridor_stall ~corridor_st:corridor_state ~surface ~far_band
        ~stall_action m;
    Option.is_some !stall_action
    || stop rf (meadow_seen ~watch ~keyframes ~surface ~ground m)
  in
  let ps = meadow_probes ~picture ~watch ~keyframes ~surface ~ground in
  Effects.with_probes ps (fun () ->
      started (Effects.now ());
      let res =
        match Effects.race cs ~stop with
        | Effects.Stopped _ -> true
        | Effects.Finished _ -> false
      in
      finish_corridor_stall ~log ~stalled !stall_action;
      res)
