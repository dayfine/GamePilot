module Walk = Sv_rules.Walk_args

let still hold_ms : Walk.stick_move =
  {
    x = 0.;
    y = 0.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let total_ms moves =
  List.fold_left (fun a (m : Walk.stick_move) -> a + m.hold_ms) 0 moves

let rec drop ~skip_ms = function
  | [] -> []
  | (m : Walk.stick_move) :: rest when m.hold_ms <= skip_ms ->
      drop ~skip_ms:(skip_ms - m.hold_ms) rest
  | m :: rest -> { m with hold_ms = m.hold_ms - skip_ms } :: rest

let last ~hold_ms moves = drop ~skip_ms:(max 0 (total_ms moves - hold_ms)) moves

let rec first ~hold_ms : Walk.stick_move list -> Walk.stick_move list = function
  | m :: rest when m.hold_ms < hold_ms ->
      m :: first ~hold_ms:(hold_ms - m.hold_ms) rest
  | m :: _ when hold_ms > 0 -> [ { m with hold_ms } ]
  | _ -> []
