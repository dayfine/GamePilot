(* Next_pokemon_prompt on console A's frames (images/next-pokemon-prompt, each
   redacted to the probed strips): the faint prompt of two wild battles
   (Scarlet in Traditional Chinese, 09.06 and 05.03 of 2026-12-10 and 12-07,
   each from its 1080p failure.png and from two 640-wide run frames), the
   trainer's switch prompt with either row lit (Scarlet in English and
   Traditional Chinese, Violet in English), and screens that are not the
   prompt: battle menus, the frames before the faint prompt, a snowy
   overworld, a meal's servings menu and the Pokémon Center's list (menus at
   the same place, longer), the save prompt's Yes/No, a yellow wall, an
   explosion, a flame, a Star barrage and a trainer's intro. Each frame with its
   colours shifted as another capture card might show it
   (fixtures/next-pokemon-prompt.shifted.probes.jsonl, regen_fixture.sh), named
   <shift>/<frame>, reads as the frame itself. The strips' headroom against
   the reader's limits is printed. *)

open OUnit2
open Matchers
open Sv_readers

let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let fixture name =
  Image_probe_fixtures.read_image_probes ("fixtures/" ^ name ^ ".probes.jsonl")

let frame_name path = Filename.remove_extension (Filename.basename path)

let expected : (string * int option) list =
  [
    ("scarlet-zh-wild-faint-golduck-1080p", Some 0);
    ("scarlet-zh-wild-faint-drednaw-1080p", Some 0);
    ("scarlet-zh-wild-faint-golduck-a", Some 0);
    ("scarlet-zh-wild-faint-golduck-b", Some 0);
    ("scarlet-zh-wild-faint-drednaw-a", Some 0);
    ("scarlet-zh-wild-faint-drednaw-b", Some 0);
    ("scarlet-en-switch-kofu", Some 0);
    ("scarlet-en-switch-iono", Some 0);
    ("scarlet-en-switch-atticus", Some 0);
    ("scarlet-en-switch-hugo", Some 0);
    ("scarlet-zh-switch-larry", Some 0);
    ("scarlet-zh-switch-kofu", Some 0);
    ("scarlet-zh-switch-iono", Some 0);
    ("scarlet-en-keep-atticus", Some 1);
    ("scarlet-en-keep-kofu", Some 1);
    ("scarlet-en-keep-iono", Some 1);
    ("scarlet-zh-keep-brassius", Some 1);
    ("violet-en-keep-clive", Some 1);
    ("violet-en-keep-atticus", Some 1);
    ("scarlet-zh-battle-menu-golduck", None);
    ("scarlet-zh-attack-golduck", None);
    ("scarlet-zh-faint-before-prompt", None);
    ("scarlet-zh-overworld-snow", None);
    ("scarlet-zh-battle-menu", None);
    ("scarlet-en-battle-menu", None);
    ("scarlet-zh-servings-menu", None);
    ("scarlet-en-pokecenter-menu", None);
    ("scarlet-en-save-prompt-on-yes-1080p", None);
    ("scarlet-zh-yellow-wall", None);
    ("scarlet-zh-explosion", None);
    ("scarlet-en-star-barrage", None);
    ("scarlet-zh-flame", None);
    ("scarlet-zh-trainer-intro", None);
  ]

let show = function None -> "no prompt" | Some r -> Printf.sprintf "row %d" r
let frames = fixture "next-pokemon-prompt"
let shifted = fixture "next-pokemon-prompt.shifted"
let shifts = 9

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let case (path, probes) =
  path >:: fun _ ->
  let got = Next_pokemon_prompt.read (measurements probes) in
  assert_that
    (List.assoc_opt (frame_name path) expected)
    (is_some_and (equal_to ~printer:show got))

(* The prompt frames' measurements with their lit row. *)
let prompts =
  List.filter_map
    (fun (path, probes) ->
      match List.assoc_opt (frame_name path) expected with
      | Some (Some row) -> Some (row, measurements probes)
      | Some None | None -> None)
    (frames @ shifted)

let strips pick =
  List.filter_map
    (fun (row, m) -> Next_pokemon_prompt.row_stats m (pick row))
    prompts

let least l = List.fold_left Float.min Float.infinity l
let most l = List.fold_left Float.max Float.neg_infinity l
let means f l = List.map (fun (s : Switch.Solid_color.stats) -> f s.mean) l

let spreads l =
  List.map
    (fun (s : Switch.Solid_color.stats) -> Switch.Solid_color.sum s.stddev)
    l

(* The lit strip against the yellow's limits (red from 200, green 150 to 250,
   blue to 40, spread to 20); the other row's against light grey's (every
   channel from 200, spread to 30). *)
let headroom _ =
  let lit = strips Fun.id in
  let other = strips (fun row -> 1 - row) in
  let darkest (s : Wire.rgb) = Float.min s.r (Float.min s.g s.b) in
  Printf.printf
    "next pokemon prompt: lit red >= %.0f, green %.0f..%.0f, blue <= %.0f, \
     spread <= %.1f; other row channels >= %.0f, spread <= %.1f\n"
    (least (means (fun c -> c.r) lit))
    (least (means (fun c -> c.g) lit))
    (most (means (fun c -> c.g) lit))
    (most (means (fun c -> c.b) lit))
    (most (spreads lit))
    (least (means darkest other))
    (most (spreads other));
  assert_that (List.length lit)
    (equal_to ~printer:string_of_int (List.length prompts))

let () =
  run_test_tt_main
    ("SV next Pokémon prompt"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "headroom" >:: headroom;
         ]
         @ List.map case frames @ List.map case shifted)
