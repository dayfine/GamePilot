(* Port of encounter_roamer (PokemonFRLG_RngNavigation.cpp), with grass_spin
   (PokemonFRLG_Navigation.cpp), on the D-pad; travels in {!Roamer_travel}. A
   shiny intro is checked before the name, as the fork; a Pidgey or Rattata is
   fled and the Repel renewed. Unlike the fork, the turns are door rounds
   ({!Roamer_round}, walked by {!Roamer_door}), a Fly only starts or recovers,
   and the Repel is renewed at its "wore off" box, walked off inside the house
   when it would wear off on the way. Nothing reads whether the walk reached
   the grass; a door that does not fade takes the player for lost. *)

open Frlg_readers
module M = Menu_input
module Shiny = Shiny_encounter_reader
module Round = Roamer_round

type config = { fly_slot : int; repels : string list }

let route1_species = [ "pidgey"; "rattata" ]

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
  then M.fail "roamer_box" "a box in Pallet Town did not close"

let renew ~log config =
  log "Roamer: the Repel wore off; using another.";
  close_box ();
  Round.used (Roamer_travel.use_repel ~log config.repels)

(* Steps inside the house until the Repel's box shows, so it never stops a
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
      Roamer_door.inside_step i;
      go (i + 1))
  in
  go 0

let fly_tries = 2

(* Fly to Pallet Town, walk to the house door and in; again after a box that
   stopped the walk. *)
let rec fly_in ~log config repel tries =
  if tries >= fly_tries then
    M.fail "roamer_door" "the walks from the Fly spot did not reach the door";
  Roamer_travel.fly_to_pallet ~log ~fly_slot:config.fly_slot;
  Roamer_door.walk_from_fly_spot ();
  if box_up () then fly_in ~log config (renew ~log config) (tries + 1)
  else if Roamer_door.enter () then Round.spend repel Roamer_door.fly_steps
  else fly_in ~log config repel (tries + 1)

(* The search's first Fly, with a Repel used on landing. *)
let start ~log config =
  Roamer_travel.fly_to_pallet ~log ~fly_slot:config.fly_slot;
  let repel = Round.used (Roamer_travel.use_repel ~log config.repels) in
  Roamer_door.walk_from_fly_spot ();
  if (not (box_up ())) && Roamer_door.enter () then
    Round.spend repel Roamer_door.fly_steps
  else fly_in ~log config (if box_up () then renew ~log config else repel) 0

let leave_tries = 2

let rec leave ~log config repel tries =
  let repel = if box_up () then renew ~log config else repel in
  if Roamer_door.leave () then repel
  else if tries + 1 >= leave_tries then
    M.fail "roamer_door" "the rival's house did not let the player out"
  else leave ~log config repel (tries + 1)

type round = { n : int; repel : Round.repel }

let rec rounds ~log config ~reading r =
  if r.n >= Round.max_rounds then (
    log (Printf.sprintf "Roamer: no roamer in %d rounds." Round.max_rounds);
    false)
  else
    let repel =
      if Round.burn_first r.repel ~round_steps:Roamer_door.round_steps then
        burn ~log config r.repel
      else r.repel
    in
    out ~log config ~reading r (leave ~log config repel 0)

and out ~log config ~reading r repel =
  Roamer_door.walk_out ();
  if box_up () && not (battle_up ()) then
    recover ~log config ~reading r repel "a box stopped the walk to the grass"
  else spun ~log config ~reading r repel

and spun ~log config ~reading r repel =
  match classify ~log ~reading with
  | Roamer_battle -> true
  | No_battle -> back ~log config ~reading r repel
  | Route1_battle ->
      flee ~log;
      let repel =
        if repel = Round.No_repel then repel
        else Round.used (Roamer_travel.use_repel ~log config.repels)
      in
      back ~log config ~reading r repel

and back ~log config ~reading r repel =
  Roamer_door.walk_back ();
  if box_up () then
    recover ~log config ~reading r repel "a box stopped the walk to the door"
  else if Roamer_door.enter () then
    rounds ~log config ~reading
      { n = r.n + 1; repel = Round.spend repel Roamer_door.round_steps }
  else recover ~log config ~reading r repel "no door below Route 1"

and recover ~log config ~reading r repel why =
  log ("Roamer: " ^ why ^ "; flying back.");
  let repel = if box_up () then renew ~log config else repel in
  let repel = fly_in ~log config repel 0 in
  rounds ~log config ~reading { n = r.n + 1; repel }

let searched ~log config ~reading ~from_celio () =
  reading := None;
  let found = ref false in
  let body () =
    Effects.with_probes Screen_facts.probes (fun () ->
        if from_celio then Roamer_travel.travel_from_celio_to_kanto ~log;
        let repel = start ~log config in
        found := rounds ~log config ~reading { n = 0; repel })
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
