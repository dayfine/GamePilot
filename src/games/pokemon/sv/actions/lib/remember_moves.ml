module Move = Sv_rules.Remember_move
module Move_type = Sv_rules.Move_type
open Battle_press

type after_yes = Learned of Wire.rgb option list | Asks_to_forget

type game_steps = {
  open_moves_page : member:int -> (Wire.rgb option list, string) result;
  open_remember_list : unit -> (unit, string) result;
  point_at_row : row:int -> (Wire.rgb option, string) result;
  remember : unit -> (after_yes, string) result;
  point_at_slot : slot:int -> (Wire.rgb option, string) result;
  forget : unit -> (Wire.rgb option list, string) result;
  leave : unit -> unit;
  log : string -> unit;
}

let ( let* ) = Result.bind
let move_slots = 4
let fail fmt = Printf.ksprintf (fun s -> Error ("SV remember_moves: " ^ s)) fmt

let colour_text = function
  | None -> "no icon"
  | Some (c : Wire.rgb) ->
      Printf.sprintf "an icon (%.0f, %.0f, %.0f)" c.r c.g c.b

let shows t icon =
  Option.fold ~none:false ~some:(Sv_readers.Type_icon.shows t) icon

let check_icon ~what (move : Move.t) icon =
  if shows move.move_type icon then Ok ()
  else
    fail "%s shows %s, not %s." what (colour_text icon)
      (Move_type.name move.move_type)

let check_slot (move : Move.t) slots slot =
  check_icon
    ~what:(Printf.sprintf "move slot %d" slot)
    move
    (Option.join (List.nth_opt slots (slot - 1)))

let known slots = List.length (List.filter Option.is_some slots)

(* No forget_slot on four known moves fails before anything opens. *)
let check_room (move : Move.t) slots =
  match (move.forget_slot, known slots) with
  | None, n when n >= move_slots ->
      fail "the member knows %d moves: %s needs a forget_slot." n
        (Move.to_string move)
  | _ -> Ok ()

let unused_slot steps = function
  | Some slot ->
      steps.log
        (Printf.sprintf "SV remember_moves: a free slot: forget_slot %d unused."
           slot)
  | None -> ()

let learn steps (move : Move.t) slots =
  let* after = steps.remember () in
  match (after, move.forget_slot) with
  | Learned now, slot when known slots < move_slots ->
      unused_slot steps slot;
      Result.map (fun () -> now) (check_slot move now (known slots + 1))
  | Asks_to_forget, Some slot ->
      let* _ = steps.point_at_slot ~slot in
      let* now = steps.forget () in
      Result.map (fun () -> now) (check_slot move now slot)
  | Learned _, _ -> fail "the game took a slot the member does not have."
  | Asks_to_forget, None -> fail "the game asks for a move to forget."

let max_scan_rows = 40 (* the list wraps: more rows repeat *)

(* From row 0, one Down at a time, to the first row of the move's type. *)
let rec scan_from steps (move : Move.t) row =
  let type_name = Move_type.name move.move_type in
  if row >= max_scan_rows then
    fail "no %s row in the remember list's first %d rows." type_name
      max_scan_rows
  else
    let* icon = steps.point_at_row ~row:(Int.min row 1) in
    if not (shows move.move_type icon) then scan_from steps move (row + 1)
    else
      Ok
        (steps.log
           (Printf.sprintf "SV remember_moves: row %d shows %s." row type_name))

let point_at_move steps (move : Move.t) =
  match move.row with
  | Some row ->
      let* icon = steps.point_at_row ~row in
      check_icon ~what:(Printf.sprintf "row %d" row) move icon
  | None -> scan_from steps move 0

let remember_one steps slots (move : Move.t) =
  steps.log ("SV remember_moves: " ^ Move.to_string move);
  let* () = check_room move slots in
  let* () = steps.open_remember_list () in
  let* () = point_at_move steps move in
  learn steps move slots

let rec remember_all steps slots = function
  | [] -> Ok ()
  | move :: rest ->
      let* slots = remember_one steps slots move in
      remember_all steps slots rest

let run steps ~member ~moves =
  let result =
    let* slots = steps.open_moves_page ~member in
    remember_all steps slots moves
  in
  steps.leave ();
  result

(* Live steps. *)

let probes ~picture =
  let open Sv_readers in
  Overworld.probes ~picture
  @ Menu_highlight.probes ~picture
  @ Summary_moves.probes ~picture
  @ Move_list.probes ~picture @ Dialog_box.probes ~picture
  @ Yes_no.probes ~picture

type timings = {
  open_ms : int;  (** a screen's wait for its reader *)
  menu_ms : int;  (** after X *)
  small_menu_ms : int;  (** after A on the member *)
  summary_ms : int;  (** after A on "Summary", the fork's 5 s *)
  page_ms : int;  (** after Right, the fork's 1 s *)
  list_step_ms : int;  (** after a Down in a list *)
  blind_a_ms : int;  (** a box read as printing this long gets A *)
  messages_ms : int;  (** the messages' wait for the next screen *)
  back_ms : int;  (** after each B *)
  back_presses : int;
}

let timings =
  {
    open_ms = 3_000;
    menu_ms = 1_000;
    small_menu_ms = 800;
    summary_ms = 5_000;
    page_ms = 1_000;
    list_step_ms = 320;
    blind_a_ms = 2_500;
    messages_ms = 20_000;
    back_ms = 1_000;
    back_presses = 8;
  }

let read_with f = Option.bind (read_frame ()) f
let wait_for f = wait_until ~timeout_ms:timings.open_ms (fun () -> read_with f)
let when_true f m = if f m then Some () else None
let no_dialog m = Sv_readers.Dialog_box.read m = Sv_readers.Dialog_box.No_dialog
let moves_page m = if no_dialog m then Sv_readers.Summary_moves.read m else None

let move_list kind m =
  match Sv_readers.Move_list.read m with
  | Some l when l.kind = kind && no_dialog m -> Some l
  | Some _ | None -> None

let rec press_times n button ~cooldown_ms =
  if n > 0 then (
    press ~cooldown_ms button;
    press_times (n - 1) button ~cooldown_ms)

let or_fail what = function Some v -> Ok v | None -> fail "%s" what

let open_main_menu () =
  let* () =
    or_fail "not on the overworld."
      (wait_for (when_true Sv_readers.Overworld.shown))
  in
  press ~cooldown_ms:timings.menu_ms Wire.X;
  let* () =
    or_fail "the main menu did not open."
      (wait_for (when_true Sv_readers.Menu_highlight.shown))
  in
  press ~cooldown_ms:timings.menu_ms Wire.Left;
  or_fail "the main menu's cursor is not on the lead's card."
    (wait_for (when_true Sv_readers.Menu_highlight.on_lead_card))

let open_moves_page ~member =
  let* () = open_main_menu () in
  press_times (member - 1) Wire.Down ~cooldown_ms:timings.list_step_ms;
  press ~cooldown_ms:timings.small_menu_ms Wire.A;
  press ~cooldown_ms:timings.summary_ms Wire.A;
  press ~cooldown_ms:timings.page_ms Wire.Right;
  or_fail "the summary's moves page did not open." (wait_for moves_page)

let open_remember_list () =
  press ~cooldown_ms:timings.small_menu_ms Wire.A;
  press ~cooldown_ms:settle_ms Wire.A;
  let* list =
    or_fail "the remember list did not open."
      (wait_for (move_list Sv_readers.Move_list.Remember_list))
  in
  if list.cursor = 0 then Ok ()
  else fail "the remember list opened with its cursor on row %d." list.cursor

let point_at_row ~row =
  press_times row Wire.Down ~cooldown_ms:timings.list_step_ms;
  wait_ms settle_ms;
  let* list =
    or_fail "the remember list is gone."
      (wait_for (move_list Sv_readers.Move_list.Remember_list))
  in
  Ok list.cursor_icon

let answer_yes what =
  press ~cooldown_ms:settle_ms Wire.A;
  let on_yes m = Sv_readers.Yes_no.read m = Sv_readers.Yes_no.On_yes in
  let* () = or_fail ("no Yes/No " ^ what ^ ".") (wait_for (when_true on_yes)) in
  press ~cooldown_ms:settle_ms Wire.A;
  Ok ()

(* What a wait through the messages does with one frame: done, A pressed,
   or nothing yet. A box read as printing for [blind_a_ms] gets A too. *)
let message_step screen ~printing_since m =
  match (screen m, Sv_readers.Dialog_box.read m) with
  | Some v, _ -> `Done v
  | None, Finished -> `Press
  | None, Printing -> (
      match printing_since with
      | Some since when now_ms () - since >= timings.blind_a_ms -> `Press
      | Some since -> `Wait (Some since)
      | None -> `Wait (Some (now_ms ())))
  | None, No_dialog -> `Wait None

(* A through the message boxes until [screen] reads with no box. *)
let through_messages screen =
  let deadline = now_ms () + timings.messages_ms in
  let rec loop printing_since =
    if now_ms () >= deadline then None
    else
      match
        Option.map (message_step screen ~printing_since) (read_frame ())
      with
      | Some (`Done v) -> Some v
      | Some `Press ->
          press ~cooldown_ms:settle_ms Wire.A;
          loop None
      | Some (`Wait since) ->
          wait_ms poll_ms;
          loop since
      | None -> loop printing_since
  in
  loop None

let after_yes m =
  match moves_page m with
  | Some slots -> Some (Learned slots)
  | None ->
      Option.map
        (fun _ -> Asks_to_forget)
        (move_list Sv_readers.Move_list.Forget_list m)

let remember () =
  let* () = answer_yes "after the row" in
  or_fail "no moves page or forget list after the Yes."
    (through_messages after_yes)

let point_at_slot ~slot =
  press_times (slot - 1) Wire.Down ~cooldown_ms:timings.list_step_ms;
  wait_ms settle_ms;
  match wait_for (move_list Sv_readers.Move_list.Forget_list) with
  | Some list when list.cursor = slot - 1 -> Ok list.cursor_icon
  | Some list ->
      fail "the forget list's cursor is on slot %d, not %d." (list.cursor + 1)
        slot
  | None -> fail "the forget list is gone."

let forget () =
  let* () = answer_yes "after the slot to forget" in
  or_fail "no moves page after forgetting." (through_messages moves_page)

let leave () =
  let rec back n =
    if
      n > 0
      && not (Option.is_some (read_with (when_true Sv_readers.Overworld.shown)))
    then (
      press ~cooldown_ms:timings.back_ms Wire.B;
      back (n - 1))
  in
  back timings.back_presses

let live_game_steps ~log =
  {
    open_moves_page;
    open_remember_list;
    point_at_row;
    remember;
    point_at_slot;
    forget;
    leave;
    log;
  }
