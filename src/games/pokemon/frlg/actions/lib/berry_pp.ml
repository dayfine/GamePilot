module J = Json_field
module M = Menu_input
module S = Pokemon_battle.Scripted_battle

type plan = {
  species : string;
  move : string;
  backup_move : string;
  pace : Grid_geometry.Direction.t;
}

(* The fields are read last first, the order in which the decoder that raised
   read them, so args with two bad fields report the same one. *)
let read_plan ~where args =
  let ( let* ) = J.( let* ) and ( let+ ) = J.( let+ ) in
  let* pace = Grid_maps.Grid_field.direction ~where "pace" args in
  let* backup_move = J.string ~where "backup_move" args in
  let* move = J.string ~where "move" args in
  let+ species = J.string ~where "species" args in
  { species; move; backup_move; pace }

let decode = Action_args.decode ~action:"prepare_berry_pp" read_plan

let apply_options options (plan : plan) =
  let species =
    Option.value (Run_options.find options "sweeper") ~default:plan.species
  in
  let move =
    Option.value (Run_options.find options "depleted-move") ~default:plan.move
  in
  { plan with species; move }

let script ~move_slot ~backup_slot =
  Pokemon_battle.Battle_script.make
    (Attack
       { slots = [ move_slot; backup_slot ]; target = Default; backups = [] })

let max_battles = 64

type game_steps = {
  lead : unit -> string option;
  known_moves : slot:int -> string list;
  find_battle : unit -> unit;
  battle :
    Frlg_readers.Bag_screen.pocket Pokemon_battle.Battle_script.t -> S.outcome;
  log : string -> unit;
}

let lead_slot = 1

let slot_of known species move =
  match List.find_index (String.equal move) known with
  | Some i -> i
  | None ->
      M.fail "berry_pp_missing_move"
        (Printf.sprintf "%s knows no %s" species move)

(* One wild battle: [true] once the game refused the move in it. The fork turns
   in place, reading the facing; with no facing reader, turning stepped off the
   grass, so the battles are paced for ({!Pacing}). The fork's shiny check,
   Super Potion and poison stop are left out: no reader for them. *)
let fight game_steps script n =
  game_steps.find_battle ();
  match game_steps.battle script with
  | S.Failed { why; _ } ->
      M.fail "berry_pp_battle_failed" (Printf.sprintf "battle %d: %s" n why)
  | S.Over summary ->
      game_steps.log
        (Printf.sprintf "Berry PP: battle %d %s." n
           (S.describe (S.Over summary)));
      summary.refusals > 0

(* The fork counts the move's PP down off the summary; with no PP reader, the
   move is used until the game refuses it, one battle more than the fork when
   the last PP went on a battle's last turn. The fork's closing turn to the
   event's facing is left out (no facing reader). *)
let rec battles game_steps plan script n =
  if n > max_battles then
    M.fail "berry_pp_out_of_battles"
      (Printf.sprintf "%s still has PP after %d battles" plan.move max_battles)
  else if fight game_steps script n then
    game_steps.log
      (Printf.sprintf "Berry PP: %s has no PP left after %d battles." plan.move
         n)
  else battles game_steps plan script (n + 1)

let backup_slot_of known species ~depleted ~preferred =
  match List.find_index (String.equal preferred) known with
  | Some i -> i
  | None -> (
      let fallback m =
        m <> depleted && not (Frlg_battle.Attack_choice.is_two_turn m)
      in
      match List.find_index fallback known with
      | Some i -> i
      | None -> slot_of known species preferred)

let run game_steps plan =
  (match game_steps.lead () with
  | Some s when s = plan.species -> ()
  | lead ->
      M.fail "berry_pp_wrong_lead"
        (Printf.sprintf "%s leads, not %s"
           (Option.value lead ~default:"no one")
           plan.species));
  let known = game_steps.known_moves ~slot:lead_slot in
  let move_slot = slot_of known plan.species plan.move in
  let backup_slot =
    backup_slot_of known plan.species ~depleted:plan.move
      ~preferred:plan.backup_move
  in
  battles game_steps plan (script ~move_slot ~backup_slot) 1
