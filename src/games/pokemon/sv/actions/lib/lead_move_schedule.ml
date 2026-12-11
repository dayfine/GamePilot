module B = Pokemon_battle.Battle

(* Entry [n], or the last past the end. *)
let entry schedule n =
  match List.nth_opt schedule n with
  | Some slot -> Some slot
  | None -> List.nth_opt (List.rev schedule) 0

let wrap ~turn ~schedule (steps : unit B.game_steps) =
  let chosen = ref 0 and refused = ref [] in
  let count result =
    if result = B.Chosen then incr chosen;
    result
  in
  let use_move ~slot ~target ~expect =
    let left = Double_turn.position turn = Double_turn.Left in
    match entry schedule !chosen with
    | Some due when left && due <> slot && not (List.mem due !refused) -> (
        match steps.use_move ~slot:due ~target ~expect:None with
        | Refused | Blocked ->
            refused := due :: !refused;
            count (steps.use_move ~slot ~target ~expect)
        | result -> count result)
    | Some _ when left -> count (steps.use_move ~slot ~target ~expect)
    | Some _ | None -> steps.use_move ~slot ~target ~expect
  in
  { steps with use_move }
