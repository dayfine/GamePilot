module Choice = Pokemon_attack_choice.Attack_choice
module Powers = Pokemon_attack_choice.Move_powers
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
