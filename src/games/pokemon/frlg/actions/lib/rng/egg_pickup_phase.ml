(* Port of EggRng::reset_and_check_seed (its pickup branch) and
   EggRng::pickup_frame_check, PokemonFRLG_EggRng.cpp. *)

(* Differs: no Rock Smash; the egg hatches on Egg_hatch_ride's lap; the wild
   history takes the seed ID's last hits once, not after each candy; without
   the parents' IVs inherited stats are free (the fork's rows default to 31);
   the attempt count is the plan's, not MAX_RESETS; no egg in the party stops
   the run; a plain egg from any of shiny_advances ends it. GamePilot's own:
   the watch page's counters, the held window's radius (held_search_radius)
   and, on an unverified save (Egg_held_evidence), the end that names another
   held frame and a plain hit that proves nothing counted as a miss. *)

module Id = Egg_seed_id
module H = Frlg_rng.Rng_calibration_history
module EH = Frlg_rng.Egg_calibration_histories
module EM = Frlg_rng.Egg_miss_search
module MS = Frlg_rng.Rng_miss_search
module Refine = Egg_calibration_refine

type game_steps = {
  reset_and_pickup : H.calibrations -> (unit, string) result;
  end_man_lines : unit -> unit;
  identify_seed : unit -> (Id.outcome, string) result;
  return_to_man : unit -> unit;
  egg_slot : unit -> int option;
  hatch : on_steps:(int -> unit) -> bool;
  read_egg : int -> Egg_held_phase.hatched;
  candies : Rng_candy_refinement.game_steps;
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  show_counters : Wire.Watch.counter list -> unit;
  log : string -> unit;
}

type target = {
  held_seed : int;
  held_advance : int;
  seed : int;
  advance : int;
  shiny_advances : int list;
  seed_values : int list;
  seed_position : int;
  rare_candies : int;
}

type state = {
  attempts : int;
  failed_searches : int;
  hist : EH.t;
  evidence : Egg_held_evidence.t option;
  last_seed : int option;
  last_advance : int option;
  max_attempts : int;
}

let start ?(max_attempts = 0) ?hist ?evidence c =
  {
    attempts = 0;
    failed_searches = 0;
    evidence;
    hist = Option.value hist ~default:(EH.make c);
    last_seed = None;
    last_advance = None;
    max_attempts;
  }

let max_history = 5
let initial_advances_radius = 128

type attempt = Next | Target_hit | Shiny | Pond_shiny | No_egg | No_hatch

type end_ =
  | Hatched_shiny
  | Hit_not_shiny
  | Out_of_attempts
  | Shiny_at_pond
  | Egg_missing
  | Not_hatched
  | Held_missed of H.state

let ( let* ) = Result.bind
let held_frame t : H.state = { seed = t.held_seed; advance = t.held_advance }

let report ?hatch_steps g t s step =
  let target : H.state = { seed = t.seed; advance = t.advance } in
  let attempt = (s.attempts, s.max_attempts) and last_seed = s.last_seed in
  let last_advance = s.last_advance in
  let seed_window = (t.seed_values, t.seed_position) in
  let p =
    {
      Egg_rng_counters.step;
      attempt;
      target;
      last_seed;
      last_advance;
      seed_window;
      hatch_steps;
    }
  in
  g.show_counters (Egg_rng_counters.pickup p ~held:(held_frame t) s.hist)

let no_matches =
  "Failed to find any matches 5 times in a row. Check your seed and advances \
   settings."

(* select_calibrations_for_frame on the pickup side: the seed bump, no
   advance bump (the held frame is saved). *)
let select g t state =
  EH.select ~log:g.log state.hist ~seed_values:t.seed_values
    ~seed_position:t.seed_position ~advances:t.advance EH.Pickup
    ~previously_hit_held_frame:true ~times_not_held:0

let held_search_radius = Egg_pickup_search.held_search_radius
let min_pickup_radius = Egg_pickup_search.min_pickup_radius

(* The egg's search near the saved held frame and the target pickup. *)
let egg_near g t ~radius : Egg_pickup_search.t =
  {
    held = held_frame t;
    pickup = { seed = t.seed; advance = t.advance };
    radius;
    egg_search = g.egg_search;
    indistinguishable = g.indistinguishable;
    log = g.log;
  }

(* The hit this egg added to the history [before] it, on a shiny advance: an
   egg that recorded none leaves an earlier egg's as the newest. Differs: an
   aim that is not shiny is an ordinary miss when hit. *)
let egg_hit_target t ~(before : H.t) (h : H.t) =
  let hit s advance = H.have_hit_target ~seed:t.seed ~advance s in
  match List.rev h.entries with
  | (_, s) :: _ when h.entries <> before.entries ->
      List.exists (hit s) t.shiny_advances
  | _ -> false

(* An unverified save's held frame weighed on the egg's readings. *)
let weigh near readings state =
  let search = Egg_pickup_search.near_held near in
  let add = Egg_held_evidence.add ~log:near.log search readings in
  { state with evidence = Option.map add state.evidence }

(* On a save not verified, an egg that does not fit its held frame says
   nothing about the target's pickup. *)
let off_save state =
  Option.fold ~none:false
    ~some:(fun e -> not (Egg_held_evidence.fits_held e))
    state.evidence

let not_held_line t =
  Printf.sprintf
    "Egg RNG pickup: a plain egg on the shiny pickup, so the save does not \
     hold held %04X@%d (if the TID/SID are right)."
    t.held_seed t.held_advance

(* The egg recorded a hit on a shiny pickup, yet it is plain: as the fork, the
   run ends. GamePilot's own, on a save not verified: what the egg's pairs
   prove decides ({!Egg_held_evidence.plain_hit}). *)
let plain_on_target g t state =
  match Option.map Egg_held_evidence.plain_hit state.evidence with
  | None | Some Only_aim_fits ->
      g.log "Target Hit!";
      (Target_hit, state)
  | Some Unproven ->
      g.log "Missed target: the egg also fits a pickup that is not shiny.";
      (Next, state)
  | Some (Aim_ruled_out evidence) ->
      g.log (not_held_line t);
      (Next, { state with evidence = Some evidence })

(* The egg's Lv5 reading refined into the pickup history. *)
let refine g t state ~slot obs =
  let radius =
    H.advances_radius state.hist.pickup ~initial:initial_advances_radius
  in
  let h = state.hist in
  let near = egg_near g t ~radius in
  let search, readings = Egg_pickup_search.recorded near in
  let r =
    Refine.refine ~log:g.log
      { max_rare_candies = t.rare_candies; steps = g.candies; slot }
      search Refine.pickup_options h.egg_uncertain h.pickup
      ~max_length:max_history h.calibrations { obs with MS.level = 5 }
  in
  g.log "RNG Search finished";
  let failed_searches = if r.hits = [] then state.failed_searches + 1 else 0 in
  let last_advance = Egg_rng_counters.found_advance r.hits in
  let hist = { h with egg_uncertain = r.uncertain; pickup = r.history } in
  let state =
    { state with failed_searches; last_advance; hist }
    |> weigh near (readings ())
  in
  report g t state Pickup_egg_search;
  if egg_hit_target t ~before:h.pickup hist.pickup && not (off_save state) then
    plain_on_target g t state
  else (
    if hist.pickup.entries <> [] then g.log "Missed target.";
    (Next, state))

(* pickup_frame_check: back to the man, the hatch, the read, the refine. *)
let star_check g t state ~slot =
  report g t state Pickup_star_check;
  match g.read_egg slot with
  | Egg_held_phase.Hatched_shiny ->
      report g t state Pickup_save;
      Ok (Shiny, state)
  | Hatch_unread why -> Error ("the hatched egg's Summary: " ^ why)
  | Hatched obs ->
      report g t state Pickup_egg_search;
      Ok (refine g t state ~slot obs)

let frame_check g t state =
  g.return_to_man ();
  let on_steps n = report ~hatch_steps:n g t state Pickup_hatch in
  match g.egg_slot () with
  | None -> Ok (No_egg, state)
  | Some slot ->
      report g t state Pickup_hatch;
      if g.hatch ~on_steps then star_check g t state ~slot
      else Ok (No_hatch, state)

let seed_found g t state ~seed =
  if seed <> t.seed then (
    g.log (Printf.sprintf "Wrong seed hit (%04X)." seed);
    Ok (Next, state))
  else (
    g.log "Hit target seed.";
    frame_check g t state)

let attempt g t state =
  let state =
    { state with hist = select g t state; attempts = state.attempts + 1 }
  in
  g.log "Resetting Game...";
  report g t state Pickup_reset;
  let* () = g.reset_and_pickup state.hist.calibrations in
  report g t state Pickup_timed_pickup;
  g.end_man_lines ();
  report g t state Pickup_seed_check;
  let* found = g.identify_seed () in
  match found with
  | Id.Shiny -> Ok (Pond_shiny, state)
  | Id.Retry why ->
      g.log ("Egg RNG pickup seed ID: " ^ why ^ "; resetting.");
      Ok (Next, state)
  | Id.No_match ->
      g.log "No Wild RNG matches found. Resetting...";
      Ok (Next, { state with failed_searches = state.failed_searches + 1 })
  | Id.Seed { seed; hits } ->
      let hist = EH.update_wild ~log:g.log state.hist hits in
      let state =
        {
          state with
          hist;
          failed_searches = 0;
          last_seed = Some seed;
          last_advance = None;
        }
      in
      seed_found g t state ~seed

let end_of state = function
  | Next ->
      Option.bind state.evidence Egg_held_evidence.saved_elsewhere
      |> Option.map (fun frame -> Held_missed frame)
  | Target_hit -> Some Hit_not_shiny
  | Shiny -> Some Hatched_shiny
  | Pond_shiny -> Some Shiny_at_pond
  | No_egg -> Some Egg_missing
  | No_hatch -> Some Not_hatched

(* Saving the histories is GamePilot's own: the fork keeps them in memory
   for one run. *)
let run ?hist ?(save = ignore) ?(held_unverified = false) g t calibrations
    ~max_attempts =
  let evidence =
    if held_unverified then Some (Egg_held_evidence.start ~held:(held_frame t))
    else None
  in
  let rec loop state =
    if state.attempts > 0 then save state.hist;
    if state.failed_searches >= Egg_held_phase.max_failed_searches then
      Error no_matches
    else if state.attempts >= max_attempts then Ok (Out_of_attempts, state)
    else
      let* check, state = attempt g t state in
      match end_of state check with
      | Some end_ -> Ok (end_, state)
      | None -> loop state
  in
  loop (start ~max_attempts ?hist ?evidence calibrations)
  |> Result.map (fun ((_, s) as r) ->
         save s.hist;
         r)
