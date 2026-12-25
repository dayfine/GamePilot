(* A wild RNG that may run on the Switch needs a lead with Spore in move 1
   (Capture_needs.spore_lead), judged by the pre-flight on the lead's summary
   (Need_check); an mGBA one needs none. *)

open OUnit2
open Matchers
open Frlg_checkpoints

type verdict = Preflight.verdict = Ok | Mismatch | Not_read [@@deriving show]

type row = Preflight.row = { need : string; read : string; verdict : verdict }
[@@deriving test_matcher, show]

let stocks = Result.get_ok (Frlg_actions.Mart_plan.load ())

(* A one-event wild RNG plan, its args with [extra] (JSON fields, each after a
   comma). *)
let wild_rng_plan extra =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "w", "title": "Wild RNG", "start": {"anywhere": "outdoors"},
         "events": [
           {"id": "shiny", "kind": "game_action", "action": "wild_rng",
            "args": {"species": "paras", "location": "route_10"%s}}]},
       "execution": {"menu": "full"}}|}
    extra
  |> Yojson.Safe.from_string
  |> Plan_file.decode ~source:"w"
  |> Result.get_ok

let needs ?options ?(extra = "") () =
  Result.get_ok
    (Preflight.needs ?options stocks ~before:None (wild_rng_plan extra))

let non_shiny_options =
  let decl : Run_options.declared list =
    [
      {
        key = "shiny";
        value = One_of [ "true"; "false" ];
        presence = Default "true";
        doc = "";
      };
    ]
  in
  Result.get_ok (Run_options.check decl [ ("shiny", "false") ])

let spore_need =
  Need.Lead_move { move = "spore"; move_slot = 1; for_ = "wild_rng" }

let lead species moves : Room_policy.member =
  { slot = 1; species; level = Some 30; moves = Some moves }

(* The pre-flight's rows for the Spore need, the lead read as [members]. *)
let lead_rows members =
  Preflight.compare [ spore_need ]
    {
      observed = Pokemon_engine.Postcondition_check.nothing_read;
      place = None;
      card = None;
      members;
    }

let need_text = equal_to ~printer:Fun.id "the lead's move 1 is spore (wild_rng)"

let row ~read ~verdict =
  match_row ~need:need_text
    ~read:(equal_to ~printer:Fun.id read)
    ~verdict:(equal_to ~printer:show_verdict verdict)

let has_spore_need = List.mem spore_need

let tests =
  [
    ( "a wild RNG with no frame model needs the Spore lead" >:: fun _ ->
      assert_that (has_spore_need (needs ())) (equal_to true) );
    ( "a wild RNG on the Switch's frame model needs it" >:: fun _ ->
      assert_that
        (has_spore_need (needs ~extra:{|, "frame_model": "switch"|} ()))
        (equal_to true) );
    ( "a wild RNG on mGBA needs none: its misses are not caught" >:: fun _ ->
      assert_that
        (has_spore_need (needs ~extra:{|, "frame_model": "mgba"|} ()))
        (equal_to false) );
    ( "a wild RNG that throws balls only at its misses needs none" >:: fun _ ->
      assert_that
        (has_spore_need
           (needs ~extra:{|, "calibration_catch": "throw_only"|} ()))
        (equal_to false) );
    ( "a wild RNG with shiny=false needs no Spore lead" >:: fun _ ->
      assert_that
        (has_spore_need (needs ~options:non_shiny_options ()))
        (equal_to false) );
    ( "Spore in move 1: ok" >:: fun _ ->
      assert_that
        (lead_rows (Some [ lead "parasect" [ "spore"; "leech-life" ] ]))
        (elements_are [ row ~read:"parasect's move 1 is spore" ~verdict:Ok ]) );
    ( "Spore in move 2: a mismatch" >:: fun _ ->
      assert_that
        (lead_rows (Some [ lead "parasect" [ "leech-life"; "spore" ] ]))
        (elements_are
           [ row ~read:"parasect's move 1 is leech-life" ~verdict:Mismatch ]) );
    ( "the lead's moves not read: not read" >:: fun _ ->
      assert_that
        (lead_rows (Some [ { (lead "parasect" []) with moves = None } ]))
        (elements_are
           [ row ~read:"parasect: moves not read" ~verdict:Not_read ]) );
    ( "the party not read: not read" >:: fun _ ->
      assert_that (lead_rows None)
        (elements_are [ row ~read:"not read" ~verdict:Not_read ]) );
  ]

let () = run_test_tt_main ("spore_lead" >::: tests)
