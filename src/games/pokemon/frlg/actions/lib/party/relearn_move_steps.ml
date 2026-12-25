open Frlg_readers
module M = Menu_input
module Text = Frlg_text
module List_screen = Relearner_list

let forget_list = Frlg_battle.Level_up_screens.forget_list
let list_shows m = Option.is_some (List_screen.row m)

let probes =
  List_screen.probes @ Summary_screen.probes @ Move_list_cursor.probes

(* Longer than a screen's fade and the capture's lag, so the screen an A opens
   is seen before the next A would go in. *)
let page_ms = 1500
let max_pages = 20

let shows screen =
  match Effects.read () with Some m -> screen m | None -> false

(* A while [on] shows, until [next] does. *)
let turn_pages ~on ~next what =
  let rec turn left =
    match Effects.await ~timeout_ms:page_ms next with
    | Holds _ -> ()
    | Timeout when left = 0 -> M.fail "relearner_stuck" (what ^ " did not show")
    | Timeout ->
        if shows on then M.press Wire.A;
        turn (left - 1)
  in
  turn max_pages

let never (_ : Effects.measurements) = false
let party_settle_ms = 800

let open_list slot () =
  M.start_talk ~code:"no_move_maniac" "the Move Maniac's words";
  M.answer_yes ~code:"no_relearn_offer" ~taken:never
    "his offer (it needs a Big Mushroom or two TinyMushrooms)";
  turn_pages ~on:Dialog.dialog_up ~next:Party_menu.party_menu
    "the party to choose from";
  ignore (Effects.submit [ Wire.Wait { wait_ms = party_settle_ms } ]);
  Party_actions.choose_slot slot;
  turn_pages ~on:Dialog.dialog_up ~next:list_shows "the list of moves"

(* The game's own name for its last line. *)
let cancel = "CANCEL"
let reread_ms = 200
let max_reads = 10

let read_shown_row row =
  let moves = Text_data.move_names () in
  match
    Text.Line_reading.read (Text_data.glyphs ())
      (Text.Relearner_lines.row row)
      (cancel :: List.map snd moves)
  with
  | Ok (Read { text; _ }) when text = cancel -> Relearn_move.Cancel
  | Ok (Read { text; _ }) -> (
      match List.find_opt (fun (_, name) -> name = text) moves with
      | Some (slug, _) -> Move slug
      | None -> Unread)
  | Ok (No_match _) | Error _ -> Unread

let read_arrow_line () =
  match Option.bind (Effects.read ()) List_screen.row with
  | Some row -> read_shown_row row
  | None -> Unread

(* The arrow and the rows are redrawn after a press: a line counts once two
   reads in a row agree. *)
let line_at_arrow ~log () =
  let rec settle previous reads =
    let line = read_arrow_line () in
    if line <> Relearn_move.Unread && Some line = previous then line
    else if reads >= max_reads then Relearn_move.Unread
    else (
      ignore (Effects.submit [ Wire.Wait { wait_ms = reread_ms } ]);
      settle (Some line) (reads + 1))
  in
  let line = settle None 1 in
  (match line with
  | Move slug -> log ("Relearn: the arrow is on " ^ slug ^ ".")
  | Cancel -> log "Relearn: the arrow is on CANCEL."
  | Unread -> log "Relearn: the arrow's line does not read.");
  line

let choose_line () =
  M.press Wire.A;
  turn_pages ~on:list_shows ~next:forget_list "the known moves to forget from"

let cursor_ms = 1500
let summary_settle_ms = 500
let relearner_back_ms = 5000

let await_cursor row =
  ignore
    (M.await_screen ~timeout_ms:cursor_ms ~code:"forget_cursor"
       (Printf.sprintf "the cursor on known move %d" (row + 1))
       (fun m -> Move_list_cursor.row m = Some row))

let field_text m = (not (list_shows m)) && Dialog.dialog_up m

(* His "learned" page takes A alone; the pages back in the room take B. *)
let forget_row ~log row =
  ignore (Effects.submit [ Wire.Wait { wait_ms = summary_settle_ms } ]);
  await_cursor 0;
  for next = 1 to row do
    M.taps Wire.Down 1;
    await_cursor next
  done;
  M.press Wire.A;
  ignore
    (M.await_screen ~timeout_ms:relearner_back_ms ~code:"relearner_stuck"
       "the relearner's screen after the choice" list_shows);
  turn_pages ~on:list_shows ~next:field_text "the mushroom handed over";
  M.settle_back ~label:"move maniac" ~log

let known_moves ~log slot () =
  let member =
    Party_summary.read_slot ~log
      ~read_level:(fun _ -> false)
      ~read_moves:(fun _ -> true)
      ~slot ()
  in
  Option.value member.moves ~default:[]

let live_game_steps ~log slot : Relearn_move.game_steps =
  {
    known_moves = known_moves ~log slot;
    open_list = open_list slot;
    line_at_arrow = line_at_arrow ~log;
    arrow_down = (fun () -> M.taps Wire.Down 1);
    choose_line;
    forget_row = forget_row ~log;
  }

let decode ~where args : (Relearn_move.request, string) result =
  let open Json_field in
  let* slot = Action_args.slot ~where "slot" args in
  let* move = string ~where "move" args in
  let* forget = string ~where "forget" args in
  Ok { Relearn_move.slot; move; forget }

let run ~log (req : Relearn_move.request) () =
  Effects.with_probes probes (fun () ->
      M.raise_error
        (Relearn_move.relearn (live_game_steps ~log req.slot) ~log req))

let relearn_move ~log (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Action_args.decode ~action:"relearn_move" decode args)
    (fun req -> M.run (run ~log req))

let handlers ~log = [ ("relearn_move", relearn_move ~log) ]
