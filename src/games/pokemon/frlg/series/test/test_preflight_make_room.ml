(* Route propagation in Preflight_command and Make_room_command, plain-file plan
   copying with route manifest preservation in Make_room_command.write_plans,
   and log/finish lifecycle guarantees in Preflight_command.with_run_log. *)

open OUnit2
open Matchers
open Frlg_series
module M = Frlg_checkpoints.Make_room
module R = Room_policy

let programs = "src/games/pokemon/frlg/programs"

let plan_dir program =
  Result.get_ok
    (Repo_io.Repo_files.require (Filename.concat programs (program ^ "/plans")))

let options_of pairs =
  List.fold_left (fun o (k, v) -> Run_options.set o k v) Run_options.none pairs

let mail_glitch = lazy (plan_dir "glitch/mail_glitch")
let autostory = lazy (plan_dir "autostory")
let roaming = lazy (plan_dir "rng/roaming")

let sample_room =
  lazy
    (let towns = Result.get_ok (Frlg_actions.Fly_towns.load ()) in
     let places = Result.get_ok (Frlg_places.Place_table.load ()) in
     let world =
       Result.get_ok (Frlg_checkpoints.Checkpoint_run.load_world ())
     in
     let center =
       Result.get_ok
         (M.nearest_center towns ~places ~maps:world.maps "CeladonCity")
     in
     let member slot species level moves : R.member =
       { slot; species; level = Some level; moves = Some moves }
     in
     {
       M.center;
       deposits = [ { slot = 2; species = "magikarp" } ];
       party =
         [
           member 1 "blastoise" 59 [ "surf"; "strength" ];
           member 2 "magikarp" 5 [ "splash" ];
           member 3 "pidgey" 24 [ "fly" ];
         ];
       needed_moves = [ "fly" ];
     })

let plan_ids plans =
  List.map (fun (p : Pokemon_engine.Plan.t) -> p.checkpoint.checkpoint_id) plans

let event_ids (p : Pokemon_engine.Plan.t) =
  List.map (fun (e : Pokemon_engine.Plan.event) -> e.id) p.checkpoint.events

let need_descriptions needs = List.map Frlg_checkpoints.Preflight.describe needs

let test_mail_glitch_route_preflight _ =
  let dir = Lazy.force mail_glitch in
  let pre_e4 = options_of [ ("route", "pre_e4") ] in
  let default_plans =
    Result.get_ok
      (Preflight_command.chain_plans ~options:Run_options.none ~plan_dir:dir
         ~from_id:"04-grind-farfetchd" ~to_id:(Some "04-grind-farfetchd") ())
  in
  let pre_e4_plans =
    Result.get_ok
      (Preflight_command.chain_plans ~options:pre_e4 ~plan_dir:dir
         ~from_id:"04-grind-farfetchd" ~to_id:(Some "04-grind-farfetchd") ())
  in
  assert_bool "default 04-grind-farfetchd flies to Indigo Plateau"
    (List.mem "fly_indigo_plateau" (event_ids (List.hd default_plans)));
  assert_that
    (event_ids (List.hd pre_e4_plans))
    (each (not_ (equal_to "fly_indigo_plateau")));
  let default_needs, _ =
    Result.get_ok
      (Preflight_command.needs ~options:Run_options.none ~plan_dir:dir
         ~to_id:(Some "04-grind-farfetchd") "04-grind-farfetchd")
  in
  let pre_e4_needs, _ =
    Result.get_ok
      (Preflight_command.needs ~options:pre_e4 ~plan_dir:dir
         ~to_id:(Some "04-grind-farfetchd") "04-grind-farfetchd")
  in
  assert_that
    (String.concat "\n" (need_descriptions default_needs))
    (contains_substring "knows fly");
  assert_that
    (need_descriptions pre_e4_needs)
    (each (not_ (contains_substring "fly")))

let test_autostory_route_preflight _ =
  let dir = Lazy.force autostory in
  let bulbasaur = options_of [ ("starter", "bulbasaur") ] in
  let bulba_plans =
    Result.get_ok
      (Preflight_command.chain_plans ~options:bulbasaur ~plan_dir:dir
         ~from_id:"06.00" ~to_id:(Some "06.01-ss-anne") ())
  in
  assert_that (plan_ids bulba_plans)
    (elements_are
       [ equal_to "06.00-route6-grind-venusaur"; equal_to "06.01-ss-anne" ]);
  let no_glitch = options_of [ ("use_mail_glitch", "false") ] in
  let plain_plans =
    Result.get_ok
      (Preflight_command.chain_plans ~options:no_glitch ~plan_dir:dir
         ~from_id:"11.03" ~to_id:(Some "12.01") ())
  in
  assert_that (plan_ids plain_plans)
    (elements_are
       [
         equal_to "11.03-safari-zone-surf-and-teeth";
         equal_to "12.01-fuchsia-gym-to-koga";
       ]);
  let glitch_plans =
    Result.get_ok
      (Preflight_command.chain_plans ~options:Run_options.none ~plan_dir:dir
         ~from_id:"11.03" ~to_id:(Some "12.01") ())
  in
  assert_bool "mail_glitch route includes 11.04 overlay"
    (List.mem "11.04-candy-and-party-reset" (plan_ids glitch_plans));
  assert_bool "mail_glitch route visits 15.01 before 12.01"
    (List.mem "15.01-celadon-to-saffron" (plan_ids glitch_plans))

let test_write_plans_copies_route_and_manifest ctx =
  let dir = Lazy.force mail_glitch in
  let out = Filename.concat (bracket_tmpdir ctx) "plans" in
  let res =
    Make_room_command.write_plans ~route:"pre_e4" ~plan_dir:dir ~from_id:"04"
      out (Lazy.force sample_room)
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  let copied = Filename.concat out "04-grind-farfetchd.plan.json" in
  assert_equal ~msg:"copied plan must be a regular file, not a symlink"
    Unix.S_REG (Unix.lstat copied).Unix.st_kind;
  let pre_e4 = options_of [ ("route", "pre_e4") ] in
  assert_that
    (Plan_dir.route_of_options ~plan_dir:out pre_e4)
    (is_some_and (equal_to "pre_e4"));
  let range =
    Result.get_ok
      (Plan_dir.select_range_for ~route:(Some "pre_e4") ~plan_dir:out
         ~from_id:"00-make-room" ~to_id:"05")
  in
  assert_that range.selected
    (elements_are
       [
         equal_to "00-make-room";
         equal_to "04-grind-farfetchd";
         equal_to "05-grind-mr-mime";
       ]);
  let loaded =
    Result.get_ok
      (Plan_dir.load_plan ~route:"pre_e4" ~plan_dir:out "04-grind-farfetchd")
  in
  assert_that (event_ids loaded) (each (not_ (equal_to "fly_indigo_plateau")))

let test_write_plans_preserves_non_lexical_route_order ctx =
  let dir = Lazy.force autostory in
  let out = Filename.concat (bracket_tmpdir ctx) "plans" in
  let res =
    Make_room_command.write_plans ~route:"squirtle_mail_glitch" ~plan_dir:dir
      ~from_id:"11.04" out (Lazy.force sample_room)
  in
  assert_that res (is_ok_and_holds (equal_to ()));
  let range =
    Result.get_ok
      (Plan_dir.select_range_for ~route:(Some "squirtle_mail_glitch")
         ~plan_dir:out ~from_id:"00-make-room" ~to_id:"12.01")
  in
  assert_bool "15.01 stays before 12.01 in copied route manifest"
    (List.mem "15.01-celadon-to-saffron" range.selected);
  assert_equal ~msg:"00-make-room runs first" "00-make-room"
    (List.hd range.selected)

let test_write_plans_without_route_and_fs_error ctx =
  let dir = Lazy.force roaming in
  let out = Filename.concat (bracket_tmpdir ctx) "plans" in
  assert_that
    (Make_room_command.write_plans ~plan_dir:dir ~from_id:"01a" out
       (Lazy.force sample_room))
    (is_ok_and_holds (equal_to ()));
  assert_bool "no routes dir written without route"
    (not (Sys.file_exists (Filename.concat out "routes")));
  assert_that
    (Result.get_ok (Plan_dir.checkpoint_ids out))
    (elements_are
       [
         equal_to "00-make-room";
         equal_to "01a-roamer-chip";
         equal_to "01b-roamer-sleep";
         equal_to "02-roamer-catch";
         equal_to "04-back-to-celio";
       ]);
  assert_that
    (Make_room_command.write_plans ~plan_dir:dir ~from_id:"01a" out
       (Lazy.force sample_room))
    (is_error_and_holds __)

let test_with_run_log_finishes_on_normal_and_exception ctx =
  let runs_dir = bracket_tmpdir ctx in
  let record =
    Result.get_ok
      (Run_record.create ~runs_dir ~checkpoint:"test-cp" ~mode:"preflight")
  in
  let seen = ref None in
  Preflight_command.with_run_log record
    ~finish:(fun outcome -> seen := Some outcome)
    (fun log ->
      log "hello";
      42);
  assert_equal (Some (Some 42)) !seen;
  let story =
    Result.get_ok (Repo_io.File_io.read (Run_record.path record "story.log"))
  in
  assert_that story (contains_substring "hello");
  let exception Boom in
  let aborted = ref None in
  let raised =
    try
      Preflight_command.with_run_log record
        ~finish:(fun outcome -> aborted := Some outcome)
        (fun _ -> raise Boom);
      false
    with Boom -> true
  in
  assert_bool "exception re-raised after finish" raised;
  assert_equal (Some None) !aborted

let () =
  run_test_tt_main
    ("preflight_make_room"
    >::: [
           "mail_glitch route=pre_e4 propagates to preflight"
           >:: test_mail_glitch_route_preflight;
           "autostory starter and use_mail_glitch propagate to preflight"
           >:: test_autostory_route_preflight;
           "write_plans copies resolved route plans and writes manifest"
           >:: test_write_plans_copies_route_and_manifest;
           "write_plans preserves non-lexical route order"
           >:: test_write_plans_preserves_non_lexical_route_order;
           "write_plans works without route and wraps FS errors"
           >:: test_write_plans_without_route_and_fs_error;
           "with_run_log always closes log and runs finish"
           >:: test_with_run_log_finishes_on_normal_and_exception;
         ])
