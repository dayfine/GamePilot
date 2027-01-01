(* The ways are followed on a grid beside the line, a place [s] seconds along it
   taken to be reached [s] seconds from now, though a turned walk comes there
   later. A walk is taken to go one cell across for two along at most, though it
   can turn twice as far: a turn comes late, by a look and the time until the
   sticks change, and what is left for later must still be done then. *)
let grid = 0.05
let cells far = int_of_float (Float.round (far /. grid))
let steps = 2 * cells (Dodge_ways.horizon /. 2.)

(* The least room of a way, and all of it added up: of two that come as near a
   Pokémon the one that is farther from it for longer turns sooner. *)
type way = { least : float; sum : float }

let better a b = if (a.least, a.sum) >= (b.least, b.sum) then a else b
let past_end = { least = 0.; sum = 0. }
let no_way = { least = neg_infinity; sum = neg_infinity }

(* More room than this over what a Pokémon needs is no better. *)
let ample = 0.2

let through room way =
  { least = Float.min way.least room; sum = way.sum +. Float.min ample room }

type t = {
  ways : Dodge_ways.t;
  free : Free_way.t;
  first : int;  (** the leftmost column's cells off the line *)
  best : way array array;  (** from each place on, by step and column *)
}

let room_at ways free place ~after =
  Free_way.on_plane free place |> Dodge_ways.room_at ways ~after

let make ways (free : Free_way.t) =
  let across = (Sv_motion.Walk_pose.place free.pose).across in
  let first = cells (Float.min across (-.free.room.left))
  and last = cells (Float.max across free.room.right) in
  let width = last - first + 1 in
  let best = Array.make_matrix (steps + 1) width past_end in
  let from k i = if i < 0 || i >= width then no_way else best.(k).(i) in
  for k = steps - 1 downto 0 do
    for i = 0 to width - 1 do
      let on = from (k + 1) i in
      let on =
        if k mod 2 = 0 then on
        else better on (better (from (k + 1) (i - 1)) (from (k + 1) (i + 1)))
      in
      let along = grid *. float_of_int k
      and beside = grid *. float_of_int (first + i) in
      best.(k).(i) <-
        through (room_at ways free (along, beside) ~after:along) on
    done
  done;
  { ways; free; first; best }

(* A turn is held for this long until it can be chosen anew. *)
let held_s = 0.4

let on_from t (along, across) =
  let width = Array.length t.best.(0) in
  let i = max 0 (min (width - 1) (cells across - t.first)) in
  t.best.(max 0 (min steps (cells along))).(i)

let way t ~late_s ~held deg =
  let run from deg ~after = Free_way.beside_line t.free from deg ~after in
  let here = (0., (Sv_motion.Walk_pose.place t.free.pose).across) in
  let turned = run here held ~after:late_s in
  let half = run turned deg ~after:(held_s /. 2.)
  and last = run turned deg ~after:held_s in
  let met s place = room_at t.ways t.free place ~after:s in
  on_from t last
  |> through (met (late_s +. (held_s /. 2.)) half)
  |> through (met late_s turned)

(* Rooms the places read cannot tell apart. *)
let even = 0.05

(* What a degree of a turn, and one of a change of it, must gain in room over
   the seconds ahead: else a walk in the middle between two weaves there.
   Crossing to the opposite side carries an extra penalty so detection jitter
   does not flip +45 deg to -45 deg mid-dodge. *)
type price = { turn : float; change : float; flip : float }

let price = { turn = 0.001; change = 0.002; flip = 0.15 }

let gain ~held (deg, way) =
  let flip_cost = if held *. deg < 0. then price.flip else 0. in
  (grid *. way.sum)
  -. (price.turn *. Float.abs deg)
  -. (price.change *. Float.abs (deg -. held))
  -. flip_cost

let best ~late_s t ~held turns =
  let ways = List.map (fun deg -> (deg, way t ~late_s ~held deg)) turns in
  let least =
    List.fold_left (fun m (_, w) -> Float.max m w.least) neg_infinity ways
  in
  List.filter (fun (_, w) -> w.least >= least -. even) ways
  |> List.sort (fun a b -> Float.compare (gain ~held b) (gain ~held a))
  |> List.map fst
