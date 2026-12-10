(* The partner's own move slots in a double, then the left battler's [moves],
   tried in order past the ones the game refused the partner before. The
   shared script's [moves] and refusals stay the left battler's: a refusal at
   the partner's menu never reaches the script, which would strike the left
   battler's slot. *)
let rec partner_move ~refused (steps : unit Pokemon_battle.Battle.game_steps)
    ~target ~expect = function
  | [] ->
      Pokemon_battle.Battle.Not_done "every move slot was refused the partner"
  | slot :: rest -> (
      match steps.use_move ~slot ~target ~expect with
      | Refused | Blocked ->
          refused := slot :: !refused;
          partner_move ~refused steps ~target ~expect rest
      | result -> result)

let wrap ~turn ~partner_moves ~moves
    (steps : unit Pokemon_battle.Battle.game_steps) =
  let refused = ref [] in
  let slots =
    partner_moves @ List.filter (fun s -> not (List.mem s partner_moves)) moves
  in
  let use_move ~slot ~target ~expect =
    if Double_turn.position turn = Double_turn.Left then
      steps.use_move ~slot ~target ~expect
    else
      partner_move ~refused steps ~target ~expect
        (List.filter (fun s -> not (List.mem s !refused)) slots)
  in
  { steps with use_move }
