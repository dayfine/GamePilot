open Frlg_readers

exception Trainer_battle
exception Message_stuck
exception Flee_failed of Pokemon_engine.Failure.cause

let late_wild_battle_delay_ms = 3700

(* On mGBA the flash watcher fires about 13 frames after the step that set the
   battle off. 15 frames places the step within half a
   tile either way, walking (16 frames a tile) or running (8). On the Switch
   (its GBA app through the capture card) it fired about 360 ms
   after, a tile later running; 380 places that within half a running tile. *)
let mgba_flash_delay_ms = 250
let console_flash_delay_ms = 380

let wild_flash_delay_ms ~console =
  if console then console_flash_delay_ms else mgba_flash_delay_ms

(* The box shows as the step ends; then video lag. On mGBA a Repel's message
   ending a running leg's 13th step (Nugget Bridge, north) was seen 1892 ms
   into the hold, which 400 reckoned 11 tiles, so the leg walked on 2 too far:
   anything from 97 to 229 places it on its tile, and 160 is the middle. On
   the Switch a Repel's message ending a running leg's second step was seen
   497 ms into the hold, which 400 reckons a tile short: 250 places it on its
   tile, within half a running tile. *)
let mgba_message_delay_ms = 160
let console_message_delay_ms = 250

let message_delay_ms ~console =
  if console then console_message_delay_ms else mgba_message_delay_ms

type delays = { flash_ms : int; message_ms : int }

let delays ~console =
  if console then
    { flash_ms = console_flash_delay_ms; message_ms = console_message_delay_ms }
  else { flash_ms = mgba_flash_delay_ms; message_ms = mgba_message_delay_ms }

(* A hold's release can leave a step to finish (16 frames), and the flash
   fires 13 frames after it. *)
let flash_watch_ms = 600
let trainer_battle_watch_ms = 6000

(* B presses that close a message: up to 5, a second apart. *)
let max_b_presses = 5
let b_hold_ms = 160
let b_cooldown_ms = 840
let probes = Screen_facts.probes

let run_flee flee () =
  Result.iter_error (fun cause -> raise (Flee_failed cause)) (flee ())

let wild_flash ~delay_ms ~flee : Grid_walker.Leg_interrupt.t =
  {
    name = "a wild battle";
    kind = Wild_battle;
    seen = Battle_flash.seen (Battle_flash.create ());
    detection_delay_ms = delay_ms;
    clear = run_flee flee;
  }

let wild_battle ~flee : Grid_walker.Leg_interrupt.t =
  {
    name = "a wild battle (seen late)";
    kind = Wild_battle;
    seen = Battle_screen.battle_shows;
    detection_delay_ms = late_wild_battle_delay_ms;
    clear = run_flee flee;
  }

let closed m = not (Dialog.dialog_up m)

let press_b () =
  Wire.press ~hold_ms:b_hold_ms ~cooldown_ms:b_cooldown_ms [ Wire.B ]

let rec close_message presses =
  if presses >= max_b_presses then raise Message_stuck
  else
    match Effects.race [ press_b () ] ~stop:closed with
    | Stopped _ -> ()
    | Finished _ -> (
        match Effects.read () with
        | Some m when closed m -> ()
        | _ -> close_message (presses + 1))

(* A trainer's battle starts its transition as their text closes: a screen
   that stood still this long after the box closed shows no battle coming. *)
let after_message_still_ms = 1000

let battle_or_still () =
  let still =
    Leg_end_still.settled ~still_ms:after_message_still_ms
      (Leg_end_still.create ()) ()
  in
  fun m -> Battle_screen.battle_shows m || still m

let clear_message ?fight_trainer () =
  close_message 0;
  match
    Effects.await ~timeout_ms:trainer_battle_watch_ms (battle_or_still ())
  with
  | Holds m when Battle_screen.battle_shows m -> (
      match fight_trainer with
      | None -> raise Trainer_battle
      | Some fight -> (
          match fight () with
          | Ok () -> ()
          | Error cause -> raise (Flee_failed cause)))
  | Holds _ | Timeout -> ()

let message ~delay_ms ?fight_trainer () : Grid_walker.Leg_interrupt.t =
  {
    name = "a message";
    kind = Dialogue;
    seen = Dialog.dialog_up;
    detection_delay_ms = delay_ms;
    clear = clear_message ?fight_trainer;
  }

let for_leg ~delays ~flee ~wild =
  let msg = message ~delay_ms:delays.message_ms () in
  if wild then
    [ wild_flash ~delay_ms:delays.flash_ms ~flee; wild_battle ~flee; msg ]
  else [ msg ]

let for_leg_fighting ~delays ~flee ~fight_trainer ~wild =
  let msg = message ~delay_ms:delays.message_ms ~fight_trainer () in
  if wild then
    [ wild_flash ~delay_ms:delays.flash_ms ~flee; wild_battle ~flee; msg ]
  else [ msg ]

let watched f =
  match Effects.with_probes probes f with
  | v -> Ok v
  | exception Grid_walker.Leg_walker.Interrupted_too_often s ->
      Error (Pokemon_engine.Failure.cause "interrupted" s)
  | exception Trainer_battle ->
      Error
        (Pokemon_engine.Failure.cause "trainer_battle"
           "a battle started after a message on the overworld")
  | exception Message_stuck ->
      Error
        (Pokemon_engine.Failure.cause "message_stuck"
           "a message on the overworld did not close")
  | exception Flee_failed cause -> Error cause
