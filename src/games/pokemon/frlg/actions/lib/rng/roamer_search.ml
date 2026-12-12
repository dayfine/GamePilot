(* Port of encounter_roamer (PokemonFRLG_RngNavigation.cpp), with grass_spin
   (PokemonFRLG_Navigation.cpp), on the D-pad; travels in {!Roamer_travel}. A
   shiny intro is checked before the name, as the fork; a Pidgey or Rattata is
   fled and the Repel renewed. Unlike the fork, rounds follow {!Roamer_round}:
   shorter spins and step releases, the Repel renewed at its "wore off" box,
   and a Fly only to start or recover. Nothing reads whether a step crossed the
   border (no FireRed banner or grass reader yet); a box after the walk, or a
   Repel outlasting its steps, takes the player for lost. *)

open Frlg_readers
module M = Menu_input
module Shiny = Shiny_encounter_reader
module Round = Roamer_round

type config = { fly_slot : int; repels : string list }

let route1_species = [ "pidgey"; "rattata" ]

(* The fork's 200 ms step; its 800 ms release cut to 400 ms, still past the
   turn and the 267 ms walk (Roamer_round.cross_ms). *)
let step_hold_ms = 200
let step_release_ms = 400

(* grass_spin(leftright = true)'s taps, a right and a left each 366 ms, for
   Roamer_round.spin_checks turns rather than 8 s. *)
let tap_ms = 33
let tap_release_ms = 150

let spin_presses =
  let tap = M.hold ~hold_ms:tap_ms ~cooldown_ms:tap_release_ms in
  List.init (Round.spin_checks / 2) (fun _ -> [ tap Wire.Right; tap Wire.Left ])
  |> List.concat

(* grass_spin: a battle shows, or false. *)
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

let seen () =
  match Effects.read () with
  | Some m when Dialog.dialog_up m -> Round.Box
  | Some _ | None -> Round.Clear

let box_presses = 10
let box_tap_ms = 80
let box_release_ms = 240

(* The ferry from Celio's west lands in Vermilion City, the first Fly's start;
   a search from anywhere outdoors has no known start. *)
let arrive ~log ~from_celio =
  if from_celio then (
    Roamer_travel.travel_from_celio_to_kanto ~log;
    Some Roamer_fly.From_vermilion)
  else None

(* B until no box reads. *)
let close_box () =
  let b = M.hold ~hold_ms:box_tap_ms ~cooldown_ms:box_release_ms Wire.B in
  if
    not
      (Roamer_travel.stopped
         (List.init box_presses (fun _ -> b))
         ~stop:(fun m -> not (Dialog.dialog_up m)))
  then M.fail "roamer_box" "a box on Route 1's border did not close"

let renew ~log config =
  log "Roamer: the Repel wore off; using another.";
  close_box ();
  Roamer_travel.use_repel ~log config.repels

(* The walk to the border, again after a box that stopped it short; [start]
   is where the Fly starts ({!Roamer_fly}), unknown for a recovery. *)
let rec travel ~log config ~start tries =
  Roamer_travel.travel_to_route1 ~log ~fly_slot:config.fly_slot
    ~repels:config.repels start;
  match Round.after_arrival ~tries (seen ()) with
  | Arrived -> ()
  | Fly_again ->
      log "Roamer: a box stopped the walk short; flying back.";
      close_box ();
      travel ~log config ~start:None (tries + 1)
  | Give_up -> M.fail "roamer_travel" "the walks to Route 1 stopped short"

(* One step across the border, a box before it (left by the last step) or
   after it renewing the Repel; the steps since the Repel and whether the
   player is lost. *)
let border_step ~log config ~steps button =
  let steps =
    if seen () = Box then (
      renew ~log config;
      0)
    else steps
  in
  Roamer_travel.hold ~release_ms:step_release_ms button ~hold_ms:step_hold_ms;
  let steps = steps + 1 in
  let lost_after = Round.lost_after config.repels in
  match Round.after_step ~lost_after ~steps (seen ()) with
  | Renew_repel ->
      renew ~log config;
      (0, false)
  | Fly_back -> (steps, true)
  | Go_on -> (steps, false)

type round = { n : int; steps : int }

let next_round r ~steps = { n = r.n + 1; steps }

let rec rounds ~log config ~reading r =
  if r.n >= Round.max_rounds then (
    log (Printf.sprintf "Roamer: no roamer in %d rounds." Round.max_rounds);
    false)
  else
    match border_step ~log config ~steps:r.steps Wire.Up with
    | _, true ->
        log "Roamer: no Repel wore off in its steps; lost, flying back.";
        travel ~log config ~start:None 0;
        rounds ~log config ~reading (next_round r ~steps:0)
    | steps, false -> spun ~log config ~reading r ~steps

and spun ~log config ~reading r ~steps =
  match classify ~log ~reading with
  | Roamer_battle -> true
  | No_battle -> step_back ~log config ~reading r ~steps
  | Route1_battle ->
      flee ~log;
      Roamer_travel.use_repel ~log config.repels;
      step_back ~log config ~reading r ~steps:0

and step_back ~log config ~reading r ~steps =
  let steps, _ = border_step ~log config ~steps Wire.Down in
  rounds ~log config ~reading (next_round r ~steps)

let searched ~log config ~reading ~from_celio () =
  reading := None;
  let found = ref false in
  let body () =
    Effects.with_probes Screen_facts.probes (fun () ->
        travel ~log config ~start:(arrive ~log ~from_celio) 0;
        found := rounds ~log config ~reading { n = 0; steps = 0 })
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
