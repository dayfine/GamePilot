module Level = Sv_motion.Camera_level
module Estimate = Sv_place.Walk_estimate

type edge = { at_ms : float; below : float }

type t = {
  probes : Wire.probe_spec list;
  when_lost : Level.ground;
  edge : edge option;  (** of the last picture that was read *)
  pushed_ms : float;  (** the start of the last sticks with a push *)
}

let make ~picture ~when_lost =
  {
    when_lost;
    probes = Sv_readers.Grass_edge.probes ~picture;
    edge = None;
    pushed_ms = Float.neg_infinity;
  }

let saw t (m : Effects.measurements) =
  let looked (p : Wire.probe_spec) = Option.is_some (Effects.probe m p.id) in
  let edge row =
    { at_ms = m.t_ms; below = Sv_readers.Grass_edge.degrees_below row }
  in
  if List.exists looked t.probes then
    { t with edge = Option.map edge (Sv_readers.Grass_edge.read m) }
  else t

type times = {
  edge_holds_ms : float;  (** the player has run on since *)
  rests_ms : float;  (** from one push to the next *)
  lost_ms : float;  (** so long without a map that reads the pictures *)
}

let times = { edge_holds_ms = 2_500.; rests_ms = 1_500.; lost_ms = 6_000. }

let on t : Sv_dodging.Way_source.event -> t = function
  | Picture m -> saw t m
  | Battle_began _ -> t
  | Fled _ -> { t with edge = None }

(* The tilt for sticks that begin at [start_ms], and how far down the camera
   looks then: at most as far as a lowered one, as near its low stop a push
   hardly moves it and would be laid far too long. *)
let due t estimate ~on_level_ground ~t_ms ~start_ms =
  let of_edge edge =
    let from_ms = Estimate.shown_ms estimate edge.at_ms in
    let tilt = Estimate.tilt estimate ~t_ms:from_ms in
    let tilted = Estimate.tilted estimate ~tilt ~from_ms ~to_ms:start_ms in
    let lost = t_ms -. Estimate.tilt_known_ms estimate >= times.lost_ms in
    let ground : Level.ground =
      if on_level_ground ~t_ms:edge.at_ms then Level
      else if lost then t.when_lost
      else May_slope
    in
    let by =
      Level.step_if_horizon ground ~edge_below:edge.below ~tilt ~tilted
    in
    if by = 0. then None
    else Some (by, Float.min Estimate.lowered_tilt (tilt +. tilted))
  in
  match t.edge with
  | Some edge
    when t_ms -. edge.at_ms <= times.edge_holds_ms
         && start_ms -. t.pushed_ms >= times.rests_ms ->
      of_edge edge
  | _ -> None

(* A level camera looks along ground that falls, and shows its lawn and where it
   ends edge-on: so on it the camera is brought down to where a plan lowers it,
   whatever the pictures show. *)
let lowered t estimate ~start_ms =
  let tilt = Estimate.tilt estimate ~t_ms:start_ms in
  let by = Level.step_down_to Estimate.lowered_tilt ~tilt in
  if by = 0. || start_ms -. t.pushed_ms < times.rests_ms then None
  else Some (by, tilt)

let wish t estimate ~on_level_ground ~downhill ~t_ms ~start_ms =
  let asked =
    if downhill then lowered t estimate ~start_ms
    else due t estimate ~on_level_ground ~t_ms ~start_ms
  in
  match asked with
  | None -> (Sv_ways.Path_sticks.As_it_is, t)
  | Some (by, from) -> (Tilt { by; from }, { t with pushed_ms = start_ms })

let rec camera t : Sv_dodging.Way_source.camera =
  {
    probes = t.probes;
    on = (fun event -> camera (on t event));
    wish =
      (fun estimate ~on_level_ground ~downhill ~t_ms ~start_ms ->
        let wish, t =
          wish t estimate ~on_level_ground ~downhill ~t_ms ~start_ms
        in
        (wish, camera t));
  }
