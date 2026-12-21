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

let count_and_after ~log known =
  let got = ref (0, []) in
  let read () =
    got := Party_summary.read_after ~log ~known:(List.length known) ()
  in
  Result.map (fun () -> !got) (Menu_input.run read)

let all_read ~log ~known count =
  log
    (Printf.sprintf
       "Party: %d members kept from the start, the party menu shows %d: \
        reading every member."
       known count);
  read ~log

let kept_and_after ~log kept count later =
  log
    (Printf.sprintf
       "Party: slots 1-%d as kept from the start; the party menu shows %d."
       (List.length kept) count);
  Ok (kept @ later)

let read_with_kept ~log ~kept =
  let known = List.length kept in
  let use (count, later) =
    if count < known then all_read ~log ~known count
    else kept_and_after ~log kept count later
  in
  if known = 0 then read ~log else Result.bind (count_and_after ~log kept) use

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
  | ranked ->
      (* The base plan's other moves (a lone lead's status moves) after the
         ranked attacks, in its order. *)
      let rest = List.filter (fun s -> not (List.mem s ranked)) base.lead in
      { base with lead = ranked @ rest }

let plan_for_foes ?(spa_stage = 0) ?(acc_stage = 0) ~foes party =
  Result.bind (plan party) (fun base ->
      match (Lazy.force move_powers, party) with
      | Ok table, (lead : Room_policy.member) :: _ when lead.slot = 1 ->
          Ok (rerank_lead ~spa_stage ~acc_stage table ~foes lead base)
      | _ -> Ok base)

let battler_option = "battler"
let species_of (m : Room_policy.member) = m.species
let same_species a b = String.lowercase_ascii a = String.lowercase_ascii b

let not_in_party ~battler party =
  Failure.cause ~repeats:true "battler_not_in_party"
    (Printf.sprintf
       "--options %s=%s: no %s in the party (%s); withdraw it first"
       battler_option battler battler
       (String.concat ", " (List.map species_of party)))

let battler_slot ~battler party =
  match List.find_opt (fun m -> same_species (species_of m) battler) party with
  | Some (m : Room_policy.member) -> Ok m.slot
  | None -> Error (not_in_party ~battler party)

let led_by slot base =
  Result.map_error
    (Failure.cause ~repeats:true "battler_no_damaging_move")
    (Choice.led_by slot base)

let plan_led_by ~battler party =
  let ( let* ) = Result.bind in
  let* slot = battler_slot ~battler party in
  let* base = plan party in
  led_by slot base
