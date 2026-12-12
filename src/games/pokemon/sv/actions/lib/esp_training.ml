(* Each round, as the fork: wait up to 15 s for Dendra's speech bubble (none:
   the minigame is over, the run ends); wait up to 5 s for the emotion in it;
   answer it (red X, yellow A, blue B, green Y; grey, the round changing, B);
   wait up to 1 s for the answer to show pressed and press again if it does
   not; then wait up to 15 s for the bubble to vanish before the next emotion.
   No emotion read in 5 s ends the run after that round's press, as the fork's
   loop does (its default answer X pressed once more). Presses are held 80 ms
   with 400 ms after, the fork's timings. *)

module Screen = Sv_readers.Esp_training_screen

type game_steps = {
  await_bubble : timeout_ms:int -> bool;
  await_emotion : timeout_ms:int -> Screen.emotion option;
  await_answer_pressed : timeout_ms:int -> bool;
  await_bubble_gone : timeout_ms:int -> bool;
  press : Wire.button -> unit;
  log : string -> unit;
}

type tally = { answered : int; round_changes : int }

(* run_esp_training's waits (PokemonSV_ESPTraining.cpp). *)
type timeouts = {
  bubble_ms : int;
  emotion_ms : int;
  pressed_ms : int;
  bubble_gone_ms : int;
}

let timeouts =
  {
    bubble_ms = 15_000;
    emotion_ms = 5_000;
    pressed_ms = 1_000;
    bubble_gone_ms = 15_000;
  }

let log steps line = steps.log ("SV esp training: " ^ line)

let answer : Screen.emotion -> Wire.button = function
  | Red -> X
  | Yellow -> A
  | Blue -> B
  | Green -> Y
  (* Any button starts the next round; A makes Dendra cheer twice more in the
     change, so the fork presses B. *)
  | Grey -> B

let describe : Screen.emotion -> string = function
  | Red -> "angry (red): X"
  | Yellow -> "joy (yellow): A"
  | Blue -> "surprised (blue): B"
  | Green -> "excited (green): Y"
  | Grey -> "grey, the round changes: B"

let count tally : Screen.emotion option -> tally = function
  | Some Grey -> { tally with round_changes = tally.round_changes + 1 }
  | Some (Red | Yellow | Blue | Green) ->
      { tally with answered = tally.answered + 1 }
  | None -> tally

(* The fork's default answer when no emotion was read. *)
let no_emotion_button = Wire.X

(* One press, checked: pressed again when it did not show. *)
let press_checked steps button =
  steps.press button;
  if steps.await_answer_pressed ~timeout_ms:timeouts.pressed_ms then
    log steps "the answer shows pressed."
  else (
    log steps "the answer does not show pressed: pressing again.";
    steps.press button)

type round = Next | Over

let play_round steps tally =
  let emotion = steps.await_emotion ~timeout_ms:timeouts.emotion_ms in
  let button =
    match emotion with
    | Some e ->
        log steps (describe e);
        answer e
    | None ->
        log steps "no emotion in 5 s: the last round.";
        no_emotion_button
  in
  press_checked steps button;
  if not (steps.await_bubble_gone ~timeout_ms:timeouts.bubble_gone_ms) then
    log steps "the bubble did not vanish in 15 s.";
  (count tally emotion, if Option.is_some emotion then Next else Over)

let rec rounds steps tally =
  if not (steps.await_bubble ~timeout_ms:timeouts.bubble_ms) then (
    log steps "no bubble in 15 s: the training is over.";
    tally)
  else
    match play_round steps tally with
    | tally, Next -> rounds steps tally
    | tally, Over -> tally

let run steps =
  let tally = rounds steps { answered = 0; round_changes = 0 } in
  log steps
    (Printf.sprintf "%d emotions answered, %d round changes." tally.answered
       tally.round_changes);
  tally

let probes = Screen.probes

(* PokemonSV_ESPTraining.cpp: pbf_press_button(button, 80ms, 400ms). *)
let press_timing : Story_input.press_timing = { hold = 80; release = 400 }

let holds timeout_ms test =
  match Effects.await ~timeout_ms test with
  | Effects.Holds _ -> true
  | Effects.Timeout -> false

let await_emotion ~timeout_ms =
  match
    Effects.await ~timeout_ms (fun m -> Option.is_some (Screen.emotion m))
  with
  | Effects.Holds m -> Screen.emotion m
  | Effects.Timeout -> None

let live_game_steps ~submit ~log =
  {
    await_bubble = (fun ~timeout_ms -> holds timeout_ms Screen.bubble_shown);
    await_emotion;
    await_answer_pressed =
      (fun ~timeout_ms -> holds timeout_ms Screen.answer_pressed);
    await_bubble_gone =
      (fun ~timeout_ms ->
        holds timeout_ms (fun m -> not (Screen.bubble_shown m)));
    press = Story_input.press_with press_timing submit;
    log;
  }
