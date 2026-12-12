(* Port of encounter_roamer (PokemonFRLG_RngNavigation.cpp), with grass_spin
   (PokemonFRLG_Navigation.cpp), on the D-pad; the travels it calls are
   {!Roamer_travel}. The intro is checked for a shiny before the name is read,
   as the fork does; a Pidgey or Rattata is fled and the Repel renewed. The Fly
   is by the [fly_slot] member. *)

open Frlg_readers
module M = Menu_input
module Shiny = Shiny_encounter_reader

type config = { fly_slot : int; repels : string list }

let max_attempts = 250
let travel_every = 5
let route1_species = [ "pidgey"; "rattata" ]

(* The fork's step between turns (ms), on the D-pad. *)
let step_hold_ms = 200
let step_release_ms = 800

(* grass_spin(leftright = true, 8 s): a right and a left tap each 366 ms. *)
type spin = {
  timeout_ms : int;
  tap_ms : int;
  release_ms : int;
  period_ms : int;
}

let spin = { timeout_ms = 8000; tap_ms = 33; release_ms = 150; period_ms = 366 }

let spin_presses =
  let tap = M.hold ~hold_ms:spin.tap_ms ~cooldown_ms:spin.release_ms in
  List.init (spin.timeout_ms / spin.period_ms) (fun _ ->
      [ tap Wire.Right; tap Wire.Left ])
  |> List.concat

(* grass_spin(leftright = true, 8 s): a battle shows, or false. *)
let grass_spin () =
  Roamer_travel.stopped spin_presses ~stop:Spin_for_encounter.encounter
  &&
  match
    Effects.await ~timeout_ms:Wild_rng_steps.battle_timeout_ms
      Battle_screen.battle_shows
  with
  | Holds _ -> true
  | Timeout -> false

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
    Capture_steps.read_foe_species

type found = Roamer_battle | Route1_battle | No_battle

let by_name ~log =
  match read_species () with
  | Some s when List.mem s route1_species ->
      log ("Roamer: a wild " ^ s ^ "; fleeing.");
      Route1_battle
  | name ->
      log ("Roamer: battle with " ^ Option.value name ~default:"?" ^ ".");
      Roamer_battle

let intro ~log ~reading =
  let r = Shiny_encounter_detector.detect () in
  log ("Roamer: " ^ Shiny.format_reading r);
  reading := Some r;
  if r.verdict = Shiny then Roamer_battle else by_name ~log

(* A battle's intro checked for a shiny first, then its name, as the fork. *)
let classify ~log ~reading =
  if grass_spin () then intro ~log ~reading else No_battle

let step button =
  Roamer_travel.hold ~release_ms:step_release_ms button ~hold_ms:step_hold_ms

let step_up () = step Wire.Up
let step_down () = step Wire.Down

(* [start]: where the next travel's Fly starts; the first from the ferry's
   Vermilion City (unknown for a search from anywhere), every later one from
   Route 1's grass. *)
let rec attempt ~log config ~reading ~start n =
  if n >= max_attempts then (
    log "Roamer: failed to encounter the roamer in 250 attempts.";
    false)
  else (
    if n mod travel_every = 0 then
      Roamer_travel.travel_to_route1 ~log ~fly_slot:config.fly_slot
        ~repels:config.repels start;
    step_up ();
    match classify ~log ~reading with
    | Roamer_battle -> true
    | No_battle ->
        step_down ();
        attempt ~log config ~reading ~start:(Some Roamer_fly.From_route1) (n + 1)
    | Route1_battle ->
        flee ~log;
        Roamer_travel.use_repel ~log config.repels;
        step_down ();
        attempt ~log config ~reading ~start:(Some Roamer_fly.From_route1) n)

(* The ferry from Celio's west lands in Vermilion City, the first Fly's start;
   a search from anywhere outdoors has no known start. *)
let arrive ~log ~from_celio =
  if from_celio then (
    Roamer_travel.travel_from_celio_to_kanto ~log;
    Some Roamer_fly.From_vermilion)
  else None

let searched ~log config ~reading ~from_celio () =
  reading := None;
  let found = ref false in
  let body () =
    Effects.with_probes Screen_facts.probes (fun () ->
        found := attempt ~log config ~reading ~start:(arrive ~log ~from_celio) 0)
  in
  match M.run body with
  | Ok () -> !found
  | Error cause ->
      log ("Roamer: " ^ Pokemon_engine.Failure.cause_to_string cause);
      false

let encounter ~log config ~reading () =
  searched ~log config ~reading ~from_celio:true ()

let search ~log config ~reading () =
  searched ~log config ~reading ~from_celio:false ()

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

let config ~options args =
  let fly_slot = Run_options.int options Fly_args.option_key in
  match (fly_slot, Roamer_repel.of_args args) with
  | _, Error e -> Error (Pokemon_engine.Failure.cause "bad_args" e)
  | None, _ ->
      Error
        (Pokemon_engine.Failure.cause ~repeats:true "fly_slot_unset"
           "the roamer's search flies to Pallet Town: pass --options fly_slot=N")
  | Some fly_slot, Ok repels -> Ok { fly_slot; repels }

let live_calibrated_game_steps ~log ?reset_mode ?persistence config
    (plan : Static_rng.plan) target =
  let reading = ref None in
  Static_rng.live_calibrated_game_steps ~log ?reset_mode ?persistence
    ~find_battle:(encounter ~log config ~reading)
    plan target
  |> with_stashed_reading ~log ~species:plan.species ~reading
