(* GamePilot's own: the fork's EggRng (PokemonFRLG_EggRng.cpp) keeps its
   calibration histories in memory for one program run. *)

module EH = Frlg_rng.Egg_calibration_histories
module Store = Frlg_rng.Egg_calibration_store
module Carry = Frlg_rng.Egg_calibration_carry
module C = Frlg_rng.Switch_rng_calibration

type t = {
  path : string option;
  console_id : string;
  saved_entry : C.entry option;
  target : Store.target;
}

let make (p : Rng_miss_calibration.persistence) ~compatibility
    (egg : Frlg_rng.Egg_target.t) =
  let { Frlg_rng.Egg_target.held; pickup; _ } = egg in
  {
    path = p.path;
    console_id = p.console_id;
    saved_entry = p.saved_entry;
    target =
      {
        held = { seed = held.seed; advance = held.advance };
        pickup = { seed = pickup.seed; advance = pickup.advance };
        compatibility;
      };
  }

let side_name : EH.frame -> string = function
  | Held -> "held"
  | Pickup -> "pickup"

let describe f (h : EH.t) =
  let c = h.calibrations in
  Printf.sprintf
    "Egg RNG: %s calibration history from earlier runs: %d %s hits, %d wild \
     hits, %d uncertain attempts; seed offset %+.1f frames, csf %+.1f, in-game \
     %+.1f."
    (side_name f)
    (List.length (EH.frame h f).entries)
    (side_name f)
    (List.length h.wild.entries)
    (List.length h.egg_uncertain.attempts)
    c.seed_offset c.csf_offset c.ingame_offset

let saved t f =
  match t with
  | Some { saved_entry = Some (e : C.entry); target; _ } ->
      Store.find e.egg_histories target f
  | _ -> None

let same_held t =
  let same (s : Store.saved) =
    s.target.held = t.target.held
    && s.target.compatibility = t.target.compatibility
  in
  Option.fold ~none:[]
    ~some:(fun (e : C.entry) -> List.filter same e.egg_histories)
    t.saved_entry
  |> List.map (fun (s : Store.saved) -> { t with target = s.target })

let log_plan_offsets ~log f ~no_wild =
  let side = side_name f in
  if no_wild then
    Printf.ksprintf log
      "Egg RNG: the saved %s offsets have no hits behind them; the plan's are \
       used."
      side
  else
    Printf.ksprintf log
      "Egg RNG: the saved %s frame offsets have no %s hits behind them; the \
       plan's csf and in-game offsets are used."
      side side

(* Offsets no hit stands behind are an older plan's: this plan's replace them.
   Wild pond hits calibrate only the seed offset, never CSF or in-game. *)
let with_plan_offsets ~log f ~(initial : Frlg_rng.Rng_timings.calibrations)
    (h : EH.t) =
  let no_wild = h.wild.entries = [] in
  let calibrations =
    if no_wild then initial
    else { initial with seed_offset = h.calibrations.seed_offset }
  in
  if (EH.frame h f).entries <> [] || h.calibrations = calibrations then h
  else (
    log_plan_offsets ~log f ~no_wild;
    { h with calibrations })

(* The offsets another target's hits taught, for a side with no hit of its
   own; the saved hits stay with their target. *)
let carried t f =
  match t with
  | Some { saved_entry = Some (e : C.entry); target; _ } ->
      Carry.offsets e.egg_histories target f
  | _ -> None

let log_carried ~log f =
  log
    (Printf.sprintf
       "Egg RNG: no %s hit on this target yet; starting from the timing \
        offsets of the last target hit."
       (side_name f))

let load_own ~log f ~initial side =
  Store.restore side f ~initial |> with_plan_offsets ~log f ~initial

let has_hits (side : Store.side) = side.history.entries <> []

let load ~log t f ~initial =
  let own = saved t f in
  let taught =
    if Option.fold ~none:false ~some:has_hits own then None else carried t f
  in
  if taught <> None then log_carried ~log f;
  let initial = Option.value taught ~default:initial in
  let h =
    match own with
    | Some side -> Some (load_own ~log f ~initial side)
    | None -> Option.map EH.make taught
  in
  Option.iter (fun h -> log (describe f h)) h;
  h

let save ~log t f h =
  Option.iter
    (fun t ->
      match
        C.record_egg_side ?path:t.path ~console_id:t.console_id t.target f h
      with
      | Ok _ -> ()
      | Error e -> log ("Egg RNG: could not save the calibration history: " ^ e))
    t
