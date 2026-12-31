(* Lazy template caching in Standard_center: repeated ground- and second-floor
   builds reuse the parsed template grids while keeping each Center's own name,
   warps, and people. *)

open OUnit2
open Matchers
open Grid_maps
module Center = Frlg_overworld.Standard_center

let cinnabar = "CinnabarIsland_PokemonCenter_1F"
let viridian = "ViridianCity_PokemonCenter_1F"
let one_island = "OneIsland_PokemonCenter_1F"

let outside map : Map_features.warp_destination =
  { to_map = map; to_point = "warp_3" }

let room center town = Center.room ~center ~outside:(outside town)

let both r1 r2 =
  match (r1, r2) with
  | Ok a, Ok b -> Ok (a, b)
  | Error e, _ | _, Error e -> Error e

let bool = equal_to ~printer:string_of_bool
let text = equal_to ~printer:Fun.id
let tiles_shared (a, b) = a.Map_data.tiles == b.Map_data.tiles

let cases =
  [
    ( "repeated room calls return equal ground-floor maps" >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room cinnabar "CinnabarIsland"))
        (is_ok_and_holds (field (fun (a, b) -> a = b) (bool true))) );
    ( "repeated room calls reuse the parsed ground-floor tile grid" >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room cinnabar "CinnabarIsland"))
        (is_ok_and_holds (field tiles_shared (bool true))) );
    ( "different Centers share the parsed ground-floor tile grid" >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room viridian "ViridianCity"))
        (is_ok_and_holds (field tiles_shared (bool true))) );
    ( "different Centers keep their own names when sharing the ground-floor \
       template"
    >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room viridian "ViridianCity"))
        (is_ok_and_holds
           (pair
              (field (fun (m : Map_data.t) -> m.name) (text cinnabar))
              (field (fun (m : Map_data.t) -> m.name) (text viridian)))) );
    ( "different Centers keep their own warps when sharing the ground-floor \
       template"
    >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room viridian "ViridianCity"))
        (is_ok_and_holds
           (field
              (fun (a, b) -> a.Map_data.warps <> b.Map_data.warps)
              (bool true))) );
    ( "different Centers keep their own objects when sharing the ground-floor \
       template"
    >:: fun _ ->
      assert_that
        (both (room cinnabar "CinnabarIsland") (room viridian "ViridianCity"))
        (is_ok_and_holds
           (field
              (fun (a, b) -> a.Map_data.objects <> b.Map_data.objects)
              (bool true))) );
    ( "repeated upstairs_room calls return equal second-floor maps" >:: fun _ ->
      assert_that
        (both
           (Center.upstairs_room ~center:cinnabar)
           (Center.upstairs_room ~center:cinnabar))
        (is_ok_and_holds (field (fun (a, b) -> a = b) (bool true))) );
    ( "repeated upstairs_room calls reuse the parsed second-floor tile grid"
    >:: fun _ ->
      assert_that
        (both
           (Center.upstairs_room ~center:cinnabar)
           (Center.upstairs_room ~center:cinnabar))
        (is_ok_and_holds (field tiles_shared (bool true))) );
    ( "different Centers share the parsed second-floor tile grid" >:: fun _ ->
      assert_that
        (both
           (Center.upstairs_room ~center:cinnabar)
           (Center.upstairs_room ~center:viridian))
        (is_ok_and_holds (field tiles_shared (bool true))) );
    ( "different Centers keep their own second-floor names" >:: fun _ ->
      assert_that
        (both
           (Center.upstairs_room ~center:cinnabar)
           (Center.upstairs_room ~center:viridian))
        (is_ok_and_holds
           (pair
              (field
                 (fun (m : Map_data.t) -> m.name)
                 (text "CinnabarIsland_PokemonCenter_2F"))
              (field
                 (fun (m : Map_data.t) -> m.name)
                 (text "ViridianCity_PokemonCenter_2F")))) );
    ( "non-standard Center returns an error for room" >:: fun _ ->
      assert_that
        (room one_island "OneIsland")
        (is_error_and_holds
           (text
              "OneIsland_PokemonCenter_1F does not use LAYOUT_POKEMON_CENTER_1F"))
    );
    ( "non-standard Center returns an error for upstairs_room" >:: fun _ ->
      assert_that
        (Center.upstairs_room ~center:one_island)
        (is_error_and_holds
           (text
              "OneIsland_PokemonCenter_1F does not use LAYOUT_POKEMON_CENTER_1F"))
    );
  ]

let () = run_test_tt_main ("standard_center_cache" >::: cases)
