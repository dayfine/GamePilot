module Move_type = Sv_rules.Move_type
open Battle_press

(* The swap, from the overworld: X, Left to the lead's card, Down to the
   member, A, Down to "Move" (the member's menu's second row: Summary, Move,
   ...), A; the game asks which Pokémon to swap with in a dialog box; Up to the
   lead, A. The two swap places and the cursor stays on the lead. *)

type game_steps = {
  read_moves : member:int -> (Wire.rgb option list, string) result;
  swap_with_lead : member:int -> (unit, string) result;
  log : string -> unit;
}

let ( let* ) = Result.bind
let party_size = 6
let fail fmt = Printf.ksprintf (fun s -> Error ("SV lead_with: " ^ s)) fmt

let shows moves slots =
  List.length slots >= List.length moves
  && List.for_all2
       (fun t icon ->
         Option.fold ~none:false ~some:(Sv_readers.Type_icon.shows t) icon)
       moves
       (List.filteri (fun i _ -> i < List.length moves) slots)

let names moves = String.concat ", " (List.map Move_type.name moves)

let rec find steps ~moves member =
  if member > party_size then
    fail "no party member's moves show %s." (names moves)
  else
    let* slots = steps.read_moves ~member in
    if shows moves slots then Ok member else find steps ~moves (member + 1)

(* Slots are read in turn until one shows [moves] (each type on the slot of
   its place, top first; slots past [moves] are not read). Slot 1: nothing to
   do. Any other: swapped with the lead, then slot 1's moves page read again,
   which must show [moves]. A slot past the party's end fails its read. *)
let run steps ~moves =
  let* member = find steps ~moves 1 in
  if member = 1 then (
    steps.log "SV lead_with: the lead already shows the moves.";
    Ok ())
  else (
    steps.log (Printf.sprintf "SV lead_with: party slot %d to the lead." member);
    let* () = steps.swap_with_lead ~member in
    let* slots = steps.read_moves ~member:1 in
    if shows moves slots then Ok ()
    else fail "after the swap the lead's moves do not show %s." (names moves))

(* Live steps. *)

let probes = Remember_moves.probes

type timings = {
  open_ms : int;  (** a screen's wait for its reader *)
  menu_ms : int;  (** after X, and after Left to the party *)
  small_menu_ms : int;  (** after A on the member *)
  list_step_ms : int;  (** after a Down or Up in a list *)
  back_ms : int;  (** after each B *)
  back_presses : int;
}

let timings =
  {
    open_ms = 3_000;
    menu_ms = 1_000;
    small_menu_ms = 800;
    list_step_ms = 320;
    back_ms = 1_000;
    back_presses = 8;
  }

let holds f () =
  match read_frame () with Some m when f m -> Some () | _ -> None

let wait_or what f =
  match wait_until ~timeout_ms:timings.open_ms (holds f) with
  | Some () -> Ok ()
  | None -> fail "%s" what

let rec press_times n button =
  if n > 0 then (
    press ~cooldown_ms:timings.list_step_ms button;
    press_times (n - 1) button)

let open_main_menu () =
  let* () = wait_or "not on the overworld." Sv_readers.Overworld.shown in
  press ~cooldown_ms:timings.menu_ms Wire.X;
  let* () =
    wait_or "the main menu did not open." Sv_readers.Menu_highlight.shown
  in
  press ~cooldown_ms:timings.menu_ms Wire.Left;
  wait_or "the main menu's cursor is not on the lead's card."
    Sv_readers.Menu_highlight.on_lead_card

let prompt_shows m =
  Sv_readers.Dialog_box.read m <> Sv_readers.Dialog_box.No_dialog

let swapped m = Sv_readers.Menu_highlight.on_lead_card m && not (prompt_shows m)

let leave () =
  let rec back n =
    if n > 0 && Option.is_none (holds Sv_readers.Overworld.shown ()) then (
      press ~cooldown_ms:timings.back_ms Wire.B;
      back (n - 1))
  in
  back timings.back_presses

let swap ~member =
  let* () = open_main_menu () in
  press_times (member - 1) Wire.Down;
  press ~cooldown_ms:timings.small_menu_ms Wire.A;
  press_times 1 Wire.Down;
  press ~cooldown_ms:settle_ms Wire.A;
  let* () = wait_or "no \"swap with which Pokemon?\" prompt." prompt_shows in
  press_times (member - 1) Wire.Up;
  press ~cooldown_ms:settle_ms Wire.A;
  wait_or "the swap did not end on the lead's card." swapped

let swap_with_lead ~member =
  let result = swap ~member in
  leave ();
  result

(* The main menu opens with its cursor where it was left, and the moves pages
   open from the lead's card: B from the summary back to the member's card,
   then Up to the lead's before leaving. *)
let back_to_lead_card ~member =
  press ~cooldown_ms:timings.back_ms Wire.B;
  press_times (member - 1) Wire.Up

(* The moves pages are opened as Remember_moves.live_game_steps opens them,
   left with B and Up to the lead's card (the menu opens where its cursor was
   left); the swap's presses 320 ms apart in the lists, 800 ms after the A that
   opens the member's menu, the prompt and the lead's card each waited for by
   their readers (3 s). *)
let live_game_steps ~log =
  let summary = Remember_moves.live_game_steps ~log in
  let read_moves ~member =
    let slots = summary.open_moves_page ~member in
    if Result.is_ok slots then back_to_lead_card ~member;
    summary.leave ();
    slots
  in
  { read_moves; swap_with_lead; log }
