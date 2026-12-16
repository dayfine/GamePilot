module STL = Bdsp_rng.Static_timeline
module XS = Bdsp_rng.Xorshift128
module ICR = In_chamber_reidentifier

type t = Reset | Continuous

let of_string s =
  match String.lowercase_ascii (String.trim s) with
  | "reset" -> Ok Reset
  | "continuous" -> Ok Continuous
  | other ->
      Error
        (Printf.sprintf "unknown trigger model %S (expected reset|continuous)"
           other)

let to_string = function Reset -> "reset" | Continuous -> "continuous"

type chamber_confirm = { confirm_seconds : float; margin_seconds : float }
type confirm_counts = { reset : int; chamber_low : int; chamber_high : int }

let horizon_factor = 1.5
let horizon_extra_s = 20.0

let horizon_seconds (anchor : ICR.anchor) ~events =
  (float_of_int events *. anchor.fitted_tick_seconds *. horizon_factor)
  +. horizon_extra_s

let state_at base_state advance =
  let rng = XS.create base_state in
  XS.advance rng advance;
  XS.state rng

let first_chamber_advance (anchor : ICR.anchor) =
  anchor.advances_to_last_blink + 1

let chamber_events (anchor : ICR.anchor) ~first_pokemon_blink_seconds
    ~duration_seconds =
  STL.simulate_from_phase
    (state_at anchor.base_state (first_chamber_advance anchor))
    ~tick_seconds:anchor.fitted_tick_seconds
    ~first_player_tick_seconds:anchor.fitted_tick_seconds
    ~first_pokemon_blink_seconds ~duration_seconds

let both_ends (anchor : ICR.anchor) ~duration_seconds =
  let events first_pokemon_blink_seconds =
    chamber_events anchor ~first_pokemon_blink_seconds ~duration_seconds
  in
  Result.bind (events anchor.next_pokemon_blink_min_seconds) (fun low ->
      Result.map
        (fun high -> (low, high))
        (events anchor.next_pokemon_blink_max_seconds))

let count_before events at_seconds =
  List.length
    (List.filter (fun (ev : STL.event) -> ev.time_seconds < at_seconds) events)

let chamber_advances_at anchor ~at_seconds =
  let duration_seconds = Float.max 0.0 at_seconds +. horizon_extra_s in
  Result.map
    (fun (low, high) ->
      ( first_chamber_advance anchor + count_before low at_seconds,
        first_chamber_advance anchor + count_before high at_seconds ))
    (both_ends anchor ~duration_seconds)

(* The gap that holds [n] events before it: the end of event [n - 1] and the
   start of event [n]. *)
let gap_of events n =
  match (List.nth_opt events (n - 1), List.nth_opt events n) with
  | Some (prev : STL.event), Some (next : STL.event) ->
      Ok (prev.time_seconds, next.time_seconds)
  | _ -> Error "Static_trigger_model: chamber horizon too short for the confirm"

let place_in_gap ~guard_seconds ~earliest_seconds (left, right) =
  let lo = Float.max (left +. guard_seconds) earliest_seconds in
  let hi = right -. guard_seconds in
  if lo > hi then None
  else
    let confirm_seconds = (lo +. hi) /. 2.0 in
    Some
      {
        confirm_seconds;
        margin_seconds =
          Float.min (confirm_seconds -. left) (right -. confirm_seconds);
      }

let ( let* ) = Result.bind

let find_chamber_confirm (anchor : ICR.anchor) ~advance ~guard_seconds
    ~earliest_seconds =
  let n = advance - first_chamber_advance anchor in
  if n < 1 then Ok None
  else
    let* low, high =
      both_ends anchor
        ~duration_seconds:(horizon_seconds anchor ~events:(n + 1))
    in
    let* low_left, low_right = gap_of low n in
    let* high_left, high_right = gap_of high n in
    Ok
      (place_in_gap ~guard_seconds ~earliest_seconds
         (Float.max low_left high_left, Float.min low_right high_right))

let reset_advance_at ~(context : STL.context) ~start_state ~start_advance
    ~at_seconds =
  Result.map
    (fun events ->
      start_advance + context.opening_advances + context.advance_delay
      + count_before events at_seconds)
    (STL.simulate_timeline start_state ~context
       ~duration_seconds:(Float.max 0.0 at_seconds +. horizon_extra_s))

let ms_per_s = 1000.0

let confirm_counts ~context (anchor : ICR.anchor) ~start_advance ~open_t_ms
    ~confirm_t_ms =
  let* reset =
    reset_advance_at ~context
      ~start_state:(state_at anchor.base_state start_advance)
      ~start_advance
      ~at_seconds:((confirm_t_ms -. open_t_ms) /. ms_per_s)
  in
  let* chamber_low, chamber_high =
    chamber_advances_at anchor
      ~at_seconds:((confirm_t_ms -. anchor.anchor_time_ms) /. ms_per_s)
  in
  Ok { reset; chamber_low; chamber_high }

let midpoint_of_event (anchor : ICR.anchor) ~rel_index events =
  match List.nth_opt events rel_index with
  | None -> Error "Static_rng_trigger: timeline horizon too short for open"
  | Some (ev : STL.event) ->
      let prev_s =
        if rel_index = 0 then 0.0
        else (List.nth events (rel_index - 1)).time_seconds
      in
      let mid_s = (prev_s +. ev.time_seconds) /. 2.0 in
      Ok (anchor.anchor_time_ms +. (mid_s *. ms_per_s))

let open_time_1pk (anchor : ICR.anchor) ~target_advance =
  let rel_index = target_advance - first_chamber_advance anchor in
  let first_pokemon_blink_seconds =
    (anchor.next_pokemon_blink_min_seconds
   +. anchor.next_pokemon_blink_max_seconds)
    /. 2.0
  in
  Result.bind
    (chamber_events anchor ~first_pokemon_blink_seconds
       ~duration_seconds:(horizon_seconds anchor ~events:(max 1 rel_index)))
    (midpoint_of_event anchor ~rel_index)
