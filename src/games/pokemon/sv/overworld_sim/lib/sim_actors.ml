open Sim_geometry

type kind = Herd | Pale | Companion | Item
type size = Sim_camera.size = { tall : float; wide : float; base : float }

(* Sizes in seconds of running. A Girafarig is 1.5 m, and beside the player, 0.9
   from the camera at its usual tilt, 280 to 370 pixels in run frames. The others
   were sized from a camera taken to stand nearly twice as far off. *)
let size = function
  | Herd -> { tall = 0.2; wide = 0.2; base = 0. }
  | Pale -> { tall = 0.25; wide = 0.3; base = 0.4 }
  | Companion -> { tall = 0.08; wide = 0.15; base = 0. }
  | Item -> { tall = 0.15; wide = 0.07; base = 0. }

type notice = {
  range : float;
  half_cone : float;
  around : float;
  charge_speed : float;
  charge_ms : float;
}

type curious = {
  within : float;
  ask_ms : float;
  home_speed : float;
  home_ms : float;
}

type motion =
  | Stand
  | Walk of { heading : float; speed : float; wakes_within : float }
  | Follow of { ahead : float; side : float }
  | Trail of { lag_ms : float; side : float }
  | Charge of { until_ms : float; speed : float; heading : float }
  | Home of { from_ms : float; until_ms : float; speed : float }
  | Ambush of { at_ms : float }

type thing = {
  name : string;
  kind : kind;
  mutable at : vec;
  mutable facing : float;
  mutable motion : motion;
  notice : notice option;
  mutable noticed_at : float option;
  mutable noticed_player : vec;
  mutable calm_until : float;
  mutable awake : bool;
  curious : curious option;
  mutable curious_at : float option;
  unseen_beyond : float;
}

let thing ?notice ?curious ?(facing = 0.) ?(motion = Stand)
    ?(unseen_beyond = Float.infinity) name kind at =
  {
    name;
    kind;
    at;
    facing;
    motion;
    notice;
    noticed_at = None;
    noticed_player = at;
    calm_until = 0.;
    awake = false;
    curious;
    curious_at = None;
    unseen_beyond;
  }

let ms_per_s = 1000.
let friend_keep = 0.45
let follower_speed = 1.2
let alert_ms = 700.
let charge_after_ms = 700.
let sets_off = 1.5

let toward thing target ~speed ~dt_ms =
  let gap = sub target thing.at in
  let reach = speed *. dt_ms /. ms_per_s in
  if norm gap <= reach then thing.at <- target
  else (
    thing.facing <- heading_of gap;
    thing.at <- add thing.at (scale (reach /. norm gap) gap))

let angle_between a b =
  let d = Float.rem (a -. b) (2. *. half_turn) in
  Float.abs
    (if d > half_turn then d -. (2. *. half_turn)
     else if d < -.half_turn then d +. (2. *. half_turn)
     else d)

let notices ~t_ms ~player thing =
  match (thing.notice, thing.noticed_at) with
  | Some n, None ->
      let gap = sub player thing.at in
      if
        norm gap <= n.around
        || norm gap <= n.range
           && angle_between thing.facing (heading_of gap) <= n.half_cone
      then (
        thing.noticed_at <- Some t_ms;
        thing.noticed_player <- player)
  | _ -> ()

let charge ~t_ms thing (n : notice) =
  let heading = heading_of (sub thing.noticed_player thing.at) in
  Charge { until_ms = t_ms +. n.charge_ms; speed = n.charge_speed; heading }

let charges ~t_ms thing =
  match (thing.notice, thing.noticed_at, thing.motion) with
  | Some n, Some at, (Stand | Walk _) when t_ms >= at +. charge_after_ms ->
      thing.motion <- charge ~t_ms thing n
  | _ -> ()

let walk_on ~player ~dt_ms thing ~heading ~speed ~wakes_within =
  if distance thing.at player <= wakes_within then thing.awake <- true;
  if thing.awake then (
    thing.facing <- heading;
    thing.at <- add thing.at (scale (speed *. dt_ms /. ms_per_s) (dir heading)))

let follow ~player ~moving ~dt_ms thing ~ahead ~side =
  let slot =
    add player
      (add (scale ahead (dir moving)) (scale side (dir (right_of moving))))
  in
  toward thing slot ~speed:follower_speed ~dt_ms

let player_ago ~t_ms ~player ~trace ~lag_ms =
  let old (at_ms, _) = at_ms <= t_ms -. lag_ms in
  match List.find_opt old trace with
  | Some (_, place) -> place
  | None -> List.fold_left (fun _ (_, place) -> place) player trace

let trail ~t_ms ~player ~moving ~trace ~dt_ms thing ~lag_ms ~side =
  if distance thing.at player >= sets_off then thing.awake <- true;
  if thing.awake then
    let slot =
      add
        (player_ago ~t_ms ~player ~trace ~lag_ms)
        (scale side (dir (right_of moving)))
    in
    let gap = sub slot player in
    let slot =
      if norm gap >= friend_keep then slot
      else if norm gap <= 0. then sub player (scale friend_keep (dir moving))
      else add player (scale (friend_keep /. norm gap) gap)
    in
    toward thing slot ~speed:follower_speed ~dt_ms

let wonders ~t_ms ~player thing =
  match (thing.curious, thing.curious_at) with
  | Some c, None when distance thing.at player <= c.within ->
      thing.curious_at <- Some t_ms
  | Some c, Some at when t_ms >= at +. c.ask_ms && thing.motion = Stand ->
      let from_ms = at +. c.ask_ms in
      let until_ms = from_ms +. c.home_ms in
      if t_ms < until_ms then
        thing.motion <- Home { from_ms; until_ms; speed = c.home_speed }
  | _ -> ()

let asking ~t_ms thing =
  match (thing.curious, thing.curious_at) with
  | Some c, Some at -> t_ms < at +. c.ask_ms
  | _ -> false

let comes ~t_ms ~player ~dt_ms thing ~from_ms ~until_ms ~speed =
  if t_ms >= until_ms then thing.motion <- Stand
  else if t_ms >= from_ms then toward thing player ~speed ~dt_ms

let move ~t_ms ~player ~moving ~trace ~dt_ms thing =
  notices ~t_ms ~player thing;
  charges ~t_ms thing;
  wonders ~t_ms ~player thing;
  match thing.motion with
  | Stand -> ()
  | Walk { heading; speed; wakes_within } ->
      walk_on ~player ~dt_ms thing ~heading ~speed ~wakes_within
  | Follow { ahead; side } -> follow ~player ~moving ~dt_ms thing ~ahead ~side
  | Trail { lag_ms; side } ->
      trail ~t_ms ~player ~moving ~trace ~dt_ms thing ~lag_ms ~side
  | Charge { until_ms; speed; heading } ->
      if t_ms >= until_ms then thing.motion <- Stand
      else (
        thing.facing <- heading;
        thing.at <-
          add thing.at (scale (speed *. dt_ms /. ms_per_s) (dir heading)))
  | Home { from_ms; until_ms; speed } ->
      comes ~t_ms ~player ~dt_ms thing ~from_ms ~until_ms ~speed
  | Ambush { at_ms } ->
      if t_ms >= at_ms then (
        thing.at <- player;
        thing.motion <- Stand)

let wild thing = match thing.kind with Herd | Pale -> true | _ -> false
