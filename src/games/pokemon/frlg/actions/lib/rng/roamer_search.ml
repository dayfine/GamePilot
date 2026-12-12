(* Port of encounter_roamer, travel_from_celio_to_kanto, travel_to_route1 and
   use_repel (PokemonFRLG_RngNavigation.cpp), with grass_spin and the Pokémon
   Center exit (PokemonFRLG_Navigation.cpp), on the D-pad. The intro is checked
   for a shiny before the name is read, as the fork does; a Pidgey or Rattata
   is fled and the Repel renewed. The Fly is by the [fly_slot] member; the
   Repel is found by name ({!Roamer_repel}), not on the bag's second row. *)

open Frlg_readers
module M = Menu_input
module Shiny = Shiny_encounter_reader

type config = { fly_slot : int; repels : string list }

let max_attempts = 250
let travel_every = 5
let route1_species = [ "pidgey"; "rattata" ]

(* The fork's waits and joystick holds (ms), on the D-pad. *)
type timings = {
  step_hold_ms : int;
  step_release_ms : int;
  leg_release_ms : int;
  exit_hold_ms : int;
  exit_settle_ms : int;
  exit_tries : int;
  unstick_ms : int;
  sign_hold_ms : int;
  sign_wait_ms : int;
  ferry_mash_ms : int;
  arrival_wait_ms : int;
  mash_half_ms : int;
  repel_use_ms : int;
  repel_close_ms : int;
}

let fork =
  {
    step_hold_ms = 200;
    step_release_ms = 800;
    leg_release_ms = 300;
    exit_hold_ms = 10000;
    exit_settle_ms = 2500;
    exit_tries = 5;
    unstick_ms = 1000;
    sign_hold_ms = 15000;
    sign_wait_ms = 500;
    ferry_mash_ms = 20000;
    arrival_wait_ms = 6000;
    mash_half_ms = 50;
    repel_use_ms = 2000;
    repel_close_ms = 5000;
  }

(* grass_spin(leftright = true, 8 s): a right and a left tap each 366 ms. *)
type spin = {
  timeout_ms : int;
  tap_ms : int;
  release_ms : int;
  period_ms : int;
}

let spin = { timeout_ms = 8000; tap_ms = 33; release_ms = 150; period_ms = 366 }

type leg = { button : Wire.button; hold_ms : int }

let to_ferry_sign = { button = Wire.Left; hold_ms = 1280 }
let to_ferry_sailor = { button = Wire.Left; hold_ms = 430 }

let pallet_to_route1 =
  [
    { button = Wire.Right; hold_ms = 1370 };
    { button = Wire.Up; hold_ms = 1450 };
    { button = Wire.Right; hold_ms = 300 };
    { button = Wire.Up; hold_ms = 800 };
  ]

let walk ?(release_ms = fork.leg_release_ms) leg =
  ignore
    (Effects.submit
       [ M.hold ~hold_ms:leg.hold_ms ~cooldown_ms:release_ms leg.button ])

let wait ms = ignore (Effects.submit [ Wire.Wait { wait_ms = ms } ])
let faded m = (Screen_facts.of_measurements m).fade <> No_fade

let stopped cmds ~stop =
  match Effects.race cmds ~stop with Stopped _ -> true | Finished _ -> false

(* enter_leave_pokecenter(leave = true): down until the door's fade, B and
   again after a miss, up to five misses. *)
let rec leave_pokecenter ~log misses =
  if misses > fork.exit_tries then
    M.fail "roamer_travel" "failed to exit the Pokemon Center"
  else if
    stopped
      [ M.hold ~hold_ms:fork.exit_hold_ms ~cooldown_ms:0 Wire.Down ]
      ~stop:faded
  then (
    wait fork.exit_settle_ms;
    log "Roamer: exited the Pokemon Center.")
  else (
    M.mash Wire.B fork.unstick_ms;
    leave_pokecenter ~log (misses + 1))

(* Down held while A is mashed (the fork's ssf_press_left_joystick and
   ssf_mash1_button together): D-pad down in every press, A in every other. *)
let down_mashing_a ms =
  List.init (ms / fork.mash_half_ms) (fun i ->
      Wire.press ~hold_ms:fork.mash_half_ms ~cooldown_ms:0
        (if i mod 2 = 0 then [ Wire.Down; Wire.A ] else [ Wire.Down ]))

let taps button ms =
  List.init
    (ms / (2 * fork.mash_half_ms))
    (fun _ ->
      M.hold ~hold_ms:fork.mash_half_ms ~cooldown_ms:fork.mash_half_ms button)

(* Celio's last lines can still be on screen after the timed A; the dialog
   reader can miss his box, and the game drops a held direction for a moment
   after it closes: B for a while, then until no box reads, then a pause (not
   in the fork). *)
let celio_b_ms = 3000
let after_dialog_ms = 1000

let close_celio_dialog () =
  M.mash Wire.B celio_b_ms;
  ignore
    (stopped (taps Wire.B fork.ferry_mash_ms) ~stop:(fun m ->
         not (Dialog.dialog_up m)));
  wait after_dialog_ms

let travel_from_celio_to_kanto ~log =
  close_celio_dialog ();
  walk to_ferry_sign;
  leave_pokecenter ~log 0;
  if
    not
      (stopped
         [ M.hold ~hold_ms:fork.sign_hold_ms ~cooldown_ms:0 Wire.Down ]
         ~stop:Dialog.dialog_up)
  then M.fail "roamer_travel" "failed to detect the One Island sign";
  wait fork.sign_wait_ms;
  walk to_ferry_sailor;
  if not (stopped (down_mashing_a fork.ferry_mash_ms) ~stop:Dialog.dialog_up)
  then M.fail "roamer_travel" "failed to start the Seagallop ferry dialog";
  if not (stopped (taps Wire.A fork.ferry_mash_ms) ~stop:faded) then
    M.fail "roamer_travel" "failed to take the Seagallop ferry";
  wait fork.arrival_wait_ms;
  log "Roamer: arrived at the Vermilion docks."

(* The first held of the config's Repels, by name rather than the bag's second
   row. *)
let use_repel ~log config =
  Roamer_repel.use ~log config.repels;
  M.mash Wire.A fork.repel_use_ms;
  M.mash Wire.B fork.repel_close_ms

(* travel_to_route1: Fly to Pallet Town, then the walk to Route 1's edge. The
   Repel is renewed in Pallet Town before each walk, not once at Route 1 as the
   fork does: the walks of many travels outlast one Repel, and its "wore off"
   box would stop a walk. A Repel used while one lasts is not spent. *)
let travel_to_route1 ~log config start =
  let plan =
    Result.bind (Fly_towns.load ()) (fun table ->
        Roamer_fly.plan table ~slot:config.fly_slot start)
  in
  (match plan with
  | Error e -> M.fail "roamer_travel" e
  | Ok plan -> M.raise_error (Fly.fly ~log plan));
  use_repel ~log config;
  List.iter (fun leg -> walk leg) pallet_to_route1;
  wait fork.sign_wait_ms;
  log "Roamer: arrived at Route 1."

let spin_presses =
  let tap = M.hold ~hold_ms:spin.tap_ms ~cooldown_ms:spin.release_ms in
  List.init (spin.timeout_ms / spin.period_ms) (fun _ ->
      [ tap Wire.Right; tap Wire.Left ])
  |> List.concat

(* grass_spin(leftright = true, 8 s): a battle shows, or false. *)
let grass_spin () =
  stopped spin_presses ~stop:Spin_for_encounter.encounter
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
  walk ~release_ms:fork.step_release_ms { button; hold_ms = fork.step_hold_ms }

let step_up () = step Wire.Up
let step_down () = step Wire.Down

(* [start]: where the next travel's Fly starts; the first from the ferry's
   Vermilion City, every later one from Route 1's grass. *)
let rec attempt ~log config ~reading ~start n =
  if n >= max_attempts then (
    log "Roamer: failed to encounter the roamer in 250 attempts.";
    false)
  else (
    if n mod travel_every = 0 then travel_to_route1 ~log config start;
    step_up ();
    match classify ~log ~reading with
    | Roamer_battle -> true
    | No_battle ->
        step_down ();
        attempt ~log config ~reading ~start:Roamer_fly.From_route1 (n + 1)
    | Route1_battle ->
        flee ~log;
        use_repel ~log config;
        step_down ();
        attempt ~log config ~reading ~start:Roamer_fly.From_route1 n)

let encounter ~log config ~reading () =
  reading := None;
  let found = ref false in
  let body () =
    Effects.with_probes Screen_facts.probes (fun () ->
        travel_from_celio_to_kanto ~log;
        found := attempt ~log config ~reading ~start:Roamer_fly.From_vermilion 0)
  in
  match M.run body with
  | Ok () -> !found
  | Error cause ->
      log ("Roamer: " ^ Pokemon_engine.Failure.cause_to_string cause);
      false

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
