(* The partner's own move slots in a double, tried in order past the ones the
   game refused before; the shared script's [moves] and refusals stay the
   left battler's. Every slot refused is the script's one refusal. *)
let rec partner_move ~refused (steps : unit Pokemon_battle.Battle.game_steps)
    ~target ~expect = function
  | [] -> Pokemon_battle.Battle.Refused
  | slot :: rest -> (
      match steps.use_move ~slot ~target ~expect with
      | Refused | Blocked ->
          refused := slot :: !refused;
          partner_move ~refused steps ~target ~expect rest
      | result -> result)

let wrap ~turn ~partner_moves (steps : unit Pokemon_battle.Battle.game_steps) =
  let refused = ref [] in
  let use_move ~slot ~target ~expect =
    if Double_turn.position turn = Double_turn.Left then
      steps.use_move ~slot ~target ~expect
    else
      partner_move ~refused steps ~target ~expect
        (List.filter (fun s -> not (List.mem s !refused)) partner_moves)
  in
  { steps with use_move }
