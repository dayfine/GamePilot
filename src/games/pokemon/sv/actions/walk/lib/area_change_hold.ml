type game_steps = {
  hold : Timed_hold.game_steps;
  read_overworld : unit -> bool;
}

type outcome = Faded | Ran_out

let ( let* ) = Result.bind
let max_resumes = 3

let interrupted_message =
  Printf.sprintf
    "the hold was interrupted %d times; something stops the walk there."
    max_resumes

let interrupted (h : Timed_hold.game_steps) =
  Error (h.failed "leg_interrupted" interrupted_message)

let faded (h : Timed_hold.game_steps) ~left =
  h.log
    (Printf.sprintf
       "the screen faded: the area changes; the stick let go, %d ms of the \
        hold dropped."
       left);
  Ok Faded

let rec hold_from steps ~send ~hold_ms ~resumes =
  let h = steps.hold in
  match Timed_hold.cut_after ~race:h.race ~now:h.now ~send ~hold_ms with
  | None -> Ok Ran_out
  | Some held_ms ->
      let left = max 0 (hold_ms - held_ms) in
      (* Back at once: the reader missed a frame, no fade. *)
      if steps.read_overworld () then resume steps ~send ~left ~resumes
      else
        let* intr = h.check_interrupt () in
        after_cut steps ~send ~left ~resumes intr

(* What showed when the overworld went: a battle's end resumes the hold, the
   overworld back with no battle (or a screen still off it) is the fade. *)
and after_cut steps ~send ~left ~resumes (intr : Sv_actions.Walk_interrupt.t) =
  match intr with
  | Continue | Talk_started | Battle_started -> faded steps.hold ~left
  | Battle_over ->
      let* () = steps.hold.face_heading () in
      steps.hold.log
        (Printf.sprintf "resuming the hold after a wild battle: %d ms left."
           left);
      resume steps ~send ~left ~resumes

and resume steps ~send ~left ~resumes =
  if left <= 0 then Ok Ran_out
  else if resumes >= max_resumes then interrupted steps.hold
  else hold_from steps ~send ~hold_ms:left ~resumes:(resumes + 1)

let hold steps ~send ~hold_ms = hold_from steps ~send ~hold_ms ~resumes:0

let ran_out_message =
  "the legs ran out with no fade: the area did not change (the player is short \
   of the transition, or walked past it)."

let next_leg ~failed play_leg leg rest ~go =
  Result.bind (play_leg leg) (function
    | Faded -> Ok ()
    | Ran_out -> go ~failed play_leg rest)

let rec until_faded ~failed play_leg = function
  | [] -> Error (failed "no_area_change" ran_out_message)
  | leg :: rest -> next_leg ~failed play_leg leg rest ~go:until_faded
