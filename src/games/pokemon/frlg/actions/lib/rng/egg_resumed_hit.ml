(* GamePilot's own, not in PokemonFRLG_EggRng.cpp: the fork keeps no histories
   between runs, so it never resumes a hit. *)

module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
open Egg_held_phase_types

let resume ~log t state =
  let hit (_, (s : H.state)) = s.seed = t.seed && s.advance = t.advance in
  if List.exists hit state.hist.held.entries then (
    log
      "Egg RNG: an earlier run hit the target held frame; the next egg on the \
       target seed commits, and one on another seed resets.";
    { state with previously_hit_held_frame = true; resumed_hit = true })
  else state

let unconfirmed state = state.previously_hit_held_frame && state.resumed_hit

let reads_wrong_seed t state hits =
  unconfirmed state
  && (t.iv_read <> None
     || List.exists (fun (h : H.state) -> h.seed = t.seed) hits)

(* Where the held hits say this reset's calibrations land. *)
let expected_advance (h : EH.t) =
  let c = h.calibrations in
  c.csf_offset +. c.ingame_offset -. H.advances_calibration h.held ~advances:0

let agrees h (hit : H.state) =
  Float.abs (float_of_int hit.advance -. expected_advance h)
  <= float_of_int hit_advances_radius

(* The histories with this egg's reading as the only held one. *)
let restart ~log (h : EH.t) hits =
  let r =
    H.update ~log H.empty_uncertain H.empty ~max_length:held_max_history
      h.calibrations ~max_advance_possibilities:1
      ~advance_radius:Egg_calibration_refine.held_options.advance_radius
      ~force_finish:true hits
  in
  { h with egg_uncertain = r.uncertain; held = r.history }

let check ~log state hits =
  if hits = [] then state
  else if List.exists (agrees state.hist) hits then (
    log "The egg agrees with the earlier run's held hits: kept.";
    { state with resumed_hit = false })
  else (
    log
      (Printf.sprintf
         "The egg contradicts the earlier run's held hits (they expect advance \
          %.0f): dropped."
         (expected_advance state.hist));
    {
      state with
      resumed_hit = false;
      previously_hit_held_frame = false;
      hist = restart ~log state.hist hits;
    })
