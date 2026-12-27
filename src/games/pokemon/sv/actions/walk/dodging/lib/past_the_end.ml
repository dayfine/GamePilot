module Progress = Sv_place.Route_progress
module Estimate = Sv_place.Walk_estimate

let run_ms = 2_500.

(* The known rocks are not asked: the scene is to come before one does. *)
let path (known : Walk_so_far.t) (start : Way_start.t) =
  let progress = Progress.moved known.progress start.pose in
  let straight heading =
    Sv_ways.Planned_path.straight Turns start.pose ~heading
      ~for_ms:(Float.to_int run_ms)
  in
  if Progress.at_end progress start.pose then
    Option.map straight (Progress.end_heading progress)
  else None

let still_to_go (known : Walk_so_far.t) estimate ~t_ms =
  Progress.to_go known.progress (Estimate.at estimate ~t_ms)

let goes_on (known : Walk_so_far.t) estimate ~t_ms ~believed =
  match known.past_ms with
  | Some from_ms when Way_start.is_begun estimate ~t_ms ~at_ms:from_ms ->
      not (believed && still_to_go known estimate ~t_ms)
  | Some _ | None -> false

let is_over (known : Walk_so_far.t) ~t_ms =
  Option.fold ~none:false
    ~some:(fun from_ms -> t_ms > from_ms +. run_ms)
    known.past_ms
