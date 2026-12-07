module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push
module Sweep = Wooloo_sweep

(* Screen x grows east; the east side's lanes count west from its wall. *)
let away = function Swsh_rules.West -> 1. | East -> -1.

(* A blob's distance from the side's wall: the player's, plus its offset on
   screen at [Push.ms_per_px]. *)
let from_wall_ms (w : Sweep.t) side ~(player : Push.point) (b : Flock.blob) =
  Sweep.from_wall_ms w +. (away side *. (b.x -. player.x) *. Push.ms_per_px)

let outside (w : Sweep.t) ~player b =
  match w.side with
  | Some side -> from_wall_ms w side ~player b > w.band_ms
  | None -> false

let targets (w : Sweep.t) blobs =
  match w.side with Some _ when not w.position.walled -> [] | _ -> blobs

let move (w : Sweep.t) ~player b =
  match w.side with
  | Some side when outside w ~player b ->
      Push.move_aside ~player ~toward_west:(side = Swsh_rules.West) b
  | _ -> Push.move_toward ~player b

let in_lane_ahead (walker : Wooloo_sweep.t) ~player b =
  match walker.goals with
  | { kind = Far_wall; _ } :: _ ->
      Wooloo_push.ahead ~player b && not (outside walker ~player b)
  | _ -> false
