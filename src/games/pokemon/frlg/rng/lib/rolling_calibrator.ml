(* Started as a port of the rolling calibration history from
   PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp; the
   offsets come from the score grid (Rng_offset_scores), GamePilot's own. *)

module OS = Rng_offset_scores

type sample = {
  implied_boot_offset_ms : float;
  implied_ingame_offset : int;
  candidates : (float * int) list;
}

type advance_obs = {
  used_ingame_offset : int;
  seed_delta_frames : int;
  advance_delta : int;
}

type estimate = {
  boot_offset_ms : int;
  ingame_offset : int;
  csf_offset : float;
  sample_count : int;
}

type origin = { boot_ms : int; ingame : int }

type t = {
  max_history : int;
  frame_duration_ms : float;
  samples : sample list;
  advance_obs : advance_obs list;
  origin : origin option;
  scores : OS.t;
}

let max_history_length = 10
let min_parity_lock_samples = 3
let default_frame_duration_ms = Rng_timings.switch.frame_duration_ms
let advances_radius = 1024

let create ?(max_history = max_history_length)
    ?(frame_duration_ms = default_frame_duration_ms) () =
  {
    max_history = max 1 max_history;
    frame_duration_ms;
    samples = [];
    advance_obs = [];
    origin = None;
    scores = OS.empty;
  }

let empty = create ()
let count t = List.length t.samples
let samples t = t.samples
let scores t = t.scores

let reset t =
  { t with samples = []; advance_obs = []; origin = None; scores = OS.empty }

let rec take n = function
  | [] -> []
  | _ when n <= 0 -> []
  | x :: xs -> x :: take (n - 1) xs

let opt_max acc v = Some (Option.fold ~none:v ~some:(max v) acc)
let opt_min acc v = Some (Option.fold ~none:v ~some:(min v) acc)

let step_bounds (max_neg, min_pos) o =
  if o.advance_delta = -1 then (opt_max max_neg o.used_ingame_offset, min_pos)
  else (max_neg, opt_min min_pos o.used_ingame_offset)

let bracket_bounds obs = List.fold_left step_bounds (None, None) obs
let hit_target_advance o = o.seed_delta_frames = 0 && o.advance_delta = 0

(* Locked: no hit on the target seed and advance (an off-seed hit does not
   count), recent misses all by one, and every -1 miss used an offset no greater
   than every +1 miss's (adjacent offsets bracketing, or one offset straddling). *)
let parity_locked t =
  let recent = take min_parity_lock_samples t.advance_obs in
  List.length recent = min_parity_lock_samples
  && (not (List.exists hit_target_advance t.advance_obs))
  && List.for_all (fun o -> abs o.advance_delta = 1) recent
  &&
  match bracket_bounds recent with
  | Some max_neg, Some min_pos -> max_neg <= min_pos
  | _ -> false

let round_int x = int_of_float (Float.round x)

(* An offset in the grid's terms: whole frames and advances from the origin. *)
let cell t o (boot_ms, ingame) : OS.cell =
  {
    frames =
      round_int ((boot_ms -. float_of_int o.boot_ms) /. t.frame_duration_ms);
    advances = ingame - o.ingame;
  }

let sample_offsets s =
  match s.candidates with
  | [] -> [ (s.implied_boot_offset_ms, s.implied_ingame_offset) ]
  | cs -> cs

let carry t ~origin_boot_offset_ms ~origin_ingame_offset samples =
  let o = { boot_ms = origin_boot_offset_ms; ingame = origin_ingame_offset } in
  let samples = take t.max_history samples in
  let scores =
    List.fold_left
      (fun acc s -> OS.add acc (List.map (cell t o) (sample_offsets s)))
      OS.empty (List.rev samples)
  in
  { (reset t) with samples; origin = Some o; scores }

(* The fork's calibration: a miss by one advance bumps the CSF half a frame
   toward it (mod 2 frames) to flip the parity; any other keeps it. *)
let csf_half_frame = 0.5
let csf_cycle_frames = 2.0

let next_csf ~used_csf_offset ~advance_delta =
  if abs advance_delta <> 1 then used_csf_offset
  else
    let bump = if advance_delta > 0 then -.csf_half_frame else csf_half_frame in
    Float.rem (used_csf_offset +. bump) csf_cycle_frames

(* The C++'s distance between two states: advances plus 5 per frame. *)
let seed_distance_weight = 5

let distance (a : OS.cell) (b : OS.cell) =
  abs (a.advances - b.advances)
  + (seed_distance_weight * abs (a.frames - b.frames))

(* The hit whose implied offset is nearest [best], the first on a tie. *)
let closer best (h, c) (h', c') =
  if distance c' best < distance c best then (h', c') else (h, c)

let nearest best = function
  | [] -> None
  | first :: rest -> Some (List.fold_left (closer best) first rest)

type used = { boot : int; ingame_used : int; csf : float }

let implied_offsets t u (sd, ad) =
  ( float_of_int u.boot -. (float_of_int sd *. t.frame_duration_ms),
    u.ingame_used - ad )

(* The miss in the window: the chosen hit, every hit's offsets beside it. *)
let with_sample t u ~offsets (sd, ad) =
  let boot_ms, ingame = implied_offsets t u (sd, ad) in
  let sample =
    {
      implied_boot_offset_ms = boot_ms;
      implied_ingame_offset = ingame;
      candidates = offsets;
    }
  in
  let obs =
    {
      used_ingame_offset = u.ingame_used;
      seed_delta_frames = sd;
      advance_delta = ad;
    }
  in
  {
    t with
    samples = take t.max_history (sample :: t.samples);
    advance_obs = take t.max_history (obs :: t.advance_obs);
  }

let estimate t o u (best : OS.cell) ~advance_delta state =
  {
    boot_offset_ms =
      o.boot_ms + round_int (float_of_int best.frames *. t.frame_duration_ms);
    ingame_offset = o.ingame + best.advances;
    csf_offset = next_csf ~used_csf_offset:u.csf ~advance_delta;
    sample_count = count state;
  }

let record t ~used_boot_offset_ms ~used_ingame_offset ~used_csf_offset ~hits =
  let o =
    Option.value t.origin
      ~default:{ boot_ms = used_boot_offset_ms; ingame = used_ingame_offset }
  in
  let u =
    {
      boot = used_boot_offset_ms;
      ingame_used = used_ingame_offset;
      csf = used_csf_offset;
    }
  in
  let offsets = List.map (implied_offsets t u) hits in
  let scores = OS.add t.scores (List.map (cell t o) offsets) in
  let best = OS.best scores in
  let chosen = nearest best (List.combine hits (List.map (cell t o) offsets)) in
  Option.map
    (fun ((sd, ad), _) ->
      let state =
        { (with_sample t u ~offsets (sd, ad)) with origin = Some o; scores }
      in
      (state, estimate t o u best ~advance_delta:ad state))
    chosen

(* GamePilot's own: the same aim at the same target tends to land on the same
   state again, which adds nothing; another target gives other candidates. *)
let exclusions_after_miss ~excluded ~target ~used_boot_offset_ms
    ~used_ingame_offset estimate =
  let moved e =
    e.boot_offset_ms <> used_boot_offset_ms
    || e.ingame_offset <> used_ingame_offset
  in
  if Option.fold ~none:false ~some:moved estimate then excluded
  else target :: excluded
