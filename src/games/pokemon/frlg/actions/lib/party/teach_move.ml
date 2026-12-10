open Frlg_readers
module J = Json_field
module M = Menu_input
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type request = {
  item : string;
  move : string;
  slot : int option;
  species : string option;
  keep : string list;
  forget : string option;
  or_forget : string list;
}

let as_string ~where key = function
  | `String s -> Ok s
  | _ -> Error (where ^ key ^ " must be strings")

let string_list ~where key args =
  match List.assoc_opt key args with
  | None -> Ok []
  | Some (`List xs) -> J.map_list (as_string ~where key) xs
  | Some _ -> Error (where ^ key ^ " must be a list")

let int_opt ~where key args =
  match J.find key args with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> Error (where ^ key ^ " must be an integer")

let decode args =
  let where = "teach." in
  let* item = J.string ~where "item" args in
  let* move = J.string ~where "move" args in
  let* slot = int_opt ~where "slot" args in
  let* species = J.string_opt ~where "species" args in
  let* keep = string_list ~where "keep" args in
  let* forget = J.string_opt ~where "forget" args in
  let* or_forget = string_list ~where "or_forget" args in
  Ok { item; move; slot; species; keep; forget; or_forget }

let find_member req (members : Room_policy.member list) =
  match (req.slot, req.species) with
  | Some slot, _ ->
      List.find_opt (fun (m : Room_policy.member) -> m.slot = slot) members
  | None, Some sp ->
      List.find_opt
        (fun (m : Room_policy.member) ->
          String.lowercase_ascii m.species = String.lowercase_ascii sp)
        members
  | None, None -> List.nth_opt members 0

let index_of move moves =
  List.find_index
    (fun m -> String.lowercase_ascii m = String.lowercase_ascii move)
    moves

let fallback_forget_order =
  [ "tail-whip"; "withdraw"; "bubble"; "tackle"; "water-gun" ]

let pick_forget req moves =
  if List.length moves < 4 then Ok None
  else if req.keep <> [] then
    let keep = List.map String.lowercase_ascii req.keep in
    match
      List.find_index
        (fun m -> not (List.mem (String.lowercase_ascii m) keep))
        moves
    with
    | Some i -> Ok (Some i)
    | None -> (
        match
          List.find_map (fun c -> index_of c moves) fallback_forget_order
        with
        | Some i -> Ok (Some i)
        | None -> Error "every known move is in keep")
  else
    let candidates = Option.to_list req.forget @ req.or_forget in
    match List.find_map (fun c -> index_of c moves) candidates with
    | Some i -> Ok (Some i)
    | None -> Error "no move to forget found in known moves"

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

let scroll_tm_up () =
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:tm_scroll_hold_ms ~cooldown_ms:tm_scroll_gap_ms
           [ Wire.Up ];
       ])

let move_tm_cursor ~from ~to_ =
  if to_ > from then
    for _ = 1 to to_ - from do
      scroll_tm_down ()
    done
  else if from > to_ then
    for _ = 1 to from - to_ do
      scroll_tm_up ()
    done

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
  let rec scan steps cursor =
    if steps > max_tm_scrolls then
      M.fail "tm_not_found" ("TM/HM for " ^ move ^ " not found in TM Case")
    else
      let shown = List.init tm_case_rows read_tm_row in
      match List.find_index (fun r -> r = Some target) shown with
      | Some idx ->
          log (Printf.sprintf "Teach: found %s on TM Case row %d." move idx);
          move_tm_cursor ~from:cursor ~to_:idx;
          confirm_tm_row ()
      | None ->
          scroll_tm_down ();
          scan (steps + 1) (min (tm_case_rows - 1) (cursor + 1))
  in
  scan 0 0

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

let run_teach ~log req () =
  let members =
    Party_summary.read ~log
      ~read_level:(fun _ -> false)
      ~read_moves:(fun _ -> true)
      ()
  in
  let m =
    match find_member req members with
    | Some m -> m
    | None -> M.fail "no_member" "Teach: target party member not found"
  in
  let moves = Option.value m.moves ~default:[] in
  if Option.is_some (index_of req.move moves) then
    log
      ("Teach: slot " ^ string_of_int m.slot ^ " already knows " ^ req.move
     ^ "; skipped.")
  else
    let forget_slot =
      match pick_forget req moves with
      | Ok s -> s
      | Error e -> M.fail "teach_refused" e
    in
    if req.item = "tutor" then open_tutor ~log ()
    else open_tm_case ~log req.move;
    ignore (Effects.submit [ Wire.Wait { wait_ms = party_settle_ms } ]);
    Party_actions.choose_slot m.slot;
    Option.iter (forget_move_row ~log) forget_slot;
    (* Press B back through "learned <MOVE>!" and (for TM/HM) out of the TM
       Case and Bag onto the overworld. *)
    Overworld_return.mash_until_overworld ~log ()

let handle ~log (_ : Pokemon_engine.Plan.event) args =
  match decode args with
  | Error e -> Error (Failure.cause ~repeats:true "bad_args" e)
  | Ok req -> M.run (run_teach ~log req)

let handlers ~log = [ ("teach", handle ~log) ]
