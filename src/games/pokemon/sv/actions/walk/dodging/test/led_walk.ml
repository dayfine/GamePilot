(* A made-up walk led by a source of its way (Sv_dodging.Way_source), and what the
   source answers. *)
open Matchers
module Source = Sv_dodging.Way_source
module Sent = Sv_motion.Sent_sticks
module Estimate = Sv_place.Walk_estimate
module Args = Sv_rules.Walk_args

let ahead = Made_up_walk.ahead
let pose x y heading : Sv_motion.Goal_walk.pose = { x; y; heading }

let batch ?(from_ms = 0.) moves : Sent.batch =
  { asked_ms = from_ms; from_ms; moves }

let running = [ batch [ ahead 30_000 ] ]

(* A way, the walk's estimate and what it was told. *)
type 'shown led = {
  mutable source : Source.t;
  estimate : Estimate.t ref;
  shown : 'shown option ref;  (** what the newest picture read shows *)
  in_battle : Sv_motion.Goal_walk.pose option ref;  (** what its camera shows *)
  mutable told : Sent.batch list;
}

(* The source is made of the two it is to look at. *)
let lead_from pose make =
  let estimate =
    ref
      (Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
         ~tilt:Estimate.lowered_tilt pose)
  in
  let shown = ref None and in_battle = ref None in
  let source = make ~shown ~in_battle in
  { source; estimate; shown; in_battle; told = [] }

let picture t_ms : Source.event = Picture { seq = 0; t_ms; probes = [] }

(* What it says to this once these batches have been sent. *)
let path_on ?(batches = running) t event =
  let tell batch =
    if not (List.mem batch t.told) then (
      t.told <- batch :: t.told;
      t.estimate := Estimate.sent !(t.estimate) batch)
  in
  List.iter tell batches;
  let told = t.source.on !(t.estimate) event in
  t.source <- told.next;
  t.estimate := told.estimate;
  told.answer

type way = { moves : Args.stick_move list; worked_out : Source.worked_out }

(* The path's sticks, as if they were laid at its own start. *)
let laid t (run : Source.run) =
  let worked_out = run.worked_out in
  match run.stretch with
  | Moves moves -> { moves; worked_out }
  | Path path ->
      let sent = Estimate.sticks !(t.estimate) in
      let before = Sent.left_until sent worked_out.start_ms in
      let on_foot = Sv_motion.Motion.on_foot in
      let { Sv_ways.Path_sticks.moves; _ } =
        Sv_ways.Path_sticks.lay on_foot ~before ~camera:As_it_is path
      in
      { moves; worked_out }

let ask ?batches t t_ms = path_on ?batches t (picture t_ms)

let way t =
  matching ~msg:"no way" (function
    | Source.Run run -> Some (laid t run)
    | Nothing_new | Unknown _ | Give_up _ | At_the_end -> None)

let path =
  matching ~msg:"no path" (function
    | Source.Run { stretch = Path path; _ } -> Some path
    | _ -> None)

let points = field (fun (path : Sv_ways.Planned_path.t) -> path.points)
let nothing_new answer = assert_that answer (equal_to Source.Nothing_new)

let unknown =
  matching ~msg:"not unknown" (function
    | Source.Unknown why -> Some why
    | Run _ | Nothing_new | Give_up _ | At_the_end -> None)

let gives_up =
  matching ~msg:"goes on" (function
    | Source.Give_up why -> Some why
    | Run _ | Nothing_new | Unknown _ | At_the_end -> None)

let is_at_the_end answer = assert_that answer (equal_to Source.At_the_end)
