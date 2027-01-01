open Sv_readers
module Estimate = Sv_place.Walk_estimate

let area_of : Floor_underfoot.floor -> Standout_pokemon.area = function
  | Grass -> Standout_lawn.area
  | Cave_stone -> Standout_cave.area

let things area (walk : Sv_dodging.Frame_listener.walk)
    (m : Effects.measurements) =
  let estimate = !(walk.estimate) in
  Picture_on_ground.things ~downhill:walk.downhill
    ~tilt:Estimate.(tilt estimate ~t_ms:(shown_ms estimate m.t_ms))
    ~pokemon:(Standout_pokemon.sightings area m)
    ~marks:(Alert_mark.marks m)
    ~doubtful:(Standout_pokemon.doubtful area m)
    ~curious:(Curious_mark.marks m) ~walkable_ground:(Walkable_ground.read m) ()

let seen area walk m : Sv_avoid.Seen_on_run.t =
  let looked = Standout_pokemon.looked area m in
  {
    things = (if looked then Some (things area walk m) else None);
    ground =
      (if looked then Some (Picture_on_ground.ground (Walkable_ground.read m))
       else None);
    ground_motion = Sv_walk.Ground_flow.bands m;
  }

let look_probes ~picture =
  Standout_pokemon.probes Standout_lawn.area ~picture
  @ Standout_pokemon.probes Standout_cave.area ~picture
  @ Floor_underfoot.probes ~picture
  @ Alert_mark.probes ~picture
  @ Curious_mark.probes ~picture
  @ Walkable_ground.probes ~picture

(* A dialog ends the run, so it is read with its edges: a white Pokémon that
   comes close is no talk. *)
let race_probes ~picture =
  Battle_menu.probes ~picture
  @ Dialog_box.edge_probes ~picture
  @ Sv_walk.Ground_flow.probes ~picture
  @ look_probes ~picture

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

let race_looking ~picture ~probes cs ~started ~stop ~keep =
  Effects.with_probes (race_probes ~picture @ probes) @@ fun () ->
  started (Effects.now ());
  match keep with
  | Some keep -> race_keeping cs ~stop keep
  | None -> race_letting_go cs ~stop

(* A menu, a dialog or a battle shows no floor. *)
let area_seen floor ~(screen : Sv_walk.Walk_and_talk_steps.screen)
    (m : Effects.measurements) =
  if screen.overworld then
    floor := Settled_floor.saw !floor ~t_ms:m.t_ms (Floor_underfoot.read m);
  area_of (Settled_floor.floor !floor)

let race ~listeners ~picture ~screen_of ~floor cs ~walk ~probes ~started ~stop
    ~keep =
  let each tell =
    List.iter tell (listeners : Sv_dodging.Frame_listener.t list)
  in
  let stop_at (m : Effects.measurements) =
    each (fun l -> l.saw m);
    let screen = screen_of m in
    let frame : Sv_walk.Walk_and_talk_steps.raced_frame =
      { screen; measured = m; battle_slot = Battle_menu.read m }
    in
    stop frame (seen (area_seen floor ~screen m) walk m)
  in
  each (fun l -> l.begins walk);
  let theirs =
    List.concat_map (fun l -> l.Sv_dodging.Frame_listener.probes ()) listeners
  in
  let stopped_at =
    race_looking ~picture ~probes:(probes @ theirs) cs ~started ~stop:stop_at
      ~keep
  in
  each (fun l -> l.ended ());
  Option.is_some stopped_at
