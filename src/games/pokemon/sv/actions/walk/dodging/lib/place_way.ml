module Belief = Sv_place.Place_belief
module Estimate = Sv_place.Walk_estimate
module Sent_sticks = Sv_motion.Sent_sticks
module Progress = Sv_place.Route_progress
module Route = Sv_rules.Goal_route
module So_far = Walk_so_far
module Start = Way_start
module Limits = Sv_motion.Loop_limits
module Ground_room = Sv_ways.Ground_room
module Path = Sv_ways.Planned_path

let ms_per_s = 1000.

(* From the start, until the first places are read. *)
let set_off_ms = 3_000.

type t = {
  route : Route.t;
  ground : Ground_room.ground;  (** the route's hazards *)
  read : Effects.measurements -> Belief.picture option;
  read_in_battle : unit -> Sv_motion.Goal_walk.pose option;
  shown_ms : float;  (** when the last picture read was taken *)
  unread : Belief.picture option;
  known : So_far.t option;  (** [None] before the first picture or flee *)
  in_battle : Sv_motion.Goal_walk.pose option;
      (** where its camera showed the player *)
  ready : Path.t option;  (** worked out in a battle, for the landing after it *)
}

let make route ~read ~read_in_battle =
  {
    route;
    ground = Ground_room.known route.Route.hazards;
    read;
    read_in_battle;
    shown_ms = Float.neg_infinity;
    unread = None;
    known = None;
    in_battle = None;
    ready = None;
  }

(* Each picture once, however long it stays the newest. *)
let keep_newest t m =
  match t.read m with
  | Some picture when picture.taken_ms > t.shown_ms ->
      { t with shown_ms = picture.taken_ms; unread = Some picture }
  | Some _ | None -> t

let course t estimate ~t_ms =
  Option.bind t.known (fun known ->
      let at = Estimate.at estimate ~t_ms in
      Progress.direction (Progress.moved known.progress at) at)

let on_level_ground t estimate ~t_ms =
  match (t.route.level_ground, t.known) with
  | After places, Some known ->
      let at = Estimate.at estimate ~t_ms in
      Progress.behind (Progress.moved known.progress at) >= places
  | Nowhere, _ | After _, None -> false

let limits_of estimate = Limits.of_delays (Estimate.delays estimate)
let camera_turned = Way_source.Unknown "the camera is still being turned"

(* By what a picture taken then tells. *)
let start_after estimate ~t_ms ~taken_ms =
  let { Limits.ahead_ms; oldest_ms; _ } = limits_of estimate in
  Start.find estimate ~from_ms:(t_ms +. ahead_ms)
    ~until_ms:(taken_ms +. oldest_ms)

(* How the walk's way to travel runs a path from here. *)
let runs motion (start : Start.t) =
  Sv_ways.Path_sticks.runs motion ~before:start.before

let legs t motion (start : Start.t) places =
  Sv_ways.Clear_legs.through
    { ground = t.ground; line = Route.places t.route }
    ~runs:(runs motion start) start.pose places

(* What it says now, and the walk from then on. *)
let run t (known : So_far.t) ~asked_ms ~by_count (start : Start.t) path :
    Way_source.answer * t =
  let start_ms = start.at_ms in
  let known =
    { known with laid = Some { start_ms; from = start.pose; by_count } }
  in
  ( Run { stretch = Path path; worked_out = { asked_ms; start_ms } },
    { t with known = Some known } )

(* On in the walk's direction, where that is free and the camera shows enough of
   it. *)
let in_its_direction t motion progress (start : Start.t) ~since_ms =
  let free = Sv_ways.Run_on.free t.ground ~runs:(runs motion start) ~since_ms in
  Option.bind (Progress.direction progress start.pose) (fun course ->
      Sv_ways.Run_on.path start.pose ~course ~free)

(* In its direction, else by the legs, and at the last straight ahead. *)
let on_by_count t motion (known : So_far.t) (start : Start.t) =
  let progress = Progress.moved known.progress start.pose in
  let since_ms = start.at_ms -. known.placed_ms in
  match in_its_direction t motion progress start ~since_ms with
  | Some path -> path
  | None ->
      legs t motion start (Progress.left progress)
      |> Option.fold
           ~none:(Sv_ways.Run_on.ahead start.pose)
           ~some:(Path.first Sv_ways.Run_on.longest_ms)

let by_count t known estimate ~t_ms =
  match start_after estimate ~t_ms ~taken_ms:t_ms with
  | None -> (camera_turned, t)
  | Some start ->
      run t known ~asked_ms:t_ms ~by_count:true start
        (on_by_count t (Estimate.motion estimate) known start)

let without_place t (known : So_far.t) estimate ~why ~t_ms =
  let unplaced_ms = t_ms -. known.placed_ms in
  if unplaced_ms > t.route.unplaced_ms then
    let s = unplaced_ms /. ms_per_s in
    (Way_source.Give_up (Printf.sprintf "no place believed for %.0f s" s), t)
  else if
    Sent_sticks.stands_within (Estimate.sticks estimate) ~from_ms:t_ms
      ~ms:(limits_of estimate).runs_out_ms
  then by_count t known estimate ~t_ms
  else (why, t)

(* The way through the places left, as far as one picture is good for. *)
let on_one_picture t (known : So_far.t) estimate ~taken_ms (start : Start.t) =
  let progress = Progress.moved known.progress start.pose in
  let { Limits.on_one_picture_ms; _ } = limits_of estimate in
  let run_ms = on_one_picture_ms -. (start.at_ms -. taken_ms) in
  legs t (Estimate.motion estimate) start (Progress.left progress)
  |> Option.map (Path.first (Float.to_int run_ms))
  |> Option.map (run t known ~asked_ms:taken_ms ~by_count:false start)

(* Where no way leads to the last place, a wall or a drop may lie across the
   route far on: here the walk still runs on in its direction. *)
let from_place t (known : So_far.t) estimate ~t_ms (picture : Belief.picture) =
  let taken_ms = picture.taken_ms in
  let led_on =
    Option.fold ~none:false
      ~some:(fun (l : So_far.laid) -> l.by_count)
      known.laid
  in
  match start_after estimate ~t_ms ~taken_ms with
  | Some start -> (
      match on_one_picture t known estimate ~taken_ms start with
      | Some way -> way
      | None -> by_count t known estimate ~t_ms)
  | None when led_on -> by_count t known estimate ~t_ms
  | None ->
      without_place t known estimate ~t_ms
        ~why:(Unknown "too late to go on from the picture's place")

let past_the_end t known estimate ~t_ms =
  let ( let* ) = Option.bind in
  let* start = start_after estimate ~t_ms ~taken_ms:t_ms in
  let* path = Past_the_end.path known start in
  let known = { known with past_ms = Some start.at_ms } in
  Some (run t known ~asked_ms:t_ms ~by_count:false start path)

(* The run on was not taken, or a dodge used its sticks up. *)
let rest_past_the_end t known estimate ~t_ms =
  let ( let* ) = Option.bind in
  let* start = start_after estimate ~t_ms ~taken_ms:t_ms in
  let* path = Past_the_end.rest known start in
  Some (run t known ~asked_ms:t_ms ~by_count:false start path)

let waits_to_begin (known : So_far.t) estimate ~t_ms =
  match known.laid with
  | Some { start_ms; from; _ } ->
      (not (Start.is_begun estimate ~t_ms ~at_ms:start_ms))
      && Start.holds estimate ~at_ms:start_ms from
  | None -> false

(* On from there, until a picture shows the place. *)
let from_landing t motion (landing : Sv_place.Flee_landing.t) (known : So_far.t)
    (start : Start.t) =
  let { Sv_place.Flee_landing.usually; rarely; _ } = landing.off in
  let progress = Progress.moved known.progress start.pose in
  let course =
    Progress.direction progress start.pose
    |> Option.value ~default:start.pose.heading
  in
  legs t motion start (Progress.left progress)
  |> Option.map (Path.first Sv_ways.Flee_way.straight_ms)
  |> Sv_ways.Flee_way.first t.ground ~off:{ usually; rarely }
       ~runs:(runs motion start) ~course start.pose

(* Nothing is known of the battle's end yet: only the way and the place it is
   worked out from are kept. *)
let get_ready t known estimate ~t_ms =
  let motion = Estimate.motion estimate in
  let in_battle = t.read_in_battle () in
  let landing, estimate, known =
    So_far.landed known estimate ~in_battle ~t_ms
  in
  let start = start_after estimate ~t_ms ~taken_ms:t_ms in
  let ready = Option.map (from_landing t motion landing known) start in
  { t with in_battle; ready }

(* A place read from now on may change the way at once: it was laid by a guess. *)
let after_flee t landing known estimate ~t_ms =
  let ready = t.ready and t = { t with ready = None; in_battle = None } in
  match start_after estimate ~t_ms ~taken_ms:t_ms with
  | None -> (camera_turned, t)
  | Some start ->
      let path =
        match ready with
        | Some path -> path
        | None -> from_landing t (Estimate.motion estimate) landing known start
      in
      let answer, t = run t known ~asked_ms:t_ms ~by_count:true start path in
      (answer, { t with known = Option.map So_far.may_change_at_once t.known })

(* What the newest picture says. *)
type news = No_picture | Doubted | Believed of Belief.picture

let take_in t (known : So_far.t) estimate =
  match t.unread with
  | Some picture when not (So_far.too_soon known picture) ->
      let known, estimate, believed = So_far.look known estimate picture in
      (known, estimate, if believed then Believed picture else Doubted)
  | Some _ | None -> (known, estimate, No_picture)

let on_the_way t known estimate ~t_ms = function
  | Believed picture -> from_place t known estimate ~t_ms picture
  | Doubted ->
      without_place t known estimate ~t_ms
        ~why:(Unknown "the place read is not believed")
  | No_picture -> without_place t known estimate ~t_ms ~why:Nothing_new

let by_the_news t (known : So_far.t) estimate ~t_ms news =
  let believed = match news with Believed _ -> true | _ -> false in
  let goes_on = Past_the_end.goes_on known estimate ~t_ms ~believed in
  let known = if goes_on then known else { known with past_ms = None } in
  let t = { t with known = Some known } in
  if goes_on && Past_the_end.stops_early known estimate ~t_ms then
    rest_past_the_end t known estimate ~t_ms
    |> Option.value ~default:(Way_source.Nothing_new, t)
  else if goes_on then (Nothing_new, t)
  else
    match past_the_end t known estimate ~t_ms with
    | Some way -> way
    | None -> on_the_way t known estimate ~t_ms news

let going_on t known estimate ~t_ms : Way_source.answer * t * Estimate.t =
  if Past_the_end.is_over known ~t_ms then
    (Give_up "the way is at its end, and no scene came", t, estimate)
  else if waits_to_begin known estimate ~t_ms then (Nothing_new, t, estimate)
  else
    let known, estimate, news = take_in t known estimate in
    let t = { t with unread = None } in
    let answer, t = by_the_news t known estimate ~t_ms news in
    (answer, t, estimate)

let hears t estimate (event : Way_source.event) =
  let t_ms = Way_source.at_ms event in
  let known =
    Option.value t.known
      ~default:(So_far.start (Route.places t.route) estimate ~t_ms)
  in
  match event with
  | Picture m ->
      let known = { known with asked_ms = t_ms } in
      let t = { (keep_newest t m) with known = Some known } in
      going_on t known estimate ~t_ms
  | Battle_began _ -> (Nothing_new, get_ready t known estimate ~t_ms, estimate)
  | Fled _ ->
      let landing, estimate, known =
        So_far.landed known estimate ~in_battle:t.in_battle ~t_ms
      in
      let t = { t with known = Some known } in
      let answer, t = after_flee t landing known estimate ~t_ms in
      (answer, t, estimate)

let rec source t ~camera : Way_source.t =
  {
    probes = [];
    on =
      (fun estimate event ->
        let answer, t, estimate = hears t estimate event in
        { answer; estimate; next = source t ~camera });
    course = course t;
    on_level_ground = on_level_ground t;
    ground = Ground_room.outline t.ground;
    camera;
  }

let opening t motion =
  let from = t.route.from in
  let start : Start.t = { at_ms = 0.; pose = from; before = (0., 0.) } in
  let places = Route.places t.route in
  let progress =
    Progress.moved (Progress.start ~from:{ x = from.x; y = from.y } places) from
  in
  match legs t motion start (Progress.left progress) with
  | Some path -> Path.first (Float.to_int set_off_ms) path
  | None ->
      in_its_direction t motion progress start ~since_ms:0.
      |> Option.value ~default:(Sv_ways.Run_on.ahead from)
