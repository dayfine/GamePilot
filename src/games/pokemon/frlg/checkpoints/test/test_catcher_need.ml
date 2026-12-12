(* A roamer catch needs its catcher (Catcher_needs): a member of the species at
   the level that knows the three moves, judged by the pre-flight on the
   party's summaries (Need_check). *)

open OUnit2
open Matchers
open Frlg_checkpoints

type verdict = Preflight.verdict = Ok | Mismatch | Not_read [@@deriving show]

type row = Preflight.row = { need : string; read : string; verdict : verdict }
[@@deriving test_matcher, show]

let catch_plan =
  {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
     "checkpoint": {"id": "c", "title": "Catch", "start": {"anywhere": "outdoors"},
       "events": [
         {"id": "catch", "kind": "game_action", "action": "roamer_catch",
          "args": {"species": "raikou", "ball": "luxury-ball", "balls": 60,
                   "catcher": "haunter", "catcher_level": 100,
                   "trap_move": "mean-look", "chip_move": "night-shade",
                   "status_move": "hypnosis"}}]},
     "execution": {"menu": "full"}}|}
  |> Yojson.Safe.from_string
  |> Plan_file.decode ~source:"c"
  |> Result.get_ok

let catcher_need =
  Need.Catcher
    {
      species = "haunter";
      min_level = 100;
      moves = [ "mean-look"; "night-shade"; "hypnosis" ];
      for_ = "roamer_catch";
    }

let haunter ?(slot = 2) level moves : Room_policy.member =
  { slot; species = "haunter"; level; moves }

let rows members =
  Preflight.compare [ catcher_need ]
    {
      observed = Pokemon_engine.Postcondition_check.nothing_read;
      place = None;
      card = None;
      members;
    }

let need_text =
  equal_to ~printer:Fun.id
    "haunter at Lv 100 or more knowing mean-look, night-shade, hypnosis \
     (roamer_catch)"

let row ~read ~verdict =
  match_row ~need:need_text
    ~read:(equal_to ~printer:Fun.id read)
    ~verdict:(equal_to ~printer:show_verdict verdict)

let trained = [ "mean-look"; "night-shade"; "hypnosis"; "curse" ]

let tests =
  [
    ( "a roamer catch needs its catcher" >:: fun _ ->
      assert_that
        (Result.get_ok (Preflight.catchers [ catch_plan ]))
        (equal_to [ catcher_need ]) );
    ( "the pre-flight of the catch needs it too" >:: fun _ ->
      let stocks = Result.get_ok (Frlg_actions.Mart_plan.load ()) in
      assert_that
        (List.mem catcher_need
           (Result.get_ok (Preflight.needs stocks ~before:None catch_plan)))
        (equal_to true) );
    ( "a Lv 100 Haunter with the moves: ok" >:: fun _ ->
      assert_that
        (rows (Some [ haunter (Some 100) (Some trained) ]))
        (elements_are
           [
             row
               ~read:
                 "haunter Lv 100 knowing mean-look, night-shade, hypnosis, \
                  curse"
               ~verdict:Ok;
           ]) );
    ( "below Lv 100: a mismatch" >:: fun _ ->
      assert_that
        (rows (Some [ haunter (Some 64) (Some trained) ]))
        (elements_are
           [
             row
               ~read:
                 "haunter Lv 64 knowing mean-look, night-shade, hypnosis, curse"
               ~verdict:Mismatch;
           ]) );
    ( "no Mean Look: a mismatch" >:: fun _ ->
      assert_that
        (rows
           (Some [ haunter (Some 100) (Some [ "hypnosis"; "night-shade" ]) ]))
        (elements_are
           [
             row ~read:"haunter Lv 100 knowing hypnosis, night-shade"
               ~verdict:Mismatch;
           ]) );
    ( "no Haunter: a mismatch" >:: fun _ ->
      assert_that (rows (Some []))
        (elements_are [ row ~read:"no haunter in the party" ~verdict:Mismatch ])
    );
    ( "its moves not read: not read" >:: fun _ ->
      assert_that
        (rows (Some [ haunter (Some 100) None ]))
        (elements_are [ row ~read:"level or moves not read" ~verdict:Not_read ])
    );
  ]

let () = run_test_tt_main ("catcher_need" >::: tests)
