module Tracks = Pokemon_tracks
module Path = Sv_nav.Recorded_path
module Pose = Sv_nav.Walk_pose

type t = {
  tracks : Tracks.track list;
  dodge : Held_dodge.t option;  (** the turn from one on the walk's way *)
  escape : Mark_escape.t;
  ground : Free_way.look;  (** the last picture's *)
  camera : Steady_tilt.t;
  away : bool;  (** it turns, or is off its line and not back yet *)
  at_edge : bool;  (** the dodge's turn has used up its side's room *)
}

type picture = {
  t_ms : float;
  stick : float * float;
  held : float;
  pokemon : Sv_readers.Overworld_pokemon.sighting list;
  marks : Sv_readers.Alert_mark.mark list;
  doubtful : Sv_readers.Overworld_pokemon.sighting list;
  curious : Sv_readers.Curious_mark.mark list;
  ground : Free_way.look;
  pack_width : float option;
}

type leg = { tilt : float; room : Free_way.measured }

let calm =
  {
    tracks = [];
    dodge = None;
    escape = Mark_escape.calm;
    ground = { left_blocked = false; right_blocked = false };
    camera = Steady_tilt.unread;
    away = false;
    at_edge = false;
  }

let scale = Tracks.by_tilt
let radians = Overworld_camera.radians

let moved t ~walk ~dt_ms =
  let walk = Pose.at (Pokemon_dodge.pose walk) in
  { t with tracks = Tracks.moved ~scale ~walk ~dt_ms t.tracks }

let standing (t : t) =
  { t with dodge = None; escape = Mark_escape.calm; away = false }

let ways walk tracks : Dodge_ways.t =
  let pose = Pokemon_dodge.pose walk in
  {
    at = Pose.at pose;
    heading = Pose.heading pose;
    tracks;
    rocks = Pokemon_dodge.rocks walk;
  }

let free (t : t) leg walk : Free_way.t =
  {
    pose = Pokemon_dodge.pose walk;
    room = Free_way.seen_room leg.room t.ground;
  }

let free_room t leg walk ways deg =
  let way = free t leg walk in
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
let widest = Held_dodge.widest
let to_line pose = Float.max (-.widest) (Float.min widest (Pose.to_line pose))

let own_room ?horizon pose ways =
  if Float.abs (Pose.place pose).across <= beside_line then
    Dodge_ways.line_room ?horizon ways (along_line pose)
  else Dodge_ways.pokemon_room ?horizon ways (to_line pose)

(* What a new turn is made from. Farther off a Pokémon's speed is not known, and
   one gone from the picture is not run from. *)
type starts = { within : float; unseen_ms : float }

let starts = { within = 2.7; unseen_ms = 250. }
let in_sight (track : Tracks.track) = track.unseen_ms <= starts.unseen_ms

let starts_one (ways : Dodge_ways.t) (track : Tracks.track) =
  let x, y = ways.at in
  Float.hypot (track.along -. x) (track.across -. y) <= starts.within
  && in_sight track

let through t leg walk ways =
  if not (Dodge_ways.several ways) then None
  else Some (Way_through.best (Way_through.make ways (free t leg walk)))

let on_the_way dodge (ways : Dodge_ways.t) =
  match dodge with
  | Some _ -> ways
  | None -> { ways with tracks = List.filter (starts_one ways) ways.tracks }

let dodged t ~leg ~walk ~t_ms =
  let pose = Pokemon_dodge.pose walk and ways = ways walk t.tracks in
  let seen_now = { ways with tracks = List.filter in_sight ways.tracks } in
  let horizon = Option.map (fun _ -> Dodge_ways.ending_horizon) t.dodge in
  if Dodge_ways.all_passed ways then None
  else
    Held_dodge.next t.dodge ~t_ms
      ~own_way:(own_room ?horizon pose (on_the_way t.dodge ways))
      ~room:(free_room t leg walk ways)
      ~in_sight:(free_room t leg walk seen_now)
      ~in_front:(Dodge_ways.crosses_in_front ways)
      ~through:(through t leg walk ways)

let place ~tilt s = Tilted_camera.ground_position ~tilt s

(* A track this near the marked Pokémon is that one. *)
let same_place = 0.4

let look t ~leg ~walk picture mark : Mark_escape.look =
  let pose = Pokemon_dodge.pose walk in
  let marked =
    Option.bind
      (Marked_pokemon.under mark picture.pokemon)
      (place ~tilt:leg.tilt)
    |> Option.map (Pokemon_dodge.along ~stick:picture.stick)
  in
  let other (track : Tracks.track) =
    match marked with
    | Some (p : Overworld_camera.pokemon) ->
        let along, across = Pose.on_plane pose ~ahead:p.ahead ~side:p.side in
        Float.hypot (track.along -. along) (track.across -. across) > same_place
    | None -> true
  in
  let others = ways walk (List.filter other t.tracks) in
  {
    mark;
    marked;
    held = picture.held;
    off_line = Pokemon_dodge.off_line walk;
    room = free_room t leg walk others;
    turn = Free_way.turn (free t leg walk);
  }

(* A "?" is believed the first time it is read: many show in one look alone, and
   nothing else reads as one. *)
let tracked t ~leg ~walk picture =
  let pose = Pokemon_dodge.pose walk in
  let on_plane (p : Overworld_camera.pokemon) =
    Pose.on_plane pose ~ahead:p.ahead ~side:p.side
  in
  let placed =
    List.map (fun p -> on_plane (Pokemon_dodge.along ~stick:picture.stick p))
  in
  let read l = placed (List.filter_map (place ~tilt:leg.tilt) l) in
  let places = read picture.pokemon and glimpses = read picture.doubtful in
  let sure =
    placed
      (List.filter_map
         (Marked_pokemon.under_curious ~tilt:leg.tilt picture.pokemon)
         picture.curious)
  in
  let tracks = Tracks.seen ~scale ~from:(Pose.at pose) ~sure t.tracks places in
  { t with tracks = Tracks.glimpsed ~scale tracks glimpses }

(* A way's turn is asked for this much ahead: the old stick runs on for most of
   it, and a picture comes in the rest. *)
let ahead_s = 0.24

(* A walk runs past the edge of its room and is led back in. Turned out again as
   soon as it is inside, it would swing beside one Pokémon. *)
let turned_in_room t leg walk deg =
  let free = free t leg walk in
  if t.at_edge then Free_way.along_edge free deg
  else Free_way.turn free deg ~after:ahead_s

let turn t ~leg ~walk ~t_ms =
  let run = turned_in_room t leg walk in
  match (Mark_escape.plan t.escape ~t_ms, t.dodge) with
  | Some (Turn deg), _ -> Some (run deg)
  | (Some Run_on | None), Some dodge -> Some (run dodge.deg)
  | (Some Run_on | None), None -> None

let out_of_room t ~leg ~walk ~held = turned_in_room t leg walk held <> held

let escaping t ~t_ms =
  match Mark_escape.plan t.escape ~t_ms with
  | Some (Turn _) -> true
  | Some Run_on | None -> false

let dodging t = Option.is_some t.dodge
let away t = t.away

(* Back on the line within this. *)
let back_within = 0.1
let off_line walk = Float.abs (Pokemon_dodge.off_line walk) > back_within

(* A stick swap in a bend takes a walk off its line too. *)
let returned t ~walk ~t_ms =
  let made = escaping t ~t_ms || dodging t
  and strayed = Float.abs (Pokemon_dodge.off_line walk) > beside_line in
  { t with away = made || strayed || (t.away && off_line walk) }

let on_new_line t ~from ~walk ~turn =
  let pose = Pokemon_dodge.pose from in
  let tracks =
    let onto = Pokemon_dodge.pose walk in
    let heading = Pose.camera pose -. Pose.camera onto in
    Tracks.on_new_line ~at:(Pose.at pose) ~heading ~onto:(Pose.at onto) t.tracks
  and dodge = Option.map (Held_dodge.on_new_line ~turn) t.dodge
  and escape = Mark_escape.on_new_line t.escape ~turn in
  { t with tracks; dodge; escape; away = off_line walk }

let at_edge t leg walk =
  match t.dodge with
  | Some dodge ->
      Free_way.at_edge (free t leg walk) dodge.deg ~after:ahead_s ~was:t.at_edge
  | None -> false

(* A stick pushed less than this does not move the player. *)
let still = 0.2

(* Run toward the camera the walk's way is not in the picture, only what lies
   behind it: nothing there is a reason to turn. *)
let in_view (x, y) = Float.hypot x y >= still && y >= 0.

let seen t ~(leg : leg) ~walk picture =
  let camera =
    Steady_tilt.seen t.camera ~t_ms:picture.t_ms picture.pack_width
  in
  let tilt = Option.value (Steady_tilt.tilt camera) ~default:leg.tilt in
  let t = { t with camera } and leg = { leg with tilt } in
  if not (in_view picture.stick) then t
  else
    let t = tracked { t with ground = picture.ground } ~leg ~walk picture
    and t_ms = picture.t_ms in
    let mark = List.nth_opt picture.marks 0 in
    let look = Option.map (look t ~leg ~walk picture) mark in
    let t = { t with escape = Mark_escape.noticed t.escape ~t_ms look } in
    let t = { t with dodge = dodged t ~leg ~walk ~t_ms } in
    returned { t with at_edge = at_edge t leg walk } ~walk ~t_ms

(* Beside its line by no more than [beside_line], the way back is at most this
   steep: at the line's end point its bearing grows and grows. *)
let nearly_back_deg = 10.

let own_turn t ~walk =
  let deg = Pokemon_dodge.turn walk [] in
  if not t.away then 0.
  else if Float.abs (Pokemon_dodge.off_line walk) > beside_line then deg
  else Float.max (-.nearly_back_deg) (Float.min nearly_back_deg deg)

let believed t ~walk =
  let pose = Pokemon_dodge.pose walk in
  let x, y = Pose.at pose and a = -.radians (Pose.heading pose) in
  let from_player (track : Tracks.track) : Overworld_camera.pokemon =
    let along = track.along -. x and across = track.across -. y in
    {
      ahead = (along *. cos a) -. (across *. sin a);
      side = (along *. sin a) +. (across *. cos a);
    }
  in
  List.filter (Tracks.confirmed ~scale) t.tracks |> List.map from_player
