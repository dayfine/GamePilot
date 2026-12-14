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

let bump_advances ~log t (c : H.calibrations) ~egg_history ~times_not_held =
  let c = if egg_history.H.entries = [] then bump_base ~log t else c in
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
    else c
  in
  let c = if f = Pickup then H.apply_seed_bump c t.egg_uncertain else c in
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
