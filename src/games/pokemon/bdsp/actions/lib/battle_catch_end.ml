module B = Switch.Black_screen
module H = Screen_graph.Held_screen
module P = Switch.Switch_presses
module Exp_panel = Bdsp_readers.Battle_exp_panel
module Receive = Bdsp_readers.Receive_pokemon_screen
module CR = Pokemon_catch.Catch_runner

type timing = {
  press_hold_ms : int;
  press_cooldown_ms : int;
  black_hold_ms : float;
  timeout_ms : int;
}

type seen = {
  exp_panel : bool;
  received : bool;
  receive_since : float option;
      (** When the caught screen began to read, until it counts. *)
}

let receive_hold_ms = 300.
let poll_slice_ms = 500
let hold_poll_ms = 50
let probes ~picture = Receive.probes ~picture
let is_black m = if B.shown m then Some () else None
let is_not_black m = if B.shown m then None else Some ()

(* Held for [hold_ms], within a poll slice more. *)
let holds hold_ms read =
  H.wait_for
    ~timeout_ms:(int_of_float hold_ms + poll_slice_ms)
    (H.held hold_ms read)
  <> None

(* The fork's EndBattleWatcher: black held, then over. *)
let black_over t =
  holds t.black_hold_ms is_black
  &&
  (ignore
     (H.wait_for ~timeout_ms:t.timeout_ms (H.held t.black_hold_ms is_not_black)
       : unit option);
   true)

let note_exp_panel ~log m seen =
  if seen.exp_panel || not (Exp_panel.shown m) then seen
  else (
    log "BDSP: EXP panel: the foe was caught or fainted; pressing B through";
    { seen with exp_panel = true })

let note_received ~log (m : Effects.measurements) seen =
  if seen.received then seen
  else if not (Receive.shown m) then { seen with receive_since = None }
  else
    match seen.receive_since with
    | None -> { seen with receive_since = Some m.t_ms }
    | Some since when m.t_ms -. since >= receive_hold_ms ->
        log "BDSP: the caught Pokémon's screen: caught; B answers No";
        { seen with received = true }
    | Some _ -> seen

(* No B while the caught screen has yet to hold: B could take it away. *)
let press_b t seen =
  if seen.receive_since = None || seen.received then
    P.press ~hold_ms:t.press_hold_ms ~cooldown_ms:t.press_cooldown_ms Wire.B
  else P.wait hold_poll_ms

let verdict ~balls_thrown seen : CR.event =
  if seen.received && balls_thrown > 0 then CR.Caught
  else if seen.received then
    CR.Unexpected "caught screen before any ball was thrown"
  else if seen.exp_panel then CR.Foe_fainted
  else
    CR.Unexpected
      "battle ended with no EXP panel and no caught screen (the foe fled or \
       our party blacked out)"

let timed_out seen =
  CR.Unexpected
    (Printf.sprintf
       "timed out before the battle's end (EXP panel %b, caught screen %b)"
       seen.exp_panel seen.received)

let rec press_until_over ~log t ~balls_thrown deadline seen m =
  if B.shown m && black_over t then (
    log "BDSP: the battle's black screen is over";
    Ok (verdict ~balls_thrown seen))
  else
    let seen = note_received ~log m (note_exp_panel ~log m seen) in
    press_b t seen;
    next_frame ~log t ~balls_thrown deadline seen

and next_frame ~log t ~balls_thrown deadline seen =
  if Effects.now () >= deadline then Ok (timed_out seen)
  else
    match Effects.await ~timeout_ms:poll_slice_ms (fun _ -> true) with
    | Effects.Timeout -> next_frame ~log t ~balls_thrown deadline seen
    | Effects.Holds m -> press_until_over ~log t ~balls_thrown deadline seen m

let finish ~log t ~balls_thrown first =
  let deadline = Effects.now () +. float_of_int t.timeout_ms in
  press_until_over ~log t ~balls_thrown deadline
    { exp_panel = false; received = false; receive_since = None }
    first
