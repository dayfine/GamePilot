(* Each page is read once its arrow shows (or an expected line already
   reads), then A turns it; the first page showing an expected line ends the
   reading. *)
module M = Menu_input
module Lr = Frlg_text.Line_reading

type page = Lr.reading list

type game_steps = {
  press_a : unit -> unit;
  read_page : unit -> page option;
  finish : unit -> (unit, Pokemon_engine.Failure.cause) result;
}

let max_pages = 16
let shows = List.exists (function Lr.Read _ -> true | No_match _ -> false)

let line_text : Lr.reading -> string = function
  | Read { text; _ } -> text
  | No_match _ -> ""

let shown page =
  String.concat " / " (List.filter (( <> ) "") (List.map line_text page))

let best_score page =
  List.fold_left
    (fun acc (r : Lr.reading) ->
      match r with
      | Read { score; _ } | No_match { score; _ } -> Float.min acc score)
    Float.infinity page

let expected expect =
  String.concat " or " (List.map (Printf.sprintf "%S") expect)

let pages_unsaid expect pages =
  let scores =
    List.rev_map (fun p -> Printf.sprintf "%.3f" (best_score p)) pages
  in
  Printf.sprintf
    "%d page(s) read, none showing %s (each page's best score: %s; a line \
     reads at %.2f or below)"
    (List.length pages) (expected expect)
    (String.concat ", " scores)
    Frlg_text.Dialog_lines.max_score

let unsaid expect pages =
  Pokemon_engine.Failure.cause "not_said"
    (match pages with
    | [] -> "no text box opened, so nothing said " ^ expected expect
    | _ -> pages_unsaid expect pages)

let read_pages steps ~log ~expect =
  let rec next pages =
    if List.length pages >= max_pages then Error (unsaid expect pages)
    else
      match steps.read_page () with
      | None -> Error (unsaid expect pages)
      | Some page when shows page ->
          log ("The talk said: " ^ shown page);
          steps.finish ()
      | Some page ->
          steps.press_a ();
          next (page :: pages)
  in
  next []

let check steps ~log ~expect =
  steps.press_a ();
  read_pages steps ~log ~expect

(* Live: A as {!Talk}'s; a page read once its arrow shows or an expected line
   reads, at most [page_ms] after the box opens (a last page has no arrow). *)
let box_ms = 3000
let page_ms = 8000
let a_press () = ignore (Effects.submit [ Talk.press_a () ])
let page_of glyphs expect m = Frlg_text.Dialog_lines.page glyphs expect m

let page_done glyphs expect m =
  Frlg_readers.Dialog.advance_arrow m || shows (page_of glyphs expect m)

let live_read_page ~box_ms glyphs expect () =
  match Effects.await ~timeout_ms:box_ms Frlg_readers.Dialog.dialog_up with
  | Timeout -> None
  | Holds _ -> (
      match Effects.await ~timeout_ms:page_ms (page_done glyphs expect) with
      | Holds m -> Some (page_of glyphs expect m)
      | Timeout -> Option.map (page_of glyphs expect) (Effects.read ()))

let live_game_steps ~log glyphs expect =
  {
    press_a = a_press;
    read_page = live_read_page ~box_ms glyphs expect;
    finish =
      (fun () ->
        Scene_readings.settle Talk ~label:"talk check" ~battle_ends:true ~log);
  }

let check_live ~log glyphs expect line_probes =
  let steps = live_game_steps ~log glyphs expect in
  Effects.with_probes (Frlg_readers.Dialog.probes @ line_probes) (fun () ->
      M.raise_error (check steps ~log ~expect))

let run ~log expect () =
  let glyphs = Text_data.glyphs () in
  match Frlg_text.Dialog_lines.probes glyphs expect with
  | Error why -> M.fail "bad_args" ("talk_check: " ^ why)
  | Ok line_probes -> check_live ~log glyphs expect line_probes

let unprompted_game_steps ~log ~box_ms glyphs expect =
  {
    press_a = a_press;
    read_page = live_read_page ~box_ms glyphs expect;
    finish = (fun () -> Ok (M.settle_back ~label:"said" ~log));
  }

let await_said ~log ~box_ms expect =
  let glyphs = Text_data.glyphs () in
  let read_box () =
    read_pages (unprompted_game_steps ~log ~box_ms glyphs expect) ~log ~expect
  in
  match Frlg_text.Dialog_lines.probes glyphs expect with
  | Error why -> Error (Pokemon_engine.Failure.cause "bad_args" why)
  | Ok line_probes ->
      Effects.with_probes (Frlg_readers.Dialog.probes @ line_probes) read_box

let decode ~where args =
  let open Json_field in
  let* raw = field ~where "expect" args in
  let* expect = strings (where ^ "expect") raw in
  if expect = [] then error "%sexpect is empty" where else Ok expect

let talk_check ~log (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Action_args.decode ~action:"talk_check" decode args)
    (fun expect -> M.run (run ~log expect))

let handlers ~log = [ ("talk_check", talk_check ~log) ]
