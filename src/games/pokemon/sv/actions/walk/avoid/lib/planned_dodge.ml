module Tracks = Pokemon_tracks
module Line = Line_place
module Path = Sv_motion.Recorded_path
module Pose = Sv_motion.Walk_pose
module Frame = Sv_motion.Plane_frame
module Time_duration = Units.Time_duration

type dodge = {
  held : Held_dodge.t;
  at_edge : bool;  (** its turn has used up the room on its side *)
}

type t = {
  ahead_s : float;  (** {!Sv_motion.Loop_limits.t}' [turn_ahead_s] *)
  tracks : Tracks.track list;
  pace : Player_pace.t;
  dodge : dodge option;  (** the turn from one on the walk's way *)
  escape : Mark_escape.t;
  sides : Free_way.look;  (** what the last picture shows of them *)
  away : bool;  (** it turns, or is off its line and not back yet *)
}

type ground = {
  room : Free_way.measured;
  rocks : Rock_room.points;
  known : Rock_room.points;
}

let free_sides : Free_way.look = { left_blocked = false; right_blocked = false }

let start delays =
  {
    ahead_s = (Sv_motion.Loop_limits.of_delays delays).turn_ahead_s;
    tracks = [];
    pace = Player_pace.unknown;
    dodge = None;
    escape = Mark_escape.calm;
    sides = free_sides;
    away = false;
  }

let scale = Tracks.by_tilt
let player walk = Pose.player (Line.pose walk)
let restarted walk = Pose.restarted (Line.pose walk)

let moved t ~walk ~dt_ms =
  let dt = Time_duration.of_ms dt_ms in
  let from = player walk in
  {
    t with
    tracks = Tracks.moved ~scale ~from ~dt t.tracks;
    pace = Player_pace.moved t.pace ~at:from.at ~dt;
  }

let carried t ~from ~onto =
  {
    t with
    tracks = Tracks.carried ~from ~onto t.tracks;
    pace = Player_pace.carried ~from ~onto t.pace;
  }

let standing (t : t) =
  { t with dodge = None; escape = Mark_escape.calm; away = false }

(* Known ground farther off than this is left out. *)
let known_within = 3.

let near pose =
  let x, y = Pose.at pose in
  List.filter (fun (a, c) -> Float.hypot (a -. x) (c -. y) <= known_within)

let ways (t : t) ground walk tracks : Dodge_ways.t =
  let pose = Line.pose walk in
  {
    at = Pose.at pose;
    heading = Pose.heading pose;
    pace = Player_pace.speed t.pace;
    tracks;
    rocks = ground.rocks;
    known = near pose ground.known;
  }

let free (t : t) ground walk : Free_way.t =
  { pose = Line.pose walk; room = Free_way.seen_room ground.room t.sides }

let free_room t ground walk ways deg =
  let way = free t ground walk in
  Dodge_ways.room ways (fun after -> Free_way.place way deg ~after)

(* The walk's own way: along its line, as far to its side as it is now. *)
let along_line pose s =
  let path = Pose.path pose and pl = Pose.place pose in
  let x, y = Path.point_at path (pl.along +. s)
  and x0, y0 = Path.point_at path pl.along
  and ax, ay = Pose.at pose in
  (x +. ax -. x0, y +. ay -. y0)

(* Off its line by more than this, the walk's own way is the way back. *)
let beside_line = 0.3

let own_room ?horizon walk ways =
  let pose = Line.pose walk in
  if Float.abs (Pose.place pose).across <= beside_line then
    Dodge_ways.line_room ?horizon ways (along_line pose)
  else Dodge_ways.pokemon_room ?horizon ways (Line.to_line walk)

(* What a new turn is made from. Farther off a Pokémon's speed is not known, and
   one gone from the picture is not run from. *)
type starts = { within : float; unseen_ms : float }

let starts = { within = 2.7; unseen_ms = 250. }

let in_sight (track : Tracks.track) =
  track.unseen_for <= Time_duration.of_ms starts.unseen_ms

let starts_one (ways : Dodge_ways.t) (track : Tracks.track) =
  let x, y = ways.at in
  Float.hypot (track.along -. x) (track.across -. y) <= starts.within
  && in_sight track

let through t ground walk ways =
  if not (Dodge_ways.several ways) then None
  else
    Way_through.make ways (free t ground walk)
    |> Way_through.best ~late_s:t.ahead_s
    |> Option.some

let on_the_way dodge (ways : Dodge_ways.t) =
  match dodge with
  | Some _ -> ways
  | None -> { ways with tracks = List.filter (starts_one ways) ways.tracks }

let dodged t ~ground ~walk ~t_ms =
  let ways = ways t ground walk t.tracks in
  let seen_now = { ways with tracks = List.filter in_sight ways.tracks } in
  let horizon = Option.map (fun _ -> Dodge_ways.ending_horizon) t.dodge in
  if Dodge_ways.all_passed ways then None
  else
    Held_dodge.next
      (Option.map (fun dodge -> dodge.held) t.dodge)
      ~restarted:(restarted walk) ~t_ms
      ~own_way:(own_room ?horizon walk (on_the_way t.dodge ways))
      ~room:(free_room t ground walk ways)
      ~in_sight:(free_room t ground walk seen_now)
      ~in_front:(Dodge_ways.crosses_in_front ways)
      ~through:(through t ground walk ways)

(* A direction in the picture, from where the unturned stick points. *)
let from_stick (x, y) deg =
  deg -. Sv_motion.Recorded_path.bearing (0., 0.) (y, x)

(* A track this near the marked Pokémon is that one. *)
let same_place = 0.4

let look t ~ground ~walk ~stick ~held (alert : Things_seen.alert) :
    Mark_escape.look =
  let marked = Option.map (Line.along ~stick) alert.under in
  let other (track : Tracks.track) =
    match marked with
    | Some (p : Overworld_camera.pokemon) ->
        let along, across = Line.on_plane walk p in
        Float.hypot (track.along -. along) (track.across -. across) > same_place
    | None -> true
  in
  let others = ways t ground walk (List.filter other t.tracks) in
  {
    bearing = from_stick stick alert.bearing_deg;
    marked;
    held;
    off_line = Line.off_line walk;
    room = free_room t ground walk others;
    turn = Free_way.turn (free t ground walk);
  }

let tracked t ~walk ~stick (things : Things_seen.t) =
  let placed = List.map (fun p -> Line.(on_plane walk (along ~stick p))) in
  let tracks =
    Tracks.seen ~scale ~from:(player walk) ~sure:(placed things.certain)
      t.tracks (placed things.pokemon)
  in
  { t with tracks = Tracks.glimpsed ~scale tracks (placed things.doubtful) }

let turned_in_room t ground walk deg =
  Free_way.turn (free t ground walk) deg ~after:t.ahead_s

(* A walk runs past the edge of its room and is led back in. Turned out again as
   soon as it is inside, it would swing beside one Pokémon. *)
let dodge_turn t ground walk dodge =
  let deg = Held_dodge.turn dodge.held ~restarted:(restarted walk) in
  if dodge.at_edge then Free_way.along_edge (free t ground walk) deg
  else turned_in_room t ground walk deg

let turn t ~ground ~walk ~t_ms =
  match Mark_escape.plan t.escape ~restarted:(restarted walk) ~t_ms with
  | Some (Turn deg) -> Some (turned_in_room t ground walk deg)
  | Some Run_on | None -> Option.map (dodge_turn t ground walk) t.dodge

let out_of_room t ~ground ~walk ~held =
  turned_in_room t ground walk held <> held

let escaping (t : t) ~t_ms = Mark_escape.turning t.escape ~t_ms
let dodging t = Option.is_some t.dodge
let away t = t.away

(* Back on the line within this. *)
let back_within = 0.1
let off_line walk = Float.abs (Line.off_line walk) > back_within

(* A stick swap in a bend takes a walk off its line too. *)
let returned t ~walk ~t_ms =
  let made = escaping t ~t_ms || dodging t
  and strayed = Float.abs (Line.off_line walk) > beside_line in
  { t with away = made || strayed || (t.away && off_line walk) }

let with_edge t ground walk held =
  let deg = Held_dodge.turn held ~restarted:(restarted walk)
  and was = match t.dodge with Some dodge -> dodge.at_edge | None -> false in
  let at_edge =
    Free_way.at_edge (free t ground walk) deg ~after:t.ahead_s ~was
  in
  { held; at_edge }

(* A stick pushed less than this does not move the player. *)
let still = 0.2

(* Run toward the camera the walk's way is not in the picture, only what lies
   behind it: nothing there is a reason to turn, and a dodge ends. A turn from a
   "!" made before runs its time out. *)
let in_view (x, y) = Float.hypot x y >= still && y >= 0.

let seen t ~ground ~walk ~t_ms ~stick ~held (things : Things_seen.t) =
  if not (in_view stick) then returned { t with dodge = None } ~walk ~t_ms
  else
    (* Weighed with the Pokémon when the turn is chosen: a chosen turn cut to
       nothing afterwards runs the walk straight at one. *)
    let sides = Option.value things.sides ~default:free_sides in
    let t = { t with sides } in
    let t = tracked t ~walk ~stick things in
    let look = Option.map (look t ~ground ~walk ~stick ~held) things.alert in
    let escape =
      Mark_escape.noticed t.escape ~restarted:(restarted walk) ~t_ms look
    in
    let t = { t with escape } in
    let held = dodged t ~ground ~walk ~t_ms in
    let dodge = Option.map (with_edge t ground walk) held in
    returned { t with dodge } ~walk ~t_ms

(* Off its line by no more than [beside_line], the way back is at most this
   steep before known ground is looked at: at the line's end point its bearing
   grows and grows. *)
let nearly_back_deg = 10.
let widest = Line.turns.step_deg *. float_of_int Line.turns.max_steps

(* [Line.turn]'s whole steps count from the line's heading: with the camera off
   the line it can be a little wider than [widest]. *)
let way_back walk =
  let beside = Float.abs (Line.off_line walk) <= beside_line in
  let most = if beside then nearly_back_deg else widest in
  Float.max (-.most) (Float.min most (Line.turn walk))

(* Seconds of running the way back is looked along for known ground. *)
let back_horizon = 1.2

(* The first turn toward the line that keeps clear of known ground, or the
   roomiest: beside a bend the slow way back may run over a ledge. None is wider
   than the widest dodge. *)
let clear_of_known known walk deg =
  let toward = Float.copy_sign Line.turns.step_deg (-.Line.off_line walk) in
  let turns =
    List.init Line.turns.max_steps (fun i -> deg +. (toward *. float_of_int i))
    |> List.filter (fun deg -> Float.abs deg <= widest)
  in
  let room =
    Dodge_ways.known_room known (Line.pose walk) ~horizon:back_horizon
  in
  let clear deg = room deg >= 0. in
  let roomier best deg = if room deg > room best then deg else best in
  match List.find_opt clear turns with
  | Some deg -> deg
  | None -> List.fold_left roomier deg turns

let own_turn t ~(ground : ground) ~walk =
  if not t.away then 0.
  else clear_of_known (near (Line.pose walk) ground.known) walk (way_back walk)

let believed t ~walk =
  let heading = Pose.heading (Line.pose walk) in
  let from_player (track : Tracks.track) : Overworld_camera.pokemon =
    let ahead, side =
      Frame.seen_from { (player walk) with heading } (track.along, track.across)
    in
    { ahead; side }
  in
  List.filter (Tracks.confirmed ~scale) t.tracks |> List.map from_player
