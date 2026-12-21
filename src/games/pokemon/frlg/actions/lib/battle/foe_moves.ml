(* GamePilot's own: the lead's moves ranked against the foe out, its name read
   from the battle screen once per foe; each turn only that one name is
   checked. *)

let tracked ~read ~still_out ~rank =
  let kept = ref None in
  let fresh () =
    kept :=
      Option.bind (read ()) (fun foe ->
          Option.map (fun ranked -> (foe, ranked)) (rank foe));
    Option.map snd !kept
  in
  fun () ->
    match !kept with
    | Some (foe, ranked) when still_out foe -> Some ranked
    | Some _ | None -> fresh ()

let ranked_against (lead : Room_policy.member) foe =
  match Trainer_attackers.plan_for_foes ~foes:[ foe ] [ lead ] with
  | Ok p -> Some p.lead
  | Error _ -> None

let slots_for_foe ~log candidates lead =
  tracked
    ~read:(fun () -> Checkpoint_battles.read_active_foe ~log candidates)
    ~still_out:(fun foe ->
      Checkpoint_battles.read_active_foe ~log:ignore [ foe ] = Some foe)
    ~rank:(ranked_against lead)

let with_slots choose (steps : _ Pokemon_battle.Battle.game_steps) =
  { steps with choose_slots = choose }

let lone_lead options party =
  let battler = Run_options.find options Trainer_attackers.battler_option in
  match (party, battler) with
  | Some ((lead : Room_policy.member) :: _), None when lead.slot = 1 ->
      Some lead
  | _ -> None

let walk_chooser ~log ~options party =
  match lone_lead options party with
  | Some lead -> slots_for_foe ~log Frlg_battle.Kanto_types.species lead
  | None -> fun () -> None
