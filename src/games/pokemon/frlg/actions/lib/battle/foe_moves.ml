(* GamePilot's own: the lead's moves ranked against the foe out, its name read
   from the battle screen once per foe. *)

let slots_for_foe ~log candidates (lead : Room_policy.member) () =
  match Checkpoint_battles.read_active_foe ~log candidates with
  | None -> None
  | Some foe -> (
      match Trainer_attackers.plan_for_foes ~foes:[ foe ] [ lead ] with
      | Ok p -> Some p.lead
      | Error _ -> None)

let once_per_foe choose =
  let kept = ref None in
  let read () =
    match !kept with
    | Some _ as slots -> slots
    | None ->
        kept := choose ();
        !kept
  in
  (read, fun () -> kept := None)

let per_foe choose (steps : _ Pokemon_battle.Battle.game_steps) =
  let choose_slots, forget = once_per_foe choose in
  let answer_use_next yes =
    forget ();
    steps.answer_use_next yes
  in
  { steps with choose_slots; answer_use_next }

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
