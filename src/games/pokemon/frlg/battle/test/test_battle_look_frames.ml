(* Battle_look.classify on real mGBA frames (regen_fixtures.sh battle_look,
   from readers/test/battle_look.mgba.map): each image's name carries the
   screen it must read as after "__".

   - oak-rival-battle/ (00.04b on mGBA, 2026-12-09): Oak's lessons in the
     rival's first battle, the overworld's white text box over the dimmed
     battle, where no battle reader holds: White_box, so the battle is not
     over.
   - overworld-text/: the same white box on the overworld reads White_box
     too, by design: Event_rule presses B on it only after a battle showed,
     and a battle that showed is not over while it stays.
   - battle/: the battle's own screens (menus, text, its arrow, YES/NO, the
     bag, the party list) still read as before: a battle reader comes first.
   - no-battle/: the overworld with no box, a black fade and Pokemon Tower's
     fade to white read No_battle.

   battle_look.mgba.shifted.probes.jsonl holds every frame again with its
   colors shifted (dev/reader_fixtures/shift_frame.py): each must read as its
   frame, but the four known misses below. The test prints the headroom of the white box's edges and frame
   line (Frlg_readers.Dialog.dialog_up). *)

open OUnit2
open Matchers
open Frlg_battle

(* Re-declared to print a screen when a case fails. *)
type screen = Battle_look.screen =
  | Yes_no
  | Party_list
  | Level_up
  | Move_menu
  | Action_menu
  | Bag
  | Text_arrow
  | Evolution
  | Battle_text
  | White_box
  | No_battle
[@@deriving show]

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let classify read =
  Battle_look.classify (Battle_look.of_measurements (measurements read))

let expected image =
  let base = Filename.remove_extension (Filename.basename image) in
  match String.split_on_char '_' base |> List.rev with
  | "white-box" :: "" :: _ -> White_box
  | "action-menu" :: "" :: _ -> Action_menu
  | "move-menu" :: "" :: _ -> Move_menu
  | "battle-text" :: "" :: _ -> Battle_text
  | "text-arrow" :: "" :: _ -> Text_arrow
  | "yes-no" :: "" :: _ -> Yes_no
  | "bag" :: "" :: _ -> Bag
  | "party-list" :: "" :: _ -> Party_list
  | "no-battle" :: "" :: _ -> No_battle
  | _ -> failwith ("no screen in " ^ image)

let frames =
  Image_probe_fixtures.read_image_probes "battle_look.mgba.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes "battle_look.mgba.shifted.probes.jsonl"

(* Shifted frames that read otherwise today, at 90% brightness, and what
   they read: the readers' limits, not the white box's. Battle_screen's HP
   boxes stop reading on two battle texts and a move learn's YES/NO, which then
   show as an evolution (the text box alone); Pokemon Tower's floor whitened
   by the purified zone, darkened, has the white box's edges and a frame line
   under white. Fixing them is a reader change of its own (R37). *)
let known_misses =
  [
    ("bright90/battle/20261122-004503-01.05__battle-text.png", Evolution);
    ("bright90/battle/20261122-025518-05.04__battle-text.png", Evolution);
    ("bright90/battle/stop-learning__yes-no.png", Evolution);
    ("bright90/no-battle/purified-112__no-battle.png", White_box);
  ]

let case name want read =
  name >:: fun _ ->
  assert_that (classify read) (equal_to ~printer:show_screen want)

let frame_cases =
  List.map (fun (image, read) -> case image (expected image) read)

let shifted_cases =
  List.map (fun (image, read) ->
      match List.assoc_opt image known_misses with
      | Some today -> case ("shifted, known miss: " ^ image) today read
      | None -> case ("shifted: " ^ image) (expected image) read)

(* The channel sum of a probe of Dialog's box ("dialog.<edge>"). *)
let sum probes edge =
  Option.map
    (fun (s : Frlg_readers.Solid_color.stats) ->
      Frlg_readers.Solid_color.sum s.mean)
    (Frlg_readers.Solid_color.read (measurements probes) ("dialog." ^ edge))

let weakest_edge probes =
  List.fold_left
    (fun lo edge -> Float.min lo (Option.value ~default:0. (sum probes edge)))
    Float.infinity
    [ "right"; "top"; "bottom" ]

let edges_white read =
  List.for_all
    (fun edge ->
      Option.fold ~none:false ~some:Frlg_readers.Solid_color.is_white
        (Frlg_readers.Solid_color.read (measurements read) ("dialog." ^ edge)))
    [ "right"; "top"; "bottom" ]

(* The white box's edges on its frames against white (a sum from 500), and
   its frame line against the frames with no battle whose edges read white
   (a sum under 720 is the box), the known misses left out. *)
let headroom images =
  let on = List.filter (fun (image, _) -> expected image = White_box) images in
  let white_edged_off =
    List.filter
      (fun (image, p) ->
        expected image = No_battle
        && edges_white p
        && not (List.mem_assoc image known_misses))
      images
  in
  let frame p = Option.value ~default:0. (sum p "frame") in
  let fold f init l = List.fold_left (fun a (_, p) -> f a p) init l in
  Printf.printf
    "headroom white box edges (sum; white from 500): weakest on %.0f\n"
    (fold (fun a p -> Float.min a (weakest_edge p)) Float.infinity on);
  Printf.printf
    "headroom white box frame line (sum; the box under %.0f): highest on %.0f, \
     lowest off with white edges %.0f\n"
    Frlg_readers.Dialog.frame_min_white_sum
    (fold (fun a p -> Float.max a (frame p)) 0. on)
    (fold (fun a p -> Float.min a (frame p)) Float.infinity white_edged_off)

let () =
  headroom (frames @ shifted);
  run_test_tt_main
    ("battle look frames"
    >::: [
           ( "the fixture holds every probe Battle_look reads" >:: fun _ ->
             let ids (p : Wire.probe_spec) = p.id in
             let held = List.map fst (snd (List.hd frames)) in
             assert_that
               (List.filter
                  (fun id -> not (List.mem id held))
                  (List.map ids Battle_look.probes))
               (equal_to ~printer:[%show: string list] []) );
         ]
         @ frame_cases frames @ shifted_cases shifted)
