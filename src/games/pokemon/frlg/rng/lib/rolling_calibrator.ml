(* Started as a port of the rolling calibration history from
   PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp: a miss
   of several in-game offsets waits in the uncertain history until one offset
   repeats across attempts (update_history's mode and tie). The offsets come
   from the score grid (Rng_offset_scores), GamePilot's own. *)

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

(* One state of an uncertain miss: its implied [(boot_offset_ms,
   ingame_offset)], and its [(seed_delta_frames, advance_delta)] when this run
   recorded it ([None]: carried from the console's history). *)
type held_state = { offsets : float * int; hit : (int * int) option }

(* An uncertain miss, the fork's RngUncertainHistory entry. *)
type held = { states : held_state list; used_ingame : int }

type t = {
  max_history : int;
  frame_duration_ms : float;
  samples : sample list;
  advance_obs : advance_obs list;
  origin : origin option;
  scores : OS.t;
  uncertain : held list; (* Oldest first. *)
}

type recorded =
  | Nothing_matched
  | Tied of t
  | Updated of { state : t; estimate : estimate; attempts : int }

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
    uncertain = [];
  }

let empty = create ()
let count t = List.length t.samples
let samples t = t.samples
let scores t = t.scores
let uncertain_count t = List.length t.uncertain
let is_saved h = List.for_all (fun s -> s.hit = None) h.states
let saved_waiting t = List.length (List.filter is_saved t.uncertain)

let reset { max_history; frame_duration_ms; _ } =
  create ~max_history ~frame_duration_ms ()

let take n = List.filteri (fun i _ -> i < n)

(* The offsets used by the misses [delta] advances off. *)
let used_at delta obs =
  List.filter (fun o -> o.advance_delta = delta) obs
  |> List.map (fun o -> o.used_ingame_offset)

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
  match (used_at (-1) recent, used_at 1 recent) with
  | [], _ | _, [] -> false
  | early, late -> List.for_all (fun e -> List.for_all (( <= ) e) late) early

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

(* The fork's uncal_advances: the distinct in-game offsets a miss implies. *)
let distinct_ingame offsets = List.sort_uniq compare (List.map snd offsets)
let several_ingame offsets = List.length (distinct_ingame offsets) > 1

(* A window's scores: a miss (another session's too) leaves with the window. *)
let window_scores t o samples =
  List.fold_left
    (fun acc s -> OS.add acc (List.map (cell t o) (sample_offsets s)))
    OS.empty (List.rev samples)

let carried_held s =
  {
    states = List.map (fun offsets -> { offsets; hit = None }) s.candidates;
    used_ingame = s.implied_ingame_offset;
  }

(* A saved miss of several in-game offsets (one Pokémon at several advances, or
   kept before the fork's rule) waits in the uncertain history; the rest are the
   window. *)
let carry t ~origin_boot_offset_ms ~origin_ingame_offset samples =
  let o = { boot_ms = origin_boot_offset_ms; ingame = origin_ingame_offset } in
  let samples = take t.max_history samples in
  let ambiguous, settled =
    List.partition (fun s -> several_ingame (sample_offsets s)) samples
  in
  {
    (reset t) with
    samples = settled;
    origin = Some o;
    scores = window_scores t o settled;
    uncertain = List.rev_map carried_held ambiguous;
  }

(* The fork's calibration: a miss by one advance bumps the CSF half a frame
   toward it (mod 2 frames) to flip the parity; any other keeps it. *)
let csf_half_frame = 0.5
let csf_cycle_frames = 2.0

let next_csf ~used_csf_offset ~advance_delta =
  if abs advance_delta <> 1 then used_csf_offset
  else
    let bump = if advance_delta > 0 then -.csf_half_frame else csf_half_frame in
    Float.rem (used_csf_offset +. bump) csf_cycle_frames

type used = { boot : int; ingame_used : int; csf : float }

let implied_offsets t u (sd, ad) =
  ( float_of_int u.boot -. (float_of_int sd *. t.frame_duration_ms),
    u.ingame_used - ad )

(* The fork's advance_radius: how near an attempt's state supports an offset. *)
let mode_advance_radius = 2

let supports ingame (h : held) =
  List.exists
    (fun s -> abs (snd s.offsets - ingame) <= mode_advance_radius)
    h.states

(* update_history's vote: each in-game offset of the newest miss, counted once
   per uncertain attempt near it; the most counted wins, a tie none. *)
let mode uncertain (newest : held) =
  match distinct_ingame (List.map (fun s -> s.offsets) newest.states) with
  | [] -> None
  | [ only ] -> Some only
  | offsets -> (
      let count i = List.length (List.filter (supports i) uncertain) in
      let counted = List.map (fun i -> (i, count i)) offsets in
      let most = List.fold_left (fun m (_, c) -> max m c) 0 counted in
      match List.filter (fun (_, c) -> c = most) counted with
      | [ (i, _) ] -> Some i
      | _ -> None)

(* The attempt's state nearest the mode, the first on a tie (as the fork). *)
let nearest_mode ingame (h : held) =
  let dist s = abs (snd s.offsets - ingame) in
  match h.states with
  | [] -> None
  | first :: rest ->
      Some
        ( List.fold_left (fun a s -> if dist s < dist a then s else a) first rest,
          h.used_ingame )

let observed ~used_ingame (sd, ad) =
  {
    used_ingame_offset = used_ingame;
    seed_delta_frames = sd;
    advance_delta = ad;
  }

(* A miss's [candidates], [implied] among them, join the window and its
   scores. *)
let join t o state (implied_boot_offset_ms, implied_ingame_offset) candidates =
  let sample = { implied_boot_offset_ms; implied_ingame_offset; candidates } in
  let samples = take t.max_history (sample :: state.samples) in
  { state with samples; scores = window_scores t o samples }

(* One decided attempt joins as its state. *)
let commit t o state (s, used_ingame) =
  let obs = Option.map (observed ~used_ingame) s.hit |> Option.to_list in
  let advance_obs = take t.max_history (obs @ state.advance_obs) in
  join t o { state with advance_obs } s.offsets [ s.offsets ]

let estimate t o u ~advance_delta state =
  let best = OS.best state.scores in
  {
    boot_offset_ms =
      o.boot_ms + round_int (float_of_int best.frames *. t.frame_duration_ms);
    ingame_offset = o.ingame + best.advances;
    csf_offset = next_csf ~used_csf_offset:u.csf ~advance_delta;
    sample_count = count state;
  }

let newest_advance_delta chosen =
  match List.rev chosen with
  | ({ hit = Some (_, ad); _ }, _) :: _ -> ad
  | _ -> 0

(* Every uncertain attempt, the newest included, commits its state nearest the
   mode, and the uncertain history clears. *)
let decide_on t o u uncertain ingame =
  let chosen = List.filter_map (nearest_mode ingame) uncertain in
  let state =
    List.fold_left (commit t o)
      { t with uncertain = []; origin = Some o }
      chosen
  in
  Updated
    {
      state;
      estimate =
        estimate t o u ~advance_delta:(newest_advance_delta chosen) state;
      attempts = List.length chosen;
    }

(* The in-game offsets each of the newest misses implies: the window's, then the
   waiting ones', so a saved run's leave as this run's come in. *)
let newest_ingame t state =
  let states (h : held) = List.map (fun s -> s.offsets) h.states in
  List.map sample_offsets state.samples @ List.rev_map states t.uncertain
  |> take t.max_history |> List.map distinct_ingame

(* GamePilot's own. One Pokémon at several advances joins the window with all of
   them. Its seed row moves the aim at once, its advance when misses agree. *)
let decide_seed t o u candidates nearest =
  let state = join t o { t with origin = Some o } nearest candidates in
  let estimate = estimate t o u ~advance_delta:0 state in
  let used = u.ingame_used in
  let agreed = Ingame_offset_agreement.agreed ~used (newest_ingame t state) in
  let ingame_offset = Option.value agreed ~default:used in
  Updated { state; estimate = { estimate with ingame_offset }; attempts = 1 }

let record ?(one_pokemon = false) t ~used_boot_offset_ms ~used_ingame_offset
    ~used_csf_offset ~hits =
  let o =
    Option.value t.origin
      ~default:{ boot_ms = used_boot_offset_ms; ingame = used_ingame_offset }
  in
  let boot, ingame_used = (used_boot_offset_ms, used_ingame_offset) in
  let u = { boot; ingame_used; csf = used_csf_offset } in
  let held_of_hit h = { offsets = implied_offsets t u h; hit = Some h } in
  let newest =
    { states = List.map held_of_hit hits; used_ingame = used_ingame_offset }
  in
  let uncertain = t.uncertain @ [ newest ] in
  match List.map (implied_offsets t u) hits with
  | [] -> Nothing_matched
  | nearest :: _ as offsets when one_pokemon && several_ingame offsets ->
      decide_seed t o u offsets nearest
  | _ -> (
      match mode uncertain newest with
      | Some ingame -> decide_on t o u uncertain ingame
      | None -> Tied { t with uncertain; origin = Some o })

(* GamePilot's own: with the offsets unchanged, the same target tends to give the
   same Pokémon again; another target gives other candidates. *)
let exclusions_after_miss ~excluded ~target ~used_boot_offset_ms
    ~used_ingame_offset estimate =
  let moved e =
    e.boot_offset_ms <> used_boot_offset_ms
    || e.ingame_offset <> used_ingame_offset
  in
  if Option.fold ~none:false ~some:moved estimate then excluded
  else target :: excluded
