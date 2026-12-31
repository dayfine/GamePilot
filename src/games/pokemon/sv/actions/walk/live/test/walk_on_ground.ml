module World = Sv_overworld_sim.Sim_world
module Ground = Recorded_ground
module M = Scripted_meadow
module Way = Sv_dodging.Leg_way

type start = { at : World.vec; heading : float; way_before : float }

type ended =
  | At_the_huts
  | Fell
  | Too_many_battles
  | Off_the_known_ground
  | Gave_up of string

let ended_text = function
  | At_the_huts -> "at the huts"
  | Fell -> "fell"
  | Too_many_battles -> "too many battles"
  | Off_the_known_ground -> "off the known ground"
  | Gave_up code -> "gave up: " ^ code

type t = {
  ended : ended;
  at : World.vec;
  after_s : float;
  battles : World.vec list;
  dodges : int list;
  lines : string list;
}

let sharp_deg = 30

let sharp t =
  List.length (List.filter (fun deg -> abs deg >= sharp_deg) t.dodges)

(* {1 The wild Pokémon} *)

let notice : World.notice =
  {
    range = 2.5;
    half_cone = 60.;
    around = 1.;
    charge_speed = 0.6;
    charge_ms = 1_500.;
  }

let some_heading rng = Random.State.float rng 360.

let one_at rng name at =
  let facing = some_heading rng in
  let thing = World.thing ~facing name World.Herd at in
  match Random.State.float rng 1. with
  | kind when kind < 0.5 -> thing
  | kind when kind < 0.85 ->
      let speed = 0.1 +. Random.State.float rng 0.2 in
      let heading = some_heading rng in
      { thing with motion = Walk { heading; speed; wakes_within = 5. } }
  | _ -> { thing with notice = Some notice }

let rec open_place ground rng (start : start) =
  let beside = Random.State.float rng 4. -. 2. in
  let ran : World.vec = Ground.random_place ground rng in
  let at = { ran with x = ran.x +. beside } in
  if Ground.surface ground at = World.Open && World.distance at start.at >= 2.
  then at
  else open_place ground rng start

let wild_pokemon ground rng start n =
  List.init n (fun i ->
      one_at rng (Printf.sprintf "wild %d" i) (open_place ground rng start))

(* {1 The walk} *)

(* What goes on beside the walk's own code. *)
type course = {
  mutable looked : (float * Ground.look) option;  (** the last picture, when *)
  mutable ran : (float * World.vec) list;
      (** where the player was after how long of running, the last first *)
  mutable strange : int;  (** pictures in a row off the known ground *)
  mutable met : World.vec list;  (** the battles, the last first *)
  mutable menu_at : float;
  turned_by_a_battle : unit -> float;
}

exception Ended of ended

let look_ms = 208.

(* As Sv_ground_shape.Distance_gained tells it, but from the true places. *)
let gained course =
  let kept_ms = Sv_ground_shape.Distance_gained.kept_ms in
  match course.ran with
  | (now, here) :: before when now >= kept_ms ->
      let farthest far (at, place) =
        if now -. at > kept_ms then far
        else Float.max far (World.distance here place)
      in
      Some (List.fold_left farthest 0. before)
  | _ -> None

let runs_on course at ~since_ms =
  let so_far = match course.ran with (ran, _) :: _ -> ran | [] -> 0. in
  course.ran <- (so_far +. since_ms, at) :: course.ran

let most_strange = 14
let most_battles = 8

let looks ground rng course (m : M.t) =
  let now = m.world.t_ms and at = m.world.player in
  let camera = m.world.camera.heading in
  let look = Ground.look ground rng at ~camera in
  let see after =
    let seen = look ~after in
    course.looked <- Some (now, seen);
    course.strange <-
      (if Ground.is_known ground at then 0 else course.strange + 1);
    if course.strange > most_strange then raise (Ended Off_the_known_ground)
  in
  match course.looked with
  | Some (last, _) when now -. last < look_ms -> ()
  | Some (last, seen) ->
      runs_on course at ~since_ms:(now -. last);
      see (Some seen)
  | None -> see None

(* The one that was met is gone after the battle. *)
let far_off : World.vec = { x = 900.; y = 900. }

let meets_the_wild course (m : M.t) =
  match World.touching m.world with
  | None -> ()
  | Some thing ->
      course.met <- m.world.player :: course.met;
      if List.length course.met > most_battles then
        raise (Ended Too_many_battles);
      thing.at <- far_off;
      thing.motion <- Stand;
      course.looked <- None;
      course.menu_at <- m.world.t_ms +. M.battle_opening_ms;
      m.gone <- true

let opens_the_menu course (m : M.t) =
  if m.gone && m.world.t_ms >= course.menu_at then (
    let turned = course.turned_by_a_battle () in
    let camera = m.world.camera in
    m.world.camera <- { camera with heading = camera.heading +. turned };
    m.gone <- false;
    m.menu <- true)

let near_the_huts = 3.

let each_picture ground rng course (m : M.t) =
  opens_the_menu course m;
  if not (m.gone || m.menu) then (
    looks ground rng course m;
    meets_the_wild course m;
    if Option.is_some m.world.fell then raise (Ended Fell);
    if World.distance m.world.player (Ground.huts ground) < near_the_huts then
      m.talk <- true)

let plays (m : M.t) route course (start : start) =
  let read ~leg:_ estimate _ =
    let shown (at_ms, look) =
      let believed = (Sv_place.Walk_estimate.at estimate ~t_ms:at_ms).heading in
      { (Ground.shows look ~believed ~at_ms) with gained = gained course }
    in
    Option.map shown course.looked
  in
  let way = Way.make route ~read ~heading:start.way_before in
  let from : Sv_motion.Goal_walk.pose =
    { x = 0.; y = 0.; heading = start.heading }
  in
  let camera = Sv_dodging.Way_source.camera_left_alone in
  match
    M.runs_by ~from m (Way.source way ~camera) (Path (Way.opening way from))
  with
  | Ok () -> At_the_huts
  | Error code -> Gave_up code
  | exception Ended why -> why

let walk ?turned_by_a_battle ground route rng ~wild (start : start) =
  let recorded () = Ground.turned_by_a_battle ground rng in
  let course =
    {
      looked = None;
      ran = [];
      strange = 0;
      met = [];
      menu_at = infinity;
      turned_by_a_battle = Option.value turned_by_a_battle ~default:recorded;
    }
  in
  let m =
    M.make ~tilt:24. ~others:wild ~surface:(Ground.surface ground)
      (each_picture ground rng course)
  in
  m.world.player <- start.at;
  m.world.camera <- { m.world.camera with heading = start.heading };
  let ended = plays m route course start in
  {
    ended;
    at = m.world.player;
    after_s = m.world.t_ms /. 1000.;
    battles = List.rev course.met;
    dodges = List.rev (M.dodges m);
    lines = List.rev m.lines;
  }
