open Sv_readers

let seen m : Dodge_sticks.seen =
  {
    pokemon = Overworld_pokemon.sightings m;
    marks = Alert_mark.marks m;
    curious = Curious_mark.marks m;
    walkable_ground = Some (Walkable_ground.read m);
    landmark = [];
    ground = None;
    rocks = [];
    keyframe = None;
    corridor = None;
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

let race ~picture ~screen_of cs ~started ~stop =
  let look_probes = look_probes ~picture in
  let looks = List.map (fun (p : Wire.probe_spec) -> p.id) look_probes in
  let stop_at (m : Effects.measurements) =
    let frame : Walk_and_talk_steps.raced_frame =
      { screen = screen_of m; t_ms = m.t_ms; battle_slot = Battle_menu.read m }
    in
    (looked_at ~looks m || not (plain_overworld frame)) && stop frame (seen m)
  in
  Effects.with_probes (Battle_menu.probes ~picture) @@ fun () ->
  Effects.with_sampled_probes ~rest_ms look_probes @@ fun () ->
  started (Effects.now ());
  match Effects.race cs ~stop:stop_at with
  | Effects.Stopped _ -> true
  | Effects.Finished _ -> false
