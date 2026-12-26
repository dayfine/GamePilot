module Walk = Sv_rules.Walk_args

let turns (m : Walk.stick_move) = m.right_stick <> (0., 0.)

let rec turning_ms ~from_ms ~to_ms = function
  | (m : Walk.stick_move) :: rest when to_ms > 0 ->
      let held = max 0 (min to_ms m.hold_ms - max 0 from_ms) in
      let later =
        turning_ms ~from_ms:(from_ms - m.hold_ms) ~to_ms:(to_ms - m.hold_ms)
          rest
      in
      if turns m then held + later else later
  | _ -> 0

let rec without ~ms = function
  | (m : Walk.stick_move) :: rest when ms > 0 && turns m ->
      let straight = { m with right_stick = (0., 0.) } in
      if m.hold_ms <= ms then straight :: without ~ms:(ms - m.hold_ms) rest
      else
        { straight with hold_ms = ms }
        :: { m with hold_ms = m.hold_ms - ms }
        :: rest
  | m :: rest when ms > 0 -> m :: without ~ms rest
  | moves -> moves
