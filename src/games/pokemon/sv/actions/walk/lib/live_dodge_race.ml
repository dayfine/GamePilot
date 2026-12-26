open Sv_readers

let seen m : Dodge_sticks.seen =
  {
    looked = true;
    pokemon = Overworld_pokemon.sightings m;
    marks = Alert_mark.marks m;
    doubtful = [];
    curious = Curious_mark.marks m;
    walkable_ground = Some (Walkable_ground.read m);
    landmark = [];
    ground = None;
    rocks = [];
    keyframe = None;
    corridor = None;
    pack_width = None;
    ground_motion = Visual_stall.unread;
  }

let look_probes ~picture =
  Overworld_pokemon.probes ~picture
  @ Alert_mark.probes ~picture
  @ Curious_mark.probes ~picture
  @ Walkable_ground.probes ~picture

(* One look takes the daemon longer than the time between two pictures. This is
   rest enough for it to catch up, and short enough that two looks in a row are
   within {!Alert_escape}'s gap for one "!". *)
let rest_ms = 75.

let looked_at ~looks (m : Effects.measurements) =
  List.exists (fun (id, _) -> List.mem id looks) m.probes

(* No battle menu, dialog or fade: without a look the picture says nothing. *)
let plain_overworld (f : Walk_and_talk_steps.raced_frame) =
  f.screen.overworld
  && f.screen.dialog = No_dialog
  && Option.is_none f.battle_slot

let race_looking ~picture cs ~started ~stop =
  Effects.with_probes (Battle_menu.probes ~picture) @@ fun () ->
  Effects.with_sampled_probes ~rest_ms (look_probes ~picture) @@ fun () ->
  started (Effects.now ());
  match Effects.race cs ~stop with
  | Effects.Stopped m -> Some m.t_ms
  | Effects.Finished _ -> None

let race ?place_log ~picture ~screen_of cs ~started ~stop =
  let log_place f = Option.iter f place_log in
  let looks =
    List.map (fun (p : Wire.probe_spec) -> p.id) (look_probes ~picture)
  in
  let stop_at (m : Effects.measurements) =
    let battle_slot = Battle_menu.read m in
    log_place (Live_place_log.saw m ~in_battle:(Option.is_some battle_slot));
    let frame : Walk_and_talk_steps.raced_frame =
      { screen = screen_of m; t_ms = m.t_ms; battle_slot }
    in
    (looked_at ~looks m || not (plain_overworld frame)) && stop frame (seen m)
  in
  let started t_ms =
    started t_ms;
    log_place (Live_place_log.sent cs ~t_ms)
  in
  log_place Live_place_log.choose_maps;
  let stopped_at = race_looking ~picture cs ~started ~stop:stop_at in
  log_place (Live_place_log.race_ended ~stopped_at);
  Option.is_some stopped_at
