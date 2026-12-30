open Frlg_readers
module C = Release_check
module Text = Frlg_text

let look_timeout_ms = 1000
let look_wait_ms = 250

let read_frame probes read =
  Effects.with_probes probes (fun () ->
      match Effects.await ~timeout_ms:look_timeout_ms (fun _ -> true) with
      | Holds m -> read m
      | Timeout -> None)

let messages name : (C.message * string) list =
  [
    (Selected, name ^ " is selected.");
    (Question, "Release this POKéMON?");
    (Released, name ^ " was released.");
    (Bye_bye, "Bye-bye, " ^ name ^ "!");
  ]

let text_of = function
  | Ok (Text.Line_reading.Read { text; _ }) -> Some text
  | Ok (No_match _) | Error _ -> None

let read_message species =
  let shown name =
    let lines = messages name in
    Text.Line_reading.read (Text_data.glyphs ()) Text.Text_lines.pc_message
      (List.map snd lines)
    |> text_of
    |> Option.map (fun text ->
           fst (List.find (fun (_, line) -> line = text) lines))
  in
  Option.bind (List.assoc_opt species (Text_data.species_names ())) shown

let read_answer () : C.answer option =
  read_frame Pc_screen.probes (fun m ->
      match Pc_screen.read m with
      | { screen = Yes_no; cursor = Some 0 } -> Some C.Yes
      | { screen = Yes_no; cursor = Some 1 } -> Some C.No
      | _ -> None)

let first_page m : C.summary =
  { species = Party_species.read_shown (); shiny = Shiny_star.shiny m }

let read_summary () =
  read_frame (Summary_screen.probes @ Shiny_star.probes) (fun m ->
      if Summary_screen.page m = Some 1 then Some (first_page m) else None)

let read_unnamed_summary () : C.summary option =
  read_frame Summary_screen.probes (fun m ->
      if Summary_screen.page m = Some 1 then
        Some { C.species = None; shiny = false }
      else None)

let boxes_named presets title =
  let named box = List.mem title (Ace_presets.known_names presets box) in
  List.filter named (List.init Ace_presets.boxes succ)

(* No table of ACE names leaves the title unread, which releases nothing. *)
let title_boxes () =
  match Ace_presets.load () with
  | Error _ -> []
  | Ok presets ->
      let names = Box_numbering.candidates presets in
      Text.Box_title.read (Text_data.glyphs ()) names
      |> text_of
      |> Option.fold ~none:[] ~some:(boxes_named presets)

let panel_occupied () =
  read_frame Pc_box_screen.probes Pc_box_screen.panel_occupied

let menu_label () =
  read_frame Pc_screen.probes (fun m -> Pc_deposit.label (Pc_screen.read m))

let make ~log : C.game_steps =
  {
    box = Box_to_party.screen_game_steps ~log;
    panel_occupied;
    title_boxes;
    menu_label;
    read_message;
    read_answer;
    read_summary;
    wait = (fun () -> Switch.Switch_presses.wait look_wait_ms);
  }

let make_unnamed ~log = { (make ~log) with read_summary = read_unnamed_summary }

let release_box ~log ~options (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Release_box_args.decode ~options args) (fun args ->
      Menu_input.run (fun () ->
          Menu_input.raise_error (Release_box.run ~log (make ~log) args)))

let handlers ~log ~options =
  [ (Release_box_args.action, release_box ~log ~options) ]
