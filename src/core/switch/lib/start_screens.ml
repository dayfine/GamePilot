module H = Home_screen

type t =
  | Black
  | Home_again
  | User_select_shown
  | Online_check
  | System_error
  | Close_question

let probes ~picture =
  Check_online.probes ~picture
  @ System_error_dialog.probes ~picture
  @ Close_game_popup.probes ~picture

let dialog m = Check_online.shown m || System_error_dialog.shown m
let when_shown shown m = if shown m then Some () else None

(* A dimmed HOME counts as HOME, as Game_entry's screens do. *)
let home m =
  match H.read m with
  | H.Home _ | Home_dimmed -> not (dialog m)
  | User_select | Elsewhere -> false

let user_select m = H.read m = User_select

(* How long each screen must hold before the fork's watchers count it:
   HomeMenuWatcher's 2 s, the others' 250 ms. *)
type holds = { watcher_ms : float; home_again_ms : float }

let holds = { watcher_ms = 250.; home_again_ms = 2000. }

let watch ~black =
  let after = Screen_graph.Held_screen.held in
  let watchers =
    [
      (black, Black);
      (after holds.home_again_ms (when_shown home), Home_again);
      (after holds.watcher_ms (when_shown user_select), User_select_shown);
      (after holds.watcher_ms (when_shown Check_online.shown), Online_check);
      ( after holds.watcher_ms (when_shown System_error_dialog.shown),
        System_error );
      ( after holds.watcher_ms (when_shown Close_game_popup.shown),
        Close_question );
    ]
  in
  fun m ->
    List.find_map Fun.id
      (List.map (fun (w, seen) -> Option.map (fun () -> seen) (w m)) watchers)
