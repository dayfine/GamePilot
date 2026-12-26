module Walk = Sv_rules.Walk_args
module Input = Sv_actions.Story_input

type cut = { at_ms : float; heading_deg : float option }

type game_steps = {
  race_until_battle : Wire.command list -> cut option;
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
  face_heading : (float -> (unit, Engine_run.Failure.cause) result) option;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}

let ( let* ) = Result.bind
let max_resumes = 3

let total_ms moves =
  List.fold_left (fun a (m : Walk.stick_move) -> a + m.hold_ms) 0 moves

let rec drop ~skip_ms = function
  | [] -> []
  | (m : Walk.stick_move) :: rest when m.hold_ms <= skip_ms ->
      drop ~skip_ms:(skip_ms - m.hold_ms) rest
  | m :: rest -> { m with hold_ms = m.hold_ms - skip_ms } :: rest

let last ~hold_ms moves = drop ~skip_ms:(total_ms moves - hold_ms) moves

let interrupted steps =
  steps.failed "leg_interrupted"
    (Printf.sprintf
       "the timed sticks were cut %d times; something stops the walk there."
       max_resumes)

let unaimed steps =
  steps.failed "direction_unread"
    "no camera heading read before the wild battle; the timed sticks left are \
     camera-relative."

let turn_back steps heading_deg =
  match (steps.face_heading, heading_deg) with
  | None, _ -> Ok ()
  | Some _, None -> Error (unaimed steps)
  | Some face, Some deg ->
      steps.log (Printf.sprintf "turning the camera back to %.1f deg." deg);
      face deg

let rec play_from steps moves ~hold_ms ~resumes =
  match Input.stick_move_presses ~release_ms:0 (last ~hold_ms moves) with
  | Error why -> Error (steps.failed "stick_refused" why)
  | Ok [] -> Ok ()
  | Ok presses -> (
      let start = steps.now () in
      match steps.race_until_battle presses with
      | None -> Ok ()
      | Some cut ->
          let held = max 0 (min hold_ms (int_of_float (cut.at_ms -. start))) in
          let* intr = steps.check_interrupt () in
          after_cut steps moves ~left:(hold_ms - held) ~resumes cut intr)

(* What the battle menu led to: the moves left resume after a wild battle,
   the camera turned back first; a talk or the walk's own battle ends them. *)
and after_cut steps moves ~left ~resumes cut (intr : Map_walk.interrupt) =
  match intr with
  | Talk_started | Battle_started -> Ok ()
  | (Continue | Battle_over) when left <= 0 -> Ok ()
  | (Continue | Battle_over) when resumes >= max_resumes ->
      Error (interrupted steps)
  | Continue | Battle_over ->
      let* () = turn_back steps cut.heading_deg in
      resume steps moves ~left ~resumes

and resume steps moves ~left ~resumes =
  steps.log
    (Printf.sprintf "resuming the timed sticks after a wild battle: %d ms left."
       left);
  play_from steps moves ~hold_ms:left ~resumes:(resumes + 1)

let unexpected_dialog failed =
  failed "unexpected_dialog"
    "a dialog cut the timed sticks: a fall's warp back, or a talk the plan \
     does not expect."

(* With [no_dialog] the moves meet no talk: a dialog that cuts them is a fall's
   warp back (or a talk the plan does not know), and fails them. *)
let rec first ms : Walk.stick_move list -> Walk.stick_move list = function
  | m :: rest when m.hold_ms < ms -> m :: first (ms - m.hold_ms) rest
  | m :: _ when ms > 0 -> [ { m with hold_ms = ms } ]
  | _ -> []

let no_talk ~failed check_interrupt () =
  match check_interrupt () with
  | Ok Map_walk.Talk_started -> Error (unexpected_dialog failed)
  | r -> r

let play ?(no_dialog = false) steps moves =
  let steps =
    if no_dialog then
      {
        steps with
        check_interrupt = no_talk ~failed:steps.failed steps.check_interrupt;
      }
    else steps
  in
  play_from steps moves ~hold_ms:(total_ms moves) ~resumes:0
