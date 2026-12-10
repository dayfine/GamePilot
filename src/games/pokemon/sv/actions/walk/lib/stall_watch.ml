module Leg = Stick_walk.Map_leg

(* Pressed on a wall or ledge the stick still moves and the player does not;
   sidesteps and battle restarts each look like a fresh try, so the count
   lives for the whole waypoint. *)

type t = {
  mutable best_px : float option;
  mutable held_ms : int;
  mutable restarted_at : Leg.point option;
}

let stall_ms = 6_000
let min_gain_px = 3.0
let create () = { best_px = None; held_ms = 0; restarted_at = None }

type verdict = Moving | Stalled of { held_ms : int; best_px : float }

let note t ~distance_px ~hold_ms =
  match t.best_px with
  | Some best when distance_px > best -. min_gain_px ->
      t.held_ms <- t.held_ms + hold_ms;
      if t.held_ms >= stall_ms then
        Stalled { held_ms = t.held_ms; best_px = best }
      else Moving
  | _ ->
      t.best_px <- Some distance_px;
      t.held_ms <- 0;
      Moving

let stalled ~name (w : Leg.waypoint) (p : Leg.point) ~held_ms ~best_px =
  Engine_run.Failure.cause "leg_stalled"
    (Printf.sprintf
       "SV %s: %s: %d ms of holds since the best read, %.0f px from it, and \
        never closer (at %s); a wall or ledge is in the way."
       name w.name held_ms best_px
       (Walk_reads.point_text (Some p)))

let check t ~name (w : Leg.waypoint) ~hold_ms (p : Leg.point) =
  let distance_px = Walk_reads.distance p w.pin in
  match note t ~distance_px ~hold_ms with
  | Moving -> Ok ()
  | Stalled { held_ms; best_px } -> Error (stalled ~name w p ~held_ms ~best_px)

(* A restart from a read where the last one began: the holds between moved
   the player nowhere (a signboard at Medali's Gym, Violet 08.05). *)
let restart t (p : Leg.point) =
  let again =
    match t.restarted_at with
    | Some r -> Walk_reads.distance r p <= Walk_reads.agree_px
    | None -> false
  in
  t.restarted_at <- Some p;
  t.best_px <- None;
  t.held_ms <- 0;
  again
