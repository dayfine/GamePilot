module Estimate = Sv_place.Walk_estimate
module Legs = Sv_rules.Route_legs
module Shown = Sv_ways.Way_shown
module Way = Sv_dodging.Leg_way

type walk = {
  legs : Legs.leg list;
  ahead : Way_ahead.t;
  mutable leg : Legs.leg option;  (** the one asked about last *)
}

type t = {
  picture : Wire.box;
  readers : (module Landmark_reader.S) list;
  routes : (string * Legs.t) list;
  log : string -> unit;
  mutable walk : walk option;
}

let make ~picture ~readers ~routes ~log =
  { picture; readers; routes; log; walk = None }

let failed code text = Error (Engine_run.Failure.cause code text)

(* What the newest picture showed, for whoever reads the log. *)
let shown_text (shown : Shown.t) =
  let degrees = Printf.sprintf "%.0f" in
  let at name = Option.map (fun way -> name ^ " " ^ degrees way) in
  let sight (s : Shown.sight) =
    Printf.sprintf "%s %.0f to %.0f" s.landmark s.left s.right
  in
  let ground (ground : Legs.ground) =
    match ground with Grass -> "on grass" | Bare -> "on bare ground"
  in
  let seen =
    List.filter_map Fun.id
      [
        Option.map ground shown.ground;
        at "wall" shown.walls.on_right;
        at "riverbed" shown.riverbed;
        at "grass beyond" shown.grass_beyond;
      ]
    @ List.map sight shown.sights
    @ Option.to_list (Option.map (Printf.sprintf "gained %.1f") shown.gained)
  in
  let camera =
    Printf.sprintf "; at %.0f ms the camera at %.0f" shown.at_ms shown.camera
  in
  String.concat ", " (camera :: seen)

let number walk (leg : Legs.leg) =
  let same (other : Legs.leg) = other.name = leg.name in
  Option.fold ~none:0 ~some:succ (List.find_index same walk.legs)

let which walk leg =
  Printf.sprintf "leg %d of %d, %s" (number walk leg) (List.length walk.legs)
    leg.name

let line walk leg (race : Sv_dodging.Frame_listener.walk) =
  let leads =
    match race.course ~t_ms:(Effects.now ()) with
    | Some heading -> Printf.sprintf ", leads at %.0f" heading
    | None -> ""
  in
  let shown = Way_ahead.newest walk.ahead ~leg in
  Printf.sprintf "%s%s%s" (which walk leg) leads
    (Option.fold ~none:"" ~some:shown_text shown)

let of_walk t ~none f =
  match t.walk with
  | None -> none
  | Some walk -> f walk (Way_ahead.listener walk.ahead)

let listener t : Sv_dodging.Frame_listener.t =
  {
    begins =
      (fun race ->
        of_walk t ~none:() @@ fun walk ahead ->
        Option.iter (fun leg -> t.log (line walk leg race)) walk.leg;
        ahead.begins race);
    probes = (fun () -> of_walk t ~none:[] (fun _ ahead -> ahead.probes ()));
    saw = (fun m -> of_walk t ~none:() (fun _ ahead -> ahead.saw m));
    ended = (fun () -> of_walk t ~none:() (fun _ ahead -> ahead.ended ()));
  }

let from : Sv_motion.Goal_walk.pose = Sv_motion.Walk_pose.origin

(* Whoever talks before the last leg is not the one the route leads to. *)
let check_end walk =
  match walk.leg with
  | Some leg when number walk leg < List.length walk.legs ->
      failed "talk_off_route" ("The walk ended on " ^ which walk leg ^ ".")
  | Some _ | None -> Ok ()

let walk t (route : Legs.t) ahead estimate play =
  let walk = { legs = route.legs; ahead; leg = List.nth_opt route.legs 0 } in
  let read ~leg _ _ =
    walk.leg <- Some leg;
    Way_ahead.newest ahead ~leg
  in
  let way = Way.make route ~read ~heading:from.heading in
  let camera =
    Camera_leveller.camera
      (Camera_leveller.make ~picture:t.picture ~when_lost:May_slope)
  in
  t.walk <- Some walk;
  let result =
    Effects.with_probes (Way_ahead.held ahead) @@ fun () ->
    play (Way.source way ~camera) ~estimate
      (Sv_dodging.Way_source.Path (Way.opening way from))
  in
  t.walk <- None;
  Result.bind result (fun () -> check_end walk)

let play_route t ~delays ~name route play =
  let estimate =
    ref
      (Estimate.start delays Sv_motion.Motion.on_foot
         ~tilt:Estimate.lowered_tilt from)
  in
  match Way_ahead.make ~picture:t.picture ~readers:t.readers route estimate with
  | Error why -> failed "bad_route" (Printf.sprintf "route %S: %s" name why)
  | Ok ahead -> walk t route ahead estimate play

let with_way t ~delays ~route:name play =
  match List.assoc_opt name t.routes with
  | None -> Live_place_route.not_read ~route:name
  | Some route -> play_route t ~delays ~name route play
