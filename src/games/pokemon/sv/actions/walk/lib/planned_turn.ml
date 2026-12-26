open Dodge_walk
open Stick_turns

let ms_per_s = 1000.

let rocks_seen w ~stick (seen : seen) =
  w.gap <- Pokemon_dodge.seen_rocks w.gap (rocks_along stick seen.rocks)

(* Weighed with the Pokémon when the turn is chosen: a chosen turn cut to
   nothing afterwards runs the walk straight at one. *)
let blocked_sides (seen : seen) : Free_way.look =
  match seen.walkable_ground with
  | Some g -> { left_blocked = g.left_hazard; right_blocked = g.right_hazard }
  | None -> { left_blocked = false; right_blocked = false }

(* The planned dodge, else the walk's own way. *)
let want w ~leg ~t_ms =
  match Planned_dodge.turn w.plan ~leg ~walk:w.gap ~t_ms with
  | Some deg -> deg
  | None -> Planned_dodge.own_turn w.plan ~walk:w.gap

let read w ~(leg : Planned_dodge.leg) ~held ~t_ms ~stick (seen : seen) =
  rocks_seen w ~stick seen;
  let picture : Planned_dodge.picture =
    {
      t_ms;
      stick;
      held;
      pokemon = seen.pokemon;
      marks = seen.marks;
      doubtful = seen.doubtful;
      curious = seen.curious;
      ground = blocked_sides seen;
    }
  in
  let leg = { leg with tilt = Counted_tilt.tilt w.camera } in
  w.plan <- Planned_dodge.seen w.plan ~leg ~walk:w.gap picture;
  w.want <- want w ~leg ~t_ms

(* A turn being held still ends with its leg's room while the camera swings:
   that takes no picture, only the walk's place. *)
let keep_to_room w ~leg ~t_ms =
  Planned_dodge.turn w.plan ~leg ~walk:w.gap ~t_ms
  |> Option.iter (fun deg -> w.want <- deg)

let between_looks setup w ~(state : state) ~leg ~t_ms =
  if t_ms < state.blind_until then keep_to_room w ~leg ~t_ms
  else Dodge_ground.apply_last setup w ~state ~t_ms ~want:(want w ~leg ~t_ms)

let past_room w ~leg ~held =
  Planned_dodge.out_of_room w.plan ~leg ~walk:w.gap ~held

(* The dodge steers when it asks for a turn: one that finds the way ahead free
   leaves the walk on its own sticks. *)
let dodge_steers w ~t_ms =
  w.want <> 0.
  && (Planned_dodge.dodging w.plan || Planned_dodge.escaping w.plan ~t_ms)

(* A dodge's turn goes first. After the turn from the rock the walk goes on from
   where the player is: its old line leads to the rock again. *)
let from_wall (setup : setup) w ~start ~(state : state) ~t_ms ~stick bands =
  let pushed = Float.hypot (fst stick) (snd stick) >= still in
  let steering : Turn_from_wall.steering =
    if pushed && not (dodge_steers w ~t_ms) then Own else Elsewhere
  in
  let was = Wall_turn.turning w.wall in
  w.wall <- Wall_turn.look w.wall ~t_ms steering bands;
  if Wall_turn.turning w.wall then w.want <- Wall_turn.deg w.wall
  else if was then (
    let played = Keyframe_tap.recording_ms state ~start ~t_ms in
    let left_ms = Float.max 0. (float_of_int setup.total_ms -. played) in
    w.gap <- Pokemon_dodge.line_from_here w.gap ~left:(left_ms /. ms_per_s);
    if steering = Own then w.want <- 0.)
