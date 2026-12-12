module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

let total_ms moves =
  List.fold_left (fun a (m : Walk.stick_move) -> a + m.hold_ms) 0 moves

let rec drop ~skip_ms = function
  | [] -> []
  | (m : Walk.stick_move) :: rest when m.hold_ms <= skip_ms ->
      drop ~skip_ms:(skip_ms - m.hold_ms) rest
  | m :: rest -> { m with hold_ms = m.hold_ms - skip_ms } :: rest

let last ~hold_ms moves = drop ~skip_ms:(total_ms moves - hold_ms) moves

let send moves submit ~hold_ms =
  match
    List.filter_map (Input.stick_move_press ~release_ms:0) (last ~hold_ms moves)
  with
  | [] -> ()
  | presses -> submit presses
