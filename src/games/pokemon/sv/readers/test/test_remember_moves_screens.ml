(* The remember_moves event's readers (Summary_moves, Move_list, Type_icon,
   Dialog_box, Yes_no, Move_learn_choice and Menu_highlight's lead card) on
   every Summary and move-list scene frame (scenes/summary, probed into
   fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/summary.shifted.probes.jsonl), plus remember_moves' remaining
   non-summary frames (images/remember-moves, fixtures/remember-moves*.probes.jsonl:
   the main menu, save Yes/No, evolution's field move offer and forget-or-keep
   choices, other Yes/Nos and the nurse's menu on Cancel). Each type icon is
   told by Type_icon.shows among the three types these frames show (Fire,
   Normal, Dark: exactly one must match). Each shifted frame (<shift>/<frame>)
   reads the same, but for Dialog_box, whose arrow a darker frame can hide (the
   event's steps press A on a box that stays printing). The worst distance of a
   matched icon to its type's colour is printed, the headroom under Type_icon's
   50, and Move_learn_choice's least margins to its colour tests over every
   frame it reads. No fakes: the probe results are the daemon's on those
   frames. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

type move_type = Sv_rules.Move_type.t =
  | Normal
  | Fire
  | Water
  | Grass
  | Electric
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon
  | Dark
  | Steel
  | Fairy
[@@deriving show]

type kind = Move_list.kind = Remember_list | Forget_list [@@deriving show]

(* An icon as these frames' three types tell it. *)
type icon = Icon of move_type | No_icon | Unclear of float * float * float
[@@deriving show]

type move_list = { kind : kind; cursor : int; cursor_icon : icon }
[@@deriving show]

type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]
type yes_no = Yes_no.t = On_yes | On_no | Not_shown [@@deriving show]

type choice = Move_learn_choice.t = On_forget | On_keep | Not_shown
[@@deriving show]

type screen = {
  slots : icon list option;
  list : move_list option;
  dialog : dialog;
  yes_no : yes_no;
  choice : choice;
  lead_card : bool;
}
[@@deriving show]

let candidates = [ Fire; Normal; Dark ]
let worst = ref 0.

let colour : move_type -> Wire.rgb = function
  | Fire -> { r = 228.; g = 40.; b = 40. }
  | Normal -> { r = 160.; g = 160.; b = 160. }
  | _ -> { r = 76.; g = 64.; b = 60. }

let icon = function
  | None -> No_icon
  | Some c -> (
      match List.filter (fun t -> Type_icon.shows t c) candidates with
      | [ t ] ->
          worst := Float.max !worst (Switch.Solid_color.distance c (colour t));
          Icon t
      | _ -> Unclear (c.r, c.g, c.b))

let move_list (l : Move_list.t) =
  { kind = l.kind; cursor = l.cursor; cursor_icon = icon l.cursor_icon }

let read ~dialog (probes : (string * Wire.probe_result) list) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  {
    slots = Option.map (List.map icon) (Summary_moves.read m);
    list = Option.map move_list (Move_list.read m);
    dialog = (if dialog then Dialog_box.read m else No_dialog);
    yes_no = Yes_no.read m;
    choice = Move_learn_choice.read m;
    lead_card = Menu_highlight.on_lead_card m;
  }

let nothing =
  {
    slots = None;
    list = None;
    dialog = No_dialog;
    yes_no = Not_shown;
    choice = Not_shown;
    lead_card = false;
  }

let three_moves = Some [ Icon Fire; Icon Normal; Icon Normal; No_icon ]
let four_moves = Some [ Icon Fire; Icon Normal; Icon Normal; Icon Fire ]

let remember ~cursor t =
  Some { kind = Remember_list; cursor; cursor_icon = Icon t }

let forget = Some { kind = Forget_list; cursor = 0; cursor_icon = Icon Fire }

let summary_expected =
  [
    ("summary-info", nothing);
    ("summary-moves", { nothing with slots = three_moves });
    ("moves-menu", { nothing with slots = three_moves });
    ("remember-list", { nothing with list = remember ~cursor:0 Fire });
    ( "remember-yes-no",
      {
        nothing with
        list = remember ~cursor:0 Fire;
        dialog = Finished;
        yes_no = On_yes;
        choice = On_forget;
      } );
    ( "remembered",
      { nothing with list = remember ~cursor:0 Fire; dialog = Finished } );
    ("summary-moves-learned", { nothing with slots = four_moves });
    ("remember-list-scrolled", { nothing with list = remember ~cursor:0 Normal });
    ( "forget-prompt",
      { nothing with list = remember ~cursor:2 Fire; dialog = Finished } );
    ("forget-list", { nothing with list = forget });
    ( "forget-yes-no",
      {
        nothing with
        list = forget;
        dialog = Finished;
        yes_no = On_yes;
        choice = On_forget;
      } );
    ("forgetting", { nothing with slots = four_moves; dialog = Finished });
    ("forgot", { nothing with slots = four_moves; dialog = Finished });
    ( "evolution-forget-list",
      {
        nothing with
        list =
          Some { kind = Forget_list; cursor = 0; cursor_icon = Icon Normal };
      } );
    ( "remember-yes-no-english",
      {
        nothing with
        list =
          Some { kind = Remember_list; cursor = 2; cursor_icon = Icon Dark };
        dialog = Finished;
        yes_no = On_yes;
        choice = On_forget;
      } );
  ]

let remember_moves_expected =
  [
    ("main-menu", { nothing with lead_card = true });
    ("evolution-learn-message", { nothing with dialog = Printing });
    ( "evolution-forget-or-keep",
      { nothing with dialog = Printing; choice = On_forget } );
    ( "save-yes-no",
      {
        nothing with
        dialog = Printing;
        yes_no = On_yes;
        choice = On_forget;
        lead_card = true;
      } );
    ( "evolution-forget-or-keep-2",
      { nothing with dialog = Printing; choice = On_forget } );
    ( "yes-no-on-no",
      { nothing with dialog = Printing; yes_no = On_no; choice = On_keep } );
    ( "yes-no-on-yes",
      { nothing with dialog = Printing; yes_no = On_yes; choice = On_forget } );
    (* The nurse's four-row menu on its last row, Cancel: both readers take
       its last two rows for their answers. *)
    ( "nurse-menu-cancel",
      { nothing with dialog = Printing; yes_no = On_no; choice = On_keep } );
  ]

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let summary_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want =
    let got = read ~dialog:true frame.probes in
    if got = want then Ok ()
    else
      Error
        (Printf.sprintf "expected %s, got %s" (show_screen want)
           (show_screen got))
  in
  match
    Scenes.check_theme ~theme:"summary" ~frames ~expected:summary_expected
      ~check
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let summary_shifted = fixture "summary.shifted"
let remember_moves_frames = fixture "remember-moves"
let remember_moves_shifted = fixture "remember-moves.shifted"

let every_summary_shifted _ =
  assert_that
    (List.length summary_shifted)
    (equal_to ~printer:string_of_int (9 * List.length summary_expected))

let every_remember_moves_expected _ =
  assert_that
    (List.length remember_moves_frames)
    (equal_to ~printer:string_of_int (List.length remember_moves_expected))

let every_remember_moves_shifted _ =
  assert_that
    (List.length remember_moves_shifted)
    (equal_to ~printer:string_of_int (9 * List.length remember_moves_expected))

let case ~expected ~dialog (path, probes) =
  path >:: fun _ ->
  match List.assoc_opt (frame_name path) expected with
  | None -> assert_that (Some (frame_name path)) is_none
  | Some screen ->
      let screen =
        if dialog then screen else { screen with dialog = No_dialog }
      in
      assert_that (read ~dialog probes) (equal_to ~printer:show_screen screen)

(* Move_learn_choice's strips on every frame it reads, raw and shifted: the lit
   strip's least margin to Menu_colors.yellow's limits (red 200 up, green 150
   to 250, blue 80 at most), the unlit strip's to light_grey's (every channel
   200 up, stddevs summing to 30 at most). *)
let choice_strips (_, probes) =
  let m : Effects.measurements = { seq = 1; t_ms = 0.; probes } in
  let lit, unlit =
    match Move_learn_choice.read m with
    | On_forget -> ("sv.move_learn_forget", "sv.move_learn_keep")
    | On_keep -> ("sv.move_learn_keep", "sv.move_learn_forget")
    | Not_shown -> ("", "")
  in
  match (Switch.Solid_color.stats m lit, Switch.Solid_color.stats m unlit) with
  | Some l, Some u -> Some (l, u)
  | _ -> None

let yellow_margin (s : Switch.Solid_color.stats) =
  List.fold_left Float.min Float.infinity
    [ s.mean.r -. 200.; s.mean.g -. 150.; 250. -. s.mean.g; 80. -. s.mean.b ]

let grey_margin (s : Switch.Solid_color.stats) =
  List.fold_left Float.min
    (30. -. Switch.Solid_color.sum s.stddev)
    [ s.mean.r -. 200.; s.mean.g -. 200.; s.mean.b -. 200. ]

let least f l = List.fold_left (fun a x -> Float.min a (f x)) Float.infinity l

let headroom _ =
  Printf.printf "type icons: worst distance %.1f (limit 50)\n" !worst;
  let summary_frames =
    (Scenes.theme_frames ~theme:"summary" (load_scenes ())).in_theme
    |> List.map (fun (f : Scenes.scene_frame) -> (f.name, f.probes))
  in
  let read =
    List.filter_map choice_strips
      (summary_frames @ summary_shifted @ remember_moves_frames
     @ remember_moves_shifted)
  in
  Printf.printf
    "move learn choice (%d reads): lit strip's least margin to yellow %.1f, \
     unlit strip's to light grey %.1f\n"
    (List.length read)
    (least (fun (l, _) -> yellow_margin l) read)
    (least (fun (_, u) -> grey_margin u) read)

let () =
  run_test_tt_main
    ("SV remember_moves screens"
    >::: [
           "summary theme expectations" >:: summary_theme;
           "every summary frame shifted 9 ways" >:: every_summary_shifted;
           "every non-summary remember-moves frame has an expectation"
           >:: every_remember_moves_expected;
           "every non-summary remember-moves frame shifted 9 ways"
           >:: every_remember_moves_shifted;
         ]
         @ List.map
             (case ~expected:summary_expected ~dialog:false)
             summary_shifted
         @ List.map
             (case ~expected:remember_moves_expected ~dialog:true)
             remember_moves_frames
         @ List.map
             (case ~expected:remember_moves_expected ~dialog:false)
             remember_moves_shifted
         @ [ "headroom" >:: headroom ])
