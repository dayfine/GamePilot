(* Regression test for Line_reading.upload_many and Mail_fields.read_field:
   stops on an undrawable candidate before uploading any template. The fake
   effect handler counts Upload_template effects without a live daemon. *)

open OUnit2
open Matchers
open Frlg_text

let count_uploads f =
  let uploads = ref 0 in
  let effc (type a) (eff : a Effect.t) =
    match eff with
    | Effects.Upload_template _ ->
        Some
          (fun (k : (a, _) Effect.Deep.continuation) ->
            incr uploads;
            Effect.Deep.continue k "fake_hash")
    | _ -> None
  in
  let res = Effect.Deep.match_with f () { retc = Fun.id; exnc = raise; effc } in
  (!uploads, res)

let () =
  run_test_tt_main
    ("upload_many"
    >::: [
           ( "mail_fields.read_field uploads nothing on draw error" >:: fun _ ->
             let glyphs =
               Result.get_ok
                 (Glyph_table.of_string
                    "bb 2 0041 ../##/##/##/##/##/##/##/##/##/##/##/##/..\n")
             in
             let uploads, res =
               count_uploads (fun () ->
                   Mail_fields.read_field glyphs ~row:0
                     ~left:Mail_fields.first_left [ "A"; "?" ])
             in
             assert_that uploads (equal_to ~printer:string_of_int 0);
             assert_that (Result.is_error res)
               (equal_to ~printer:string_of_bool true) );
         ])
