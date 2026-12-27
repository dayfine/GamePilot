module Args = Sv_rules.Walk_args

type t = {
  t_ms : float;
  pose : Goal_walk.pose;
  before : float * float;  (** the left stick up to [t_ms] *)
  moves : Args.stick_move list;  (** from [t_ms] on *)
}

let start ~t_ms pose = { t_ms; pose; before = (0., 0.); moves = [] }

let let_go hold_ms : Args.stick_move =
  {
    x = 0.;
    y = 0.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

(* The moves of the first [ms], both sticks let go once they ran out, and the
   moves after it. *)
let rec split ms = function
  | [] -> ([ let_go ms ], [])
  | (move : Args.stick_move) :: rest when move.hold_ms <= ms ->
      let first, after = split (ms - move.hold_ms) rest in
      (move :: first, after)
  | move :: rest ->
      ( [ { move with hold_ms = ms } ],
        { move with hold_ms = move.hold_ms - ms } :: rest )

let ms_since t t_ms = Float.to_int (Float.round (Float.max 0. (t_ms -. t.t_ms)))

let left_stick_at_end ~before moves =
  List.fold_left
    (fun last (m : Args.stick_move) ->
      if m.hold_ms > 0 then (m.x, m.y) else last)
    before moves

let moved_on t t_ms =
  let ms = ms_since t t_ms in
  let played, moves = split ms t.moves in
  {
    t_ms = t.t_ms +. float_of_int ms;
    pose = Motion.(pose_after on_foot) ~before:t.before t.pose played;
    before = left_stick_at_end ~before:t.before played;
    moves;
  }

let at t t_ms = (moved_on t t_ms).pose

(* The count stays where it is, so a picture taken before these moves and read
   after them still finds its own place. *)
let sent t ~t_ms moves =
  let played, _ = split (ms_since t t_ms) t.moves in
  { t with moves = played @ moves }

let placed t ~t_ms pose = { (moved_on t t_ms) with pose }
