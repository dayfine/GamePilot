(* Sv_readers.Standout_pokemon with a made-up area, in which everything found is
   a Pokémon and only what is wide is doubtful. *)
open OUnit2
open Matchers
module Standout = Sv_readers.Standout_pokemon

let where (b : Wire.Blob_find.blob) : Sv_readers.Overworld_pokemon.sighting =
  { x = b.x; y = b.y; w = b.w; h = b.h; grass = 1. }

let area : Standout.area =
  {
    id = "made_up";
    search =
      Wire.Blob_find.params
        ~filters:
          [ Switch.Find_probe.filter { min = 0xff000000; max = 0xff0000ff } ]
        ~min_area:1. ();
    pokemon = List.map where;
    doubtful =
      (fun found ->
        List.filter (fun (b : Wire.Blob_find.blob) -> b.w > 50.) found
        |> List.map where);
  }

let piece ~x ~y ~w ~h : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill = 1.;
    stray = None;
    score = None;
    overlap = None;
    ground = None;
  }

(* The tall one starts higher up than the far one and ends lowest of all. *)
let far = piece ~x:100. ~y:300. ~w:20. ~h:20.
let near = piece ~x:200. ~y:600. ~w:80. ~h:50.
let tall = piece ~x:300. ~y:200. ~w:30. ~h:700.

let frame id blobs : Effects.measurements =
  { seq = 1; t_ms = 0.; probes = [ (id, Wire.Find { blobs }) ] }

let lefts = List.map (fun (s : Sv_readers.Overworld_pokemon.sighting) -> s.x)
let stand_at places = elements_are (List.map float_equal places)
let bool_is = equal_to ~printer:string_of_bool

let nearest_first _ =
  assert_that
    (lefts (Standout.sightings area (frame area.id [ far; tall; near ])))
    (stand_at [ 300.; 200.; 100. ])

let doubtful_is_the_area's _ =
  assert_that
    (lefts (Standout.doubtful area (frame area.id [ far; tall; near ])))
    (stand_at [ 200. ])

let looked_at_with_none_found _ =
  let m = frame area.id [] in
  assert_that (Standout.looked area m) (bool_is true);
  assert_that (Standout.sightings area m) is_empty

let another_area's_frame _ =
  let m = frame "another" [ near ] in
  assert_that (Standout.looked area m) (bool_is false);
  assert_that (Standout.sightings area m) is_empty;
  assert_that (Standout.doubtful area m) is_empty

let () =
  run_test_tt_main
    ("standout_area"
    >::: [
           "the nearest comes first" >:: nearest_first;
           "the area says what is doubtful" >:: doubtful_is_the_area's;
           "a frame looked at with none" >:: looked_at_with_none_found;
           "a frame searched for another area" >:: another_area's_frame;
         ])
