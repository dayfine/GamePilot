let a_hold_ms = 160

(* The text box opening after the A. *)
let a_cooldown_ms = 500

let press_a () =
  Wire.press ~hold_ms:a_hold_ms ~cooldown_ms:a_cooldown_ms [ Wire.A ]

let talk ~log () =
  ignore (Effects.submit [ press_a () ]);
  Scene_readings.settle Talk ~label:"talk" ~battle_ends:true ~log

let wanderer_tries = 60
let wanderer_watch_ms = 400

let try_dialog_once () =
  ignore (Effects.submit [ press_a () ]);
  Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
      Effects.await ~timeout_ms:wanderer_watch_ms Frlg_readers.Dialog.dialog_up)

let rec talk_wanderer_loop ~log n =
  if n <= 0 then
    Error
      (Pokemon_engine.Failure.cause "wanderer_not_found"
         "wandering NPC never stepped onto the faced tile")
  else
    match try_dialog_once () with
    | Effects.Holds _ ->
        Scene_readings.settle Talk ~label:"talk" ~battle_ends:true ~log
    | Effects.Timeout -> talk_wanderer_loop ~log (n - 1)

let talk_wanderer ~log () = talk_wanderer_loop ~log wanderer_tries

(* How long a found item's text box takes to show after the A, with room. *)
let item_text_ms = 2000

let pick_up ~log () =
  ignore (Effects.submit [ press_a () ]);
  let shown =
    Effects.with_probes Frlg_readers.Dialog.probes (fun () ->
        Effects.await ~timeout_ms:item_text_ms Frlg_readers.Dialog.dialog_up)
  in
  match shown with
  | Effects.Timeout ->
      Error
        (Pokemon_engine.Failure.cause "nothing_picked_up"
           "no text box after A: the item is not on the faced tile")
  | Holds _ ->
      Scene_readings.settle Talk ~label:"pick up" ~battle_ends:false ~log

(* A scene always returns to the overworld (including the old man's catching
   demo in Viridian, which shows a battle screen mid-scene); never stop on a
   battle screen, matching the fork's MASH (AutoStoryStepTable.cpp). *)
let scene ~log () =
  Scene_readings.settle Talk ~label:"scene" ~battle_ends:false
    ~ignore_battle:true ~log

let free_control_tries = 40
let free_control_start_cooldown_ms = 500
let free_control_b_cooldown_ms = 400
let free_control_late_ms = 250

let press_start_probe () =
  Wire.press ~hold_ms:a_hold_ms ~cooldown_ms:free_control_start_cooldown_ms
    [ Wire.Start ]

let press_b_probe () =
  Wire.press ~hold_ms:a_hold_ms ~cooldown_ms:free_control_b_cooldown_ms
    [ Wire.B ]

let start_menu_opened () =
  match
    Effects.race
      [ press_start_probe () ]
      ~stop:Frlg_readers.Start_menu.start_menu_open
  with
  | Effects.Stopped _ -> true
  | Effects.Finished _ -> (
      match
        Effects.await ~timeout_ms:free_control_late_ms
          Frlg_readers.Start_menu.start_menu_open
      with
      | Effects.Holds _ -> true
      | Effects.Timeout -> false)

let close_start_menu ~log () =
  log "Free control: Start menu opened; closing.";
  Menu_input.run (fun () ->
      Menu_input.close "the Start menu" Frlg_readers.Start_menu.start_menu_open)

let rec wait_free_control_loop ~log n =
  if n <= 0 then
    Error
      (Pokemon_engine.Failure.cause "no_free_control"
         "the Start menu did not open within the cutscene wait")
  else if
    Option.fold ~none:false ~some:Frlg_readers.Dialog.dialog_up
      (Effects.read ())
  then (
    ignore (Effects.submit [ press_b_probe () ]);
    wait_free_control_loop ~log (n - 1))
  else if start_menu_opened () then close_start_menu ~log ()
  else wait_free_control_loop ~log (n - 1)

let wait_free_control ~log () =
  Effects.with_probes
    (Frlg_readers.Start_menu.probes @ Frlg_readers.Dialog.probes) (fun () ->
      wait_free_control_loop ~log free_control_tries)

(* No screen ends the question but the question itself: the YES box's default
   is taken only by our deliberate A. *)
let never_past_question (_ : Effects.measurements) = false

(* In a scene the speaker's text is up already, and the A turns its page. The
   settle runs through whatever the answer starts, a battle included. *)
let answer ~log ~yes () =
  let code = "no_question" and what = "the Yes/No question" in
  Menu_input.run (fun () ->
      ignore (Effects.submit [ press_a () ]);
      if yes then Menu_input.answer_yes ~code ~taken:never_past_question what
      else Menu_input.answer_no ~code what;
      Menu_input.raise_error
        (Scene_readings.settle Talk ~label:"answer" ~battle_ends:true ~log))
