module R = Sv_rules.Goal_route

type point = float * float
type hazard = { kind : R.hazard_kind; edges : (point * point) list }
type t = { hazards : hazard list; slack : float }

let none = { hazards = []; slack = 0. }
let half_turn = 180.
let radians d = d *. Float.pi /. half_turn

(* A rock's outline is closed even when the plane leaves out its last edge. *)
let closed kind points =
  match (kind, points) with
  | R.Rock, first :: _ :: _
    when List.nth points (List.length points - 1) <> first ->
      points @ [ first ]
  | _ -> points

let rec edges = function
  | a :: (b :: _ as rest) -> (a, b) :: edges rest
  | [ _ ] | [] -> []

let in_frame ?(slack = 0.) hazards ~(from : R.point) ~heading =
  let h = radians heading in
  let s = sin h and c = cos h in
  let local (p : R.point) =
    let dx = p.x -. from.x and dy = p.y -. from.y in
    ((dx *. s) +. (dy *. c), (dx *. c) -. (dy *. s))
  in
  {
    hazards =
      List.map
        (fun (z : R.hazard) ->
          {
            kind = z.kind;
            edges = edges (List.map local (closed z.kind z.points));
          })
        hazards;
    slack;
  }

(* The plane's hazards are drawn to a second or so; a rim is fallen over, a
   rock or a wall only slid along. *)
type keeps = { drop_keep : float; side_keep : float }

let keeps = { drop_keep = 1.; side_keep = 0.5 }

let keep : R.hazard_kind -> float = function
  | Drop -> keeps.drop_keep
  | Rock | Wall -> keeps.side_keep

let to_point ((px, py) : point) (((ax, ay), (bx, by)) : point * point) =
  let dx = bx -. ax and dy = by -. ay in
  let len2 = (dx *. dx) +. (dy *. dy) in
  let k =
    if len2 <= 0. then 0.
    else
      Float.max 0.
        (Float.min 1. ((((px -. ax) *. dx) +. ((py -. ay) *. dy)) /. len2))
  in
  Float.hypot (px -. (ax +. (k *. dx))) (py -. (ay +. (k *. dy)))

let cross (ax, ay) (bx, by) (cx, cy) =
  ((bx -. ax) *. (cy -. ay)) -. ((by -. ay) *. (cx -. ax))

let crossing (p, q) (a, b) =
  cross p q a *. cross p q b < 0. && cross a b p *. cross a b q < 0.

let between ((p, q) as way) ((a, b) as edge) =
  if crossing way edge then 0.
  else
    List.fold_left Float.min Float.infinity
      [ to_point p edge; to_point q edge; to_point a way; to_point b way ]

let nearest_edge f h =
  List.fold_left (fun m e -> Float.min m (f e)) Float.infinity h.edges

let distance t ~at =
  List.fold_left
    (fun m h -> Float.min m (nearest_edge (to_point at) h))
    Float.infinity t.hazards

(* The walk may be [slack] off where it reckons: a drop's room grows by it. *)
let room_of t h =
  match h.kind with R.Drop -> keep h.kind +. t.slack | _ -> keep h.kind

let margin ?keep:wanted t ~at:((x, y) as at) ~heading ~horizon =
  let a = radians heading in
  let way = (at, (x +. (horizon *. cos a), y +. (horizon *. sin a))) in
  List.fold_left
    (fun m h ->
      let now = nearest_edge (to_point at) h in
      let room =
        match wanted with
        | Some k when h.kind = R.Drop -> k +. t.slack
        | Some k -> k
        | None -> room_of t h
      in
      Float.min m (nearest_edge (between way) h -. Float.min room now))
    Float.infinity t.hazards
