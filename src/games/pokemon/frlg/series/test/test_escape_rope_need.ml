(* Escape_rope_need: the ropes the repo's own plans need at their start, and
   what a count of the bag says of them. No fakes: the bag is not opened. *)

open OUnit2
open Matchers
open Frlg_series

let programs = "src/games/pokemon/frlg/programs"

(* The ropes the checkpoint of the program folder needs, or why not. *)
let ropes folder id =
  let ( let* ) = Result.bind in
  let* plan_dir =
    Repo_io.Repo_files.require
      (Filename.concat programs (Filename.concat folder "plans"))
  in
  let* plan = Plan_dir.load_plan ~plan_dir id in
  Escape_rope_need.of_plan ~options:Run_options.none plan

let needs count (folder, id) =
  assert_that (ropes folder id)
    (is_ok_and_holds (equal_to ~printer:string_of_int count))

let test_of_plan _ =
  needs 1 ("dex/legendaries", "33-leave-cerulean-cave");
  (* The rope is in a fragment of the plan. *)
  needs 1 ("dex/collection", "100-unown");
  needs 0 ("dex/collection", "65-magikarp")

let judged ~needed held = Escape_rope_need.judge ~needed held

let test_judge _ =
  assert_that
    (judged ~needed:1 (Some 0))
    (is_error_and_holds
       (equal_to ~printer:Fun.id
          "it leaves by Escape Rope: needs 1, the bag holds 0"));
  assert_that (judged ~needed:1 (Some 1)) (is_ok_and_holds (equal_to ()));
  assert_that (judged ~needed:1 None) (is_ok_and_holds (equal_to ()))

let () =
  run_test_tt_main
    ("escape_rope_need"
    >::: [
           "the ropes a plan needs at its start" >:: test_of_plan;
           "a count below the need stops the run; none read does not"
           >:: test_judge;
         ])
