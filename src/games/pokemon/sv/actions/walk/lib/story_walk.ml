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

(* The stick held at [s] through taps of A, 80 ms pressed and 80 ms released,
   for [ms] (at least one tap). *)
let spam_a_hold (s : Wire.stick) ~ms =
  let tap buttons =
    Wire.press ~left_stick:s ~hold_ms:a_tap_ms ~cooldown_ms:0 buttons
  in
  let pairs = max 1 (ms / (2 * a_tap_ms)) in
  List.concat (List.init pairs (fun _ -> [ tap [ Wire.A ]; tap [] ]))

(* One step at [stick]: the stick held 500 ms, then 160 ms released; or held
   through three taps of A (480 ms). *)
let step ~stick steps = function
  | Directional -> Input.stick steps.submit stick walk_step_ms
  | Directional_spam_a ->
      let x, y = stick in
      Result.iter
        (fun s -> steps.submit (spam_a_hold s ~ms:walk_step_ms))
        (Wire.stick x y)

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

let no_dialog_message limit_ms =
  Printf.sprintf "no dialog box within %d s of walking forward."
    (seconds limit_ms)

let continuous_walk ~stick mode ~limit_ms =
  let x, y = stick in
  match Wire.stick x y with
  | Error _ -> []
  | Ok s -> (
      match mode with
      | Directional ->
          [ Wire.press ~left_stick:s ~hold_ms:limit_ms ~cooldown_ms:0 [] ]
      | Directional_spam_a -> spam_a_hold s ~ms:limit_ms)

type dialog_walk = {
  race : Wire.command list -> stop:(screen -> bool) -> bool;
  stick : float * float;
  mode : mode;
  meet_battle : unit -> (bool, Engine_run.Failure.cause) result;
  failure_text : string;
}

(* One hold to [deadline] with no release, raced against a dialog box or the
   overworld changing, which releases the stick at once: on the overworld its
   going (a battle's intro, a talk's fade in); before the walk has seen it (a
   house before the Rotom Phone), its showing. Off the overworld once seen, a
   step as before, so a battle's intro is not walked through. *)
let walk_on w steps ~overworld ~seen ~deadline =
  if overworld || not seen then
    let limit_ms = max 1 (int_of_float (deadline -. steps.now ())) in
    ignore
      (w.race (continuous_walk ~stick:w.stick w.mode ~limit_ms) ~stop:(fun s ->
           s.dialog || s.overworld <> overworld)
        : bool)
  else step ~stick:w.stick steps w.mode

(* A battle met on the way pushes the deadline back by its own time: only
   walking counts against the limit. [seen]: whether the walk has read the
   overworld. *)
let rec dialog_over_battles w steps ~seen ~deadline =
  let s = steps.read_screen () in
  let seen = seen || s.overworld in
  if s.dialog then Ok ()
  else
    let started = steps.now () in
    match w.meet_battle () with
    | Error _ as e -> e
    | Ok true ->
        let deadline = deadline +. (steps.now () -. started) in
        dialog_over_battles w steps ~seen ~deadline
    | Ok false when steps.now () >= deadline ->
        Error (steps.failed "walk_failed" w.failure_text)
    | Ok false ->
        walk_on w steps ~overworld:s.overworld ~seen ~deadline;
        dialog_over_battles w steps ~seen ~deadline

let until_dialog ?(stick = (0., 1.)) ?(meet_battle = fun () -> Ok false)
    ?failure_text ~race steps mode ~limit_ms =
  let failure_text =
    Option.value failure_text ~default:(no_dialog_message limit_ms)
  in
  dialog_over_battles
    { race; stick; mode; meet_battle; failure_text }
    steps ~seen:false
    ~deadline:(steps.now () +. float_of_int limit_ms)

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

(* One probe: [side_ms] sideways (none on the first), then a push forward in
   [mode] raced against [arrived] or [left_overworld]. Door entries and talk
   probes share it. *)
let try_probe ~race steps ~mode ~arrived ~left_overworld { side_x; side_ms } =
  if side_ms > 0 then
    Input.stick_with steps.submit (side_x, 0.) ~hold_ms:side_ms
      ~release_ms:door_side_release_ms;
  let stop s = arrived s || left_overworld s in
  stop (steps.read_screen ())
  || race (continuous_walk ~stick:(0., 1.) mode ~limit_ms:door_push_ms) ~stop

(* Whether any probe stopped at [arrived] or [left_overworld]. *)
let probe ~race steps ~mode ~arrived ~left_overworld =
  List.exists (try_probe ~race steps ~mode ~arrived ~left_overworld) door_probes

let enter_door ~race steps =
  if
    probe ~race steps ~mode:Directional
      ~arrived:(fun s -> not s.overworld)
      ~left_overworld:(fun _ -> false)
  then Ok ()
  else
    Error
      (steps.failed "door_failed" "did not enter door (overworld still shown).")

(* A talk's box fades in: the minimap goes a moment before the box reads as a
   dialog, so the screen is read again for up to [settle_reads] x
   [Input.poll_ms] before a stop with no dialog counts as a battle. *)
let settle_reads = 6

let dialog_settles steps =
  let rec go n =
    if (steps.read_screen ()).dialog then true
    else if n <= 1 then false
    else (
      Input.wait steps.submit Input.poll_ms;
      go (n - 1))
  in
  go settle_reads

(* A push stops at a dialog box or at a screen that is neither overworld nor
   dialog (a wild battle, which spam A would otherwise fight blind): with no
   dialog the walk fails with the battle on screen, which the caller fights
   before trying again. *)
let talk_probe ~race steps =
  if
    probe ~race steps ~mode:Directional_spam_a
      ~arrived:(fun s -> s.dialog)
      ~left_overworld:(fun s -> (not s.overworld) && not s.dialog)
  then
    if dialog_settles steps then Ok ()
    else
      Error
        (steps.failed "walk_failed"
           "the push left the overworld with no dialog box (a wild battle?).")
  else
    Error
      (steps.failed "walk_failed"
         "no dialog box after pushing forward pressing A, left and right.")

(* The first screen by [deadline] with a dialog box or without the minimap: a
   talk, a scene, or a wild battle. *)
let rec interrupted_by steps ~deadline =
  let screen = steps.read_screen () in
  if screen.dialog || not screen.overworld then Some screen
  else if steps.now () >= deadline then None
  else (
    Input.wait steps.submit Input.poll_ms;
    interrupted_by steps ~deadline)

let rec talk_within steps ~off_overworld ~limit_ms =
  let deadline = steps.now () +. float_of_int limit_ms in
  match interrupted_by steps ~deadline with
  | None -> Ok false
  | Some { overworld = true; _ } -> Ok true
  | Some _ -> (
      match off_overworld () with
      | Error _ as failed -> failed
      | Ok Sv_actions.Walk_interrupt.Talk_started -> Ok true
      | Ok _ -> talk_within steps ~off_overworld ~limit_ms)

let until_overworld steps ~limit_ms =
  repeat_until steps ~limit_ms
    ~done_:(fun s -> s.overworld)
    ~act:(fun () -> Input.wait steps.submit Input.poll_ms)
    ~kind:"overworld_failed"
    ~message:
      (Printf.sprintf "no overworld within %d s of the screen fading."
         (seconds limit_ms))

let mash_chunk_ms = 2000
let race_mash_chunk_ms = 5000
let is_overworld s = s.overworld && not s.dialog
let overworld_hold = [ Wire.Wait { wait_ms = 300 } ]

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
  let holds () = not (race overworld_hold ~stop:(Fun.negate is_overworld)) in
  let rec go () =
    if is_overworld (steps.read_screen ()) && holds () then Ok ()
    else
      let remaining_ms = int_of_float (deadline -. steps.now ()) in
      if remaining_ms <= 0 then Error (steps.failed "overworld_failed" message)
      else
        let chunk_ms = min race_mash_chunk_ms remaining_ms in
        let batch = race_mash_batch ~button ~b_after_a chunk_ms in
        if race batch ~stop:is_overworld && holds () then Ok () else go ()
  in
  go ()

let mash_until_overworld ?(button = Wire.A) ?(b_after_a = false) ?race steps
    ~limit_ms =
  let then_b = if b_after_a then " and B" else "" in
  let message =
    Printf.sprintf "no overworld within %d s of mashing %s%s."
      (seconds limit_ms)
      (Wire.string_of_button button)
      then_b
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
