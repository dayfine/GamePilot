module Legs = Sv_rules.Route_legs
module Estimate = Sv_place.Walk_estimate
module Shown = Sv_ways.Way_shown
open Sv_readers

type t = {
  picture : Wire.box;
  legs : Legs.leg list;
  estimate : Estimate.t ref;
  mutable leg : Legs.leg;  (** the one asked about last *)
  mutable landmarks : Landmarks_ahead.t;
  mutable ground_ahead : Ground_ahead.t;
  mutable newest : Shown.t option;
}

let is_found readers (landmark : Legs.landmark) =
  List.exists
    (fun (module Reader : Landmark_reader.S) ->
      Reader.read_by = landmark.read_by)
    readers

let follows_a_wall_on_the_left (leg : Legs.leg) = leg.beside.left = Some Wall

let start ~picture ~readers (route : Legs.t) estimate leg =
  {
    picture;
    legs = route.legs;
    estimate;
    leg;
    landmarks = Landmarks_ahead.start readers route.landmarks;
    ground_ahead = Ground_ahead.start ~picture;
    newest = None;
  }

let make ~picture ~readers (route : Legs.t) estimate =
  let not_found l = not (is_found readers l) in
  match
    ( route.legs,
      List.find_opt not_found route.landmarks,
      List.find_opt follows_a_wall_on_the_left route.legs )
  with
  | [], _, _ -> Error "there are no legs"
  | _, Some l, _ ->
      Error (Printf.sprintf "no reader %S for the landmark %S" l.read_by l.name)
  | _, _, Some leg ->
      Error
        (Printf.sprintf "the leg %S: no reader finds a wall on the left"
           leg.name)
  | leg :: _, None, None -> Ok (start ~picture ~readers route estimate leg)

let newest t ~leg =
  t.leg <- leg;
  t.newest

let is_led_from_beside leg =
  List.exists
    (fun side -> Option.is_some (Legs.led_from leg side))
    [ Legs.Left; Right ]

let held t = Ground_ahead.held t.ground_ahead

(* The leg's own and those of the one after it, seen early. *)
let looked_for t =
  let rec with_next = function
    | leg :: next :: _ when leg = t.leg ->
        Legs.landmarks_of leg @ Legs.landmarks_of next
    | _ :: legs -> with_next legs
    | [] -> Legs.landmarks_of t.leg
  in
  List.sort_uniq String.compare (with_next t.legs)

let probes t () =
  let picture = t.picture in
  let beside =
    if is_led_from_beside t.leg then Beyond_grass.probes ~picture else []
  in
  Overworld.probes ~picture
  @ Floor_underfoot.probes ~picture
  @ Ground_ahead.probes t.ground_ahead
  @ beside
  @ Landmarks_ahead.probes t.landmarks ~named:(looked_for t) ~picture

let ground m : Legs.ground option =
  Option.map
    (fun on_grass : Legs.ground -> if on_grass then Grass else Bare)
    (Floor_underfoot.on_grass m)

let read t (m : Effects.measurements) =
  let estimate = !(t.estimate) in
  let shown_ms = Estimate.shown_ms estimate m.t_ms in
  let camera = (Estimate.at estimate ~t_ms:shown_ms).heading in
  let landmarks =
    Landmarks_ahead.look t.landmarks ~named:(looked_for t) ~camera m
  in
  let seen, landmarks = Landmarks_ahead.news landmarks in
  let sight (landmark, (s : Landmark_sight.t)) : Shown.sight =
    { landmark; left = s.left; right = s.right }
  in
  let beyond reads =
    Option.bind (Beyond_grass.read m) reads
    |> Option.map (fun aside -> Sv_rules.Goal_route.wrap (camera +. aside))
  in
  t.landmarks <- landmarks;
  t.ground_ahead <- Ground_ahead.look t.ground_ahead estimate m;
  t.newest <-
    Some
      {
        at_ms = m.t_ms;
        camera;
        ground = ground m;
        sights = List.map sight seen;
        walls =
          { on_left = None; on_right = beyond Beyond_grass.rock_on_the_right };
        riverbed = beyond Beyond_grass.riverbed;
        near = Ground_ahead.near t.ground_ahead;
      }

(* A battle's screen shows no way, though the sticks still run. *)
let saw t m =
  if Overworld.shown m then read t m
  else t.ground_ahead <- Ground_ahead.hidden t.ground_ahead

let listener t : Sv_dodging.Frame_listener.t =
  {
    begins = (fun _ -> t.landmarks <- Landmarks_ahead.begins t.landmarks);
    probes = probes t;
    saw = saw t;
    ended = ignore;
  }
