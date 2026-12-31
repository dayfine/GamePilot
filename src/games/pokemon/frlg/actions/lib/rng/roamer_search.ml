(* Port of encounter_roamer (PokemonFRLG_RngNavigation.cpp), with grass_spin
   (PokemonFRLG_Navigation.cpp), on the D-pad; travels in {!Roamer_travel}. A
   shiny intro is checked before the name, as the fork; Route 7's wild ones
   are fled and the Repel renewed. Unlike the fork, the turns are rounds
   through Route 7's east gate ({!Roamer_round}, walked by {!Roamer_walk}), a
   Fly to Celadon only starts or recovers, and the Repel is renewed at its
   "wore off" box, walked off inside the gate when it would wear off on the
   way. Nothing reads whether the walk reached the grass. *)

open Frlg_readers
module M = Menu_input
module Shiny = Shiny_encounter_reader
module Round = Roamer_round

type config = {
  fly_slot : int;
  repels : string list;
  roamer_route :
    (unit -> (int option, Pokemon_engine.Failure.cause) result) option;
}

let search_route = 7

(* Route 7's grass in both games (pokefirered wild_encounters.json). *)
let route_species =
  [ "bellsprout"; "growlithe"; "meowth"; "oddish"; "pidgey"; "vulpix" ]

(* grass_spin(leftright = true)'s taps, a right and a left each 366 ms, for
   Roamer_round.spin_checks turns rather than 8 s. *)
let tap_ms = 33
let tap_release_ms = 150

let spin_presses =
  let tap = M.hold ~hold_ms:tap_ms ~cooldown_ms:tap_release_ms in
  List.init (Round.spin_checks / 2) (fun _ -> [ tap Wire.Right; tap Wire.Left ])
  |> List.concat

let await_battle () =
  match
    Effects.await ~timeout_ms:Wild_rng_steps.battle_timeout_ms
      Battle_screen.battle_shows
  with
  | Holds _ -> true
  | Timeout -> false

(* grass_spin: a battle shows, or false. *)
let grass_spin () =
  Roamer_travel.stopped spin_presses ~stop:Spin_for_encounter.encounter
  && await_battle ()

(* The flee reads the battle's own probes, without which an action menu reads
   as no battle and the flee as done; the battle checked gone after it. *)
let flee ~log =
  match
    Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
        Pokemon_battle.Wild_flee.run (Frlg_battle.Battle_steps.make ()) ~log)
  with
  | Not_fled why -> M.fail "roamer_not_fled" why
  | Fled _
    when Option.fold ~none:false ~some:Battle_screen.battle_shows
           (Effects.read ()) ->
      M.fail "roamer_not_fled" "a battle still shows after the flee"
  | Fled _ -> M.settle_closed ~label:"flee" ~log

let read_species () =
  Effects.with_probes Frlg_battle.Battle_look.probes
    (Capture_steps.read_foe_species ?among:None)

type found = Roamer_battle | Route_battle | No_battle

let by_name ~log =
  match read_species () with
  | Some s when List.mem s route_species ->
      log ("Roamer: a wild " ^ s ^ "; fleeing.");
      Route_battle
  (* Unlike the fork, which takes any other foe for the roamer: a name that
     did not read is fled as a route battle (a Route 7 Meowth was once taken
     for a roamer with no shiny). *)
  | None ->
      log "Roamer: a battle whose name did not read; fleeing.";
      Route_battle
  | Some s ->
      log ("Roamer: battle with " ^ s ^ ".");
      Roamer_battle

let intro ~log ~reading =
  let r = Shiny_encounter_detector.detect () in
  log ("Roamer: " ^ Shiny.format_reading r);
  reading := Some r;
  if r.verdict = Shiny then Roamer_battle else by_name ~log

let battle_up () =
  Option.fold ~none:false ~some:Battle_screen.battle_shows (Effects.read ())

(* A battle's intro checked for a shiny first, then its name, as the fork. *)
let classify ~log ~reading =
  if grass_spin () then intro ~log ~reading else No_battle

let box_up () = Option.fold ~none:false ~some:Dialog.dialog_up (Effects.read ())
let box_presses = 10
let box_tap_ms = 80
let box_release_ms = 240

(* B until no box reads. *)
let close_box () =
  let b = M.hold ~hold_ms:box_tap_ms ~cooldown_ms:box_release_ms Wire.B in
  if
    not
      (Roamer_travel.stopped
         (List.init box_presses (fun _ -> b))
         ~stop:(fun m -> not (Dialog.dialog_up m)))
  then M.fail "roamer_box" "a box on Route 7 did not close"

let renew ~log config =
  log "Roamer: the Repel wore off; using another.";
  close_box ();
  Round.used (Roamer_travel.use_repel ~log config.repels)

(* Steps inside the gate until the Repel's box shows, so it never stops a
   walk. *)
let burn ~log config repel =
  log "Roamer: the Repel is nearly out; walking it off inside.";
  let limit = Round.burn_limit repel in
  let rec go i =
    if box_up () then renew ~log config
    else if i >= limit then (
      log "Roamer: no box from the Repel; its steps are unknown.";
      Round.Unknown)
    else (
      Roamer_walk.inside_step i;
      go (i + 1))
  in
  go 0

let flee_route ~log config repel =
  flee ~log;
  if repel = Round.No_repel then repel
  else Round.used (Roamer_travel.use_repel ~log config.repels)

type arrival = Found | At_gate of Round.repel

let fly_tries = 2

(* Fly to Celadon City and walk to the gate's door on Route 7; again after a
   box or encounter that stopped the walk. *)
let rec fly_in ~log config ~reading repel tries =
  if tries >= fly_tries then
    M.fail "roamer_walk" "each walk from Celadon City was interrupted";
  Roamer_travel.fly_to_celadon ~log ~fly_slot:config.fly_slot;
  walk_to_gate ~log config ~reading repel (tries + 1)

and walk_to_gate ~log config ~reading repel tries =
  if Roamer_walk.walk_from_fly_spot () then
    match if await_battle () then intro ~log ~reading else No_battle with
    | Roamer_battle -> Found
    | Route_battle ->
        fly_in ~log config ~reading (flee_route ~log config repel) tries
    | No_battle -> fly_in ~log config ~reading repel tries
  else if box_up () then fly_in ~log config ~reading (renew ~log config) tries
  else At_gate (Round.spend repel Roamer_walk.fly_steps)

(* The first Fly (none from the fly spot), then a Repel used on landing. *)
let start ~log ~from_fly_spot config ~reading =
  if from_fly_spot then log "Roamer: already on Celadon City's fly spot."
  else Roamer_travel.fly_to_celadon ~log ~fly_slot:config.fly_slot;
  let repel = Round.used (Roamer_travel.use_repel ~log config.repels) in
  walk_to_gate ~log config ~reading repel 0

let leave_tries = 2

type round = { n : int; repel : Round.repel; here : bool (* on Route 7 *) }

let rec rounds ~log config ~reading r =
  if r.n >= Round.max_rounds then (
    log (Printf.sprintf "Roamer: no roamer in %d rounds." Round.max_rounds);
    false)
  else if not (Roamer_walk.enter_gate ()) then
    recover ~log config ~reading r r.repel "the gate's door did not open"
  else
    let repel =
      if Round.burn_first r.repel ~round_steps:Roamer_walk.round_steps then
        burn ~log config r.repel
      else r.repel
    in
    through ~log config ~reading r repel 0

and through ~log config ~reading r repel tries =
  let repel = if box_up () then renew ~log config else repel in
  if Roamer_walk.leave_gate () then outside ~log config ~reading r repel
  else if tries + 1 >= leave_tries then
    M.fail "roamer_walk" "the gate did not let the player out"
  else through ~log config ~reading r repel (tries + 1)

(* With the roamer's route read (the catch's), the grass only while it is on
   Route 7, else the gate again: {!Roamer_area} says why. A route not read is
   searched anyway; a Pokédex still open ends the search. Not in the fork. *)
and outside ~log config ~reading r repel =
  match Option.map (fun ask -> M.raise_error (ask ())) config.roamer_route with
  | Some (Some n) when n <> search_route ->
      rounds ~log config ~reading { r with n = r.n + 1; repel }
  | Some (Some _) -> up ~log config ~reading { r with here = true } repel
  | Some None | None -> up ~log config ~reading r repel

and up ~log config ~reading r repel =
  if Roamer_walk.walk_up () then met ~log config ~reading r repel
  else if box_up () && not (battle_up ()) then
    recover ~log config ~reading r repel "a box stopped the walk to the grass"
  else spun ~log config ~reading r repel

and spun ~log config ~reading r repel =
  found ~log config ~reading r repel (classify ~log ~reading)

(* A battle a walk stopped at, its intro read as the spin's. *)
and met ~log config ~reading r repel =
  found ~log config ~reading r repel
    (if await_battle () then intro ~log ~reading else No_battle)

and found ~log config ~reading r repel = function
  | Roamer_battle -> true
  | No_battle -> stay ~log config ~reading r repel
  | Route_battle -> stay ~log config ~reading r (flee_route ~log config repel)

(* No map changes while the roamer is on Route 7: it stays (pokefirered
   moves it only on a map load), so the spins go on in the grass. *)
and stay ~log config ~reading r repel =
  if (not r.here) || r.n + 1 >= Round.max_rounds then
    down ~log config ~reading r repel
  else spun ~log config ~reading { r with n = r.n + 1 } repel

and down ~log config ~reading r repel =
  if Roamer_walk.walk_down () then met ~log config ~reading r repel
  else if box_up () then
    recover ~log config ~reading r repel "a box stopped the walk to the gate"
  else
    rounds ~log config ~reading
      {
        n = r.n + 1;
        repel = Round.spend repel Roamer_walk.round_steps;
        here = false;
      }

and recover ~log config ~reading r repel why =
  log ("Roamer: " ^ why ^ "; flying back.");
  let repel = if box_up () then renew ~log config else repel in
  run_from ~log config ~reading (r.n + 1) (fly_in ~log config ~reading repel 0)

and run_from ~log config ~reading n = function
  | Found -> true
  | At_gate repel -> rounds ~log config ~reading { n; repel; here = false }

let searched ?(from_fly_spot = false) ~log config ~reading ~from_celio () =
  reading := None;
  let found = ref false in
  let run () =
    if from_celio then Roamer_travel.travel_from_celio_to_kanto ~log;
    found :=
      run_from ~log config ~reading 0
        (start ~log ~from_fly_spot config ~reading)
  in
  match M.run (fun () -> Effects.with_probes Screen_facts.probes run) with
  | Ok () -> !found
  | Error cause ->
      log ("Roamer: " ^ Pokemon_engine.Failure.cause_to_string cause);
      false

let encounter ~log config ~reading () =
  searched ~log config ~reading ~from_celio:true ()

let search ?from_fly_spot ~log config ~reading () =
  searched ?from_fly_spot ~log config ~reading ~from_celio:false ()

let stashed_detect ~log ~species ~reading () =
  Rng_calibrated_steps.keep_if_shiny ~log ~species
    (match !reading with
    | Some r -> r
    | None -> Shiny_encounter_detector.detect ())

let with_stashed_reading ~log ~species ~reading (steps : Wild_rng.game_steps) =
  let detect = stashed_detect ~log ~species ~reading in
  let pc (p : Wild_rng.policy_catch_steps) =
    { p with detect_shiny = Option.map (fun _ -> detect) p.detect_shiny }
  in
  { steps with policy_catch = Option.map pc steps.policy_catch }

let config ~fly ~options args =
  match Roamer_repel.of_args args with
  | Error e -> Error (Pokemon_engine.Failure.cause "bad_args" e)
  | Ok repels ->
      Result.map
        (fun fly_slot -> { fly_slot; repels; roamer_route = None })
        (Fly_args.run_slot fly options)

let live_calibrated_game_steps ~log ?reset_mode ?persistence config
    (plan : Static_rng.plan) target =
  let reading = ref None in
  Static_rng.live_calibrated_game_steps ~log ?reset_mode ?persistence
    ~find_battle:(encounter ~log config ~reading)
    plan target
  |> with_stashed_reading ~log ~species:plan.species ~reading
