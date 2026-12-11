(* Sv_readers.Map_ground on poco_path's reference map: the open sea south and
   east of the lighthouse is sea, the path inland is land, a point off the map
   is neither, and a flat field of the sea's gray is sea while a lighter or a
   varied one is land. *)

open OUnit2
open Matchers

let read_file path = In_channel.with_open_bin path In_channel.input_all

let poco_path () =
  match
    Sv_readers.Gray_pgm.decode (read_file "../../assets/maps/poco_path.pgm")
  with
  | Ok m -> m
  | Error e -> assert_failure ("failed to load poco_path.pgm: " ^ e)

let on_land m (x, y) = Sv_readers.Map_ground.on_land m ~x ~y

let test_open_sea _ =
  let m = poco_path () in
  List.iter
    (fun p -> assert_that (on_land m p) (equal_to (Some false)))
    [ (700., 264.); (600., 400.); (40., 420.) ]

let test_land_inland _ =
  let m = poco_path () in
  List.iter
    (fun p -> assert_that (on_land m p) (equal_to (Some true)))
    [ (240., 264.); (300., 340.) ]

let test_off_the_map _ =
  let m = poco_path () in
  assert_that (on_land m (-1., 10.)) (equal_to None);
  assert_that (on_land m (10., 453.)) (equal_to None)

let field ~gray ~stripe : Sv_readers.Gray_pgm.t =
  let width = 20 and height = 20 in
  {
    width;
    height;
    pixels =
      String.init (width * height) (fun i ->
          Char.chr (if stripe && i mod 2 = 0 then gray + 30 else gray));
  }

let test_flat_sea_gray_is_sea _ =
  assert_that
    (on_land (field ~gray:135 ~stripe:false) (10., 10.))
    (equal_to (Some false))

let test_light_or_varied_is_land _ =
  assert_that
    (on_land (field ~gray:180 ~stripe:false) (10., 10.))
    (equal_to (Some true));
  assert_that
    (on_land (field ~gray:120 ~stripe:true) (10., 10.))
    (equal_to (Some true))

let () =
  run_test_tt_main
    ("SV map ground"
    >::: [
           "open sea reads as sea" >:: test_open_sea;
           "the path inland reads as land" >:: test_land_inland;
           "off the map reads as neither" >:: test_off_the_map;
           "a flat field of the sea's gray is sea" >:: test_flat_sea_gray_is_sea;
           "a light or varied field is land" >:: test_light_or_varied_is_land;
         ])
