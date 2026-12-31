(* Port of the calibration-history half of PokemonFRLG_RngCalibration.cpp. *)

type calibrations = Rng_timings.calibrations
type state = { seed : int; advance : int }

let state_of (s : Rng_state.t) = { seed = s.seed; advance = s.advance }

type uncertain = { attempts : (calibrations * state list) list }
type t = { entries : (calibrations * state) list }

let empty_uncertain = { attempts = [] }
let empty = { entries = [] }

let have_hit_target ~seed ~advance (h : state) =
  h.seed = seed && h.advance = advance

(* SEED_BUMPS: 0, +1, -1, +2, -2. *)
let seed_bumps = [| 0.; 1.; -1.; 2.; -2. |]

let apply_seed_bump (c : calibrations) u =
  let bump = seed_bumps.(List.length u.attempts mod Array.length seed_bumps) in
  { c with seed_offset = c.seed_offset +. bump }

let min_advances_radius = 4

let advances_radius h ~initial =
  let rec halve r n =
    if n = 0 then r
    else
      let r = r / 2 in
      if r <= min_advances_radius then min_advances_radius else halve r (n - 1)
  in
  halve initial (List.length h.entries)

let average = function
  | [] -> 0.
  | xs -> List.fold_left ( +. ) 0. xs /. float_of_int (List.length xs)

let position_in seed_values seed = List.find_index (( = ) seed) seed_values

let seed_calibration_frames h ~seed_values ~seed_position =
  List.filter_map
    (fun ((c : calibrations), (s : state)) ->
      Option.map
        (fun position ->
          float_of_int (seed_position - position) +. c.seed_offset)
        (position_in seed_values s.seed))
    h.entries
  |> average

let advances_calibration h ~advances =
  List.map
    (fun ((c : calibrations), (s : state)) ->
      c.ingame_offset +. c.csf_offset +. float_of_int (advances - s.advance))
    h.entries
  |> average

(* Remainder modulo 2 frames, keeping the dividend's sign. *)
let csf_half_frame = 0.5
let csf_cycle_frames = 2.0
let wrap_csf_offset x = Float.rem x csf_cycle_frames

let next_csf ~used_csf_offset ~advance_delta =
  if abs advance_delta <> 1 then used_csf_offset
  else
    let bump = if advance_delta > 0 then -.csf_half_frame else csf_half_frame in
    wrap_csf_offset (used_csf_offset +. bump)

let last_entry h = List.nth h.entries (List.length h.entries - 1)

(* get_calibrations' four cases, from the last hit. *)
let advance_offsets h ~advances ~csf_first =
  let (prev : calibrations), (prev_hit : state) = last_entry h in
  let miss = prev_hit.advance - advances in
  let total () = advances_calibration h ~advances in
  if miss = 0 then (prev.csf_offset, prev.ingame_offset)
  else if abs miss < 2 then
    let csf = next_csf ~used_csf_offset:prev.csf_offset ~advance_delta:miss in
    (csf, total () -. csf)
  else if csf_first then
    let total = total () in
    let diff = total -. prev.ingame_offset -. prev.csf_offset in
    let csf = wrap_csf_offset (prev.csf_offset +. diff) in
    (csf, total -. csf)
  else (prev.csf_offset, total () -. prev.csf_offset)

let calibrations_of h ~seed_values ~seed_position ~advances ~csf_first =
  if h.entries = [] then Rng_timings.no_calibrations
  else
    let csf_offset, ingame_offset = advance_offsets h ~advances ~csf_first in
    {
      Rng_timings.seed_offset =
        seed_calibration_frames h ~seed_values ~seed_position;
      csf_offset;
      ingame_offset;
    }

let all_equal = function
  | [] | [ _ ] -> true
  | first :: rest -> List.for_all (fun s -> s = first) rest

type update = { finished : bool; uncertain : uncertain; history : t }

(* hit advance - calibrations, rounded as the C++'s std::round. *)
let uncalibrated (c : calibrations) (s : state) =
  Float.to_int
    (Float.round (float_of_int s.advance -. c.csf_offset -. c.ingame_offset))

(* The same, truncated as the C++'s int64_t cast where it picks the nearest
   hit. *)
let uncalibrated_truncated (c : calibrations) (s : state) =
  Float.to_int (float_of_int s.advance -. c.csf_offset -. c.ingame_offset)

(* Whether one attempt has a hit within [advance_radius] of [uadv]. *)
let near ~advance_radius uadv (c, states) =
  List.exists (fun s -> abs (uncalibrated c s - uadv) <= advance_radius) states

(* Attempts with a hit within [advance_radius] of [uadv]. *)
let count_near u ~advance_radius uadv =
  List.length (List.filter (near ~advance_radius uadv) u.attempts)

(* The C++'s loop over the unique advances: a higher count wins, an equal one
   is a tie. *)
let best_count u ~advance_radius (best, mode, tie) uadv =
  let count = count_near u ~advance_radius uadv in
  if count > best then (count, uadv, false)
  else if count = best then (best, mode, true)
  else (best, mode, tie)

let agreed u ~advance_radius uadvs =
  let _, mode, tie =
    List.fold_left (best_count u ~advance_radius) (0, 0, false) uadvs
  in
  if tie then None else Some mode

(* The history's resolved hits, each as an attempt with one hit. *)
let resolved h = { attempts = List.map (fun (c, s) -> (c, [ s ])) h.entries }

(* Differs: of the advances tied for the most attempts, the one the resolved
   hits agree on; [None] when none is near them. *)
let settle_tie u h ~advance_radius uadvs =
  let count = count_near u ~advance_radius in
  let top = List.fold_left (fun best a -> max best (count a)) 0 uadvs in
  let resolved = resolved h in
  uadvs
  |> List.filter (fun a ->
         count a = top && count_near resolved ~advance_radius a > 0)
  |> function
  | [] -> None
  | [ only ] -> Some only
  | tied -> agreed resolved ~advance_radius tied

(* Fewer attempts than this agree by chance too often. *)
let min_agreeing_attempts = 3

(* Differs: the C++ counts only around the newest attempt's own advances, so an
   advance between them and the others' is never tried. Here every attempt's
   advances are: the one most attempts are near, neighbours counted as one,
   when the newest attempt is near it too. *)
let agreed_by_all u ~advance_radius =
  let count = count_near u ~advance_radius in
  let uadvs =
    List.concat_map
      (fun (c, states) -> List.map (uncalibrated c) states)
      u.attempts
    |> List.sort_uniq compare
  in
  let top = List.fold_left (fun best a -> max best (count a)) 0 uadvs in
  let tied = List.filter (fun a -> count a = top) uadvs in
  match (tied, List.rev tied, List.rev u.attempts) with
  | first :: _, last :: _, newest :: _
    when top >= min_agreeing_attempts && last - first <= 2 * advance_radius ->
      let middle = List.nth tied (List.length tied / 2) in
      if near ~advance_radius middle newest then Some middle else None
  | _ -> None

(* The advance the uncertain attempts agree on most; [None] on a tie that
   neither the history nor all the attempts' advances, when asked, settle. *)
let mode u h ~advance_radius ~history_settles_ties ~attempts_settle_ties uadvs =
  let settled_by_history () =
    if history_settles_ties then settle_tie u h ~advance_radius uadvs else None
  in
  let settled_by_attempts () =
    if attempts_settle_ties then agreed_by_all u ~advance_radius else None
  in
  let or_else next = function None -> next () | some -> some in
  match uadvs with
  | [ only ] -> Some only
  | _ ->
      agreed u ~advance_radius uadvs
      |> or_else settled_by_history
      |> or_else settled_by_attempts

let most_likely_hit mode (c, states) =
  let dist s = abs (uncalibrated_truncated c s - mode) in
  let best =
    List.fold_left
      (fun best s ->
        match best with Some b when dist b <= dist s -> best | _ -> Some s)
      None states
  in
  (c, Option.value best ~default:{ seed = 0; advance = 0 })

let keep_newest ~max_length entries =
  let drop = List.length entries - max_length in
  if drop <= 0 then entries else List.filteri (fun i _ -> i >= drop) entries

let decide ~log u h ~max_length mode =
  log
    (Printf.sprintf "Hits from previous %d attempt(s): "
       (List.length u.attempts));
  let picked = List.map (most_likely_hit mode) u.attempts in
  List.iter
    (fun (_, (s : state)) ->
      log (Printf.sprintf "   %04X / %d" s.seed s.advance))
    picked;
  let entries = keep_newest ~max_length (h.entries @ picked) in
  { finished = true; uncertain = empty_uncertain; history = { entries } }

let update ?(history_settles_ties = false) ?(attempts_settle_ties = false) ~log
    u h ~max_length c ~max_advance_possibilities ~advance_radius ~force_finish
    hits =
  if hits = [] then (
    log "No matches found.";
    { finished = true; uncertain = u; history = h })
  else if
    (not force_finish)
    && List.length hits > max_advance_possibilities
    && not (all_equal hits)
  then { finished = false; uncertain = u; history = h }
  else
    let uadvs = List.sort_uniq compare (List.map (uncalibrated c) hits) in
    let u = { attempts = u.attempts @ [ (c, hits) ] } in
    match
      mode u h ~advance_radius ~history_settles_ties ~attempts_settle_ties uadvs
    with
    | None ->
        log "More than 1 possible advances value hit.";
        { finished = true; uncertain = u; history = h }
    | Some mode -> decide ~log u h ~max_length mode
