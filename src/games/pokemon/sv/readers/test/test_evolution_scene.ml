(* Evolution_scene on console A's captures of two Exp. Candy evolutions
   (Fuecoco to Crocalor, 2026-12-05: Scarlet in Traditional Chinese, Violet in
   English; images/evolution, each redacted to the probed boxes): the
   backdrop before the evolution with "What? ... is evolving!" printing and
   printed, and without it as the Pokémon starts to glow; the flash (which
   Dialog_box takes for a printing grey box: the scene's steps ask for a
   Yes/No too); the backdrop after it with "Congratulations!"; the Pokédex
   entry and its shelf after the scene, the black frame before it and the
   overworld; and a cyan-sky cutscene (a 640x360 run frame of 2026-12-03,
   upscaled), whose left boxes read cyan. Dialog_box reads the scene's
   messages. Each frame with its colours shifted as another capture card might
   show it (fixtures/evolution.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The cyan's and the lavender's
   headroom against the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers

type scene = Evolution_scene.t = Before | Lit | Not_shown [@@deriving show]
type dialog = Dialog_box.t = No_dialog | Printing | Finished [@@deriving show]
type reading = { scene : scene; dialog : dialog } [@@deriving show]

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let reading probes =
  let m = measurements probes in
  { scene = Evolution_scene.read m; dialog = Dialog_box.read m }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)
let silent scene = { scene; dialog = No_dialog }

let expected =
  [
    ("scarlet-evo-start", silent Before);
    ("scarlet-evo-message", { scene = Before; dialog = Finished });
    ("scarlet-evo-before", { scene = Before; dialog = Finished });
    ("violet-evo-before", { scene = Before; dialog = Printing });
    ("scarlet-evo-animating", silent Before);
    ("scarlet-evo-flash", { scene = Lit; dialog = Printing });
    ("scarlet-evo-congratulations", { scene = Lit; dialog = Printing });
    ("scarlet-evo-after", { scene = Lit; dialog = Finished });
    ("violet-evo-after", { scene = Lit; dialog = Finished });
    ("scarlet-evo-dex-entry", silent Not_shown);
    ("violet-evo-dex-shelf", silent Not_shown);
    ("violet-evo-black", silent Not_shown);
    ("scarlet-overworld", silent Not_shown);
    ("sky-cutscene-upscaled", silent Not_shown);
  ]

let frames = fixture "evolution"
let shifted = fixture "evolution.shifted"

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (9 * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show_reading (reading probes)))

let means probes ids =
  List.filter_map
    (fun id ->
      Option.map
        (fun (s : Switch.Solid_color.stats) -> s.mean)
        (Switch.Solid_color.stats (measurements probes) id))
    ids

let before_frames =
  List.filter
    (fun (path, _) ->
      match List.assoc_opt (frame_name path) expected with
      | Some { scene = Before; _ } -> true
      | _ -> false)
    (frames @ shifted)

let fold f init xs = List.fold_left f init xs

(* Before, over every box of every frame and shift: the left boxes' most red
   (limit 150) and least green, blue and green over red (limits 185, 215,
   100); the right boxes' least red and green, and blue (limits 140, 190). *)
let headroom _ =
  let open Wire in
  let left =
    List.concat_map
      (fun (_, p) -> means p (List.init 6 Battle_party_menu.row_id))
      before_frames
  and right =
    List.concat_map
      (fun (_, p) -> means p (List.init 2 Battle_menu.row_id))
      before_frames
  in
  let max_by f = fold (fun a c -> Float.max a (f c)) 0. in
  let min_by f = fold (fun a c -> Float.min a (f c)) Float.infinity in
  Printf.printf
    "evolution scene, before: left red <= %.1f (limit 150), green >= %.1f \
     (185), blue >= %.1f (215), green over red >= %.1f (100); right red/green \
     >= %.1f (140), blue >= %.1f (190)\n"
    (max_by (fun c -> c.r) left)
    (min_by (fun c -> c.g) left)
    (min_by (fun c -> c.b) left)
    (min_by (fun c -> c.g -. c.r) left)
    (min_by (fun c -> Float.min c.r c.g) right)
    (min_by (fun c -> c.b) right);
  assert_that (List.length before_frames) (equal_to ~printer:string_of_int 50)

let () =
  run_test_tt_main
    ("SV evolution scene"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
