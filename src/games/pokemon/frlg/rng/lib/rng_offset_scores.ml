(* GamePilot's own: a score grid over the console's timing offset, in place of
   the fork's update_history vote (PokemonFRLG_RngCalibration.cpp). *)

type cell = { frames : int; advances : int }

type params = {
  frame_radius : int;
  advance_radius : int;
  edge_frame_weight : float;
  prior_weight : float;
  prior_sigma_frames : float;
  prior_sigma_advances : float;
}

let default_params =
  {
    frame_radius = 1;
    advance_radius = 2;
    edge_frame_weight = 0.5;
    prior_weight = 0.5;
    prior_sigma_frames = 10.0;
    prior_sigma_advances = 500.0;
  }

(* Newest miss first. *)
type t = cell list list

let empty = []

(* A miss of several candidates that repeats an earlier one (the same reading at
   the same aim) does not tell which of them is true, and counts once. A lone
   state again is the console landing there again, and counts each time: else an
   aim that keeps landing on one state never moves. *)
let add t candidates =
  match List.sort_uniq compare candidates with
  | [] -> t
  | [ _ ] -> candidates :: t
  | key when List.exists (fun m -> List.sort_uniq compare m = key) t -> t
  | _ -> candidates :: t

let misses t = List.rev t

let implied ~aimed ~frames_late ~advances_late =
  {
    frames = aimed.frames - frames_late;
    advances = aimed.advances - advances_late;
  }

(* Linear in advances (1 at the candidate, 1/(r+1) at the radius), and
   [edge_frame_weight] a frame off. *)
let along params da =
  1.0 -. (float_of_int da /. float_of_int (params.advance_radius + 1))

let kernel ?(params = default_params) at candidate =
  let df = abs (at.frames - candidate.frames) in
  let da = abs (at.advances - candidate.advances) in
  if df > params.frame_radius || da > params.advance_radius then 0.0
  else if df = 0 then along params da
  else params.edge_frame_weight *. along params da

let squared_z x sigma =
  let z = float_of_int x /. sigma in
  z *. z

let half = 0.5

let prior params c =
  params.prior_weight
  *. exp
       (-.half
       *. (squared_z c.frames params.prior_sigma_frames
          +. squared_z c.advances params.prior_sigma_advances))

let support params at candidates =
  List.fold_left
    (fun best c -> Float.max best (kernel ~params at c))
    0.0 candidates

let score ?(params = default_params) t at =
  List.fold_left
    (fun acc candidates -> acc +. support params at candidates)
    (prior params at) t

let range r = List.init ((2 * r) + 1) (fun i -> i - r)

(* The cells a candidate supports. *)
let around params c =
  List.concat_map
    (fun df ->
      List.map
        (fun da -> { frames = c.frames + df; advances = c.advances + da })
        (range params.advance_radius))
    (range params.frame_radius)

(* Table sizes: the cells one candidate reaches (15 with the defaults), and a
   start for the sums. *)
let reach_cells = 16
let initial_cells = 1024

(* One miss's support at each cell it reaches: its best candidate's kernel. *)
let miss_support params candidates =
  let cells = Hashtbl.create (List.length candidates * reach_cells) in
  let note c at =
    let k = kernel ~params at c in
    let prev = Option.value ~default:0.0 (Hashtbl.find_opt cells at) in
    if k > prev then Hashtbl.replace cells at k
  in
  List.iter (fun c -> List.iter (note c) (around params c)) candidates;
  cells

(* Every miss's support summed per cell, in one pass over the candidates:
   linear in their count, not quadratic. Elsewhere the score is the prior's,
   which peaks at the origin. *)
let totals params t =
  let sums = Hashtbl.create initial_cells in
  let add at k =
    let prev = Option.value ~default:0.0 (Hashtbl.find_opt sums at) in
    Hashtbl.replace sums at (prev +. k)
  in
  List.iter (fun m -> Hashtbl.iter add (miss_support params m)) t;
  if not (Hashtbl.mem sums { frames = 0; advances = 0 }) then
    Hashtbl.replace sums { frames = 0; advances = 0 } 0.0;
  sums

let better (c, s) (c', s') =
  if s' > s || (s' = s && c' < c) then (c', s') else (c, s)

let best ?(params = default_params) t =
  let origin = { frames = 0; advances = 0 } in
  Hashtbl.fold
    (fun c k acc -> better acc (c, k +. prior params c))
    (totals params t)
    (origin, Float.neg_infinity)
  |> fst

(* Whole numbers, so equal agreement compares equal: [advance_radius + 1] at a
   candidate, 1 at the radius, 0 beyond. *)
let nearness params advances set =
  List.fold_left
    (fun near a -> max near (params.advance_radius + 1 - abs (a - advances)))
    0 set

let min_agreeing_misses = 3

(* [a] before [b]: more agreement, then nearer the origin. *)
let by_agreement (a, na) (b, nb) =
  match compare nb na with 0 -> compare (abs a, a) (abs b, b) | c -> c

let agreed_advances ?(params = default_params) t =
  let advances_of m =
    List.sort_uniq compare (List.map (fun c -> c.advances) m)
  in
  let sets = List.sort_uniq compare (List.map advances_of t) in
  let agreement a =
    List.fold_left (fun sum set -> sum + nearness params a set) 0 sets
  in
  let agreeing a =
    List.length (List.filter (fun set -> nearness params a set > 0) sets)
  in
  let one_miss = params.advance_radius + 1 in
  match
    List.sort_uniq compare (List.concat sets)
    |> List.map (fun a -> (a, agreement a))
    |> List.sort by_agreement
  with
  | [] -> None
  | (best, most) :: rest ->
      let is_rival (a, n) =
        abs (a - best) > params.advance_radius && n > most - one_miss
      in
      if agreeing best >= min_agreeing_misses && not (List.exists is_rival rest)
      then Some best
      else None
