(* One band locked by itself, or both at once: since when, and when last. *)
type locked = { since_ms : float; last_ms : float }

type t = {
  since_ms : float option;
  read_ms : float;
  told_ms : float;  (** the last reading that told of the ground *)
  left : locked option;
  right : locked option;
  both : locked option;  (** both on one frame *)
}

type verdict = Moving | Stalled of int

let stall_ms = 1000
let one_band_ms = 2000
let min_response = 0.6
let peak_response = 0.65

(* In pictures a second. Moving grass runs 0.02..0.35/s, or reads as still with at
   least one band's response low, on dark grass with subtitles over the other
   band too. Wedged on a rock or cliff it runs < 0.015/s with both bands
   sure. *)
let max_still_speed_per_s = 0.022

(* One band by itself must be stiller and surer. Against a fence it mostly
   reads 0.000..0.008/s at 0.9 or better; running over smooth grass, mostly 0.009/s or
   more, or less sure. *)
let locked_response = 0.9
let locked_speed_per_s = 0.0085

let create () =
  {
    since_ms = None;
    read_ms = Float.neg_infinity;
    told_ms = Float.neg_infinity;
    left = None;
    right = None;
    both = None;
  }

type band = { speed_per_s : float; response : float }
type bands = { left : band option; right : band option }

let unread = { left = None; right = None }

let band_text = function
  | None -> "not read"
  | Some b -> Printf.sprintf "%.4f pictures/s at %.2f" b.speed_per_s b.response

let text { left; right } =
  Printf.sprintf "ground left %s, right %s" (band_text left) (band_text right)

let is_still b =
  b.response >= min_response && b.speed_per_s < max_still_speed_per_s

let still = function
  | { left = Some l; right = Some r } ->
      is_still l && is_still r
      && Float.max l.response r.response >= peak_response
  | { left = Some b; right = None } | { left = None; right = Some b } ->
      is_still b && b.response >= peak_response
  | { left = None; right = None } -> false

(* New sticks turn the probes on again, and their first result, for their least
   time between pictures and a picture or two, has no motion to tell. *)
let warm_up_ms = 600.
let warming_up t ~t_ms = t_ms -. t.read_ms <= warm_up_ms

let judge_both (t : t) ~t_ms bands =
  let read = { t with read_ms = t_ms } in
  if bands = unread && warming_up t ~t_ms then (t, Moving)
  else if not (still bands) then ({ read with since_ms = None }, Moving)
  else
    match t.since_ms with
    | None -> ({ read with since_ms = Some t_ms }, Moving)
    | Some s ->
        let held = int_of_float (t_ms -. s) in
        (read, if held >= stall_ms then Stalled held else Moving)

let is_locked b =
  b.response >= locked_response && b.speed_per_s < locked_speed_per_s

(* New sticks, or a friend at the band's edge, leave it unsure or not read for a
   moment. *)
let unsure_ms = 1000.

let lately ~t_ms = function
  | Some (l : locked) when t_ms -. l.last_ms <= unsure_ms -> Some l
  | Some _ | None -> None

let locked_again (kept : locked option) ~t_ms =
  let since_ms =
    Option.fold ~none:t_ms ~some:(fun (l : locked) -> l.since_ms) kept
  in
  Some { since_ms; last_ms = t_ms }

let look_at_band locked ~t_ms band =
  let kept = lately locked ~t_ms in
  match band with
  | Some b when is_locked b -> locked_again kept ~t_ms
  | Some b when b.speed_per_s >= max_still_speed_per_s -> None
  | Some _ | None -> kept

(* For how long what is locked on this very frame has been so. *)
let locked_for ~t_ms = function
  | Some (l : locked) when l.last_ms = t_ms -> int_of_float (t_ms -. l.since_ms)
  | Some _ | None -> 0

let both_locked = function
  | { left = Some l; right = Some r } -> is_locked l && is_locked r
  | { left = None; _ } | { right = None; _ } -> false

(* A camera that swings to and fro shows a pinned player's ground locked only
   now and then, and moving in between: that does not end it. *)
let look_at_both locked ~t_ms bands =
  let kept = lately locked ~t_ms in
  if both_locked bands then locked_again kept ~t_ms else kept

let count_anew (t : t) = { t with both = None }
let only_locked (t : t) = { t with since_ms = None; left = None; right = None }

let judge_ground (t : t) ~t_ms (bands : bands) =
  let both = look_at_both t.both ~t_ms bands in
  let left = look_at_band t.left ~t_ms bands.left in
  let right = look_at_band t.right ~t_ms bands.right in
  let t, verdict = judge_both ({ t with left; right; both } : t) ~t_ms bands in
  let held = max (locked_for ~t_ms left) (locked_for ~t_ms right) in
  let now_and_then = locked_for ~t_ms both in
  match verdict with
  | Moving when held >= one_band_ms -> (t, Stalled held)
  | Moving when now_and_then >= stall_ms -> (t, Stalled now_and_then)
  | Moving -> (t, Moving)
  | Stalled still_for -> (t, Stalled (max still_for held))

(* The camera's own turn moves the whole picture, over a player who stands as
   over one who runs; ground locked on both sides is seen by a still one. *)
let judge t ~t_ms ~camera_turns bands =
  let t = if t_ms -. t.told_ms > unsure_ms then create () else t in
  if camera_turns && not (both_locked bands) then
    ({ t with read_ms = t_ms }, Moving)
  else
    let told_ms = if bands = unread then t.told_ms else t_ms in
    judge_ground { t with told_ms } ~t_ms bands
