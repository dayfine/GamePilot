module Level = Sv_nav.Camera_level
module Pushes = Sv_nav.Camera_pushes
module Walk = Sv_rules.Walk_args

type edge = { at_ms : float; below : float }
type read_tilt = { taken_ms : float; read : float }

type camera = { until_ms : float; tilt : float }
(** How far down it looks, by the sticks sent up to a time. *)

type t = {
  probes : Wire.probe_spec list;
  opening : Walk.stick_move list;
  mutable edge : edge option;  (** of the last picture that was read *)
  mutable read_tilt : read_tilt option;  (** not counted from yet *)
  mutable camera : camera option;  (** [None] before the first picture *)
  mutable battles : int;
  mutable running : Way_source.way option;  (** the last way *)
  mutable pushed_ms : float;  (** the start of the last way with a push *)
  mutable known_ms : float;
      (** the last picture that maps read, or the start, or the last flee *)
}

let make ~picture ~opening =
  {
    probes = Sv_readers.Grass_edge.probes ~picture;
    opening;
    edge = None;
    read_tilt = None;
    camera = None;
    battles = 0;
    running = None;
    pushed_ms = Float.neg_infinity;
    known_ms = 0.;
  }

let probes t = t.probes

let saw t (m : Effects.measurements) =
  let looked (p : Wire.probe_spec) = Option.is_some (Effects.probe m p.id) in
  if List.exists looked t.probes then
    t.edge <-
      Option.map
        (fun row ->
          { at_ms = m.t_ms; below = Sv_readers.Grass_edge.degrees_below row })
        (Sv_readers.Grass_edge.read m)

let tilt_read t ~taken_ms read =
  t.known_ms <- Float.max t.known_ms taken_ms;
  t.read_tilt <- Some { taken_ms; read }

type tilts = {
  lowered : float;  (** where a plan's walk leaves the camera *)
  after_battle : float;
}

let tilts = { lowered = 36.; after_battle = 15. }

type times = {
  picture_lag_ms : float;
      (** a picture shows the right stick this much later *)
  ahead_ms : float;  (** the sticks take their turn *)
  edge_holds_ms : float;  (** the player has run on since *)
  rests_ms : float;  (** from one push to the next *)
  taken_by_ms : float;  (** a way is begun by then after its start *)
  least_left_ms : float;  (** of a way, to send it again with a push *)
  lost_ms : float;  (** so long without a map that reads the pictures *)
}

let times =
  {
    picture_lag_ms = 180.;
    ahead_ms = 350.;
    edge_holds_ms = 2_500.;
    rests_ms = 1_500.;
    taken_by_ms = 350.;
    least_left_ms = 600.;
    lost_ms = 6_000.;
  }

let tilted (asked : Way_source.asked) ~tilt ~from_ms ~to_ms =
  Pushes.tilted
    (Sent_sticks.between asked.sent ~from_ms ~to_ms)
    { from_ms = 0.; until_ms = to_ms -. from_ms }
    ~tilt

let counted_on (asked : Way_source.asked) camera =
  let { until_ms = from_ms; tilt } = camera and to_ms = asked.t_ms in
  { until_ms = to_ms; tilt = tilt +. tilted asked ~tilt ~from_ms ~to_ms }

let shown_ms at_ms = at_ms -. times.picture_lag_ms

(* A battle leaves the camera level, and its pictures tell nothing of the walk.
*)
let after_battle t (asked : Way_source.asked) =
  t.battles <- asked.battles;
  t.known_ms <- asked.t_ms;
  t.edge <- None;
  t.read_tilt <- None;
  t.running <- None;
  { until_ms = asked.t_ms; tilt = tilts.after_battle }

let begin_walk t (asked : Way_source.asked) =
  let start_ms, _ = Sent_sticks.kept asked.sent ~from_ms:0. ~to_ms:asked.t_ms in
  let worked_out : Stretch_start.worked_out =
    { asked_ms = start_ms; start_ms }
  in
  t.known_ms <- start_ms;
  t.running <- Some { moves = t.opening; worked_out };
  { until_ms = start_ms; tilt = tilts.lowered }

let count t (asked : Way_source.asked) =
  let before =
    match t.camera with Some camera -> camera | None -> begin_walk t asked
  in
  let camera =
    if asked.battles > t.battles then after_battle t asked
    else
      match t.read_tilt with
      | Some { taken_ms; read } ->
          counted_on asked { until_ms = shown_ms taken_ms; tilt = read }
      | None -> counted_on asked before
  in
  t.read_tilt <- None;
  t.camera <- Some camera;
  camera

(* The tilt to lay into sticks that begin at [start_ms], and how far down the
   camera looks then. *)
let due t (asked : Way_source.asked) camera ~start_ms =
  let of_edge edge =
    let between from_ms to_ms =
      if from_ms < to_ms then tilted asked ~tilt:camera.tilt ~from_ms ~to_ms
      else 0.
    in
    let from_ms = shown_ms edge.at_ms in
    let since = between from_ms asked.t_ms in
    let tilted = since +. between asked.t_ms start_ms in
    let tilt = camera.tilt -. since in
    let lost = asked.t_ms -. t.known_ms >= times.lost_ms in
    let by = Level.step_if_open ~lost ~edge_below:edge.below ~tilt ~tilted in
    if by = 0. then None else Some (by, Float.min tilts.lowered (tilt +. tilted))
  in
  match t.edge with
  | Some edge
    when asked.t_ms -. edge.at_ms <= times.edge_holds_ms
         && start_ms -. t.pushed_ms >= times.rests_ms ->
      of_edge edge
  | _ -> None

let levelled t asked camera (way : Way_source.way) : Way_source.way option =
  let start_ms = way.worked_out.start_ms in
  Option.map
    (fun (tilt, tilt_now) ->
      t.pushed_ms <- start_ms;
      { way with moves = Pushes.tilt_while_running way.moves ~tilt ~tilt_now })
    (due t asked camera ~start_ms)

let rec without_first ms : Walk.stick_move list -> Walk.stick_move list =
  function
  | m :: rest when m.hold_ms <= ms -> without_first (ms - m.hold_ms) rest
  | m :: rest -> { m with hold_ms = m.hold_ms - ms } :: rest
  | [] -> []

let lasts_ms moves =
  List.fold_left (fun ms (m : Walk.stick_move) -> ms + m.hold_ms) 0 moves
  |> float_of_int

let from_then_on ~start_ms ~asked_ms (way : Way_source.way) : Way_source.way =
  let gone_ms = Float.to_int (start_ms -. way.worked_out.start_ms) in
  {
    moves = without_first gone_ms way.moves;
    worked_out = { asked_ms; start_ms };
  }

(* What is left of the last way, once it runs and no push is under way. *)
let left_of (asked : Way_source.asked) (way : Way_source.way) =
  let began_ms = way.worked_out.start_ms in
  let ends_ms = began_ms +. lasts_ms way.moves in
  let from_ms = asked.t_ms +. times.ahead_ms in
  let to_ms = ends_ms -. times.least_left_ms in
  if asked.t_ms < began_ms +. times.taken_by_ms || from_ms >= to_ms then None
  else
    Way_start.straight_from asked.sent ~from_ms ~to_ms
    |> Option.map (fun start_ms ->
           from_then_on ~start_ms ~asked_ms:asked.t_ms way)

let run t way : Way_source.answer =
  t.running <- Some way;
  Run way

let on_levelled t asked camera =
  Option.bind t.running (left_of asked)
  |> Fun.flip Option.bind (levelled t asked camera)

let source t (source : Way_source.t) (asked : Way_source.asked) =
  let camera = count t asked in
  match source asked with
  | answer when asked.in_battle -> answer
  | Give_up _ as answer -> answer
  | Run way -> run t (Option.value (levelled t asked camera way) ~default:way)
  | (Nothing_new | Unknown _) as answer ->
      Option.fold ~none:answer ~some:(run t) (on_levelled t asked camera)
