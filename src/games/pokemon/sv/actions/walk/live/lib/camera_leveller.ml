module Level = Sv_motion.Camera_level
module Estimate = Sv_place.Walk_estimate

type edge = { at_ms : float; below : float }

(* Pictures in a row that show no end of grass: the first and the last. *)
type bare = { from_ms : float; to_ms : float }

type t = {
  probes : Wire.probe_spec list;
  when_lost : Level.ground;
  edge : edge option;  (** of the last picture that was read *)
  bare : bare option;  (** of the last pictures, unless one showed its end *)
  pushed_ms : float;  (** the start of the last sticks with a push *)
}

let make ~picture ~when_lost =
  {
    when_lost;
    probes = Sv_readers.Grass_edge.probes ~picture;
    edge = None;
    bare = None;
    pushed_ms = Float.neg_infinity;
  }

type times = {
  edge_holds_ms : float;  (** the player has run on since *)
  rests_ms : float;  (** from one push to the next *)
  lost_ms : float;  (** so long without a map that reads the pictures *)
  bare_ms : float;  (** no end of grass for so long is no missed reading *)
  bare_gap_ms : float;
      (** bare pictures further apart are not in a row, and the last one is old
          after so long: under [bare_ms], so that two never make a row *)
}

let times =
  {
    edge_holds_ms = 2_500.;
    rests_ms = 1_500.;
    lost_ms = 6_000.;
    bare_ms = 500.;
    bare_gap_ms = 400.;
  }

let is_recent bare ~t_ms = t_ms -. bare.to_ms <= times.bare_gap_ms

let saw t (m : Effects.measurements) =
  let looked (p : Wire.probe_spec) = Option.is_some (Effects.probe m p.id) in
  let edge row =
    { at_ms = m.t_ms; below = Sv_readers.Grass_edge.degrees_below row }
  in
  if List.exists looked t.probes then
    match Sv_readers.Grass_edge.read m with
    | Some row -> { t with edge = Some (edge row); bare = None }
    | None ->
        let from_ms =
          match t.bare with
          | Some bare when is_recent bare ~t_ms:m.t_ms -> bare.from_ms
          | _ -> m.t_ms
        in
        { t with edge = None; bare = Some { from_ms; to_ms = m.t_ms } }
  else t

let on t : Sv_dodging.Way_source.event -> t = function
  | Picture m -> saw t m
  | Battle_began _ -> t
  | Fled _ -> { t with edge = None; bare = None }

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

(* Bare ground shows no end of grass. Known to be level, it has the horizon
   mid-picture for a level camera, so the camera goes there by its tilt alone. *)
let raised t estimate ~t_ms ~start_ms =
  let bare =
    match t.bare with
    | Some bare ->
        is_recent bare ~t_ms && bare.to_ms -. bare.from_ms >= times.bare_ms
    | None -> false
  in
  let tilt = Estimate.tilt estimate ~t_ms:start_ms in
  let by = Level.step_up_to_level ~tilt in
  if (not bare) || by = 0. || start_ms -. t.pushed_ms < times.rests_ms then None
  else Some (by, Float.min Estimate.lowered_tilt tilt)

(* A flat camera looks over ground that falls, hiding its lawn and where it
   ends: so on a downhill slope the camera is kept down at [usual_tilt], keeping
   the slope's horizon in view while still placing Pokémon on the slope. *)
let lowered t estimate ~start_ms =
  let tilt = Estimate.tilt estimate ~t_ms:start_ms in
  let by = Level.step_down_to Estimate.usual_tilt ~tilt in
  if by = 0. || start_ms -. t.pushed_ms < times.rests_ms then None
  else Some (by, tilt)

let wish t estimate ~on_level_ground ~downhill ~t_ms ~start_ms =
  let asked =
    if downhill then lowered t estimate ~start_ms
    else
      match due t estimate ~on_level_ground ~t_ms ~start_ms with
      | None when on_level_ground ~t_ms -> raised t estimate ~t_ms ~start_ms
      | asked -> asked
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
