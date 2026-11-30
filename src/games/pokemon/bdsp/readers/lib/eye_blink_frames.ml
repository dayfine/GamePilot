module ECM = Eye_change_maps

type run = { first : int; last : int }
type found = { runs : run list; rolls : float list }

(* About the iris at 1080p: a shut eye changes it most. *)
let window_side = 12

type settings = {
  mad_factor : float;  (** a closed frame's change is this many MADs up *)
  min_change : float;  (** and at least this many gray levels up *)
  typical_frames : int;
      (** frames whose change maps set a pixel's typical change *)
  typical_factor : float;
      (** a pixel's change counts above this many typical *)
  min_run_frames : int;  (** a blink lasts at least this many frames *)
  max_run_ms : float;  (** and at most this long *)
  double_blink_ms : float;  (** runs closer than this are one roll *)
  min_tick_s : float;
      (** [PokemonBDSP_BlinkModel.h]'s NPC tick, 1.017 s, as the capture's clock
          may measure it *)
  max_tick_s : float;
  tick_step_s : float;
  tick_tolerance : float;  (** a gap's distance to whole ticks, in ticks *)
  min_rolls : int;
  ms_per_s : float;
}

let settings =
  {
    mad_factor = 6.;
    min_change = 8.;
    typical_frames = 61;
    typical_factor = 2.;
    min_run_frames = 2;
    max_run_ms = 400.;
    double_blink_ms = 550.;
    min_tick_s = 1.010;
    max_tick_s = 1.025;
    tick_step_s = 0.0005;
    tick_tolerance = 0.15;
    min_rolls = 2;
    ms_per_s = 1000.;
  }

type spot = { change : float; x : int; y : int }

let spots_of (image : Gray_image.t) map ~side ~count ~apart =
  let w = side and h = side in
  let sums = Box_sums.make ~width:image.width ~height:image.height map in
  Box_sums.best_apart sums ~w ~h ~count ~apart
  |> List.map (fun (s, x, y) -> { change = s /. float_of_int (w * h); x; y })

(* At most [n] of [0 .. len - 1], evenly spread. *)
let spread n len =
  if len <= n then List.init len Fun.id else List.init n (fun k -> k * len / n)

let median a =
  let s = Array.copy a in
  Array.sort Float.compare s;
  let n = Array.length s in
  if n = 0 then 0. else (s.(n / 2) +. s.((n - 1) / 2)) /. 2.

(* Each pixel's median change over frames spread through the capture: high
   where the player's sway moves an edge, low on the still eye. *)
let typical_change capture =
  let maps =
    spread settings.typical_frames (ECM.length capture)
    |> List.filter_map (ECM.change_map capture)
    |> Array.of_list
  in
  if Array.length maps = 0 then None
  else
    Some
      (Array.init
         (Array.length maps.(0))
         (fun p -> median (Array.map (fun m -> m.(p)) maps)))

let excess ~typical map =
  Array.mapi
    (fun p v -> Float.max 0. (v -. (settings.typical_factor *. typical.(p))))
    map

let frame_spots capture ~typical ~side ~count ~apart i =
  match ECM.change_map capture i with
  | None -> []
  | Some m ->
      spots_of (ECM.frame capture i).image (excess ~typical m) ~side ~count
        ~apart

let spots ?(side = window_side) ~count ~apart capture =
  match typical_change capture with
  | None -> Array.make (ECM.length capture) []
  | Some typical ->
      Array.init (ECM.length capture)
        (frame_spots capture ~typical ~side ~count ~apart)

let largest = function s :: _ -> s.change | [] -> 0.

let closed_threshold changes =
  let m = median changes in
  let mad = median (Array.map (fun d -> Float.abs (d -. m)) changes) in
  m +. Float.max (settings.mad_factor *. mad) settings.min_change

(* Runs of consecutive closed frames, as (first, last), in order. *)
let closed_runs closed =
  let runs = ref [] and start = ref None in
  Array.iteri
    (fun i c ->
      match (c, !start) with
      | true, None -> start := Some i
      | false, Some s ->
          runs := { first = s; last = i - 1 } :: !runs;
          start := None
      | _ -> ())
    closed;
  (match !start with
  | Some s -> runs := { first = s; last = Array.length closed - 1 } :: !runs
  | None -> ());
  List.rev !runs

let t_ms capture i = (ECM.frame capture i).t_ms

let is_blink capture r =
  r.last - r.first + 1 >= settings.min_run_frames
  && t_ms capture r.last -. t_ms capture r.first <= settings.max_run_ms

let rolls_of capture runs =
  List.fold_left
    (fun acc r ->
      let t = t_ms capture r.first in
      match acc with
      | last :: _ when t -. last < settings.double_blink_ms -> acc
      | _ -> t :: acc)
    [] runs
  |> List.rev_map (fun t -> t /. settings.ms_per_s)

let blinks capture closed =
  let runs = closed_runs closed |> List.filter (is_blink capture) in
  { runs; rolls = rolls_of capture runs }

let find capture =
  let changes = Array.map largest (spots ~count:1 ~apart:0 capture) in
  let limit = closed_threshold changes in
  blinks capture (Array.map (fun d -> d > limit) changes)

(* How far [t] lies from the grid of [tick] through [anchor], in ticks. *)
let off_by ~tick ~anchor t =
  let ticks = (t -. anchor) /. tick in
  Float.abs (ticks -. Float.round ticks)

let rec gaps = function
  | a :: (b :: _ as rest) -> (b -. a) :: gaps rest
  | _ -> []

(* Every roll on one grid of ticks, through any of them (a roll's first closed
   frame may come a frame late), and no two rolls on one tick: a rhythm a
   little off the tick (an idle animation every 3.0 s, 2.95 ticks) passes gap
   by gap but drifts off the grid. *)
let through ~tick rolls anchor =
  List.for_all
    (fun t -> off_by ~tick ~anchor t <= settings.tick_tolerance)
    rolls

let fits rolls tick =
  List.for_all (fun g -> Float.round (g /. tick) >= 1.) (gaps rolls)
  && List.exists (through ~tick rolls) rolls

(* The ticks tried: the capture's clock runs a little off the game's (console
   A measured 1.020 s over a minute in the Genome room, 2026-11-30), so a grid
   held a minute long needs its own tick. *)
let ticks =
  let n =
    int_of_float
      (Float.round
         ((settings.max_tick_s -. settings.min_tick_s) /. settings.tick_step_s))
  in
  List.init (n + 1) (fun k ->
      settings.min_tick_s +. (float_of_int k *. settings.tick_step_s))

let off_grid_refusal rolls =
  Printf.sprintf
    "blinks at %s are not whole ticks of %.3f-%.3fs apart: not the player's eye"
    (String.concat ", " (List.map (Printf.sprintf "%.2fs") rolls))
    settings.min_tick_s settings.max_tick_s

let min_rolls = settings.min_rolls

let check_rolls found =
  let n = List.length found.rolls in
  if n < settings.min_rolls then
    Error (Printf.sprintf "saw %d blink(s), need %d" n settings.min_rolls)
  else if List.exists (fits found.rolls) ticks then Ok ()
  else Error (off_grid_refusal found.rolls)
