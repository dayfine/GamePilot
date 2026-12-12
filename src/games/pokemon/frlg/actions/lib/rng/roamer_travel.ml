(* Port of travel_from_celio_to_kanto, travel_to_route1 and use_repel
   (PokemonFRLG_RngNavigation.cpp), with the Pokémon Center exit
   (PokemonFRLG_Navigation.cpp), on the D-pad. The Fly is GamePilot's {!Fly};
   the Repel is found by name ({!Roamer_repel}), not on the bag's second
   row. *)

open Frlg_readers
module M = Menu_input

(* The fork's waits and joystick holds (ms), on the D-pad. *)
type timings = {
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

type leg = { button : Wire.button; hold_ms : int }

let to_ferry_sign = { button = Wire.Left; hold_ms = 1280 }
let to_ferry_sailor = { button = Wire.Left; hold_ms = 430 }

let hold ?(release_ms = fork.leg_release_ms) button ~hold_ms =
  ignore (Effects.submit [ M.hold ~hold_ms ~cooldown_ms:release_ms button ])

let walk leg = hold leg.button ~hold_ms:leg.hold_ms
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

(* The first held of the Repels, by name rather than the bag's second row, and
   its name; none for an empty list. *)
let use_repel ~log repels =
  match repels with
  | [] -> None
  | _ ->
      let used = Roamer_repel.use ~log repels in
      M.mash Wire.A fork.repel_use_ms;
      M.mash Wire.B fork.repel_close_ms;
      Some used

(* travel_to_route1's Fly, to Celadon City rather than Pallet Town; the walk
   from there is Roamer_walk's. *)
let fly_to_celadon ~log ~fly_slot =
  let town =
    Result.bind (Fly_towns.load ()) (fun table ->
        Option.to_result ~none:"no CeladonCity in the fly table"
          (Fly_towns.find table "CeladonCity"))
  in
  match town with
  | Error e -> M.fail "roamer_travel" e
  | Ok town ->
      M.raise_error (Fly.fly ~log { town; slot = fly_slot; from_cell = None })
