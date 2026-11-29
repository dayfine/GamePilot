(* The foe status badge reader (Battle_hud.foe_status) on native mGBA frames:
   Route 10's wild battles at the action menu (dex-route10/, a healthy Ekans
   and Voltorb and a caught Spearow), and the same frames with a status badge
   drawn on the foe's HP box as the game draws it (status-badge/, by
   dev/reader_fixtures/frlg_status_badge.py from pret pokefirered's tiles and
   status colours): PAR and SLP on all three, PSN, FRZ and BRN on Ekans. The
   fixtures are probe_images output (regen_fixtures.sh status, from
   status.mgba.map); each image's name carries its status after "__".

   The shifted fixture holds every frame at brightness x0.9 and x1.1, each
   channel +-12 and 10% toward mid-grey (dev/reader_fixtures/shift_frame.py):
   a PAR frame must still read Paralyzed and no other frame may. The headroom
   tests hold the worst PAR margins across the PAR frames against
   Battle_hud's thresholds, one threshold each.

   NOTE: at brightness x0.9 Battle_screen.foe_box itself fails (the box's
   light edges sum 660, its floor is 680), so no status is read there.

   NOTE: shifted, the SLP badge and a caught species' healthy box are not
   told apart (the reader tells them by brightness alone), so the shifted
   tests check paralysis only.

   TODO(test): a console capture of a paralysed foe (Switch, console B's
   Stun Spore Parasect) and of a real mGBA one, beside the drawn badges. *)

open OUnit2
open Matchers
open Frlg_readers

(* Re-declared so [show] prints a mismatch. *)
type foe_status = Battle_hud.foe_status =
  | Healthy
  | Asleep
  | Paralyzed
  | Other_status
[@@deriving show]

let real =
  Image_probe_fixtures.read_image_probes "fixtures/status.mgba.probes.jsonl"

let shifted =
  Image_probe_fixtures.read_image_probes
    "fixtures/status.mgba.shifted.probes.jsonl"

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let tag image =
  let base = Filename.remove_extension (Filename.basename image) in
  match String.split_on_char '_' base |> List.rev with
  | last :: "" :: _ -> last
  | _ -> failwith ("no tag in " ^ image)

let shift image =
  match String.split_on_char '/' image with
  | "." :: s :: _ | s :: _ -> s
  | [] -> ""

let is_par image = tag image = "par"
let box_shows image = shift image <> "bright90"

let expected_status image =
  match tag image with
  | "healthy" -> Healthy
  | "slp" -> Asleep
  | "par" -> Paralyzed
  | _ -> Other_status

let is_status status = equal_to ~printer:show_foe_status status

(* One test per frame: its status as drawn. *)
let real_tests =
  List.map
    (fun (image, probes) ->
      "mgba: " ^ image >:: fun _ ->
      assert_that
        (Battle_hud.foe_status (measurements probes))
        (is_some_and (is_status (expected_status image))))
    real

(* One test per shifted frame: whether the foe's box shows. *)
let shifted_box_tests =
  List.map
    (fun (image, probes) ->
      "mgba shifted, the foe's box: " ^ image >:: fun _ ->
      assert_that
        (Battle_screen.foe_box (measurements probes))
        (equal_to ~printer:string_of_bool (box_shows image)))
    shifted

(* One test per shifted frame: Paralyzed on a PAR frame, never on another. *)
let shifted_par_tests =
  List.map
    (fun (image, probes) ->
      let reading = Battle_hud.foe_status (measurements probes) in
      "mgba shifted, paralysis: " ^ image >:: fun _ ->
      if not (box_shows image) then assert_that reading is_none
      else if is_par image then
        assert_that reading (is_some_and (is_status Paralyzed))
      else assert_that reading (is_some_and (not_ (is_status Paralyzed))))
    shifted

(* The PAR margins of every PAR frame whose foe box shows. *)
let par_margins () =
  List.filter (fun (image, _) -> is_par image) (real @ shifted)
  |> List.filter_map (fun (_, probes) ->
         Battle_hud.par_margins (measurements probes))

(* The worst of one margin across {!par_margins}: [f] keeps the worse. *)
let worst f start pick =
  List.fold_left (fun m p -> f m (pick p)) start (par_margins ())

let test_par_frames _ =
  (* 3 frames, and 7 of their 9 shifts with the foe box (not bright90). *)
  assert_that (par_margins ()) (size_is 27)

let test_par_chroma _ =
  assert_that
    (worst Float.min Float.infinity (fun p -> p.Battle_hud.chroma))
    (ge (module Float_ord) Battle_hud.par_min_chroma)

let test_par_blue_share _ =
  assert_that
    (worst Float.max 0. (fun p -> p.Battle_hud.blue_share))
    (le (module Float_ord) Battle_hud.par_max_blue_share)

let test_par_red_green_gap _ =
  assert_that
    (worst Float.max 0. (fun p -> p.Battle_hud.red_green_gap))
    (le (module Float_ord) Battle_hud.par_max_red_green_gap)

let () =
  run_test_tt_main
    ("status readers"
    >::: [
           "PAR frames with the foe box" >:: test_par_frames;
           "PAR headroom: chroma" >:: test_par_chroma;
           "PAR headroom: blue share" >:: test_par_blue_share;
           "PAR headroom: red-green gap" >:: test_par_red_green_gap;
         ]
         @ real_tests @ shifted_box_tests @ shifted_par_tests)
