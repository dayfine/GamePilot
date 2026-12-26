module Belief = Sv_nav.Place_belief
module Progress = Sv_nav.Route_progress
module Walk = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route
module Landing = Sv_nav.Flee_landing
module Start = Way_start
module Ground_room = Sv_nav.Ground_room

let ms_per_s = 1000.
let cut = Timed_sticks.first

type route = {
  from : Sv_nav.Goal_walk.pose;
  places : Route.point list;
  ground : Ground_room.ground;
  unplaced_ms : float;
}

type laid = { start_ms : float; by_count : bool }

type known = {
  belief : Belief.t;
  counted_ms : float;  (** the sticks up to then are in [belief] *)
  progress : Progress.t;
  placed_ms : float;  (** the picture of the last place believed *)
  laid : laid option;  (** the last way *)
  past_ms : float option;  (** when the run on past the last place begins *)
  battles : int;  (** those fled so far *)
}

type t = {
  route : route;
  mutable unread : Belief.picture option;
  mutable known : known option;  (** [None] before the first picture *)
  mutable ready : Walk.stick_move list option;
      (** worked out in a battle, for the landing after it *)
}

let make route = { route; unread = None; known = None; ready = None }
let place_read t picture = t.unread <- Some picture

let player t ~t_ms =
  Option.fold ~none:t.route.from
    ~some:(fun known -> Belief.at known.belief ~t_ms)
    t.known

let course t ~t_ms =
  Option.bind t.known (fun known ->
      let at = Belief.at known.belief ~t_ms in
      Progress.direction (Progress.moved known.progress at) at)

type times = {
  ahead_ms : float;  (** from what is known to its way: the sticks' turn *)
  oldest_ms : float;  (** no way starts later than this after its picture *)
  on_one_picture_ms : float;  (** nor lasts longer *)
  taken_by_ms : float;
      (** a way is begun by then after its start; one laid sooner would take its
          place, and none ever begin *)
  runs_out_ms : float;  (** with less left to run, the walk is led on *)
  set_off_ms : float;  (** at the start: no other maps are asked before *)
  landing_ms : float;  (** the longest from a landing without a place *)
  past_the_end_ms : float;
      (** a scene is met a little before the last place or past it, as the place
          read may be off *)
}

let times =
  {
    ahead_ms = 350.;
    oldest_ms = 3_000.;
    on_one_picture_ms = 4_000.;
    taken_by_ms = 350.;
    runs_out_ms = 1_000.;
    set_off_ms = 3_000.;
    landing_ms = 6_000.;
    past_the_end_ms = 2_500.;
  }

let begin_walk t (asked : Way_source.asked) =
  let t_ms, _ = Sent_sticks.kept asked.sent ~from_ms:0. ~to_ms:asked.t_ms in
  {
    belief = Belief.start ~t_ms t.route.from;
    counted_ms = t_ms;
    progress = Progress.start t.route.places;
    placed_ms = t_ms;
    laid = None;
    past_ms = None;
    battles = asked.battles;
  }

(* Counted on at every picture: old sticks are forgotten. For a player who
   stands at a rock, again from when they came to it. *)
let count_on t (asked : Way_source.asked) =
  let known =
    match t.known with Some known -> known | None -> begin_walk t asked
  in
  let from_ms = Option.value asked.stands_since ~default:known.counted_ms in
  let t_ms, moves = Sent_sticks.kept asked.sent ~from_ms ~to_ms:asked.t_ms in
  let held = Option.is_some asked.stands_since in
  let moves = if held then Sent_sticks.standing moves else moves in
  let belief = Belief.sent known.belief ~t_ms moves in
  { known with belief; counted_ms = asked.t_ms }

let start_after known (asked : Way_source.asked) ~until_ms =
  Start.find known.belief asked
    ~from_ms:(asked.t_ms +. times.ahead_ms)
    ~until_ms

let legs route (start : Start.t) places =
  Sv_nav.Clear_legs.through
    { ground = route.ground; line = route.places }
    ~before:start.before start.pose places

let run t known ~asked_ms ~by_count (start : Start.t) moves : Way_source.answer
    =
  t.known <-
    Some { known with laid = Some { start_ms = start.at_ms; by_count } };
  Run { moves; worked_out = { asked_ms; start_ms = start.at_ms } }

(* On in the walk's direction; where that is not free or the camera shows too
   little of it, by the legs, and at the last straight ahead. *)
let on_by_count route known (start : Start.t) =
  let progress = Progress.moved known.progress start.pose in
  let along course =
    Run_on.moves ~camera:start.pose.heading ~course
      ~free:
        (Run_on.free route.ground ~before:start.before
           ~since_ms:(start.at_ms -. known.placed_ms)
           start.pose)
  in
  match Option.bind (Progress.direction progress start.pose) along with
  | Some moves -> moves
  | None ->
      legs route start (Progress.left progress)
      |> Option.fold ~none:(Run_on.ahead ()) ~some:(cut Run_on.longest_ms)

let by_count t known (asked : Way_source.asked) =
  match start_after known asked ~until_ms:(asked.t_ms +. times.oldest_ms) with
  | None -> Way_source.Unknown "the camera is still turned"
  | Some start ->
      run t known ~asked_ms:asked.t_ms ~by_count:true start
        (on_by_count t.route known start)

let without_place t known ~why (asked : Way_source.asked) =
  let unplaced_ms = asked.t_ms -. known.placed_ms in
  if unplaced_ms > t.route.unplaced_ms then
    Way_source.Give_up
      (Printf.sprintf "no place believed for %.0f s" (unplaced_ms /. ms_per_s))
  else if
    Sent_sticks.stands_within asked.sent ~from_ms:asked.t_ms
      ~ms:times.runs_out_ms
  then by_count t known asked
  else why

let from_place t known (asked : Way_source.asked) (picture : Belief.picture) =
  let known = { known with placed_ms = picture.taken_ms } in
  let until_ms = picture.taken_ms +. times.oldest_ms in
  let laid =
    Option.bind (start_after known asked ~until_ms) (fun start ->
        let progress = Progress.moved known.progress start.pose in
        legs t.route start (Progress.left progress)
        |> Option.map (fun moves -> (start, moves)))
  in
  let led_on = Option.fold ~none:false ~some:(fun l -> l.by_count) known.laid in
  match laid with
  | Some (start, moves) ->
      let run_ms =
        times.on_one_picture_ms -. (start.at_ms -. picture.taken_ms)
      in
      run t known ~asked_ms:picture.taken_ms ~by_count:false start
        (cut (Float.to_int run_ms) moves)
  | None when led_on -> by_count t known asked
  | None ->
      without_place t known asked
        ~why:(Unknown "too late to go on from the picture's place")

let look t known (asked : Way_source.asked) picture =
  let belief, believed = Belief.look known.belief picture in
  let known = { known with belief } in
  match believed with
  | None ->
      t.known <- Some known;
      without_place t known asked
        ~why:(Unknown "the place read is not believed")
  | Some _ ->
      let progress = Progress.moved known.progress picture.place in
      let known = { known with progress } in
      t.known <- Some known;
      from_place t known asked picture

(* The heading to run on in, for a start by which the last place is about
   reached. *)
let end_reached known (start : Start.t) =
  let progress = Progress.moved known.progress start.pose in
  if Progress.at_end progress start.pose then Progress.end_heading progress
  else None

(* On past the last place, the way the route comes to it: too short a run to look
   for rocks. *)
let past_the_end t known (asked : Way_source.asked) =
  let ( let* ) = Option.bind in
  let until_ms = asked.t_ms +. times.oldest_ms in
  let* start = start_after known asked ~until_ms in
  let* heading = end_reached known start in
  let known = { known with past_ms = Some start.at_ms } in
  Some
    (run t known ~asked_ms:asked.t_ms ~by_count:false start
       (Run_on.far_on ~before:start.before start.pose heading
       |> cut (Float.to_int times.past_the_end_ms)))

let waits_to_begin known (asked : Way_source.asked) =
  match known.laid with
  | Some { start_ms; _ } -> asked.t_ms < start_ms +. times.taken_by_ms
  | None -> false

(* A picture from before a flee shows a place the player has left. *)
let on_the_way t known asked =
  match t.unread with
  | None -> without_place t known asked ~why:Nothing_new
  | Some picture when picture.taken_ms < known.placed_ms ->
      t.unread <- None;
      without_place t known asked ~why:Nothing_new
  | Some picture ->
      t.unread <- None;
      look t known asked picture

(* The walk as if the player stood at the counted landing since the battle. *)
let landed known (asked : Way_source.asked) ~from_ms =
  let t_ms = Sent_sticks.stood_until asked.sent ~from_ms ~to_ms:asked.t_ms in
  let landing = Landing.counted (Belief.at known.belief ~t_ms) in
  {
    known with
    belief = Belief.set_down known.belief ~error:Landing.most_off ~t_ms landing;
    progress = Progress.set_back known.progress landing;
    placed_ms = t_ms;
    laid = None;
    past_ms = None;
    battles = asked.battles;
  }

(* On from there, until a picture shows the place. *)
let from_landing route known (start : Start.t) =
  let places = Progress.left (Progress.moved known.progress start.pose) in
  let course =
    Progress.direction known.progress start.pose
    |> Option.value ~default:start.pose.heading
  in
  legs route start places
  |> Option.map (cut (Float.to_int times.landing_ms))
  |> Sv_nav.Flee_way.first route.ground ~course start.pose

let landing_start known (asked : Way_source.asked) =
  start_after known asked ~until_ms:(asked.t_ms +. times.oldest_ms)

(* Nothing is known of the battle's end yet: only the way is kept. *)
let get_ready t known asked =
  t.ready <- Option.map (from_landing t.route known) (landing_start known asked);
  Way_source.Nothing_new

let after_flee t known (asked : Way_source.asked) =
  let ready = t.ready in
  t.known <- Some known;
  t.ready <- None;
  match landing_start known asked with
  | None -> Way_source.Unknown "the camera is still turned"
  | Some start ->
      let moves =
        match ready with
        | Some moves -> moves
        | None -> from_landing t.route known start
      in
      run t known ~asked_ms:asked.t_ms ~by_count:true start moves

let going_on t known (asked : Way_source.asked) =
  t.known <- Some known;
  match known.past_ms with
  | Some from_ms when asked.t_ms > from_ms +. times.past_the_end_ms ->
      Way_source.Give_up "the way is at its end, and no scene came"
  | Some _ -> Nothing_new
  | None when waits_to_begin known asked -> Nothing_new
  | None -> (
      match past_the_end t known asked with
      | Some answer -> answer
      | None -> on_the_way t known asked)

let source t (asked : Way_source.asked) =
  let from_ms = Option.fold ~none:0. ~some:(fun k -> k.counted_ms) t.known in
  let known = count_on t asked in
  if asked.in_battle then get_ready t (landed known asked ~from_ms) asked
  else if asked.battles > known.battles then
    after_flee t (landed known asked ~from_ms) asked
  else going_on t known asked

let opening (route : route) =
  let start : Start.t = { at_ms = 0.; pose = route.from; before = (0., 0.) } in
  legs route start
    (Progress.left (Progress.moved (Progress.start route.places) route.from))
  |> Option.fold ~none:(Run_on.ahead ())
       ~some:(cut (Float.to_int times.set_off_ms))
