open Dodge_walk
module Next = Next_sticks

type hand_over =
  | Into_tail of int
  | Onto_way of Way_source.run
  | Camera of Sv_ways.Path_sticks.camera_wish
  | Lost of string
  | At_the_end

type t = {
  batch : batch;
  walk : state;
  hand_over : hand_over option;
  turn_due : bool;
  last_frame_ms : float;
}

type looked = { estimate : Sv_place.Walk_estimate.t; now : t; ends : bool }

let start estimate walk ~hold_ms moves ~began_ms =
  let sent = Sv_motion.Stick_moves.last ~hold_ms moves in
  let walk = Next.started estimate walk ~start:began_ms sent in
  let batch =
    {
      began_ms;
      moves;
      sent;
      hold_ms;
      plan_before = walk.known.plan;
      ground_before = walk.ground;
    }
  in
  let walk =
    {
      walk with
      turn = Batch_turn.goes_out walk.turn;
      stretch = Stretch_progress.batch_begins walk.stretch ~hold_ms;
    }
  in
  ( Next.sent estimate walk ~start:began_ms sent,
    { batch; walk; hand_over = None; turn_due = false; last_frame_ms = 0. } )

let left_at { batch = { began_ms; hold_ms; _ }; walk; _ } at_ms =
  Stretch_progress.ms_left ~hold_ms ~tail:walk.stretch.tail ~deg:walk.turn.deg
    ~ms:(at_ms -. began_ms)

let tail_due estimate walk ~left =
  if Next.tail_due estimate walk ~left then
    Next.tail_ms walk ~left |> Option.map (fun ms -> Into_tail ms)
  else None

(* Sticks are sent anew for the camera only once these have run for a while, and
   where enough of them is left. *)
type for_the_camera = { least_run_ms : float; least_left_ms : int }

let for_the_camera = { least_run_ms = 350.; least_left_ms = 600 }

let camera_due estimate walk ~began_ms ~left ~t_ms =
  let { Stretch_progress.parts; tail; _ } = walk.stretch in
  let runs_on =
    (not (parts.standing || tail))
    && t_ms -. began_ms >= for_the_camera.least_run_ms
    && left - Next.swap_ms estimate >= for_the_camera.least_left_ms
  in
  if not runs_on then (None, walk)
  else
    let start_ms = Next.starts_ms estimate ~at_ms:t_ms in
    match Asked_way.camera_meanwhile estimate walk ~t_ms ~start_ms with
    | As_it_is, walk -> (None, walk)
    | (Tilt _ as wish), walk -> (Some (Camera wish), walk)

let own_hand_over estimate t walk ~t_ms =
  let left = left_at t t_ms in
  match tail_due estimate walk ~left with
  | Some _ as due -> (due, walk)
  | None -> camera_due estimate walk ~began_ms:t.batch.began_ms ~left ~t_ms

(* The way first, then the line's end, then the camera. *)
let hand_over_due estimate t (m : Effects.measurements) =
  let { Asked_way.due; estimate; walk } =
    Asked_way.on estimate t.walk (Picture m)
  in
  let hand_over, walk =
    match due with
    | Take run -> (Some (Onto_way run), walk)
    | Lost why -> (Some (Lost why), walk)
    | At_the_end -> (Some At_the_end, walk)
    | Run_on -> own_hand_over estimate t walk ~t_ms:m.t_ms
  in
  (estimate, { t with walk; hand_over })

let on_frame ~room estimate t (m : Effects.measurements) seen =
  let { Dodge_frame.estimate; walk; turn_due } =
    Dodge_frame.on_frame ~room estimate t.batch t.walk ~t_ms:m.t_ms seen
  in
  let t = { t with walk; last_frame_ms = m.t_ms } in
  let estimate, now =
    if Option.is_some t.hand_over then (estimate, t)
    else hand_over_due estimate { t with turn_due } m
  in
  let turns = turn_due && not walk.stretch.parts.standing in
  { estimate; now; ends = Option.is_some now.hand_over || turns }

let runs_on t =
  match t.hand_over with
  | Some (Lost _ | At_the_end) -> false
  | Some (Into_tail _ | Onto_way _ | Camera _) | None -> true

let with_walk t walk = { t with walk }
let last_seen_ms t = Float.max t.batch.began_ms t.last_frame_ms

(* Out of the pictures for this long, it has gone. *)
let left_overworld_ms = 300.
let left_overworld batch ~now = now -. last_seen_ms batch > left_overworld_ms
