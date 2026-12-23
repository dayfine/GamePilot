open Frlg_readers

exception Action_failed of Pokemon_engine.Failure.cause

let fail ?repeats code detail =
  raise (Action_failed (Pokemon_engine.Failure.cause ?repeats code detail))

let raise_error = function
  | Ok () -> ()
  | Error cause -> raise (Action_failed cause)

let probes =
  Scene_readings.probes @ Party_menu.probes @ Bag_screen.probes
  @ Money_box.probes

let run body =
  match Effects.with_probes probes body with
  | () -> Ok ()
  | exception Action_failed c -> Error c

let button_hold_ms = 160
let tap_hold_ms = 80
let tap_release_ms = 240
let screen_timeout_ms = 3000

let press ?(cooldown_ms = 0) button =
  ignore
    (Effects.submit
       [ Wire.press ~hold_ms:button_hold_ms ~cooldown_ms [ button ] ])

let hold ~hold_ms ~cooldown_ms button =
  Wire.press ~hold_ms ~cooldown_ms [ button ]

let taps button n =
  let tap = hold ~hold_ms:tap_hold_ms ~cooldown_ms:tap_release_ms button in
  if n > 0 then ignore (Effects.submit (List.init n (fun _ -> tap)))

let mash button ms = taps button (ms / (tap_hold_ms + tap_release_ms))

let moves ~from ~to_ =
  if to_ >= from then taps Wire.Down (to_ - from) else taps Wire.Up (from - to_)

let await_screen ?(timeout_ms = screen_timeout_ms) ~code what reader =
  match Effects.await ~timeout_ms reader with
  | Holds m -> m
  | Timeout -> fail code (what ^ " did not show")

let settle_back ~label ~log =
  raise_error (Scene_readings.settle Talk ~label ~battle_ends:false ~log)

let settle_closed ~label ~log =
  raise_error
    (Scene_readings.settle ~await_fade_in:true Menu_closed ~label
       ~battle_ends:false ~log)

module Fade_in = Frlg_overworld.Warp_fade_in

(* A menu's close: its fade out, the black, the dim spell, the steps up and
   the still spell after them take about 2 s (110 frames). *)
let fade_in_timeout_ms = 5000

let fade_in_over watch ~code what =
  let came_up m =
    Fade_in.watch_frame watch m;
    Fade_in.came_up watch
  in
  await_screen ~timeout_ms:fade_in_timeout_ms ~code what came_up

(* Every frame watched: a look alone reads the dim spell as the overworld and
   the steps up as a screen that moves. *)
let await_fade_in ~code what =
  ignore (fade_in_over (Fade_in.watch ()) ~code what)

(* The menus a party read goes through: none has a box or a fade the settle's
   look tells from the overworld. *)
let party_menus m =
  Party_menu.party_menu m
  || Option.is_some (Member_menu.cursor_row m)
  || Option.is_some (Summary_screen.page m)

(* Still for 0.5 s, not the talk's 5 s quiet: no text comes after a menu. *)
let settle_menu_closed ~label ~log () =
  Scene_readings.settle ~menu_open:party_menus ~await_fade_in:true Menu_closed
    ~label ~battle_ends:false ~log

let close_to_overworld ~label ~log =
  raise_error
    (Effects.with_probes
       (Member_menu.probes @ Summary_screen.probes)
       (settle_menu_closed ~label ~log))

let max_pages = 8
let question m = Option.is_some (Dialog.yes_no_cursor m)

(* We see the box within a frame, the fork's 300 ms poll later; an A 3 ms
   after the box was lost (mGBA), 118 ms after was taken. *)
let question_input_ms = 300
let answer_cooldown_ms = 800

let answer_yes_to m =
  if Dialog.yes_no_cursor m = Some false then taps Wire.Up 1;
  ignore (Effects.submit [ Wire.Wait { wait_ms = question_input_ms } ]);
  press ~cooldown_ms:answer_cooldown_ms Wire.A

let page_press_ms = 600

(* A script's button wait (pret's msgbox, waitbuttonpress) shows no arrow: a
   box held still this long with no arrow is a page to turn. *)
let arrowless_page_ms = 2000

(* A speaker may walk off between pages with no box up (Celio to his machine
   in pret's GiveCelioRuby): this many waits of [arrowless_page_ms]. *)
let scene_gap_waits = 5

(* One look, one move: Screen_state.Choice_talk on the FRLG readers. *)
let choice_reading ~taken m : Screen_state.Choice_talk.reading =
  { choice = question m; page = Dialog.advance_arrow m; past_choice = taken m }

let arrowless_box () =
  match Effects.read () with
  | Some m -> Dialog.dialog_up m && not (question m)
  | None -> false

(* The next screen to act on: [Some m] once the move is not [Wait], [None] for
   a still box with no arrow (a page all the same). *)
let rec next_screen ~code what ready waits =
  match Effects.await ~timeout_ms:arrowless_page_ms ready with
  | Holds m -> Some m
  | Timeout when arrowless_box () -> None
  | Timeout when waits < scene_gap_waits ->
      next_screen ~code what ready (waits + 1)
  | Timeout -> fail code (what ^ " did not show")

let turn_page page ~code what =
  if page > max_pages then fail code (what ^ " did not show")
  else press ~cooldown_ms:page_press_ms Wire.A

(* The last page's A can land on the Yes/No box as it draws (red text reads as
   the arrow while it prints; console frames lag 160-335 ms), so the question
   is never seen: YES is the default, so [taken] means YES. *)
let rec answer_yes_from page ~code ~taken what =
  let move m =
    Screen_state.Choice_talk.move ~pressed:(page > 1) (choice_reading ~taken m)
  in
  let next () =
    turn_page page ~code what;
    answer_yes_from (page + 1) ~code ~taken what
  in
  match next_screen ~code what (fun m -> move m <> Wait) 0 with
  | None -> next ()
  | Some m -> (
      match move m with
      | Pick -> answer_yes_to m
      | Answered | Wait -> ()
      | Next_page -> next ())

let answer_yes ~code ~taken what =
  Effects.with_probes Dialog.yes_no_probes (fun () ->
      answer_yes_from 1 ~code ~taken what)

(* B turns a page as A does, and B on the Yes/No box is NO: a B that lands on
   the box as it draws answers NO too, so no stray YES is taken. *)
let rec answer_no_from page ~code what =
  let ready m = question m || Dialog.advance_arrow m in
  match Effects.await ~timeout_ms:arrowless_page_ms ready with
  | Holds m when question m ->
      ignore (Effects.submit [ Wire.Wait { wait_ms = question_input_ms } ]);
      press ~cooldown_ms:answer_cooldown_ms Wire.B
  | (Holds _ | Timeout) when page <= max_pages ->
      press ~cooldown_ms:page_press_ms Wire.B;
      answer_no_from (page + 1) ~code what
  | Holds _ | Timeout -> fail code (what ^ " did not show")

let answer_no ~code what =
  Effects.with_probes Dialog.yes_no_probes (fun () ->
      answer_no_from 1 ~code what)

let answer_if_asked ~timeout_ms () =
  match Effects.await ~timeout_ms question with
  | Holds m ->
      answer_yes_to m;
      true
  | Timeout -> false

let answer_yes_if_asked ~timeout_ms =
  Effects.with_probes Dialog.yes_no_probes (answer_if_asked ~timeout_ms)

let default_max_presses = 45

let press_until ?(max_presses = default_max_presses) ~code what button
    ~cooldown_ms reader =
  let presses =
    List.init max_presses (fun _ ->
        Wire.press ~hold_ms:button_hold_ms ~cooldown_ms [ button ])
  in
  let holds = match Effects.read () with Some m -> reader m | None -> false in
  if not holds then
    match Effects.race presses ~stop:reader with
    | Stopped _ -> ()
    | Finished _ -> fail code (what ^ " did not show")

(* pret drops an A in the frames after a menu closes; a box shows within the
   wait, 335 ms of capture lag included, so a second A turns no page unseen. *)
type talk_start = { presses : int; press_ms : int }

let talk_start = { presses = 3; press_ms = 1200 }

let start_talk ~code what =
  press_until ~max_presses:talk_start.presses ~code what Wire.A
    ~cooldown_ms:talk_start.press_ms Dialog.dialog_up

let dpad : Grid_geometry.Direction.t -> Wire.button = function
  | North -> Up
  | South -> Down
  | East -> Right
  | West -> Left

let close_press_ms = 500

let close what reader =
  press_until ~code:"not_closed" (what ^ " closed") Wire.B
    ~cooldown_ms:close_press_ms (fun m -> not (reader m))

(* The editor, the party and the bag: each closes through a fade of its own. *)
let max_faded_closes = 3
let fade_start_ms = 1000

let open_now reader =
  match Effects.read () with Some m -> reader m | None -> false

(* Whether a fade shows within fade_start_ms, [watch] fed every frame. *)
let fade_starts watch =
  let started m =
    Fade_in.watch_frame watch m;
    Fade_in.fading watch || Fade_in.came_up watch
  in
  match Effects.await ~timeout_ms:fade_start_ms started with
  | Holds _ -> true
  | Timeout -> false

(* When the reader did not hold and no fade starts, the caller's settle goes
   on: a switched held item's message hides the party's prompt, so that close
   is still the talk settle's B. *)
let rec close_faded_from closes what reader =
  let opened = open_now reader in
  close what reader;
  let watch = Fade_in.watch () in
  if opened || fade_starts watch then
    let m =
      fade_in_over watch ~code:"not_closed" ("the screen after " ^ what)
    in
    if reader m then
      if closes >= max_faded_closes then
        fail "not_closed" (what ^ " did not close")
      else close_faded_from (closes + 1) what reader

let close_through_fades what reader = close_faded_from 1 what reader
