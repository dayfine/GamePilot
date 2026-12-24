(* Port of EggCalibrationHistories, select_calibrations_for_frame,
   confirm_held_frame_hit and states_from_pairs, PokemonFRLG_RngLoopRoutines,
   and of EggRng::reset_and_check_seed's wild refine (update_wild). *)

module H = Rng_calibration_history

type t = {
  initial : H.calibrations;
  calibrations : H.calibrations;
  wild_uncertain : H.uncertain;
  egg_uncertain : H.uncertain;
  wild : H.t;
  held : H.t;
  pickup : H.t;
}

type frame = Held | Pickup

let make c =
  {
    initial = c;
    calibrations = c;
    wild_uncertain = H.empty_uncertain;
    egg_uncertain = H.empty_uncertain;
    wild = H.empty;
    held = H.empty;
    pickup = H.empty;
  }

let frame t = function Held -> t.held | Pickup -> t.pickup

let with_frame t f h =
  match f with Held -> { t with held = h } | Pickup -> { t with pickup = h }

let clear_uncertain t =
  {
    t with
    wild_uncertain = H.empty_uncertain;
    egg_uncertain = H.empty_uncertain;
  }

let advances_bump ~times_not_held ~uncertain_attempts =
  let bumpval = (times_not_held / 4) + (uncertain_attempts / 2) in
  let sign = if bumpval mod 2 = 0 then 1. else -1. in
  sign *. Float.of_int ((bumpval + 1) / 2)

(* The C++'s fmod: the remainder keeps the dividend's sign. *)
let fmod2 x = Float.rem x 2.
let entries (h : H.t) = List.length h.entries

(* The last uncertain attempt's calibrations, or the UI's, so bumps do not
   add up while there is no history. *)
let bump_base ~log t =
  match List.rev t.egg_uncertain.attempts with
  | (c, _) :: _ -> c
  | [] ->
      log "No calibration history yet. Using initial calibrations from UI...";
      t.initial

(* Differs: the fork's base replaces the whole calibrations; with wild hits
   it keeps the seed offset [select] just set from them, or a held frame not
   yet hit would aim every reset at the base seed offset whatever the pond
   catches read. *)
let bump_advances ~log t (c : H.calibrations) ~egg_history ~times_not_held =
  let c =
    if egg_history.H.entries <> [] then c
    else if t.wild.H.entries = [] then bump_base ~log t
    else { (bump_base ~log t) with seed_offset = c.seed_offset }
  in
  let bump =
    advances_bump ~times_not_held
      ~uncertain_attempts:(List.length t.egg_uncertain.attempts)
  in
  let csf = fmod2 (c.csf_offset +. bump) in
  {
    c with
    csf_offset = csf;
    ingame_offset = c.ingame_offset +. bump -. (csf -. c.csf_offset);
  }

(* GamePilot's own, not in select_calibrations_for_frame
   (PokemonFRLG_RngLoopRoutines.cpp): there, once the egg history is as long as
   the wild one, only target-seed hits move the seed offset, so a constant
   one-row lean never corrects. A seed-table row is one frame of seed offset;
   half a step per hit, averaged over the wild hits, settles between rows. *)
let wrong_seed_max_rows = 5
let wrong_seed_damping = 0.5

let damped_seed_offset ~seed_values ~seed_position ((c : H.calibrations), s) =
  match List.find_index (( = ) s.H.seed) seed_values with
  | Some row when abs (row - seed_position) <= wrong_seed_max_rows ->
      Some
        (c.seed_offset
        +. (wrong_seed_damping *. float_of_int (seed_position - row)))
  | _ -> None

let newest_wild_off_target t ~seed_values ~seed_position =
  match (List.rev t.wild.H.entries, List.nth_opt seed_values seed_position) with
  | (_, newest) :: _, Some target -> newest.H.seed <> target
  | _ -> false

(* The row offset of a wild hit from the target row, when it is near. *)
let row_off ~seed_values ~seed_position (_, s) =
  match List.find_index (( = ) s.H.seed) seed_values with
  | Some row when abs (row - seed_position) <= wrong_seed_max_rows ->
      Some (row - seed_position)
  | _ -> None

(* The two newest wild hits on opposite sides of the target row: their
   average is the aim that made them, so averaging would aim there again.
   Console B, 12-21: rows 69 and 71 in turn around 70, never 70. *)
let straddles t ~seed_values ~seed_position =
  match List.rev t.wild.H.entries with
  | newest :: older :: _ -> (
      match
        ( row_off ~seed_values ~seed_position newest,
          row_off ~seed_values ~seed_position older )
      with
      | Some a, Some b -> a * b < 0
      | _ -> false)
  | _ -> false

(* The fork's uncertain-attempt bump, but not while the newest wild hit is on
   another seed near the target: there the correction above sets the aim, and
   a bump on every try cancels it. Console B, 12-24: one uncertain attempt
   kept 12 tries about two rows late. *)
let seed_bump t c ~seed_values ~seed_position =
  let correcting =
    match List.rev t.wild.H.entries with
    | newest :: _ -> (
        match row_off ~seed_values ~seed_position newest with
        | Some off -> off <> 0
        | None -> false)
    | [] -> false
  in
  if correcting then c else H.apply_seed_bump c t.egg_uncertain

let average xs = List.fold_left ( +. ) 0. xs /. float_of_int (List.length xs)

let wrong_seed_seed_offset t ~seed_values ~seed_position =
  let damped = damped_seed_offset ~seed_values ~seed_position in
  if not (newest_wild_off_target t ~seed_values ~seed_position) then None
  else if straddles t ~seed_values ~seed_position then
    (* The newest hit alone: half a row toward the gap, the other way on the
       next straddling hit. *)
    damped (List.nth t.wild.entries (List.length t.wild.entries - 1))
  else
    match List.filter_map damped t.wild.entries with
    | [] -> None
    | xs -> Some (average xs)

let log_correction ~log seed_offset =
  log
    (Printf.sprintf
       "Wrong seed hit: seed calibration moved toward the target row (frames): \
        %f"
       seed_offset)

let wrong_seed_correction ~log t (c : H.calibrations) ~seed_values
    ~seed_position =
  match wrong_seed_seed_offset t ~seed_values ~seed_position with
  | None -> c
  | Some seed_offset ->
      log_correction ~log seed_offset;
      { c with seed_offset }

let select ~log t ~seed_values ~seed_position ~advances f
    ~previously_hit_held_frame ~times_not_held =
  let egg_history = frame t f in
  let c =
    if entries egg_history > 0 then
      H.calibrations_of egg_history ~seed_values ~seed_position ~advances
        ~csf_first:(f = Held)
    else t.calibrations
  in
  let c =
    if entries t.wild > entries egg_history then (
      let seed_offset =
        H.seed_calibration_frames t.wild ~seed_values ~seed_position
      in
      log (Printf.sprintf "Updated Seed Calibration (frames): %f" seed_offset);
      { c with seed_offset })
    else wrong_seed_correction ~log t c ~seed_values ~seed_position
  in
  let c = if f = Pickup then seed_bump t c ~seed_values ~seed_position else c in
  let c =
    if f = Held && not previously_hit_held_frame then
      bump_advances ~log t c ~egg_history ~times_not_held
    else c
  in
  { t with calibrations = c }

(* EggRng::reset_and_check_seed's wild refine (PokemonFRLG_EggRng.cpp):
   MAX_HISTORY_LENGTH 2, one advance possibility, advance radius 2, forced
   to finish: the candies already narrowed the hits to one seed. *)
let wild_max_history = 2
let wild_advance_radius = 2

let update_wild ~log h hits =
  let r =
    H.update ~log h.wild_uncertain h.wild ~max_length:wild_max_history
      h.calibrations ~max_advance_possibilities:1
      ~advance_radius:wild_advance_radius ~force_finish:true hits
  in
  { h with wild_uncertain = r.uncertain; wild = r.history }

let hit ~target_seed ~target_advance (_, s) =
  H.have_hit_target ~seed:target_seed ~advance:target_advance s

let confirm_held_frame_hit (h : H.t) (u : H.uncertain) ~locked_in ~target_seed
    ~target_advance =
  let hit = hit ~target_seed ~target_advance in
  if locked_in then
    match List.rev h.entries with
    | newest :: _ -> (hit newest, h)
    | [] -> (false, h)
  else if u.attempts <> [] then (false, h)
  else
    match List.filter hit h.entries with
    | [] -> (false, h)
    | kept -> (true, { entries = kept })

let states_from_pairs ~take_first pairs =
  List.sort_uniq compare (List.map (if take_first then fst else snd) pairs)
