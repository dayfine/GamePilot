module Described = Sv_rules.Described_route
module Estimate = Sv_place.Walk_estimate
module Motion = Sv_motion.Motion
module Progress = Sv_ways.Leg_progress
module Grass = Sv_readers.Grass_ahead

type walk = {
  legs : int;
  estimate : Estimate.t ref;
  mutable on : int;  (** the leg's number; past [legs] after the last *)
  mutable progress : Progress.t;
  mutable looked_ms : float;
  mutable landmarks : Landmarks_ahead.t;
}

type t = {
  picture : Wire.box;
  log : string -> unit;
  readers : (module Landmark_reader.S) list;
  mutable walk : walk option;
  mutable waiting : string list;  (** not logged yet, newest first *)
}

let make ~picture ~readers ~log =
  { picture; log; readers; walk = None; waiting = [] }

(* Well under the longest gap {!Sv_ways.Leg_progress} counts as running on. *)
let look_every_ms = 200.

(* Shares of grass: patches and shadows lie between. *)
let bare_most = 0.3
let grass_least = 0.5

let ground_of share : Described.ground option =
  if share <= bare_most then Some Bare
  else if share >= grass_least then Some Grass
  else None

(* What the picture shows of the way the player runs; nothing while they stand
   or run where it does not reach. *)
let look_at (walk : walk) (m : Effects.measurements) : Progress.look option =
  let estimate = !(walk.estimate) in
  let t_ms = Estimate.shown_ms estimate m.t_ms in
  let stick =
    Sv_motion.Sent_sticks.left_until (Estimate.sticks estimate) t_ms
  in
  let { Motion.pace; aside } = Motion.run (Estimate.motion estimate) stick in
  let share =
    if pace > 0. then
      Option.bind (Grass.read m) (fun grass -> Grass.toward grass aside)
    else None
  in
  let seen share : Progress.look =
    let camera = (Estimate.at estimate ~t_ms).heading in
    {
      at_ms = m.t_ms;
      heading = Sv_rules.Goal_route.wrap (camera +. aside);
      ground = ground_of share;
      shows = [];
    }
  in
  Option.map seen share

(* The landmarks of the leg the walk is on. *)
let named walk =
  Option.fold ~none:[]
    ~some:(fun (leg : Described.leg) -> leg.confirm)
    (Progress.leg walk.progress)

let look_for_landmarks walk (m : Effects.measurements) =
  let estimate = !(walk.estimate) in
  let t_ms = Estimate.shown_ms estimate m.t_ms in
  let camera = (Estimate.at estimate ~t_ms).heading in
  walk.landmarks <-
    Landmarks_ahead.look walk.landmarks ~named:(named walk) ~camera m

let place walk ~t_ms =
  let at = Estimate.at !(walk.estimate) ~t_ms in
  Printf.sprintf "right %.1f ahead %.1f" at.x at.y

let line walk ~t_ms =
  match Progress.leg walk.progress with
  | Some leg ->
      Printf.sprintf "leg %d of %d at %.0f ms, %s: %s" walk.on walk.legs t_ms
        (place walk ~t_ms) leg.name
  | None ->
      Printf.sprintf "legs: the last ended at %.0f ms, %s" t_ms
        (place walk ~t_ms)

let follow t walk look =
  let before = Progress.leg walk.progress in
  walk.progress <- Progress.look walk.progress look;
  if Progress.leg walk.progress <> before then (
    walk.on <- walk.on + 1;
    t.waiting <- line walk ~t_ms:look.at_ms :: t.waiting)

(* As a battle opens the sticks still run for a while, over another screen. *)
let saw t (m : Effects.measurements) =
  match t.walk with
  | Some walk
    when m.t_ms -. walk.looked_ms >= look_every_ms
         && Sv_readers.Overworld.shown m ->
      walk.looked_ms <- m.t_ms;
      Option.iter (follow t walk) (look_at walk m);
      look_for_landmarks walk m
  | Some _ | None -> ()

let landmark_line walk (name, (sight : Landmark_sight.t)) =
  Printf.sprintf "%s at heading %.0f at %.0f ms, %s" name
    (Landmark_sight.middle sight)
    sight.at_ms
    (place walk ~t_ms:sight.at_ms)

let tell_landmarks t walk =
  let news, landmarks = Landmarks_ahead.news walk.landmarks in
  walk.landmarks <- landmarks;
  List.iter (fun seen -> t.log (landmark_line walk seen)) news

let ended t () =
  let lines = List.rev t.waiting in
  t.waiting <- [];
  List.iter t.log lines;
  Option.iter (tell_landmarks t) t.walk

let begins t _ =
  let begins walk = walk.landmarks <- Landmarks_ahead.begins walk.landmarks in
  Option.iter begins t.walk

let probes t () =
  let picture = t.picture in
  let of_landmarks walk =
    Landmarks_ahead.probes walk.landmarks ~named:(named walk) ~picture
  in
  Grass.probes ~picture
  @ Sv_readers.Overworld.probes ~picture
  @ Option.fold ~none:[] ~some:of_landmarks t.walk

let listener t : Sv_dodging.Frame_listener.t =
  { begins = begins t; probes = probes t; saw = saw t; ended = ended t }

let told_at_the_end walk =
  if walk.on > walk.legs then "legs: the walk ended after the last."
  else Printf.sprintf "legs: the walk ended on leg %d of %d." walk.on walk.legs

let landmark (cue : Described.cue) =
  let found read_by : Sv_rules.Route_legs.landmark =
    { name = cue.name; looks = cue.looks; read_by }
  in
  Option.map found cue.read_by

let following_legs t (route : Described.t) estimate f =
  let walk =
    {
      legs = List.length route.legs;
      estimate;
      on = 1;
      progress = Progress.start route.legs;
      looked_ms = Float.neg_infinity;
      landmarks =
        Landmarks_ahead.start t.readers
          (List.filter_map landmark route.landmarks);
    }
  in
  t.walk <- Some walk;
  t.log (line walk ~t_ms:(Effects.now ()));
  let result = f () in
  t.walk <- None;
  t.log (told_at_the_end walk);
  result

let following t (route : Described.t) estimate f =
  match route.legs with [] -> f () | _ -> following_legs t route estimate f
