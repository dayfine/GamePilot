type game_steps = {
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  face_heading : unit -> (unit, Engine_run.Failure.cause) result;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let max_resumes = 3

(* Only a hold that saw the overworld stops when it goes: a hold that starts
   indoors, with no minimap, runs to its end. *)
let overworld_lost () =
  let seen = ref false in
  fun (s : Story_walk.screen) ->
    if s.overworld then (
      seen := true;
      false)
    else !seen

(* [true] when the overworld went before the hold ended. *)
let race_hold steps ~send ~hold_ms =
  let stopped = ref false in
  let lost = overworld_lost () in
  send (fun cs -> stopped := steps.race cs ~stop:lost) ~hold_ms;
  !stopped

let interrupted steps =
  let message =
    Printf.sprintf
      "the hold was interrupted %d times; something stops the walk there."
      max_resumes
  in
  Error (steps.failed "leg_interrupted" message)

(* What showed when the overworld went: the hold resumes for [left] ms after
   a wild battle (turned back first) or a brief loss, else ends. *)
let rec after_cut steps ~send ~left ~resumes (intr : Map_walk.interrupt) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when resumes >= max_resumes -> interrupted steps
  | Continue -> hold_from steps ~send ~hold_ms:left ~resumes:(resumes + 1)
  | Battle_over ->
      let* () = steps.face_heading () in
      steps.log
        (Printf.sprintf "resuming the hold after a wild battle: %d ms left."
           left);
      hold_from steps ~send ~hold_ms:left ~resumes:(resumes + 1)

and hold_from steps ~send ~hold_ms ~resumes =
  let start = steps.now () in
  if not (race_hold steps ~send ~hold_ms) then Ok ()
  else
    let left = hold_ms - int_of_float (steps.now () -. start) in
    Result.bind (steps.check_interrupt ())
      (after_cut steps ~send ~left ~resumes)

let hold steps ~send ~hold_ms = hold_from steps ~send ~hold_ms ~resumes:0

let rec rest_in_turn ~stop ~on_stop play = function
  | [] -> Ok ()
  | _ :: _ when stop () ->
      on_stop ();
      Ok ()
  | x :: xs ->
      let* () = play x in
      rest_in_turn ~stop ~on_stop play xs

let in_turn ~stop ~on_stop play = function
  | [] -> Ok ()
  | first :: rest ->
      let* () = play first in
      rest_in_turn ~stop ~on_stop play rest
