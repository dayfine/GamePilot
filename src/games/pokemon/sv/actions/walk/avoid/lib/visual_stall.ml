type t = { since_ms : float option; read_ms : float }
type verdict = Moving | Stalled of int

let stall_ms = 1000
let min_response = 0.6
let peak_response = 0.65

(* In pictures a second. Moving grass runs 0.02..0.35/s, or reads as still with at
   least one band's response low, on dark grass with subtitles over the other
   band too. Wedged on a rock or cliff it runs < 0.015/s with both bands
   locked. *)
let max_still_speed_per_s = 0.022
let create () = { since_ms = None; read_ms = Float.neg_infinity }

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

let judge t ~t_ms bands =
  let read = { t with read_ms = t_ms } in
  if bands = unread && warming_up t ~t_ms then (t, Moving)
  else if not (still bands) then ({ read with since_ms = None }, Moving)
  else
    match t.since_ms with
    | None -> ({ read with since_ms = Some t_ms }, Moving)
    | Some s ->
        let held = int_of_float (t_ms -. s) in
        (read, if held >= stall_ms then Stalled held else Moving)
