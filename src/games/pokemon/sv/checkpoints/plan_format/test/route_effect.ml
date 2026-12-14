(* What a waypoint route does on its map, reduced to what a walk acts on: its
   map and plan start, the pins it walks in order with their stop radii, and
   the path through them. Two routes have the same effect within [tolerance]
   when they share the map, start, first and last pins, every point of each
   path lies within [tolerance] px of the other path, and the first route's
   pins come in the second's order of travel. Test support, kept small to
   merge with a barrage's Step_effect into one effect helper. *)

module Walk = Sv_rules.Walk_args

type pin = { x : float; y : float; radius : float }
type t = { map : string; start : (float * float) option; pins : pin list }

let of_route (r : Walk.route) =
  {
    map = r.map;
    start = Option.map (fun (p : Walk.point) -> (p.x, p.y)) r.start;
    pins =
      List.map
        (fun (w : Walk.waypoint) ->
          { x = w.pin.x; y = w.pin.y; radius = w.stop_radius })
        r.waypoints;
  }

let xy p = (p.x, p.y)

let rec legs = function
  | a :: (b :: _ as rest) -> (a, b) :: legs rest
  | [ _ ] | [] -> []

let leg_length ((x0, y0), (x1, y1)) = Float.hypot (x1 -. x0) (y1 -. y0)

let length e =
  List.fold_left (fun s l -> s +. leg_length l) 0. (legs (List.map xy e.pins))

(* How far along the leg (0 to 1) the point's nearest point is, and how far
   from it. *)
let project (px, py) ((ax, ay), (bx, by)) =
  let dx = bx -. ax and dy = by -. ay in
  let l2 = (dx *. dx) +. (dy *. dy) in
  let t =
    if l2 = 0. then 0.
    else
      Float.min 1.
        (Float.max 0. ((((px -. ax) *. dx) +. ((py -. ay) *. dy)) /. l2))
  in
  (t, Float.hypot (px -. ax -. (t *. dx)) (py -. ay -. (t *. dy)))

(* The point's nearest place on the path: (distance along it, distance off
   it). *)
let nearest p path =
  let _, best =
    List.fold_left
      (fun (along, best) leg ->
        let t, off = project p leg in
        let here = (along +. (t *. leg_length leg), off) in
        let best = if off < snd best then here else best in
        (along +. leg_length leg, best))
      (0., (0., Float.infinity))
      (legs path)
  in
  best

(* Points every px or less along the path. *)
let samples path =
  List.concat_map
    (fun (((ax, ay), (bx, by)) as leg) ->
      let n = Int.max 1 (int_of_float (Float.ceil (leg_length leg))) in
      List.init (n + 1) (fun k ->
          let t = float_of_int k /. float_of_int n in
          (ax +. (t *. (bx -. ax)), ay +. (t *. (by -. ay)))))
    (legs path)

(* The farthest either route's path gets from the other's, in px. *)
let deviation a b =
  let pa = List.map xy a.pins and pb = List.map xy b.pins in
  let off path p = snd (nearest p path) in
  List.fold_left Float.max 0.
    (List.map (off pb) (samples pa) @ List.map (off pa) (samples pb))

(* [a]'s pins meet [b]'s path in order of travel. *)
let in_order a b =
  let path = List.map xy b.pins in
  let alongs = List.map (fun p -> fst (nearest (xy p) path)) a.pins in
  List.for_all (fun (x, y) -> x <= y) (legs alongs)

let ends e = (List.hd e.pins, List.hd (List.rev e.pins))

let same_within ~tolerance a b =
  a.map = b.map && a.start = b.start
  && ends a = ends b
  && deviation a b <= tolerance
  && in_order a b

let to_string e =
  Printf.sprintf "%s: %d pins, %.1f px, from (%.0f, %.0f) to (%.0f, %.0f)" e.map
    (List.length e.pins) (length e) (fst (ends e)).x (fst (ends e)).y
    (snd (ends e)).x (snd (ends e)).y
