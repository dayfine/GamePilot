type cursor_dir = Up | Down

type game_steps = {
  read_dialog : unit -> Sv_readers.Dialog_box.t;
  press_a : unit -> unit;
  press_cursor : cursor_dir -> count:int -> wait_ms:int -> unit;
  mash_a : duration_ms:int -> wait_ms:int -> unit;
  wait : int -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
}

let poll_ms = 250

(* Choice-box answer timing: D-pad per row then A mashed 1 s, as in
   PokemonSV_AutoStory_Segment_33.cpp; where it differs, GamePilot waits 300 ms
   after each cursor press and after the mash (the fork uses 160 ms and 0 ms). *)
let cursor_wait_ms = 300
let answer_mash_ms = 1_000
let answer_mash_wait_ms = 300

let timed_out steps ~limit_ms =
  steps.failed "prompt_failed"
    (Printf.sprintf "no choice prompt within %d ms of pressing A on dialogs."
       limit_ms)

(* What to do on one read: [Wait since] carries when the box first showed
   without its arrow on every read since ([None]: it has not). *)
type next = Press_a | Wait of float option | Prompt

let next ~settle_ms ~t ~arrowless_since (dialog : Sv_readers.Dialog_box.t) =
  match (dialog, arrowless_since) with
  | Finished, _ -> Press_a
  | No_dialog, _ -> Wait None
  | Printing, None -> Wait (Some t)
  | Printing, Some since ->
      if t -. since >= float_of_int settle_ms then Prompt else Wait (Some since)

let wait_for_prompt steps ~settle_ms ~limit_ms =
  let deadline = steps.now () +. float_of_int limit_ms in
  let rec go arrowless_since =
    let t = steps.now () in
    if t > deadline then Error (timed_out steps ~limit_ms)
    else
      match next ~settle_ms ~t ~arrowless_since (steps.read_dialog ()) with
      | Prompt -> Ok ()
      | Press_a ->
          steps.press_a ();
          go None
      | Wait since ->
          steps.wait poll_ms;
          go since
  in
  go None

let pick_answer steps offset =
  if offset > 0 then
    steps.press_cursor Down ~count:offset ~wait_ms:cursor_wait_ms
  else if offset < 0 then
    steps.press_cursor Up ~count:(-offset) ~wait_ms:cursor_wait_ms;
  steps.mash_a ~duration_ms:answer_mash_ms ~wait_ms:answer_mash_wait_ms

let answer_one steps ~settle_ms ~limit_ms offset =
  Result.map
    (fun () -> pick_answer steps offset)
    (wait_for_prompt steps ~settle_ms ~limit_ms)

let rec answer_all steps ~settle_ms ~limit_ms = function
  | [] -> Ok ()
  | offset :: rest ->
      Result.bind (answer_one steps ~settle_ms ~limit_ms offset) (fun () ->
          answer_all steps ~settle_ms ~limit_ms rest)

let run ?(answers = []) steps ~settle_ms ~limit_ms =
  match answers with
  | [] -> wait_for_prompt steps ~settle_ms ~limit_ms
  | _ -> answer_all steps ~settle_ms ~limit_ms answers

let walk_game_steps (steps : Walk_and_talk_steps.game_steps) ~name : game_steps
    =
  let module Input = Sv_actions.Story_input in
  {
    read_dialog = (fun () -> (steps.read_screen ()).dialog);
    press_a = (fun () -> Input.press steps.submit Wire.A);
    press_cursor =
      (fun dir ~count ~wait_ms ->
        let button : Sv_rules.Action.button =
          match dir with Up -> Up | Down -> Down
        in
        Input.press_plan_button steps.submit ~button ~count ~wait_ms);
    mash_a =
      (fun ~duration_ms ~wait_ms ->
        Input.mash_plan_button steps.submit ~button:A ~duration_ms ~wait_ms);
    wait = Input.wait steps.submit;
    now = steps.now;
    failed =
      (fun kind message ->
        Engine_run.Failure.cause kind ("SV " ^ name ^ ": " ^ message));
  }

let done_line = function
  | [] -> "a choice prompt shows."
  | [ _ ] -> "answered 1 choice prompt."
  | answers ->
      Printf.sprintf "answered %d choice prompts." (List.length answers)

let run_in_checkpoint steps ~name ~answers ~settle_ms ~limit_ms =
  Result.map
    (fun () -> Walk_and_talk_steps.log steps ~name (done_line answers))
    (run ~answers (walk_game_steps steps ~name) ~settle_ms ~limit_ms)
