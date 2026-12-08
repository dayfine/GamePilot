(* PNG files of stored deflate blocks: the chunks a decoder reads, the
   scanlines inside the zlib stream, and the sizes refused. *)

open OUnit2
open Matchers

let be32 s pos = Int32.to_int (String.get_int32_be s pos) land 0xFFFFFFFF

(* The file's chunks as (kind, data), checking each one's length. *)
let chunks png =
  let rec go pos acc =
    if pos >= String.length png then List.rev acc
    else
      let len = be32 png pos in
      let kind = String.sub png (pos + 4) 4 in
      go (pos + 12 + len) ((kind, String.sub png (pos + 8) len) :: acc)
  in
  go 8 []

(* The bytes of a zlib stream of stored blocks. *)
let inflate_stored z =
  let buf = Buffer.create 64 in
  let rec go pos =
    let final = Char.code z.[pos] land 1 = 1 in
    let len = String.get_uint16_le z (pos + 1) in
    Buffer.add_string buf (String.sub z (pos + 5) len);
    if not final then go (pos + 5 + len)
  in
  go 2;
  Buffer.contents buf

let encoded = function
  | Ok png -> png
  | Error e -> assert_failure ("encode refused: " ^ e)

let test_gray _ =
  let png =
    encoded
      (Png_encoding.encode_gray ~width:3 ~height:2 "\001\002\003\004\005\006")
  in
  assert_that (String.sub png 0 8)
    (equal_to ~printer:String.escaped "\137PNG\r\n\026\n");
  let cs = chunks png in
  assert_that (List.map fst cs)
    (equal_to ~printer:(String.concat ",") [ "IHDR"; "IDAT"; "IEND" ]);
  let ihdr = List.assoc "IHDR" cs in
  assert_that
    (be32 ihdr 0, be32 ihdr 4, Char.code ihdr.[8], Char.code ihdr.[9])
    (equal_to (3, 2, 8, 0));
  assert_that
    (inflate_stored (List.assoc "IDAT" cs))
    (equal_to ~printer:String.escaped "\000\001\002\003\000\004\005\006");
  (* IEND's CRC is the same in every PNG. *)
  assert_that
    (be32 png (String.length png - 4))
    (equal_to ~printer:string_of_int 0xAE426082)

let test_rgb _ =
  let png =
    encoded (Png_encoding.encode_rgb ~width:1 ~height:1 "\010\020\030")
  in
  let cs = chunks png in
  assert_that (Char.code (List.assoc "IHDR" cs).[9]) (equal_to 2);
  assert_that
    (inflate_stored (List.assoc "IDAT" cs))
    (equal_to ~printer:String.escaped "\000\010\020\030")

let test_refused _ =
  assert_that (Png_encoding.encode_gray ~width:2 ~height:2 "abc") is_error;
  assert_that (Png_encoding.encode_rgb ~width:0 ~height:1 "") is_error

let test_width _ =
  let png = encoded (Png_encoding.encode_gray ~width:3 ~height:2 "abcdef") in
  assert_that (Png_encoding.width png)
    (is_some_and (equal_to ~printer:string_of_int 3));
  assert_that (Png_encoding.width (String.sub png 0 19)) is_none;
  assert_that (Png_encoding.width ("GIF89a" ^ String.make 20 '\000')) is_none

let () =
  run_test_tt_main
    ("png_encoding"
    >::: [
           "gray" >:: test_gray;
           "rgb" >:: test_rgb;
           "refused" >:: test_refused;
           "width" >:: test_width;
         ])
