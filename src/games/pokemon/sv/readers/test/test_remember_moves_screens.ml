(* The remember_moves event's readers on console A's frames of one relearn
   (images/remember-moves, Scarlet in Traditional Chinese, 640-wide run frames):
   Summary_moves' slots, Move_list's list and cursor, each type icon told by
   Type_icon.shows among the three types these frames show (Fire, Normal,
   Dark: exactly one must match), Dialog_box, Yes_no, Move_learn_choice and
   the main menu's lead card, each frame read as the screen it is. With them,
   three 640-wide run frames of Violet in English (09.06 testing-6,
   2026-12-10) after Kirlia evolved into Gardevoir in the field: the message
   offering Dazzling Gleam, the "Forget a move" / "Keep current moves" choice
   (whose labels cover Yes_no's strips: only Move_learn_choice reads it) and
   the list to forget from; and the save's Yes/No over the main menu
   (01.09 testing-1, 2026-12-01, English), which both Yes_no and
   Move_learn_choice read. And 640-wide run frames of other Yes/Nos and of
   the choice once more: 09.06 testing-7's choice (Violet, 2026-12-10), a
   Yes/No on No (Scarlet in Traditional Chinese, 02.12 testing-1,
   2026-12-03) and on Yes (10.03 testing-2, 2026-12-10), a remember Yes/No in
   English (03.03 testing-8, 2026-12-07), and the nurse's menu on Cancel
   (08.06 testing-3, 2026-12-10), which reads as a No. Each frame with its colours
   shifted as another capture card might show it
   (fixtures/remember-moves.shifted.probes.jsonl, named <shift>/<frame>) reads
   the same, but for Dialog_box, whose arrow a darker frame can hide (the
   event's steps press A on a box that stays printing). The worst distance of
   a matched icon to its type's colour is printed, the headroom under
   Type_icon's 50, and Move_learn_choice's least margins to its colour tests
   over every frame it reads. No fakes: the probe results are the daemon's on those
   frames. *)

open OUnit2
open Matchers
open Sv_readers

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

let expected =
  [
    ("main-menu", { nothing with lead_card = true });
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
    ( "evolution-forget-list",
      {
        nothing with
        list =
          Some { kind = Forget_list; cursor = 0; cursor_icon = Icon Normal };
      } );
    ( "evolution-forget-or-keep-2",
      { nothing with dialog = Printing; choice = On_forget } );
    ( "yes-no-on-no",
      { nothing with dialog = Printing; yes_no = On_no; choice = On_keep } );
    ( "yes-no-on-yes",
      { nothing with dialog = Printing; yes_no = On_yes; choice = On_forget } );
    ( "remember-yes-no-english",
      {
        nothing with
        list =
          Some { kind = Remember_list; cursor = 2; cursor_icon = Icon Dark };
        dialog = Finished;
        yes_no = On_yes;
        choice = On_forget;
      } );
    (* The nurse's four-row menu on its last row, Cancel: both readers take
       its last two rows for their answers. *)
    ( "nurse-menu-cancel",
      { nothing with dialog = Printing; yes_no = On_no; choice = On_keep } );
  ]

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let frames = fixture "remember-moves"
let shifted = fixture "remember-moves.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case ~dialog (path, probes) =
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
  let read = List.filter_map choice_strips (frames @ shifted) in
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
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
         ]
         @ List.map (case ~dialog:true) frames
         @ List.map (case ~dialog:false) shifted
         @ [ "headroom" >:: headroom ])
