module Progress = Sv_place.Route_progress
module Estimate = Sv_place.Walk_estimate
module Limits = Sv_motion.Loop_limits

let run_ms = 2_500.

(* The known rocks are not asked: the scene is to come before one does. *)
let straight progress (start : Way_start.t) ~ms =
  Progress.end_heading progress
  |> Option.map (fun heading ->
         Sv_ways.Planned_path.straight Turns start.pose ~heading
           ~for_ms:(Float.to_int ms))

let path (known : Walk_so_far.t) (start : Way_start.t) =
  let progress = Progress.moved known.progress start.pose in
  if Progress.at_end progress start.pose then straight progress start ~ms:run_ms
  else None

let rest (known : Walk_so_far.t) (start : Way_start.t) =
  Option.bind known.past_ms (fun from_ms ->
      let ms = from_ms +. run_ms -. start.at_ms in
      if ms > 0. then straight known.progress start ~ms else None)

let still_to_go (known : Walk_so_far.t) estimate ~t_ms =
  Progress.to_go known.progress (Estimate.at estimate ~t_ms)

let goes_on (known : Walk_so_far.t) estimate ~t_ms ~believed =
  match known.past_ms with
  | Some from_ms when Way_start.is_begun estimate ~t_ms ~at_ms:from_ms ->
      not (believed && still_to_go known estimate ~t_ms)
  | Some _ | None -> false

(* A stand in the run's last [ahead_ms] is left: it is too short to matter. *)
let stops_early (known : Walk_so_far.t) estimate ~t_ms =
  let { Limits.ahead_ms; runs_out_ms; _ } =
    Limits.of_delays (Estimate.delays estimate)
  in
  let stops from_ms =
    let left_ms = from_ms +. run_ms -. ahead_ms -. t_ms in
    Sv_motion.Sent_sticks.stands_within (Estimate.sticks estimate) ~from_ms:t_ms
      ~ms:(Float.min runs_out_ms left_ms)
  in
  Option.fold ~none:false ~some:stops known.past_ms

let is_over (known : Walk_so_far.t) ~t_ms =
  Option.fold ~none:false
    ~some:(fun from_ms -> t_ms > from_ms +. run_ms)
    known.past_ms
