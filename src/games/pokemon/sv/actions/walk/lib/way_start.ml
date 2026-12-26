module Belief = Sv_nav.Place_belief
module Walk = Sv_rules.Walk_args

type t = { at_ms : float; pose : Sv_nav.Goal_walk.pose; before : float * float }

let straight_from sent ~from_ms ~to_ms =
  let rec first at_ms : Walk.stick_move list -> float option = function
    | m :: rest when m.right_stick <> (0., 0.) ->
        first (at_ms +. float_of_int m.hold_ms) rest
    | _ :: _ -> Some at_ms
    | [] -> None
  in
  first from_ms (Sent_sticks.between sent ~from_ms ~to_ms)

let start_at belief (asked : Way_source.asked) at_ms =
  let from_ms = asked.t_ms in
  let still_to_run =
    Sent_sticks.between asked.sent ~from_ms ~to_ms:(at_ms +. 1.)
  in
  let belief = Belief.sent belief ~t_ms:from_ms still_to_run in
  let before =
    List.fold_left
      (fun _ (m : Walk.stick_move) -> (m.x, m.y))
      (0., 0.) still_to_run
  in
  { at_ms; pose = Belief.at belief ~t_ms:at_ms; before }

let find belief (asked : Way_source.asked) ~from_ms ~until_ms =
  straight_from asked.sent ~from_ms ~to_ms:until_ms
  |> Option.map (start_at belief asked)
