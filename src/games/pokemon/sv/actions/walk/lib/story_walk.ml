module Input = Sv_actions.Story_input

type screen = { dialog : bool; overworld : bool }

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
}

let ( let* ) = Result.bind

type mode = Sv_rules.Walk_args.mode = Directional | Directional_spam_a

let walk_step_ms = 500
let a_tap_ms = 80
let ms_per_s = 1000
let seconds ms = ms / ms_per_s

(* The stick held up through taps of A, 80 ms pressed and 80 ms released, for
   three taps (480 ms). *)
let spam_a_step (s : Wire.stick) =
  let tap buttons =
    Wire.press ~left_stick:s ~hold_ms:a_tap_ms ~cooldown_ms:0 buttons
  in
  List.concat
    (List.init
       (walk_step_ms / (2 * a_tap_ms))
       (fun _ -> [ tap [ Wire.A ]; tap [] ]))

(* One step forward: the stick up for 500 ms, then 160 ms released; or the
   stick held through taps of A. *)
let step steps = function
  | Directional -> Input.stick steps.submit (0., 1.) walk_step_ms
  | Directional_spam_a ->
      Result.iter (fun s -> steps.submit (spam_a_step s)) (Wire.stick 0. 1.)

(* [act] until [done_] reads, or [kind] with [message] once [limit_ms] passes. *)
let repeat_until steps ~limit_ms ~done_ ~act ~kind ~message =
  let deadline = steps.now () +. float_of_int limit_ms in
  let rec go () =
    if done_ (steps.read_screen ()) then Ok ()
    else if steps.now () >= deadline then Error (steps.failed kind message)
    else (
      act ();
      go ())
  in
  go ()

let until_dialog steps mode ~limit_ms =
  repeat_until steps ~limit_ms
    ~done_:(fun s -> s.dialog)
    ~act:(fun () -> step steps mode)
    ~kind:"walk_failed"
    ~message:
      (Printf.sprintf "no dialog box within %d s of walking forward."
         (seconds limit_ms))

let continuous_spam_a (s : Wire.stick) ~limit_ms =
  let tap buttons =
    Wire.press ~left_stick:s ~hold_ms:a_tap_ms ~cooldown_ms:0 buttons
  in
  let pairs = max 1 (limit_ms / (2 * a_tap_ms)) in
  List.concat (List.init pairs (fun _ -> [ tap [ Wire.A ]; tap [] ]))

let continuous_walk ~stick mode ~limit_ms =
  let x, y = stick in
  match Wire.stick x y with
  | Error _ -> []
  | Ok s -> (
      match mode with
      | Directional ->
          [ Wire.press ~left_stick:s ~hold_ms:limit_ms ~cooldown_ms:0 [] ]
      | Directional_spam_a -> continuous_spam_a s ~limit_ms)

let run_dialog_race ~stick ~race steps mode ~limit_ms =
  let batch = continuous_walk ~stick mode ~limit_ms in
  if race batch ~stop:(fun s -> s.dialog) then Ok ()
  else
    let msg =
      Printf.sprintf "no dialog box within %d s of walking." (seconds limit_ms)
    in
    Error (steps.failed "walk_failed" msg)

let race_until_dialog ?(stick = (0., 1.)) ~race steps mode ~limit_ms =
  if (steps.read_screen ()).dialog then Ok ()
  else run_dialog_race ~stick ~race steps mode ~limit_ms

type door_probe = { side_x : float; side_ms : int }

let door_push_ms = 1600
let door_side_release_ms = 120

let door_probes =
  [
    { side_x = 0.; side_ms = 0 };
    { side_x = -1.; side_ms = 220 };
    { side_x = 1.; side_ms = 440 };
    { side_x = -1.; side_ms = 660 };
    { side_x = 1.; side_ms = 880 };
    { side_x = -1.; side_ms = 1100 };
  ]

let try_door_probe ~race steps { side_x; side_ms } =
  if side_ms > 0 then
    Input.stick_with steps.submit (side_x, 0.) ~hold_ms:side_ms
      ~release_ms:door_side_release_ms;
  if not (steps.read_screen ()).overworld then true
  else
    let batch =
      continuous_walk ~stick:(0., 1.) Directional ~limit_ms:door_push_ms
    in
    race batch ~stop:(fun s -> not s.overworld)

let enter_door ~race steps =
  if
    (not (steps.read_screen ()).overworld)
    || List.exists (try_door_probe ~race steps) door_probes
  then Ok ()
  else
    Error
      (steps.failed "door_failed" "did not enter door (overworld still shown).")

(* As [try_door_probe], pressing A on the push and stopping at a dialog box. *)
let try_talk_probe ~race steps { side_x; side_ms } =
  if side_ms > 0 then
    Input.stick_with steps.submit (side_x, 0.) ~hold_ms:side_ms
      ~release_ms:door_side_release_ms;
  if (steps.read_screen ()).dialog then true
  else
    let batch =
      continuous_walk ~stick:(0., 1.) Directional_spam_a ~limit_ms:door_push_ms
    in
    race batch ~stop:(fun s -> s.dialog)

let talk_probe ~race steps =
  if
    (steps.read_screen ()).dialog
    || List.exists (try_talk_probe ~race steps) door_probes
  then Ok ()
  else
    Error
      (steps.failed "walk_failed"
         "no dialog box after pushing forward pressing A, left and right.")

let mash_chunk_ms = 2000
let race_mash_chunk_ms = 5000
let is_overworld s = s.overworld && not s.dialog

let race_mash_batch ~button ~b_after_a chunk_ms =
  let tap b = Wire.press ~hold_ms:a_tap_ms ~cooldown_ms:a_tap_ms [ b ] in
  let count = max 1 (chunk_ms / (2 * a_tap_ms)) in
  if b_after_a then
    List.concat
      (List.init (max 1 (count / 2)) (fun _ -> [ tap button; tap Wire.B ]))
  else List.init count (fun _ -> tap button)

let race_mash_until_overworld ~race ~button ~b_after_a steps ~limit_ms ~message
    =
  let deadline = steps.now () +. float_of_int limit_ms in
  let rec go () =
    if is_overworld (steps.read_screen ()) then Ok ()
    else
      let remaining_ms = int_of_float (deadline -. steps.now ()) in
      if remaining_ms <= 0 then Error (steps.failed "overworld_failed" message)
      else
        let chunk_ms = min race_mash_chunk_ms remaining_ms in
        let batch = race_mash_batch ~button ~b_after_a chunk_ms in
        if race batch ~stop:is_overworld then Ok () else go ()
  in
  go ()

let mash_until_overworld ?(button = Wire.A) ?(b_after_a = false) ?race steps
    ~limit_ms =
  let message =
    Printf.sprintf "no overworld within %d s of mashing A." (seconds limit_ms)
  in
  match race with
  | Some race ->
      race_mash_until_overworld ~race ~button ~b_after_a steps ~limit_ms
        ~message
  | None ->
      repeat_until steps ~limit_ms ~done_:is_overworld
        ~act:(fun () ->
          Input.mash steps.submit button mash_chunk_ms;
          if b_after_a then Input.mash steps.submit Wire.B mash_chunk_ms)
        ~kind:"overworld_failed" ~message

let talk_presses = 5

(* A, one press at a time, until the talk's dialog box shows. *)
let rec start_talk steps ~left =
  if (steps.read_screen ()).dialog then Ok ()
  else if left = 0 then
    Error
      (steps.failed "talk_failed"
         (Printf.sprintf "no dialog box after %d presses of A." talk_presses))
  else (
    Input.press steps.submit Wire.A;
    start_talk steps ~left:(left - 1))

let talk ~race steps ~limit_ms =
  let* () = start_talk steps ~left:talk_presses in
  mash_until_overworld ~race steps ~limit_ms
