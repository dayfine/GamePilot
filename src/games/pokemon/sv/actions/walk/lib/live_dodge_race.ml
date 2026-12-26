open Sv_readers

let seen m : Dodge_sticks.seen =
  {
    looked = Option.is_some (Effects.probe m Standout_pokemon.probe_id);
    pokemon = Standout_pokemon.sightings m;
    marks = Alert_mark.marks m;
    doubtful = Standout_pokemon.doubtful m;
    curious = Curious_mark.marks m;
    walkable_ground = Some (Walkable_ground.read m);
    landmark = [];
    ground = None;
    rocks = [];
    keyframe = None;
    corridor = None;
    pack_width = Player_pack.width m;
    ground_motion = Visual_stall.bands m;
  }

let look_probes ~picture =
  Standout_pokemon.probes ~picture
  @ Alert_mark.probes ~picture
  @ Curious_mark.probes ~picture
  @ Walkable_ground.probes ~picture

(* Read on every picture: the battle's menu, and the ground's motion, which is
   measured between two pictures 0.2 s apart. *)
let every_picture ~picture =
  Battle_menu.probes ~picture @ Visual_stall.probes ~picture

(* A look takes the daemon longer than the time between two pictures. With this
   rest it has caught up before the next one, three times a second. *)
let rest_ms = 230.

(* [stop] is asked once a frame: the swap goes by its answer. *)
let race_keeping cs ~stop keep =
  let stopped = ref false in
  let stop m =
    stopped := stop m;
    !stopped && not (keep ())
  in
  match Effects.race_to_swap cs ~stop ~swap:(fun _ -> !stopped) with
  | Swap_due m | Ended (Stopped m) -> Some m.t_ms
  | Ended (Finished _) -> None

let race_letting_go cs ~stop =
  match Effects.race cs ~stop with
  | Effects.Stopped m -> Some m.t_ms
  | Effects.Finished _ -> None

let race_looking ~picture ~far_view cs ~started ~stop ~keep =
  Effects.with_probes (every_picture ~picture) @@ fun () ->
  Effects.with_sampled_probes ~rest_ms (look_probes ~picture @ far_view)
  @@ fun () ->
  started (Effects.now ());
  match keep with
  | Some keep -> race_keeping cs ~stop keep
  | None -> race_letting_go cs ~stop

let race ?place_log ~picture ~screen_of cs ~started ~stop ~keep =
  let log_place f = Option.iter f place_log in
  let stop_at (m : Effects.measurements) =
    let battle_slot = Battle_menu.read m in
    log_place (Live_place_log.saw m ~in_battle:(Option.is_some battle_slot));
    let frame : Walk_and_talk_steps.raced_frame =
      { screen = screen_of m; t_ms = m.t_ms; battle_slot }
    in
    stop frame (seen m)
  in
  let started t_ms =
    started t_ms;
    log_place (Live_place_log.sent cs ~t_ms)
  in
  let far_view = Option.fold ~none:[] ~some:Live_place_log.far_view place_log in
  log_place Live_place_log.choose_maps;
  let stopped_at =
    race_looking ~picture ~far_view cs ~started ~stop:stop_at ~keep
  in
  log_place (Live_place_log.race_ended ~stopped_at);
  Option.is_some stopped_at
