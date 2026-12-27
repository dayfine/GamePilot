module Route = Sv_rules.Goal_route

type seen = {
  at_ms : float;
  place : Sv_motion.Goal_walk.pose;
  late_s : float;  (** the picture showed the sticks so much later *)
  error : float;
}

type doubted = {
  taken_ms : float;
  shown : Sv_motion.Goal_walk.pose;
  beside : Route.point;  (** the count, from there *)
}

type picture = {
  taken_ms : float;
  read_ms : float;
  place : Sv_motion.Goal_walk.pose;
}

type why = As_counted | Held | Count_was_off | Taken
type believed = { late_ms : float; why : why }

type verdict = {
  picture : picture;
  due : Sv_motion.Goal_walk.pose;
  believed : believed option;
}

type t = {
  seen : seen;
  known : bool;
      (** a place was where it was due, or was taken: until then [seen] may be a
          guess *)
  odd : seen option;  (** the place of the picture before, when doubted *)
  stays : doubted list;  (** the doubted that show one place, oldest first *)
  stays_near_count : bool;  (** the count was near when they began *)
  along : doubted list;  (** the doubted as far beside the count, the same *)
  last : verdict option;
}

type sticks = { motion : Sv_motion.Motion.t; sent : Sv_motion.Sent_sticks.t }

let ms_per_s = 1000.

(* Of 100 places read, 95 were within .25 of the count from the one before. *)
let read_error = 0.3
let error_per_s = 0.1

let seen ?(error = read_error) ?(late_s = 0.) at_ms place =
  { at_ms; place; late_s; error }

let from seen =
  {
    seen;
    known = false;
    odd = None;
    stays = [];
    stays_near_count = false;
    along = [];
    last = None;
  }

let start ?error ~t_ms place = from (seen ?error t_ms place)

let stood t ~until_ms =
  { t with seen = { t.seen with at_ms = Float.max t.seen.at_ms until_ms } }

let earlier ms late_s = ms -. (ms_per_s *. late_s)

(* The player runs a moment after the stick is pushed, so the count begins this
   much before the place, for the sticks still at work there. *)
let sticks_before_ms = 500.

(* Where the sticks bring the player who was seen. *)
let counted { motion; sent } (seen : seen) until_ms : Sv_motion.Goal_walk.pose =
  let since_ms = earlier seen.at_ms seen.late_s in
  if until_ms <= since_ms then seen.place
  else
    let from_ms = since_ms -. sticks_before_ms in
    let run to_ms =
      Sv_motion.Sent_sticks.run_on sent motion ~from_ms seen.place ~to_ms
    in
    let first = run since_ms and last = run until_ms in
    let turned = seen.place.heading -. first.heading in
    let y, x =
      Sv_motion.Plane_frame.placed
        { at = (seen.place.y, seen.place.x); heading = turned }
        (last.y -. first.y, last.x -. first.x)
    in
    { x; y; heading = Route.wrap (last.heading +. turned) }

let at sticks t ~t_ms = counted sticks t.seen t_ms
let due sticks t ~t_ms = counted sticks t.seen (earlier t_ms t.seen.late_s)
let point (p : Sv_motion.Goal_walk.pose) : Route.point = { x = p.x; y = p.y }
let apart a b = Route.distance (point a) (point b)

let turned (a : Sv_motion.Goal_walk.pose) (b : Sv_motion.Goal_walk.pose) =
  Float.abs (Route.wrap (a.heading -. b.heading))

(* Delays of up to .6 s, a 20th of a second apart. *)
let most_late = 12
let lates_per_s = 20.
let lates = List.init (most_late + 1) (fun k -> float_of_int k /. lates_per_s)

(* Degrees: so near the heading due, no other delay is looked for; so far off it,
   none explains it, as a full push turns less in the longest. *)
let sure_turn = 2.
let most_turn = 54.

type delayed = { late_s : float; there : Sv_motion.Goal_walk.pose; off : float }

(* The delay nearest the usual with which the picture shows the heading due. The
   heading alone tells it: a place that is off is not excused by a delay. *)
let by_heading ~usual place due_when =
  let delayed late_s =
    let there = due_when late_s in
    { late_s; there; off = turned place there }
  in
  let rec look best = function
    | late_s :: rest when best.off > sure_turn ->
        let next = delayed late_s in
        look (if next.off < best.off then next else best) rest
    | _ -> best
  in
  let nearer a b =
    Float.compare (Float.abs (a -. usual)) (Float.abs (b -. usual))
  in
  let first = delayed usual in
  if first.off > most_turn then first
  else
    look first
      (List.filter (fun late_s -> late_s <> usual) lates
      |> List.stable_sort nearer)

type reach = {
  of_guess : float;
  of_count : float;
  of_error : float;
  most : float;
}

(* How far from the way the sticks describe a doubted place may be and still be
   borne out by a second: maps can agree on a place far off, twice. The error
   grows with the time counted, else a count gone wrong is never put right. *)
let reach = { of_guess = 3.; of_count = 1.; of_error = 1.5; most = 6. }

(* Something may have held the player so long unnoticed. *)
let held_unnoticed_ms = 3000.
let held_step_ms = 250.
let held_rounding_ms = 10.

let can_be sticks t at_ms place =
  let since_ms = at_ms -. t.seen.at_ms in
  let error =
    t.seen.error +. (error_per_s *. Float.max 0. since_ms /. ms_per_s)
  in
  let within =
    Float.max
      (if t.known then reach.of_count else reach.of_guess)
      (Float.min (reach.of_error *. error) reach.most)
  in
  let most_ms = Float.min held_unnoticed_ms since_ms in
  let rec look held_ms =
    held_ms < most_ms +. held_rounding_ms
    && (apart place (due sticks t ~t_ms:(at_ms -. held_ms)) <= within
       || look (held_ms +. held_step_ms))
  in
  look 0.

(* Where the place was due: by the last believed one or, where that does not fit,
   by the doubted one before. *)
let nearest_due sticks t at_ms place =
  let by_count_from (from : seen) late_s =
    counted sticks from (earlier at_ms late_s)
  in
  let nearest = by_heading ~usual:t.seen.late_s place in
  let first = nearest (by_count_from t.seen) in
  let fits = Place_check.(is_near as_expected) place first.there in
  match t.odd with
  | Some odd when (not fits) && can_be sticks t at_ms place ->
      nearest (fun late_s -> by_count_from { odd with late_s } late_s)
  | Some _ | None -> first

type repeated = { times : int; for_ms : float }

let lasts repeated (doubted : doubted list) at_ms =
  match doubted with
  | [] -> false
  | first :: _ ->
      List.length doubted >= repeated.times
      && at_ms -. first.taken_ms >= repeated.for_ms

let looks_the_same_way place there =
  turned place there <= Place_check.as_expected.turned

let stays = { times = 3; for_ms = 2000. }
let one_place = Place_check.maps_agree

(* Of the last believed place, or of the count at first. *)
let stays_near : Place_check.near =
  { apart = 2.; turned = Place_check.as_expected.turned }

let with_stay t (doubted : doubted) due =
  let same =
    List.filter
      (fun (s : doubted) -> Place_check.is_near one_place s.shown doubted.shown)
      t.stays
  in
  {
    t with
    stays = same @ [ doubted ];
    stays_near_count =
      (t.stays_near_count && same <> [])
      || Place_check.is_near stays_near doubted.shown due;
  }

let is_held t (doubted : doubted) due =
  let near_last =
    t.known && apart doubted.shown t.seen.place <= stays_near.apart
  in
  (near_last || t.stays_near_count)
  && looks_the_same_way doubted.shown due
  && lasts stays t.stays doubted.taken_ms

let along = { times = 3; for_ms = 2500. }
let along_within = 0.5

(* The player ran at least so far meanwhile, or stood so long. *)
let ran_least = 2.
let stood_ms = 8000.

let with_along t (doubted : doubted) =
  let same (d : doubted) =
    Route.distance d.beside doubted.beside <= along_within
  in
  { t with along = List.filter same t.along @ [ doubted ] }

let count_was_off t (doubted : doubted) due =
  match t.along with
  | [] -> false
  | first :: _ ->
      looks_the_same_way doubted.shown due
      && lasts along t.along doubted.taken_ms
      && (apart doubted.shown first.shown >= ran_least
         || doubted.taken_ms -. first.taken_ms >= stood_ms)

let believe t picture ~late_s why =
  let seen =
    match why with
    | Held -> seen picture.read_ms picture.place
    | As_counted | Count_was_off | Taken ->
        seen ~late_s picture.taken_ms picture.place
  in
  let known = t.known || why = As_counted || why = Taken in
  ({ (from seen) with known }, Some { late_ms = ms_per_s *. late_s; why })

(* A place that is not where it was due, [there]. *)
let doubt sticks t (picture : picture) ~late_s there =
  let { taken_ms; place; _ } = picture in
  let count = counted sticks t.seen (earlier taken_ms late_s) in
  let beside : Route.point =
    { x = place.x -. count.x; y = place.y -. count.y }
  in
  let doubted : doubted = { taken_ms; shown = place; beside } in
  let t =
    with_along
      (with_stay { t with odd = Some (seen taken_ms place) } doubted there)
      doubted
  in
  if is_held t doubted there then believe t picture ~late_s Held
  else if count_was_off t doubted count then
    believe t picture ~late_s Count_was_off
  else (t, None)

let judged sticks t (picture : picture) =
  let { late_s; there; _ } =
    nearest_due sticks t picture.taken_ms picture.place
  in
  if Place_check.(is_near as_expected) picture.place there then
    believe t picture ~late_s As_counted
  else doubt sticks t picture ~late_s there

let look sticks t (picture : picture) =
  let due = due sticks t ~t_ms:picture.taken_ms in
  let t, believed = judged sticks t picture in
  ({ t with last = Some { picture; due; believed } }, believed)

let take sticks t (picture : picture) =
  let due = due sticks t ~t_ms:picture.taken_ms in
  let t, believed = believe t picture ~late_s:t.seen.late_s Taken in
  { t with last = Some { picture; due; believed } }

let last_verdict t = t.last
