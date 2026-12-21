(* GamePilot's own: the lead's moves ranked against the foe out, its name read
   from the battle screen when a foe comes out: the foe's HP box gone from the
   battle screen and back. *)

type watch = { mutable gone : bool }

let watch () = { gone = true }

let see w (f : Frlg_battle.Battle_look.facts) =
  if (not f.foe_box) && f.player_box then w.gone <- true

let came_out w () =
  let gone = w.gone in
  w.gone <- false;
  gone

let tracked ~read ~came_out ~rank =
  let kept = ref None in
  fun () ->
    let fresh = came_out () in
    match !kept with
    | Some ranked when not fresh -> Some ranked
    | Some _ | None ->
        kept := Option.bind (read ()) rank;
        !kept

type t = {
  choose_slots : unit -> int list option;
  on_frame : Effects.measurements -> unit;
}

let none = { choose_slots = (fun () -> None); on_frame = ignore }

let ranked_against (lead : Room_policy.member) foe =
  match Trainer_attackers.plan_for_foes ~foes:[ foe ] [ lead ] with
  | Ok p -> Some p.lead
  | Error _ -> None

let slots_for_foe ~log candidates lead =
  let w = watch () in
  {
    choose_slots =
      tracked
        ~read:(fun () -> Checkpoint_battles.read_active_foe ~log candidates)
        ~came_out:(came_out w) ~rank:(ranked_against lead);
    on_frame = (fun m -> see w (Frlg_battle.Battle_look.of_measurements m));
  }

let lone_lead options party =
  let battler = Run_options.find options Trainer_attackers.battler_option in
  match (party, battler) with
  | Some ((lead : Room_policy.member) :: _), None when lead.slot = 1 ->
      Some lead
  | _ -> None

let walk_chooser ~log ~options party =
  match lone_lead options party with
  | Some lead -> slots_for_foe ~log Frlg_battle.Kanto_types.species lead
  | None -> none

let battle_on t c =
  Checkpoint_battles.battle_on ~on_frame:c.on_frame t
    (fun (steps : _ Pokemon_battle.Battle.game_steps) ->
      { steps with choose_slots = c.choose_slots })
