module Choice = Frlg_battle.Attack_choice
module Powers = Frlg_battle.Move_powers
module Failure = Pokemon_engine.Failure

let move_powers_file = "src/games/pokemon/frlg/assets/move_powers.txt"

let members party =
  List.map
    (fun (m : Room_policy.member) : Choice.member ->
      { slot = m.slot; moves = Option.value m.moves ~default:[] })
    party

let choose table members =
  Result.map_error
    (Failure.cause "no_damaging_move")
    (Choice.choose table members)

let read ~log =
  let party = ref [] in
  let read_party () =
    party :=
      Party_summary.read ~log
        ~read_level:(fun _ -> false)
        ~read_moves:(fun _ -> true)
        ()
  in
  Result.map (fun () -> !party) (Menu_input.run read_party)

let move_powers =
  lazy
    (Result.bind
       (Repo_io.Repo_files.read_bytes move_powers_file)
       Powers.of_string
    |> Result.map_error (Failure.cause ~repeats:true "no_move_data"))

let plan party =
  Result.bind (Lazy.force move_powers) (fun table ->
      choose table (members party))

let rerank_lead ~spa_stage ~acc_stage table ~foes (lead : Room_policy.member)
    (base : Frlg_battle.Attack_choice.plan) =
  let moves = Option.value lead.moves ~default:[] in
  match
    Frlg_battle.Move_matchup.rank_moves ~spa_stage ~acc_stage table
      ~lead_species:(Some lead.species) ~foes moves
  with
  | [] -> base
  | lead -> { base with lead }

let plan_for_foes ?(spa_stage = 0) ?(acc_stage = 0) ~foes party =
  Result.bind (plan party) (fun base ->
      match (Lazy.force move_powers, party) with
      | Ok table, (lead : Room_policy.member) :: _ when lead.slot = 1 ->
          Ok (rerank_lead ~spa_stage ~acc_stage table ~foes lead base)
      | _ -> Ok base)
