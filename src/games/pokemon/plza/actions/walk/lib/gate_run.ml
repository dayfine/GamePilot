module Failure = Engine_run.Failure
module Time_duration = Units.Time_duration

let slice_ms = 250
let gone_ms = 400
let runs = 2

(* B held with the stick for the whole slice, as PokemonLZA_BasicNavigation.cpp's
   run to a gate holds it. *)
let run_whole = { Switch.Stick_tilt.button = Wire.B; speedup = 1.0 }
let ( let* ) = Result.bind

let slice (steps : Walk.game_steps) =
  match
    Switch.Stick_tilt.tilt ~run:run_whole ~degrees:0. ~duration_ms:slice_ms
      ~release_ms:0 ()
  with
  | Ok input -> Ok (steps.submit input)
  | Error e -> Error (Failure.cause ~repeats:true "walk_stick" e)

type ended = Prompt | Day_night | Out_of_time

(* Slices until the A prompt shows on two slices in a row, the party bar has
   been gone [gone_ms] (a day/night change), or [timeout_ms] of slices have
   run. [gone_since]: the first read of the bar's absence in a row.
   [prompt_before]: the last slice's read showed the prompt. A prompt on one
   slice alone can be a person passed on the way (Taunie's "(A) Talk" beside
   Wild Zone 1's gate): the run goes on past them, while the gate holds the
   player at its own prompt. *)
(* The prompt counts on two reads a slice apart (the fork's watcher wants it
   200 ms) and over the story screen's prompt box, (0.3, 0.2, 0.4, 0.65)
   where the fork's is 0.7 high. The bar gone is the party bar's D-pad marker
   or its empty last slot, where the fork reads the marker alone. *)
let rec run_slices steps ~timeout_ms ~ran ~gone_since ~prompt_before =
  if ran >= timeout_ms then Ok Out_of_time
  else
    let* () = slice steps in
    let (look : Walk_screen.t) = steps.read_screen () in
    let at = Time_duration.of_ms look.at_ms in
    let gone_since =
      if look.player_can_move then None
      else Some (Option.value gone_since ~default:at)
    in
    match gone_since with
    | _ when look.interact_prompt && prompt_before -> Ok Prompt
    | Some since when Time_duration.(at - since >= of_whole_ms gone_ms) ->
        Ok Day_night
    | _ ->
        run_slices steps ~timeout_ms ~ran:(ran + slice_ms) ~gone_since
          ~prompt_before:look.interact_prompt

let not_reached timeout_ms =
  Failure.cause "gate_not_reached"
    (Printf.sprintf "no gate A prompt in %d ms of running" timeout_ms)

let rec attempt steps ~timeout_ms n =
  let* ended =
    run_slices steps ~timeout_ms ~ran:0 ~gone_since:None ~prompt_before:false
  in
  match ended with
  | Prompt ->
      steps.Walk.log "[PLZA] run_to_gate: the gate's A prompt: reached the gate";
      Ok ()
  | Day_night when n + 1 < runs ->
      steps.log "[PLZA] run_to_gate: a day/night change while running";
      let { Walk.submit; read_screen; log; _ } = steps in
      let free =
        Free_control_wait.screen_game_steps ~submit ~read_screen ~log
      in
      let* () = Free_control_wait.wait free "run_to_gate" in
      attempt steps ~timeout_ms (n + 1)
  | Day_night | Out_of_time -> Error (not_reached timeout_ms)

let run steps ~timeout_ms = attempt steps ~timeout_ms 0
