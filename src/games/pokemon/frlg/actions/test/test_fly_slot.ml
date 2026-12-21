(* The member a Fly uses: the plan's slot, else the run's fly_slot option, else
   the member whose moves (read once) include FLY, or a fast failure
   (Fly_args.slot); and FLY's row on that member's menu as read,
   or a fast failure when the menu lists no FLY (Fly.fly_row). *)

open OUnit2
open Matchers
open Frlg_actions

type cause = Pokemon_engine.Failure.cause = {
  code : string;
  detail : string;
  repeats : bool;
}
[@@deriving test_matcher, show]

let int = equal_to ~printer:string_of_int
let text = equal_to ~printer:Fun.id

let options pairs =
  Result.get_ok
    (Run_options.check
       [
         {
           key = Fly_args.option_key;
           value = Int_range (1, 6);
           presence = Optional;
           doc = "the slot that flies";
         };
       ]
       pairs)

let request ?slot () =
  let args =
    ("town", `String "PewterCity")
    :: Option.fold ~none:[] ~some:(fun n -> [ ("slot", `Int n) ]) slot
  in
  Result.get_ok (Fly_args.decode args)

let menu moves = Some { Member_menu_moves.field_moves = moves }

let member slot moves : Room_policy.member =
  { slot; species = "PIDGEOT"; level = Some 40; moves }

(* The party read, counting its calls. *)
let party ?(reads = ref 0) members : Fly_args.game_steps =
  {
    read_party_moves =
      (fun () ->
        incr reads;
        Ok members);
  }

let no_fly = party [ member 1 (Some [ "tackle" ]) ]

let fly_in_3 =
  party
    [
      member 1 (Some [ "tackle" ]);
      member 2 None;
      member 3 (Some [ "gust"; "fly" ]);
    ]

let fails_as code =
  is_error_and_holds (match_cause ~code:(text code) ~detail:__ ~repeats:__)

let slot_tests =
  [
    ( "the run's fly_slot names the slot" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly (options [ ("fly_slot", "4") ]) (request ()))
        (is_ok_and_holds (int 4)) );
    ( "the plan's slot wins over the option" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly
           (options [ ("fly_slot", "4") ])
           (request ~slot:2 ()))
        (is_ok_and_holds (int 2)) );
    ( "neither: the member that knows FLY, slot 3" >:: fun _ ->
      assert_that
        (Fly_args.slot fly_in_3 (options []) (request ()))
        (is_ok_and_holds (int 3)) );
    ( "console B's party (lowercase ids as read): pidgeotto in slot 3"
    >:: fun _ ->
      let console_b =
        party
          [
            member 1 (Some [ "spore"; "false-swipe"; "pursuit"; "stun-spore" ]);
            member 2
              (Some [ "surf"; "body-slam"; "confuse-ray"; "perish-song" ]);
            member 3 (Some [ "wing-attack"; "gust"; "quick-attack"; "fly" ]);
            member 4 (Some [ "absorb"; "sweet-scent"; "cut"; "poison-powder" ]);
          ]
      in
      assert_that
        (Fly_args.slot console_b (options []) (request ()))
        (is_ok_and_holds (int 3)) );
    ( "a given slot reads no party" >:: fun _ ->
      let reads = ref 0 in
      let steps = party ~reads [ member 3 (Some [ "fly" ]) ] in
      ignore (Fly_args.slot steps (options [ ("fly_slot", "4") ]) (request ()));
      ignore (Fly_args.slot steps (options []) (request ~slot:2 ()));
      assert_that !reads (int 0) );
    ( "the plan's slot wins over the member that knows FLY" >:: fun _ ->
      assert_that
        (Fly_args.slot fly_in_3 (options []) (request ~slot:2 ()))
        (is_ok_and_holds (int 2)) );
    ( "no member knows FLY: fails fast as fly_slot_unset" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly (options []) (request ()))
        (fails_as "fly_slot_unset") );
    ( "fly_slot_unset repeats: a retry cannot help" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly (options []) (request ()))
        (is_error_and_holds
           (match_cause ~code:__ ~detail:__ ~repeats:(equal_to true))) );
    ( "fly_slot_unset says no member knows Fly" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly (options []) (request ()))
        (is_error_and_holds
           (match_cause ~code:__
              ~detail:(contains_substring "no party member knows Fly")
              ~repeats:__)) );
    ( "fly_slot_unset says which option to pass" >:: fun _ ->
      assert_that
        (Fly_args.slot no_fly (options []) (request ()))
        (is_error_and_holds
           (match_cause ~code:__
              ~detail:(contains_substring "--options fly_slot=N")
              ~repeats:__)) );
    ( "a plan's menu_row is refused: the row is read" >:: fun _ ->
      assert_that
        (Fly_args.decode
           [ ("town", `String "PewterCity"); ("menu_row", `Int 2) ])
        (is_error_and_holds __) );
  ]

let row_tests =
  [
    ( "FLY alone: the row after SUMMARY" >:: fun _ ->
      assert_that
        (Fly.fly_row ~slot:3 (menu [ Some "fly" ]))
        (is_ok_and_holds (int 1)) );
    ( "FLY after CUT: row 2" >:: fun _ ->
      assert_that
        (Fly.fly_row ~slot:3 (menu [ Some "cut"; Some "fly" ]))
        (is_ok_and_holds (int 2)) );
    ( "a menu with no FLY: fails fast as fly_slot_no_fly" >:: fun _ ->
      assert_that
        (Fly.fly_row ~slot:3 (menu [ Some "cut" ]))
        (fails_as "fly_slot_no_fly") );
    ( "no field moves at all: fly_slot_no_fly" >:: fun _ ->
      assert_that (Fly.fly_row ~slot:3 (menu [])) (fails_as "fly_slot_no_fly")
    );
    ( "fly_slot_no_fly repeats" >:: fun _ ->
      assert_that
        (Fly.fly_row ~slot:3 (menu [ Some "cut" ]))
        (is_error_and_holds
           (match_cause ~code:__ ~detail:__ ~repeats:(equal_to true))) );
    ( "a row not read and no FLY: fly_menu_unread" >:: fun _ ->
      assert_that
        (Fly.fly_row ~slot:3 (menu [ None ]))
        (fails_as "fly_menu_unread") );
    ( "no menu read: fly_menu_unread" >:: fun _ ->
      assert_that (Fly.fly_row ~slot:3 None) (fails_as "fly_menu_unread") );
  ]

let () = run_test_tt_main ("fly_slot" >::: slot_tests @ row_tests)
