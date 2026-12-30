type t = {
  turn : float;
  tilted : float;
  way : float;
  dip : float;
  roll : float;
}

type seen = { now : Space.vector; before : Space.vector }
type fit = { move : t; share : float }

let as_array m = [| m.turn; m.tilted; m.way; m.dip; m.roll |]

let of_array a =
  { turn = a.(0); tilted = a.(1); way = a.(2); dip = a.(3); roll = a.(4) }

let turned m =
  let open Space in
  let level = about_right (-.m.dip)
  and tilted_back = about_right (m.dip +. m.tilted) in
  after (about_deep m.roll)
    (after tilted_back (after (about_down m.turn) level))

let toward m =
  let level_way = { Space.x = sin m.way; y = 0.; z = cos m.way } in
  Space.(apply (turned m) (apply (about_right m.dip) level_way))

(* How far each point lies from the line it must move on, in focal lengths. *)
let least_size = 1e-12

let off_line m =
  let r = turned m and t = toward m in
  let right, down, deep = Space.columns r in
  let e_right = Space.cross t right
  and e_down = Space.cross t down
  and e_deep = Space.cross t deep in
  fun { now = a; before = b } ->
    let l =
      {
        Space.x = (e_right.x *. a.x) +. (e_down.x *. a.y) +. (e_deep.x *. a.z);
        y = (e_right.y *. a.x) +. (e_down.y *. a.y) +. (e_deep.y *. a.z);
        z = (e_right.z *. a.x) +. (e_down.z *. a.y) +. (e_deep.z *. a.z);
      }
    in
    let mx = Space.dot e_right b and my = Space.dot e_down b in
    let size = (l.x *. l.x) +. (l.y *. l.y) +. (mx *. mx) +. (my *. my) in
    Space.dot b l /. sqrt (size +. least_size)

(* What is likely before a look: which way the player runs is open, the rest is
   small. *)
let likely_within =
  as_array { turn = 0.5; tilted = 0.05; way = 1.; dip = 0.8; roll = 0.02 }

let usual_dip = 0.25
let prior_weight = 0.02

type task = { seen : seen array; focal : float; likely : float array }

let residuals task a =
  let off = off_line (of_array a) in
  Array.map (fun s -> off s *. task.focal) task.seen

(* Each step moves one number by [small] to see the slope, and goes no further
   than [longest_step], as far as that slope can be trusted. *)
let small = 1e-5
let damping = 1e-3
let longest_step = 0.2

let slopes task a at =
  Array.mapi
    (fun k _ ->
      let moved = Array.mapi (fun i v -> if i = k then v +. small else v) a in
      Array.map2 (fun r r0 -> (r -. r0) /. small) (residuals task moved) at)
    a

let weighted_sum weights f =
  let total = ref 0. in
  Array.iteri (fun i w -> total := !total +. (w *. f i)) weights;
  !total

let at_most most v = Float.max (-.most) (Float.min most v)

let step task a ~scale =
  let r = residuals task a in
  let j = slopes task a r in
  let weights = Array.map (fun r -> 1. /. (1. +. ((r /. scale) ** 2.))) r in
  let prior k =
    float_of_int (Array.length r) *. prior_weight /. (likely_within.(k) ** 2.)
  in
  let row k =
    Array.init (Array.length a) (fun l ->
        let sum = weighted_sum weights (fun i -> j.(k).(i) *. j.(l).(i)) in
        if k = l then (sum +. prior k) *. (1. +. damping) else sum)
  and pull k =
    weighted_sum weights (fun i -> j.(k).(i) *. r.(i))
    +. (prior k *. (a.(k) -. task.likely.(k)))
  in
  let count = Array.length a in
  Linear_equations.solve (Array.init count row) (Array.init count pull)
  |> Option.map (Array.map2 (fun v d -> v -. at_most longest_step d) a)

(* Points this many pixels off count half: many at first, then only the near
   ones, so that moving things drop out. *)
let steps = 12
let first_scale = 2.
let last_scale = 0.5
let narrower = 0.8

let settled task start =
  let rec go n scale a =
    if n = 0 then a
    else
      match step task a ~scale with
      | None -> a
      | Some next -> go (n - 1) (Float.max last_scale (scale *. narrower)) next
  in
  go steps first_scale start

let mean values =
  Array.fold_left ( +. ) 0. values /. float_of_int (Array.length values)

let cost task a =
  let far =
    Array.mapi
      (fun k v -> ((v -. task.likely.(k)) /. likely_within.(k)) ** 2.)
      a
  in
  mean
    (Array.map
       (fun r -> Float.log1p ((r /. last_scale) ** 2.))
       (residuals task a))
  +. (prior_weight *. Array.fold_left ( +. ) 0. far)

(* A point this near its line agrees with the move. *)
let on_line_px = 0.7

let share_on_line task a =
  mean
    (Array.map
       (fun r -> if Float.abs r < on_line_px then 1. else 0.)
       (residuals task a))

let most_points = 1200

let thinned seen =
  let every = (Array.length seen / most_points) + 1 in
  Array.init
    ((Array.length seen + every - 1) / every)
    (fun i -> seen.(i * every))

(* One start alone may settle on a move that is not the likeliest. *)
let aside = 0.7
let start_ways = [ -.aside; 0.; aside ]

type start_dip = { level : float; steep : float }

let start_dip = { level = 0.05; steep = 0.4 }
let start_dips = [ start_dip.level; start_dip.steep ]

let starts turn =
  let from way dip = as_array { turn; tilted = 0.; way; dip; roll = 0. } in
  List.concat_map (fun way -> List.map (from way) start_dips) start_ways

let settled_best task turn =
  let better best start =
    let a = settled task start in
    let c = cost task a in
    match best with Some (least, _) when least <= c -> best | _ -> Some (c, a)
  in
  List.fold_left better None (starts turn) |> Option.map snd

let find ~focal ~turn seen =
  if Array.length seen = 0 then None
  else
    let likely =
      as_array { turn; tilted = 0.; way = 0.; dip = usual_dip; roll = 0. }
    in
    let task = { seen = thinned seen; focal; likely } in
    settled_best task turn
    |> Option.map (fun a -> { move = of_array a; share = share_on_line task a })
