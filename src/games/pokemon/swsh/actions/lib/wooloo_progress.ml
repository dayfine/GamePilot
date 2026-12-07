module Flock = Swsh_readers.Wooloo_flock
module Push = Wooloo_push

type spot = { at : Push.point; until_step : int }

type t = {
  since_progress : int;
  sweeps_since_progress : int;
  fewest_wool : int option;
  pushed : Push.point option;
  last_target : Push.point option;
  still : int;
  avoided : spot list;
  seen : int;
  on_target : int;
}

let start =
  {
    since_progress = 0;
    sweeps_since_progress = 0;
    fewest_wool = None;
    pushed = None;
    last_target = None;
    still = 0;
    avoided = [];
    seen = 0;
    on_target = 0;
  }

(* A target within this of the last step's target is the same one, unmoved. *)
(* The camera follows the player, so a target at the same spot on screen step
   after step has not moved relative to the player: after 4 such steps its
   spot is ignored for 15. *)
let still_px = 40.

(* A blacklisted spot hides the blobs within this of it. *)
let avoid_px = 120.
let blacklist_after = 4
let blacklist_steps = 15

let within px (a : Push.point) (b : Push.point) =
  Float.abs (a.x -. b.x) <= px && Float.abs (a.y -. b.y) <= px

let centre (b : Flock.blob) : Push.point = { x = b.x; y = b.y }

let rolled_away t wool =
  match t.pushed with
  | None -> false
  | Some spot ->
      not (List.exists (fun b -> within still_px spot (centre b)) wool)

let fewer_than_ever t count =
  match t.fewest_wool with Some f -> count > 0 && count < f | None -> false

let fewest t count =
  match t.fewest_wool with
  | _ when count = 0 -> t.fewest_wool
  | Some f -> Some (min f count)
  | None -> Some count

let note_look t wool =
  let count = List.length wool in
  let progress = rolled_away t wool || fewer_than_ever t count in
  let t = { t with fewest_wool = fewest t count; pushed = None } in
  if progress then { t with since_progress = 0; sweeps_since_progress = 0 }
  else { t with since_progress = t.since_progress + 1 }

let lost_sight t = { t with last_target = None; still = 0; on_target = 0 }

let sweep_started t =
  {
    (lost_sight t) with
    sweeps_since_progress = t.sweeps_since_progress + 1;
    pushed = None;
    seen = 0;
  }

let chase_started t = { t with since_progress = 0 }

let sighting t at =
  match t.last_target with
  | Some last when within still_px last at -> { t with still = t.still + 1 }
  | _ -> { t with still = 0 }

let chasing t =
  let on_target = if t.still > 0 then t.on_target + 1 else 1 in
  { t with seen = t.seen + 1; on_target }

let saw_wool t = { t with seen = t.seen + 1 }
let stuck t = t.still >= blacklist_after

let avoid t ~step at =
  lost_sight
    {
      t with
      avoided = { at; until_step = step + blacklist_steps } :: t.avoided;
      seen = max 0 (t.seen - t.on_target);
    }

let expire t ~step =
  { t with avoided = List.filter (fun s -> s.until_step > step) t.avoided }

let avoids t b =
  List.exists (fun s -> within avoid_px s.at (centre b)) t.avoided

let moved t at ~pushing =
  { t with last_target = Some at; pushed = (if pushing then Some at else None) }
