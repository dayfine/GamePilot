module Walk = Sv_rules.Walk_args

type batch = { asked_ms : float; from_ms : float; moves : Walk.stick_move list }
type span = { from_ms : float; to_ms : float }
type turn = { during : span; deg : float }

(* All latest first. *)
type t = { batches : batch list; held : span list; turns : turn list }

let none = { batches = []; held = []; turns = [] }
let add t batch = { t with batches = batch :: t.batches }
let let_go t ~at_ms = add t { asked_ms = at_ms; from_ms = at_ms; moves = [] }

(* One hold grows picture by picture. *)
let held t ~from_ms ~to_ms =
  let others = List.filter (fun (s : span) -> s.from_ms <> from_ms) t.held in
  { t with held = { from_ms; to_ms } :: others }

let turned t ~from_ms ~to_ms ~deg =
  if to_ms <= from_ms then t
  else { t with turns = { during = { from_ms; to_ms }; deg } :: t.turns }

let first_ms = List.fold_left (fun _ (b : batch) -> Some b.from_ms) None
let began t = first_ms (List.filter (fun b -> b.moves <> []) t.batches)

let asked_by t ms =
  {
    t with
    batches = List.filter (fun b -> b.asked_ms <= ms) t.batches;
    turns = List.filter (fun turn -> turn.during.to_ms <= ms) t.turns;
  }

let rec without_first ms : Walk.stick_move list -> Walk.stick_move list =
  function
  | m :: rest when m.hold_ms <= ms -> without_first (ms - m.hold_ms) rest
  | m :: rest when ms > 0 -> { m with hold_ms = m.hold_ms - ms } :: rest
  | moves -> moves

let rec first ms : Walk.stick_move list -> Walk.stick_move list = function
  | _ when ms <= 0 -> []
  | [] -> [ Stick_moves.still ms ]
  | m :: rest ->
      { m with hold_ms = min ms m.hold_ms } :: first (ms - m.hold_ms) rest

(* No more than there is. *)
let rec up_to ms : Walk.stick_move list -> Walk.stick_move list = function
  | m :: rest when ms > 0 ->
      { m with hold_ms = min ms m.hold_ms } :: up_to (ms - m.hold_ms) rest
  | _ -> []

let whole ms = int_of_float (Float.round ms)

(* From the last back, each until the next began. *)
let rec from_last batches ~from_ms ~to_ms =
  match batches with
  | [] -> []
  | (b : batch) :: earlier when b.from_ms >= to_ms ->
      from_last earlier ~from_ms ~to_ms
  | b :: earlier ->
      let begin_ms = Float.max from_ms b.from_ms in
      let run =
        without_first (whole (begin_ms -. b.from_ms)) b.moves
        |> first (whole (to_ms -. begin_ms))
      in
      if b.from_ms <= from_ms then run
      else from_last earlier ~from_ms ~to_ms:b.from_ms @ run

let between t = from_last t.batches

let rec stick_at ~ms = function
  | [] -> (0., 0.)
  | (m : Walk.stick_move) :: rest ->
      if ms < m.hold_ms then (m.x, m.y) else stick_at ~ms:(ms - m.hold_ms) rest

let left_at t ms =
  match List.find_opt (fun (b : batch) -> b.from_ms <= ms) t.batches with
  | Some b -> stick_at ~ms:(int_of_float (ms -. b.from_ms)) b.moves
  | None -> (0., 0.)

let left_until t ms = left_at t (ms -. 1.)

let stands_within t ~from_ms ~ms =
  between t ~from_ms ~to_ms:(from_ms +. ms)
  |> List.exists (fun (m : Walk.stick_move) ->
         (m.x, m.y) = (0., 0.) && m.right_stick = (0., 0.))

let standing = List.map (fun (m : Walk.stick_move) -> { m with x = 0.; y = 0. })

(* The same, the left stick let go in each hold. *)
let rec moving t held ~from_ms ~to_ms =
  match held with
  | _ when from_ms >= to_ms -> []
  | [] -> between t ~from_ms ~to_ms
  | (s : span) :: rest ->
      let hold_ms = Float.min to_ms (Float.max from_ms s.from_ms) in
      let free_ms = Float.min to_ms (Float.max hold_ms s.to_ms) in
      moving t rest ~from_ms ~to_ms:hold_ms
      @ standing (moving t rest ~from_ms:hold_ms ~to_ms:free_ms)
      @ moving t rest ~from_ms:free_ms ~to_ms

(* The stick sent until this time is what the player still answers. *)
let answered_at t ms =
  match moving t t.held ~from_ms:(ms -. 1.) ~to_ms:ms with
  | (m : Walk.stick_move) :: _ -> (m.x, m.y)
  | [] -> (0., 0.)

(* The moves from a time on, the right stick pushed in each turn seen, the first
   one first, as far as turns the camera so. *)
let rec as_seen motion turns ~from_ms moves =
  match turns with
  | [] -> moves
  | _ when moves = [] -> []
  | { during; deg } :: rest ->
      let before_ms = whole (Float.max 0. (during.from_ms -. from_ms)) in
      let start_ms = from_ms +. float_of_int before_ms in
      let turn_ms = whole (Float.max 0. (during.to_ms -. start_ms)) in
      let push =
        deg /. (Motion.turn_rate motion 1. *. (during.to_ms -. during.from_ms))
      in
      let turn (m : Walk.stick_move) =
        { m with right_stick = (push, snd m.right_stick) }
      in
      let from_turn = without_first before_ms moves in
      up_to before_ms moves
      @ List.map turn (up_to turn_ms from_turn)
      @ as_seen motion rest
          ~from_ms:(start_ms +. float_of_int turn_ms)
          (without_first turn_ms from_turn)

let turns_since t from_ms =
  let rec later turns = function
    | turn :: earlier when turn.during.to_ms > from_ms ->
        later (turn :: turns) earlier
    | _ -> turns
  in
  later [] t.turns

(* No moves come before the first batch, so the turns seen count from there. *)
let run_on t motion ~from_ms pose ~to_ms =
  let from_ms =
    Float.max from_ms (Option.value (first_ms t.batches) ~default:from_ms)
  in
  moving t t.held ~from_ms ~to_ms
  |> as_seen motion (turns_since t from_ms) ~from_ms
  |> Motion.pose_after motion ~before:(answered_at t from_ms) pose

(* Sticks let go before any were sent count: the battle was then. *)
let stood_until t ~from_ms ~to_ms =
  let first_ms = Option.value (first_ms t.batches) ~default:to_ms in
  let start_ms = Float.max from_ms first_ms in
  let stand (at_ms, stood_ms) (m : Walk.stick_move) =
    let at_ms = at_ms +. float_of_int m.hold_ms in
    (at_ms, if (m.x, m.y) = (0., 0.) then at_ms else stood_ms)
  in
  between t ~from_ms:start_ms ~to_ms
  |> List.fold_left stand (start_ms, to_ms)
  |> snd
