(* EggRng::pickup_frame_check's call of get_egg_search_results
   (PokemonFRLG_EggRng.cpp), apart from the phase's loop. *)

module H = Frlg_rng.Rng_calibration_history
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine

type t = {
  held : H.state;
  pickup : H.state;
  radius : int;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  log : string -> unit;
}

(* Not the fork's 0: the held check's Lv5 egg, searched over its wide pickup
   window, fits nearly every held advance that makes an egg, so the save may
   hold a held frame a few advances off. On the exact frame such a save's
   eggs match nothing, and the pickup never calibrates. *)
let held_search_radius = 8

(* Not the fork's halving to 4: a pickup near advance 10409 lands 20 to 50
   advances off its target, so a halved window left the egg's own pickup out,
   and a wrong pair fit or none did. *)
let min_pickup_radius = 64

let log_windows ~log (held : EM.window) (pickup : EM.window) obs =
  log
    (Printf.sprintf
       "Egg RNG pickup search: Lv%d %s; held %04X@%d+-%d, pickup %04X@%d+-%d"
       obs.MS.level
       (MS.format_observation obs)
       held.target_seed held.target_advance held.radius pickup.target_seed
       pickup.target_advance pickup.radius)

let window (s : H.state) radius : EM.window =
  {
    seeds = [ s.seed ];
    target_seed = s.seed;
    target_advance = s.advance;
    radius;
  }

let pickup_window t = window t.pickup (max t.radius min_pickup_radius)

let near_held t : Refine.search =
  {
    pairs =
      t.egg_search
        ~held:(window t.held held_search_radius)
        ~pickup:(pickup_window t);
    indistinguishable = t.indistinguishable;
  }

(* get_egg_search_results as pickup_frame_check calls it: the held frame the
   save holds (the fork's exactly, radius 0), then near it when none fits; the
   pickup near its target, at least [min_pickup_radius]; each search logged.
   The held frame exactly comes first: with free inherited stats a Lv5 egg
   fits some pair on nearly every nearby held advance, and a nearer pickup on
   a wrong one would outrank the egg's own pair. *)
let search t : Refine.search =
  let pickup = pickup_window t in
  let search_held held_radius obs =
    let held = window t.held held_radius in
    log_windows ~log:t.log held pickup obs;
    t.egg_search ~held ~pickup obs
  in
  let pairs obs =
    let pairs =
      match search_held 0 obs with
      | [] -> search_held held_search_radius obs
      | on_target -> on_target
    in
    t.log (EM.report pairs);
    Egg_held_evidence.warn ~log:t.log t.held pairs;
    pairs
  in
  { pairs; indistinguishable = t.indistinguishable }

let recorded t =
  let search = search t and readings = ref [] in
  let pairs obs =
    readings := obs :: !readings;
    search.pairs obs
  in
  ({ search with pairs }, fun () -> List.rev !readings)
