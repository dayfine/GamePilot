type screen = {
  dialog : Sv_readers.Dialog_box.t;
  choice : bool;
  overworld : bool;
}

type game_steps = {
  read_screen : unit -> screen;
  press_a : unit -> unit;
  press_b : unit -> unit;
  wait : int -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
}

type outcome = Talked | No_talk

let poll_ms = 250
let no_talk_ms = 3_000

let timed_out steps ~limit_ms ~talked =
  steps.failed "overworld_failed"
    (Printf.sprintf "%s within %d ms."
       (if talked then "no overworld after the talk" else "no talk")
       limit_ms)

let not_talked steps =
  steps.failed "no_talk"
    (Printf.sprintf
       "A started no talk within %d ms: the player may not face the staff."
       no_talk_ms)

let refused steps =
  steps.failed "choice_refused"
    "the talk offered a choice, backed out with B: the step it follows was \
     missed."

(* After a lost run the staff's post-run talk asks nothing; his talk again
   offers the run in a three-row menu (challenge, explain, never mind), which B
   leaves as never mind. A is pressed only on a box with its advance arrow,
   never on a choice, as Mash_until_prompt. *)

(* [talked]: a box has shown; [refused]: a choice has shown; [started]: when
   the A that starts the talk was pressed. *)
type state = { talked : bool; refused : bool; started : float option }

(* What to do on one read. *)
type next =
  | Press_a
  | Start
  | Press_b
  | Wait
  | Done of outcome
  | Refused
  | Not_talked

let after_choice (s : screen) =
  match s.dialog with
  | Finished -> Press_b
  | Printing -> Wait
  | No_dialog -> if s.overworld then Refused else Wait

let at_overworld ~wait_for_talk ~pass_on_no_talk ~now st =
  if st.talked then Done Talked
  else if wait_for_talk then Wait
  else
    match st.started with
    | None -> Start
    | Some t ->
        if now -. t <= float_of_int no_talk_ms then Wait
        else if pass_on_no_talk then Done No_talk
        else Not_talked

let next ~wait_for_talk ~pass_on_no_talk ~now st (s : screen) =
  if s.choice then Press_b
  else if st.refused then after_choice s
  else
    match s.dialog with
    | Finished -> Press_a
    | Printing -> Wait
    | No_dialog when s.overworld ->
        at_overworld ~wait_for_talk ~pass_on_no_talk ~now st
    | No_dialog -> Wait

(* The state after one read. *)
let seen st (s : screen) =
  {
    st with
    talked = st.talked || s.dialog <> No_dialog;
    refused = st.refused || s.choice;
  }

(* One step's press or wait. *)
let act steps ~now st = function
  | Start ->
      steps.press_a ();
      { st with started = Some now }
  | Press_a ->
      steps.press_a ();
      st
  | Press_b ->
      steps.press_b ();
      st
  | Wait | Done _ | Refused | Not_talked ->
      steps.wait poll_ms;
      st

let run steps ~wait_for_talk ~pass_on_no_talk ~limit_ms =
  let deadline = steps.now () +. float_of_int limit_ms in
  let rec go st =
    let now = steps.now () in
    if now > deadline then Error (timed_out steps ~limit_ms ~talked:st.talked)
    else
      let s = steps.read_screen () in
      let st = seen st s in
      match next ~wait_for_talk ~pass_on_no_talk ~now st s with
      | Done outcome -> Ok outcome
      | Refused -> Error (refused steps)
      | Not_talked -> Error (not_talked steps)
      | step -> go (act steps ~now st step)
  in
  go { talked = false; refused = false; started = None }
