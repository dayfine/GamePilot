open Frlg_readers
module M = Menu_input
module Level_up = Pokemon_battle.Level_up
module Level_up_screens = Frlg_battle.Level_up_screens

let candy = "rare-candy"
let use_row = 0
let probes = Party_dialogs.probes @ Level_up_screens.probes @ Dialog.probes
let known_moves = 4
let look_ms = 250
let still_ms = 1500
let page_press_ms = 600
let next_timeout_ms = 20_000
let list_timeout_ms = 8000
let question_ms = 8000
let evolution_hold_ms = 12_000
let evolution_timeout_ms = 30_000

(* The bag back, its pocket's arrows shown, which the C++ does not read: the
   item-use animation that runs before a level-up (pokefirered
   src/party_menu.c) fades in through a frame of one dim colour, where the
   bag's boxes pass by their hue alone (mGBA, dex collection 04, Pidgey's first
   candy). *)
let in_bag m =
  Bag_screen.bag_open m
  && Bag_screen.pocket m <> None
  && not (Bag_screen.item_menu m)

let party_menu : Level_up_screens.context =
  {
    stats = Party_dialogs.level_up_box;
    question = Party_dialogs.move_learn_box;
    back = in_bag;
  }

let forget_list = Level_up_screens.forget_list
let question = Level_up_screens.question party_menu
let classify = Level_up_screens.classify party_menu
let arrow m = Dialog.advance_arrow m || Battle_text_arrow.advance_arrow m

(* The bag with an item's menu (USE, GIVE, TOSS, CANCEL) open over it: an A
   meant for the stats window that landed after it closed, on RARE CANDY (a
   stale frame still showed the window). The C++ mashes B there and never opens it. Its "RARE CANDY is
   selected." box is a text box: left to the quiet A below, it would take
   USE. *)
let stray_item_menu m = Bag_screen.item_menu m
let watched m = classify m <> None || arrow m || stray_item_menu m
let press_a () = M.press ~cooldown_ms:page_press_ms Wire.A

type party_choose_timing = { input_ms : int; press_ms : int; max_presses : int }

let party_choose = { input_ms = 500; press_ms = 600; max_presses = 5 }

(* On "Use on which POKéMON?" the blue CANCEL button covers the right edge of
   Dialog.dialog_up; once A is taken, the full-width white dialog box (or the
   stats/bag/evolution) appears. Waiting [party_choose.input_ms] and retrying A
   avoids an A dropped during the fade-in from Bag to Party. *)
let candy_taken m =
  Dialog.dialog_up m || classify m <> None || not (Party_menu.party_menu m)

(* The menu steps below fail by raising Menu_input.Action_failed (main's
   contract); each is run through Menu_step.result, which turns that into a
   Result, until main's steps are converted in their own PR. *)
let choose_party_slot ~slot () =
  ignore
    (M.await_screen ~code:"no_party" "the party to use it on"
       Party_menu.party_menu);
  ignore (Effects.submit [ Wire.Wait { wait_ms = party_choose.input_ms } ]);
  Menu_cursor.move_to ~code:"no_party" Menu_cursor.party slot;
  M.press_until ~max_presses:party_choose.max_presses ~code:"no_party"
    "the item used on the member" Wire.A ~cooldown_ms:party_choose.press_ms
    candy_taken

let closed_without_candy ~log () =
  M.close_through_fades "the bag" Bag_screen.bag_open;
  M.settle_back ~label:"no rare candy" ~log

let open_bag ~log () : (Rare_candy.opened, Pokemon_engine.Failure.cause) result
    =
  match Menu_step.result (fun () -> Bag_items.open_to_item candy) with
  | Ok () -> Ok Rare_candy.Opened
  | Error { Pokemon_engine.Failure.code = "not_in_bag"; _ } ->
      Result.map
        (fun () -> Rare_candy.No_candy)
        (Menu_step.result (closed_without_candy ~log))
  | Error c -> Ok (Not_opened (Pokemon_engine.Failure.cause_to_string c))

let use_candy ~slot : (Rare_candy.opened, Pokemon_engine.Failure.cause) result =
  match Menu_step.result (fun () -> Bag_items.use_selected candy use_row) with
  | Ok () ->
      Result.map
        (fun () -> Rare_candy.Opened)
        (Menu_step.result (choose_party_slot ~slot))
  | Error { Pokemon_engine.Failure.code = "not_in_bag"; _ } ->
      Ok Rare_candy.No_candy
  | Error c -> Ok (Not_opened (Pokemon_engine.Failure.cause_to_string c))

(* A message with no arrow ("... was elevated to Lv. 51.", "... learned
   ...!") waits for A once printed. A is pressed only after it has shown
   [still_ms] with no box: the last page of "Should a move be deleted ...?"
   has no arrow either, and an A as its YES/NO box draws would take YES. *)
let timed_out started = Effects.now () -. started > float_of_int next_timeout_ms

(* Where a quiet look has seen the same text box since, if it has. *)
let still_since m ~quiet_since =
  if not (Dialog.dialog_up m) then None
  else Some (Option.value quiet_since ~default:(Effects.now ()))

let shows ~timeout_ms pred =
  match Effects.await ~timeout_ms pred with
  | Effects.Holds _ -> true
  | Timeout -> false

(* B closes the item menu, back to the bag where the candy's screens end. *)
let item_menu_taps = 3
let item_menu_closed_ms = 1500

let rec close_item_menu taps =
  M.press ~cooldown_ms:page_press_ms Wire.B;
  if shows ~timeout_ms:item_menu_closed_ms in_bag then Level_up.Back
  else if taps > 1 then close_item_menu (taps - 1)
  else Level_up.Timed_out

let rec next_look ~started ~quiet_since =
  if timed_out started then Level_up.Timed_out
  else
    match Effects.await ~timeout_ms:look_ms watched with
    | Holds m -> on_look m ~started
    | Timeout -> quiet ~started ~quiet_since

and on_look m ~started =
  match classify m with
  | Some look -> look
  | None when stray_item_menu m -> close_item_menu item_menu_taps
  | None ->
      press_a ();
      next_look ~started ~quiet_since:None

and quiet ~started ~quiet_since =
  match Option.bind (Effects.read ()) (still_since ~quiet_since) with
  | Some since when Effects.now () -. since > float_of_int still_ms ->
      press_a ();
      next_look ~started ~quiet_since:None
  | since -> next_look ~started ~quiet_since:since

(* Page 1, page 2, then the window closes: A while it shows, at most one per
   page and one lost. *)
let stats_presses = 3

let rec through_stats presses =
  if presses > 0 && shows ~timeout_ms:look_ms Party_dialogs.level_up_box then (
    press_a ();
    through_stats (presses - 1))
  else
    (* Until the window is gone, so a late frame of it is not read as another
       level. *)
    ignore
      (shows ~timeout_ms:still_ms (fun m -> not (Party_dialogs.level_up_box m)))

let next () =
  match next_look ~started:(Effects.now ()) ~quiet_since:None with
  | Stats who ->
      through_stats stats_presses;
      Level_up.Stats who
  | look -> look

let rec open_list_until ~deadline ~quiet_since =
  if Effects.now () > deadline then false
  else
    match
      Effects.await ~timeout_ms:look_ms (fun m -> forget_list m || arrow m)
    with
    | Holds m when forget_list m -> true
    | Holds _ ->
        press_a ();
        open_list_until ~deadline ~quiet_since:None
    | Timeout -> open_list_quiet ~deadline ~quiet_since

and open_list_quiet ~deadline ~quiet_since =
  match Option.bind (Effects.read ()) (still_since ~quiet_since) with
  | Some since when Effects.now () -. since > float_of_int still_ms ->
      press_a ();
      open_list_until ~deadline ~quiet_since:None
  | since -> open_list_until ~deadline ~quiet_since:since

(* YES (the box's cursor starts there); the party then prints "Which move
   should be forgotten?" (with no advance arrow on the party menu!) and waits
   for A, while the evolution scene fades to the list at once. *)
let open_list () =
  M.press ~cooldown_ms:page_press_ms Wire.A;
  open_list_until
    ~deadline:(Effects.now () +. float_of_int list_timeout_ms)
    ~quiet_since:None

let read_list () : Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init known_moves Summary_moves.read_row;
  }

(* After the A that answers, the next look must not find the same screen
   still fading out: the list, or the box, has to go first. *)
let gone ~timeout_ms pred = shows ~timeout_ms (fun m -> not (pred m))

let forget row =
  M.taps Wire.Down row;
  if
    shows ~timeout_ms:M.screen_timeout_ms (fun m ->
        Move_list_cursor.row m = Some row)
  then (
    M.press ~cooldown_ms:page_press_ms Wire.A;
    gone ~timeout_ms:list_timeout_ms forget_list)
  else false

(* "Stop trying to teach ...?" after a NO or a list left: its box goes, comes
   back, and YES (A, where its cursor starts) stops. *)
let stop_teaching () =
  ignore (gone ~timeout_ms:M.screen_timeout_ms question);
  if shows ~timeout_ms:question_ms question then (
    M.press ~cooldown_ms:page_press_ms Wire.A;
    gone ~timeout_ms:M.screen_timeout_ms question)
  else false

(* B on the list only leaves it; a B it does not take (Battle_steps'
   leave_list, mGBA, mg-04 testing 14) is tapped again. *)
let leave_taps = 3
let list_left_ms = 1500

let rec leave_list_after taps =
  M.press Wire.B;
  if shows ~timeout_ms:list_left_ms (fun m -> not (forget_list m)) then
    stop_teaching ()
  else taps > 1 && leave_list_after (taps - 1)

let leave_list () = leave_list_after leave_taps

let decline () =
  M.press ~cooldown_ms:page_press_ms Wire.B;
  stop_teaching ()

let not_evolving m = not (Evolution_screen.evolution_shows m)

(* The scene goes on while a question, the list or a page with its arrow
   shows; anything else (its fade out, the bag) ends it. *)
let scene_goes_on m = question m || forget_list m || arrow m

(* The game stops an evolution while B alone is held as the sprites cycle
   ([gMain.heldKeys == B_BUTTON]): held from the scene's first look. *)
let evolution ~cancel : Level_up.scene =
  if cancel then
    ignore
      (Effects.submit
         [ M.hold ~hold_ms:evolution_hold_ms ~cooldown_ms:0 Wire.B ]);
  match Effects.await ~timeout_ms:evolution_timeout_ms not_evolving with
  | Holds m when scene_goes_on m -> Continues
  | Holds _ | Timeout -> Ended

(* Through its fade: no B while the overworld's fade-in is still coming up. *)
let close_bag ~log () =
  Menu_step.result (fun () ->
      M.close_through_fades "the bag" Bag_screen.bag_open;
      M.settle_back ~label:"rare candy" ~log)

let party_menu_game_steps ~log : Level_up.game_steps =
  { next; open_list; read_list; forget; leave_list; decline; evolution; log }

let make ~log : Rare_candy.game_steps =
  {
    open_bag = open_bag ~log;
    use_candy;
    level_up = party_menu_game_steps ~log;
    close_bag = close_bag ~log;
    log;
  }
