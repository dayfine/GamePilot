(* The Pokédex reader (Pokedex_list) on native mGBA frames of the Mail Glitch
   save's Pokédex (pokedex-list/, 2026-11-25): its table of contents, its
   numerical list scrolled to several places (No001 at the top, No124 to No132,
   the end at No149, the arrow on rows 0, 3, 5 and 8), and the overworld and
   Start menu around it. The fixtures are probe_images output
   (regen_fixtures.sh dex, from dex.mgba.map); the shifted fixture holds every
   frame at brightness x0.9 and x1.1, each channel +-12 and in grey 10 levels
   (dev/reader_fixtures/shift_frame.py), and each must read the same.
   Headroom: Pokedex_list's doc comment. The Switch frames (sw-*,
   pokedex-area-20261212, the green Pokédex on console B) add the national
   list past No151 and Raikou's AREA page with its marker on Route 5 and on
   Route 10, Dragonite's AREA UNKNOWN, its entry page and the overworld; they
   test Pokedex_area too. *)

open Frlg_readers

let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let read m =
  let caught =
    List.filter (Pokedex_list.caught m) (List.init 9 Fun.id)
    |> List.map string_of_int |> String.concat ","
  in
  let area =
    Pokedex_area.marked_routes m |> List.map string_of_int |> String.concat ","
  in
  Printf.sprintf
    "contents %b, list %b, arrow %s, caught [%s], area %b, unknown %b, routes \
     [%s]"
    (Pokedex_list.contents_shown m)
    (Pokedex_list.list_shown m)
    (match Pokedex_list.cursor_row m with
    | Some r -> string_of_int r
    | None -> "-")
    caught
    (Pokedex_area.area_shown m)
    (Pokedex_area.area_unknown m)
    area

let expected =
  [
    ("contents", "contents true, list false, arrow -, caught [], area false, unknown false, routes []");
    ("list-001", "contents false, list true, arrow 0, caught [6,7,8], area false, unknown false, routes []");
    ("list-009", "contents false, list true, arrow 3, caught [1,2,3], area false, unknown false, routes []");
    ("list-010", "contents false, list true, arrow 5, caught [2,3,4], area false, unknown false, routes []");
    ("list-011", "contents false, list true, arrow 5, caught [1,2,3], area false, unknown false, routes []");
    ("list-012", "contents false, list true, arrow 3, caught [0,7], area false, unknown false, routes []");
    ("list-129", "contents false, list true, arrow 5, caught [], area false, unknown false, routes []");
    ("list-130", "contents false, list true, arrow 3, caught [], area false, unknown false, routes []");
    ("list-149-end", "contents false, list true, arrow 8, caught [], area false, unknown false, routes []");
    ("overworld", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
    ("start-menu", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
    ("start-menu-after-close", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
    ("sw-area-route5", "contents false, list false, arrow -, caught [], area true, unknown false, routes [5]");
    ("sw-area-route10", "contents false, list false, arrow -, caught [], area true, unknown false, routes [10]");
    ("sw-area-unknown-dragonite", "contents false, list false, arrow -, caught [], area true, unknown true, routes []");
    ("sw-entry-raikou", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
    ("sw-contents", "contents true, list false, arrow -, caught [], area false, unknown false, routes []");
    ("sw-list-001", "contents false, list true, arrow 0, caught [6,7,8], area false, unknown false, routes []");
    ("sw-list-010", "contents false, list true, arrow 5, caught [2,3,4,5,6,8], area false, unknown false, routes []");
    ("sw-list-149", "contents false, list true, arrow 8, caught [3,4,5,6,7,8], area false, unknown false, routes []");
    ("sw-list-243", "contents false, list true, arrow 5, caught [], area false, unknown false, routes []");
    ("sw-list-235", "contents false, list true, arrow 5, caught [], area false, unknown false, routes []");
    ("sw-overworld-route7", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
    ("sw-overworld-gate", "contents false, list false, arrow -, caught [], area false, unknown false, routes []");
  ]
[@@ocamlformat "disable"]

let base image = Filename.remove_extension (Filename.basename image)

let cases label images =
  List.map
    (fun (image, probes) ->
      {
        Table_test.name = Printf.sprintf "%s: %s" label image;
        input = (fun () -> read (measurements probes));
        expectation =
          Option.value (List.assoc_opt (base image) expected) ~default:"?";
      })
    images

let () =
  Table_test.run "dex readers"
    (cases "mgba"
       (Image_probe_fixtures.read_image_probes "fixtures/dex.mgba.probes.jsonl")
    @ cases "mgba shifted"
        (Image_probe_fixtures.read_image_probes
           "fixtures/dex.mgba.shifted.probes.jsonl")
    @ cases "switch"
        (Image_probe_fixtures.read_image_probes
           "fixtures/dex.switch.probes.jsonl")
    @ cases "switch shifted"
        (Image_probe_fixtures.read_image_probes
           "fixtures/dex.switch.shifted.probes.jsonl"))
