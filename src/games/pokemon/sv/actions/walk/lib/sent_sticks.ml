module Walk = Sv_rules.Walk_args

type batch = { asked_ms : float; from_ms : float; moves : Walk.stick_move list }

(* Latest first. *)
type t = batch list

let none = []

(* A way is not begun later than this after the picture it was worked out
   from. *)
let oldest_ms = 4_000.

let rec until_one ~old = function
  | [] -> []
  | b :: rest -> if old b then [ b ] else b :: until_one ~old rest

let add t batch =
  let old b = batch.asked_ms -. b.asked_ms > oldest_ms in
  batch :: until_one ~old t

let let_go t ~at_ms = add t { asked_ms = at_ms; from_ms = at_ms; moves = [] }

let still hold_ms : Walk.stick_move =
  {
    x = 0.;
    y = 0.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let rec without_first ms : Walk.stick_move list -> Walk.stick_move list =
  function
  | m :: rest when m.hold_ms <= ms -> without_first (ms - m.hold_ms) rest
  | m :: rest when ms > 0 -> { m with hold_ms = m.hold_ms - ms } :: rest
  | moves -> moves

let rec first ms : Walk.stick_move list -> Walk.stick_move list = function
  | _ when ms <= 0 -> []
  | [] -> [ still ms ]
  | m :: rest ->
      { m with hold_ms = min ms m.hold_ms } :: first (ms - m.hold_ms) rest

let whole ms = int_of_float (Float.round ms)

(* From the last back, each until the next began. *)
let rec between t ~from_ms ~to_ms =
  match t with
  | [] -> []
  | b :: earlier when b.from_ms >= to_ms -> between earlier ~from_ms ~to_ms
  | b :: earlier ->
      let begin_ms = Float.max from_ms b.from_ms in
      let run =
        without_first (whole (begin_ms -. b.from_ms)) b.moves
        |> first (whole (to_ms -. begin_ms))
      in
      if b.from_ms <= from_ms then run
      else between earlier ~from_ms ~to_ms:b.from_ms @ run
