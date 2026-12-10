(* Party_look: the kept look and its members round-trip, load as none when
   there is none or after a drop, and are kept per save. Runs in a temporary
   folder. *)

open OUnit2
open Matchers
open Frlg_series

let save = Census_cache.Console "console-b"
let with_config f = f (Filename.temp_dir "party_look_" "")
let ok = function Ok v -> v | Error e -> assert_failure e

(* 18 boxes of 2 by 2 pixels, each pixel [v]. *)
let look v =
  let box =
    `Assoc
      [
        ("width", `Int 2);
        ("height", `Int 2);
        ("pixels", `String (Wire.Base64.encode (String.make 4 (Char.chr v))));
      ]
  in
  ok
    (Frlg_readers.Party_menu_text.of_json ~where:""
       (`List (List.init 18 (fun _ -> box))))

let member slot species : Room_policy.member =
  { slot; species; level = Some 100; moves = Some [ "spore"; "cut" ] }

let kept =
  {
    Party_look.look = look 120;
    party =
      {
        Party_cache.run = "2026-12-09-09-ruby-path-preflight-2";
        members = [ member 1 "parasect"; member 2 "blastoise" ];
      };
  }

let runs = Option.map (fun (t : Party_look.t) -> t.party.run)
let run_is = equal_to ~printer:(Option.value ~default:"none")

let cases =
  [
    ( "the JSON round-trips" >:: fun _ ->
      let back = ok (Party_look.of_json ~where:"" (Party_look.to_json kept)) in
      assert_that back.party (equal_to kept.party);
      assert_that
        (Frlg_readers.Party_menu_text.same back.look kept.look)
        (equal_to true) );
    ( "kept: loads; dropped: none" >:: fun _ ->
      with_config (fun dir ->
          assert_that (runs (ok (Party_look.load ~dir save))) (run_is None);
          ok (Party_look.store ~dir save kept);
          assert_that
            (runs (ok (Party_look.load ~dir save)))
            (run_is (Some kept.party.run));
          ok (Party_look.drop ~dir save);
          ok (Party_look.drop ~dir save);
          assert_that (runs (ok (Party_look.load ~dir save))) (run_is None)) );
    ( "a pass does not age it, unlike the kept party" >:: fun _ ->
      with_config (fun dir ->
          ok (Party_look.store ~dir save kept);
          ok (Census_cache.mark_pass ~dir save);
          assert_that
            (runs (ok (Party_look.load ~dir save)))
            (run_is (Some kept.party.run))) );
    ( "another save's look is not this one's" >:: fun _ ->
      with_config (fun dir ->
          ok (Party_look.store ~dir (Census_cache.Console "console-a") kept);
          assert_that (runs (ok (Party_look.load ~dir save))) (run_is None)) );
    ( "a look with the wrong boxes is an error" >:: fun _ ->
      assert_that
        (Party_look.of_json ~where:""
           (`Assoc
              [ ("look", `List []); ("party", Party_cache.to_json kept.party) ]))
        is_error );
  ]

let () = run_test_tt_main ("party look" >::: cases)
