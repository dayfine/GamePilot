open Dodge_walk
module Taps = Walk_camera_taps
module Next = Next_sticks

type clock =
  float -> float * watch * state * (t_ms:float -> Dodge_walk.seen -> bool)

(* A batch's state as it starts: camera swing/tap windows and played ms. *)
let started (setup : setup) (state : state) ~start ~hold_ms recorded =
  (* A planned walk places what it sees with the camera's turn reckoned in. *)
  let swing =
    if Option.is_some setup.planned then start
    else Taps.swing_end ~at:start recorded
  and tapped = Taps.tap_end ~at:start state.tap in
  let pitched =
    match state.tap with
    | Some t when t.up <> 0. -> tapped
    | _ -> state.blind_until
  in
  let played_ms =
    if state.tail then setup.total_ms else setup.total_ms - hold_ms
  in
  {
    state with
    tap_ready_at = max state.tap_ready_at (max tapped swing);
    blind_until = max swing pitched;
    played_ms;
  }

(* Recording uses progress along the line; tail uses wall clock. *)
let left_at (state : state) ~start ~hold_ms at_ms =
  let ms = at_ms -. start in
  let gone =
    if state.tail then ms else Pokemon_dodge.progress ~deg:state.deg ~ms
  in
  hold_ms - max 0 (min hold_ms (int_of_float gone))

let make setup (state : state) ~hold_ms recorded rest start =
  let before = state in
  let state = Next.after_run_on setup state ~start in
  let w =
    {
      gap = state.gap;
      plan = state.plan;
      alert = state.alert;
      seen_at = start;
      want = state.deg;
      tap = None;
      ground = None;
      arrived = false;
      steer = None;
      centre = state.centre;
      ground_center = state.ground_center;
      last_ground = state.last_ground;
      wall = state.wall;
      camera = state.camera;
    }
  in
  let state = started setup state ~start ~hold_ms recorded in
  let state = Next.sent ~before state ~start rest in
  let pose_moves = if state.steered then recorded else rest in
  (start, w, state, Dodge_frame.on_frame setup w ~start ~state ~pose_moves rest)

(* Made once at daemon stick start so probe uploads do not consume sticks. *)
let clock setup (state : state) ~hold_ms recorded rest =
  let began = ref None in
  fun start ->
    match !began with
    | Some b -> b
    | None ->
        let b = make setup state ~hold_ms recorded rest start in
        began := Some b;
        b

type hand_over =
  | Into_tail of int
  | Onto_way of Way_source.way
  | Lost of string

(* A batch's race as it goes: what ends it, and the time it was last asked. *)
type asked = {
  mutable hand_over : hand_over option;
  mutable turn_due : bool;
  mutable at_ms : float;
}

let nothing_asked () = { hand_over = None; turn_due = false; at_ms = 0. }

let way_due (setup : setup) (state : state) w ~t_ms =
  let { sent; battles; _ } : state = state in
  let stands_since = Wall_turn.stands_since w.wall in
  let asked : Way_source.asked =
    { t_ms; sent; battles; in_battle = false; stands_since }
  in
  match Option.map (fun n -> Next_way.ask n asked) setup.next_way with
  | None | Some Run_on -> None
  | Some (Take way) -> Some (Onto_way way)
  | Some (Lost why) -> Some (Lost why)

let tail_due setup (state : state) w ~left =
  if Next.tail_due setup state w ~left then
    Next.tail_ms setup state w ~left |> Option.map (fun ms -> Into_tail ms)
  else None

let due_to_hand_over setup state w ~left ~t_ms =
  match way_due setup state w ~t_ms with
  | Some _ as due -> due
  | None -> tail_due setup state w ~left

(* A picture may come after the one that ended the batch. *)
let turn_asked (setup : setup) ~(clock : clock) ~hold_ms asked ~t_ms seen =
  asked.at_ms <- t_ms;
  let start, w, state, on_frame = clock t_ms in
  let turn_due = on_frame ~t_ms seen in
  let left = left_at state ~start ~hold_ms t_ms in
  if Option.is_none asked.hand_over then (
    asked.hand_over <- due_to_hand_over setup state w ~left ~t_ms;
    asked.turn_due <- turn_due);
  Option.is_some asked.hand_over || (turn_due && not setup.standing)

(* Asked by the race itself, where no step of the game may be taken. *)
let keeping (setup : setup) ~(clock : clock) asked =
  let keep () =
    let _, w, _, _ = clock asked.at_ms in
    match asked.hand_over with
    | Some (Lost _) -> false
    | Some (Into_tail _ | Onto_way _) | None -> Next.keeps_sticks setup w
  in
  Option.map (fun _ -> keep) setup.planned
