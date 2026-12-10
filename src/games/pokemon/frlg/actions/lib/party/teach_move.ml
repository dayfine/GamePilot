open Frlg_readers
module M = Menu_input
module Failure = Pokemon_engine.Failure

let never _ = false
let prompt_wait_ms = 500
let party_settle_ms = 800
let advance_timeout_ms = 10_000.
let advance_poll_ms = 800
let advance_gap_ms = 300
let tutor_hold_ms = 160
let tm_confirm_hold_ms = 120
let tm_scroll_hold_ms = 80
let tm_scroll_gap_ms = 220
let forget_step_gap_ms = 250
let max_tm_scrolls = 60

let advance_until ~code desc pred =
  let deadline = Effects.now () +. advance_timeout_ms in
  let rec loop () =
    match Effects.await ~timeout_ms:advance_poll_ms pred with
    | Effects.Holds _ -> ()
    | Effects.Timeout ->
        if Effects.now () > deadline then M.fail code (desc ^ " did not show")
        else (
          M.press ~cooldown_ms:advance_gap_ms Wire.A;
          loop ())
  in
  loop ()

let open_tutor ~log () =
  log "Teach: talking to move tutor.";
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:tutor_hold_ms ~cooldown_ms:prompt_wait_ms
           [ Wire.A ];
       ]);
  M.answer_yes ~code:"no_tutor_offer" ~taken:never "the tutor's offer";
  ignore (Effects.submit [ Wire.Wait { wait_ms = prompt_wait_ms } ]);
  M.answer_yes ~code:"no_tutor_confirm" ~taken:Party_menu.party_menu
    "the tutor's once-only confirmation";
  (* Advance "All right! Which POKéMON wants to learn it?" into the party. *)
  advance_until ~code:"no_party" "the party for move tutor"
    Party_menu.party_menu

let tm_moves =
  lazy
    (match Repo_io.Repo_files.require Frlg_text.Data_files.tm_hm_moves_eng with
    | Ok path -> Frlg_text.Tm_moves.names (Frlg_text.Tm_moves.load path)
    | Error _ -> [])

let slug_of_display s =
  String.lowercase_ascii s |> String.map (fun c -> if c = ' ' then '-' else c)

let read_tm_line line =
  let names = Lazy.force tm_moves in
  match
    Frlg_text.Line_reading.read ~ink:Frlg_text.Line_reading.ink
      (Text_data.glyphs ()) line names
  with
  | Ok (Frlg_text.Line_reading.Read { text; _ }) -> Some (slug_of_display text)
  | Ok (Frlg_text.Line_reading.No_match _) | Error _ -> None

type hm_box = { left : int; indent : int; width : int }

let hm_case_box = { left = 124; indent = 4; width = 80 }

let hm_case_row row =
  {
    (Frlg_text.Text_lines.tm_case_row row) with
    id = Printf.sprintf "hm_case.%d" row;
    left = hm_case_box.left;
    indent = hm_case_box.indent;
    width = hm_case_box.width;
  }

let read_tm_row row =
  match read_tm_line (Frlg_text.Text_lines.tm_case_row row) with
  | Some _ as hit -> hit
  | None -> read_tm_line (hm_case_row row)

let tm_case_rows = 5

let confirm_tm_row () =
  let press_a =
    Wire.press ~hold_ms:tm_confirm_hold_ms ~cooldown_ms:prompt_wait_ms
      [ Wire.A ]
  in
  ignore (Effects.submit [ press_a; press_a ])

let scroll_tm_down () =
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:tm_scroll_hold_ms ~cooldown_ms:tm_scroll_gap_ms
           [ Wire.Down ];
       ])

let tm_reset_ups = 16

let reset_tm_to_top () =
  let up =
    Wire.press ~hold_ms:tm_scroll_hold_ms ~cooldown_ms:tm_scroll_gap_ms
      [ Wire.Up ]
  in
  ignore (Effects.submit (List.init tm_reset_ups (fun _ -> up)))

let find_in_tm_case ~log move =
  reset_tm_to_top ();
  let target = String.lowercase_ascii move in
  let rec scan steps cursor prev_shown =
    if steps > max_tm_scrolls then
      M.fail "tm_not_found" ("TM/HM for " ^ move ^ " not found in TM Case")
    else
      let shown = List.init tm_case_rows read_tm_row in
      let cursor =
        match prev_shown with
        | Some prev when prev <> shown -> cursor
        | Some _ -> min (tm_case_rows - 1) (cursor + 1)
        | None -> cursor
      in
      if List.nth shown cursor = Some target then (
        log (Printf.sprintf "Teach: found %s on TM Case row %d." move cursor);
        confirm_tm_row ())
      else (
        scroll_tm_down ();
        scan (steps + 1) cursor (Some shown))
  in
  scan 0 0 None

let open_tm_case ~log move =
  log ("Teach: opening TM Case for " ^ move ^ ".");
  Bag_items.item_action "tm-case" 0;
  ignore (Effects.submit [ Wire.Wait { wait_ms = 1200 } ]);
  find_in_tm_case ~log move;
  ignore
    (M.await_screen ~code:"no_party" "the party for TM/HM" Party_menu.party_menu)

let forget_move_row ~log row =
  log (Printf.sprintf "Teach: answering YES to forget row %d." row);
  Effects.with_probes (Summary_screen.probes @ Move_list_cursor.probes)
    (fun () ->
      M.answer_yes ~code:"no_forget_prompt"
        ~taken:Frlg_battle.Level_up_screens.forget_list
        "the delete-a-move prompt";
      advance_until ~code:"no_forget_list" "the move forget list"
        Frlg_battle.Level_up_screens.forget_list;
      ignore (Effects.submit [ Wire.Wait { wait_ms = prompt_wait_ms } ]);
      for _ = 1 to row do
        M.press ~cooldown_ms:forget_step_gap_ms Wire.Down
      done;
      M.press ~cooldown_ms:prompt_wait_ms Wire.A)

type game_steps = {
  read_party : unit -> Room_policy.member list;
  open_tutor : unit -> unit;
  open_tm_case : string -> unit;
  choose_slot : int -> unit;
  forget_move_row : int -> unit;
  return_to_overworld : unit -> unit;
}

let console_game_steps ~log =
  {
    read_party =
      Party_summary.read ~log
        ~read_level:(fun _ -> false)
        ~read_moves:(fun _ -> true);
    open_tutor = open_tutor ~log;
    open_tm_case = open_tm_case ~log;
    choose_slot =
      (fun slot ->
        ignore (Effects.submit [ Wire.Wait { wait_ms = party_settle_ms } ]);
        Party_actions.choose_slot slot);
    forget_move_row = forget_move_row ~log;
    (* Press B back through "learned <MOVE>!" and (for TM/HM) out of the TM
       Case and Bag onto the overworld. *)
    return_to_overworld = Overworld_return.mash_until_overworld ~log;
  }

let learn steps (req : Teach_request.t) (m : Room_policy.member) forget_row =
  if req.item = "tutor" then steps.open_tutor ()
  else steps.open_tm_case req.move;
  steps.choose_slot m.slot;
  Option.iter steps.forget_move_row forget_row;
  steps.return_to_overworld ()

let teach ~log steps (req : Teach_request.t) =
  let members = steps.read_party () in
  match Teach_request.find_member req members with
  | None ->
      Error (Failure.cause "no_member" "Teach: target party member not found")
  | Some m when Teach_request.knows req (Option.value m.moves ~default:[]) ->
      log
        ("Teach: slot " ^ string_of_int m.slot ^ " already knows " ^ req.move
       ^ "; skipped.");
      Ok ()
  | Some m ->
      Teach_request.pick_forget req (Option.value m.moves ~default:[])
      |> Result.map_error (Failure.cause "teach_refused")
      |> Result.map (learn steps req m)

let handle ~log (_ : Pokemon_engine.Plan.event) args =
  match Teach_request.decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req ->
      let steps = console_game_steps ~log in
      let outcome = ref (Ok ()) in
      let ran = M.run (fun () -> outcome := teach ~log steps req) in
      Result.bind ran (fun () -> !outcome)

let handlers ~log = [ ("teach", handle ~log) ]
