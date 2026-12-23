(* The egg RNG's aim over the 02 and 03 plans' own args: the single targets
   they always gave, the pair's when asked, one target for both steps, and 03
   following the aim 02's commit was saved for. Console B's trainer IDs. *)

open OUnit2
open Matchers
open Frlg_actions
module C = Frlg_rng.Egg_held_commit

let trainer : Wild_rng_plan.trainer_ids = { tid = Some 15287; sid = Some 51290 }
let held = "02-egg-held.plan.json"
let pickup = "03-egg-pickup.plan.json"
let string = equal_to ~printer:Fun.id

let args file =
  let open Yojson.Safe.Util in
  Yojson.Safe.from_file file |> member "checkpoint" |> member "events"
  |> index 0 |> member "args" |> Json_field.as_object "" |> Result.get_ok

let options pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

let decode_args pairs args =
  Egg_rng_plan.decode ~options:(options pairs) ~fallback:trainer
    ~default_frame_model:"switch" args

let aimed (p : Egg_rng_plan.plan) =
  match Egg_rng_plan.target p with
  | Ok t -> Frlg_rng.Egg_target.describe t.egg
  | Error e -> "no target: " ^ e

let plan ?commit file pairs =
  match (decode_args pairs (args file), commit) with
  | Error _, _ -> assert_failure "does not decode"
  | Ok p, None -> p
  | Ok p, Some c ->
      Egg_held_handoff.with_held_commit ~options:(options pairs) p c
      |> Option.value ~default:p

let target ?commit file pairs = aimed (plan ?commit file pairs)
let pair = ("aim", "pair")
let farfetchd = ("species", "farfetchd")

let old =
  "held 2EC0 advance 602, pickup 4AA3 advance 2001: PID 2825DBC8, square"

let low_pair =
  "held 2EC0 advance 2474, pickup 4D22 advance 4473: PID AE45717F, not shiny; \
   shiny at pickup advance 4472, 4475"

let medium_pair =
  "held 2EC0 advance 1896, pickup 4D22 advance 4012: PID B66F4585, star; shiny \
   at pickup advance 4012, 4013"

(* Each step's target under the same options. *)
let both_steps name pairs expected =
  List.map
    (fun file ->
      Printf.sprintf "%s: %s" file name >:: fun _ ->
      assert_that (target file pairs) (string expected))
    [ held; pickup ]

let target_tests =
  List.concat
    [
      both_steps "no option keeps the old target" [] old;
      both_steps "aim=single is the old target" [ ("aim", "single") ] old;
      both_steps "a medium parent keeps the soonest at medium" [ farfetchd ]
        "held DF04 advance 600, pickup 4AA3 advance 2003: PID 1647E5A9, star";
      both_steps "a medium parent pinned to 602 keeps the old target"
        [ farfetchd; ("held_seed", "2EC0"); ("held_advance", "602") ]
        old;
      both_steps "aim=pair at low compatibility" [ pair ] low_pair;
      both_steps "aim=pair for a traded parent" [ pair; farfetchd ] medium_pair;
      both_steps "a pinned 602 with aim=single"
        [ ("held_seed", "2EC0"); ("held_advance", "602"); ("aim", "single") ]
        old;
      both_steps "a held frame pinned for the pair keeps its pickup"
        [ pair; ("held_seed", "2EC0"); ("held_advance", "2474") ]
        low_pair;
    ]

let commit ?(aim = Frlg_rng.Egg_target.Pair) advance : C.t =
  { species = "farfetchd"; seed = 0x2EC0; advance; verified = true; aim }

(* What an older 02 left on the console: no aim in the file. *)
let old_commit =
  Yojson.Safe.from_string
    {|{"species": "farfetchd", "held_seed": "2EC0", "held_advance": 602,
       "verified": false}|}
  |> C.of_json |> Result.get_ok

let commit_tests =
  let after commit pairs = target ~commit pickup (farfetchd :: pairs) in
  [
    ( "an old 602 commit is aimed at 2001" >:: fun _ ->
      assert_that (after old_commit []) (string old) );
    ( "and still is when the run asks for a pair" >:: fun _ ->
      assert_that (after old_commit [ pair ]) (string old) );
    ( "a pair's commit is aimed at its pair without the option" >:: fun _ ->
      assert_that (after (commit 1896) []) (string medium_pair) );
    ( "a pair's commit on another frame keeps that held frame" >:: fun _ ->
      assert_that
        (String.starts_with ~prefix:"held 2EC0 advance 1897, "
           (after (commit 1897) []))
        (equal_to ~printer:string_of_bool true) );
  ]

let decoded_error pairs json =
  decode_args pairs
    (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))

let refusal_tests =
  [
    ( "an aim that is not single or pair does not decode" >:: fun _ ->
      assert_that (decode_args [ ("aim", "triple") ] (args held)) is_error );
    ( "a pair with no pickup seeds' advances does not decode" >:: fun _ ->
      assert_that
        (decoded_error []
           {|{"phase": "held", "pair": {"held_seed": "2EC0",
              "held_advances": [600, 4000], "pickup_seeds": ["4D22"]}}|})
        is_error );
    ( "a pair asked of a plan with no ranges has no target" >:: fun _ ->
      match decoded_error [ pair ] {|{"phase": "held"}|} with
      | Error _ -> assert_failure "does not decode"
      | Ok p -> assert_that (Egg_rng_plan.target p) is_error );
    ( "the untimed prep takes the option and ignores it" >:: fun _ ->
      match decoded_error [ pair ] {|{"phase": "prep"}|} with
      | Error _ -> assert_failure "does not decode"
      | Ok p ->
          assert_that
            (Result.is_ok (Egg_rng_plan.target p))
            (equal_to ~printer:string_of_bool true) );
  ]

(* The frames 03's eggs may name after a miss, pinned by the commit: both make
   an egg, and neither has a shiny one in the plan's pair ranges. *)
let corrected_tests =
  let found advance = { (commit advance) with verified = false } in
  [
    ( "a pair's frame found with no pair is aimed at its single target"
    >:: fun _ ->
      assert_that
        (target ~commit:(found 1912) pickup [ farfetchd ])
        (string
           "held 2EC0 advance 1912, pickup 4AA3 advance 7577: PID 2C5EDFB2, \
            star") );
    ( "a pair's frame found with no shiny pickup at all has no target"
    >:: fun _ ->
      assert_that
        (Egg_rng_plan.target (plan ~commit:(found 1829) pickup [ farfetchd ]))
        is_error );
  ]

let () =
  run_test_tt_main
    ("egg_aim"
    >::: target_tests @ commit_tests @ corrected_tests @ refusal_tests)
