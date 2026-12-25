(* The misses Rng_miss_calibration keeps in the console's file across runs: a
   miss of one Pokémon at several advances waits in later runs, and is neither
   dropped by a newer miss nor saved again when one decides it. *)

open OUnit2
open Matchers
open Frlg_actions
module MS = Frlg_rng.Rng_miss_search
module C = Frlg_rng.Switch_rng_calibration
module H = Frlg_rng.Rng_miss_history

let get = function Ok v -> v | Error e -> assert_failure e
let console_id = "console-b"
let location = "tanoby_ruins_liptoo_chamber"
let now_s = 0.0
let int = equal_to ~printer:string_of_int

let hit ~pid advance_delta : MS.hit =
  {
    seed_index = 0;
    seed = 0;
    delay_ms = 0;
    advance = 1000 + advance_delta;
    pid;
    seed_delta_frames = 0;
    delay_delta_ms = 0;
    advance_delta;
  }

(* One Pokémon at each of these advances from the target. *)
let miss ~pid = List.map (hit ~pid)
let unown_1 = miss ~pid:1l [ 4; 40 ]
let unown_2 = miss ~pid:2l [ 90; 150 ]
let unown_3 = miss ~pid:3l [ 300; 420 ]
let exact = miss ~pid:4l [ 4 ]
let load path = get (C.load_console ~path ~console_id ())

(* Two Pokémon fit it, at the advances [unown_1] fits: the saved miss cannot
   tell them apart, so it waits in its own run until another settles it. *)
let tie = [ hit ~pid:5l 4; hit ~pid:6l 40 ]

(* A run started from the file, as a hunt starts, with these misses, of
   which [tie] alone leaves the offsets undecided. *)
let run_missing path misses =
  let saved_entry = load path in
  let persistence =
    Rng_miss_calibration.persistence ~path ~location ?saved_entry ~console_id
      ~press_sequence:Wild ~now_s ()
  in
  let boot, ingame =
    match saved_entry with
    | None -> (0, 0)
    | Some e -> (e.boot_offset_ms, C.ingame_offset ~location e Wild)
  in
  let miss calibrator hits =
    let correction =
      Rng_miss_calibration.rolling ~calibrator ~used_boot_offset_ms:boot
        ~used_ingame_offset:ingame ~used_csf_offset:0.0
    in
    match
      Rng_miss_calibration.decide ~log:ignore ~label:"Wild RNG" ~persistence
        ~force_finish:true correction hits
    with
    | Decided (calibrator, estimate) ->
        assert_that (Option.is_none estimate)
          (equal_to ~printer:string_of_bool (hits = tie));
        calibrator
    | Undetermined -> assert_failure "a forced miss is undetermined"
  in
  let carried =
    Rng_miss_calibration.carried_calibrator (Some persistence)
      ~used_boot_offset_ms:boot ~used_ingame_offset:ingame
  in
  ignore (List.fold_left miss carried misses)

(* The advances each saved miss fits, newest first. *)
let saved_after runs =
  let path = Filename.temp_file "gp_saved_misses_" ".json" in
  Sys.remove path;
  List.iter (run_missing path) runs;
  let saved =
    match load path with
    | None -> assert_failure "nothing saved"
    | Some e -> C.miss_history ~location ~now_s e Wild
  in
  Sys.remove path;
  List.map (fun (s : H.sample) -> List.length s.candidates) saved

let tests =
  [
    ( "a newer miss keeps the waiting ones" >:: fun _ ->
      assert_that
        (saved_after [ [ unown_1 ]; [ unown_2 ]; [ unown_3 ] ])
        (elements_are [ int 2; int 2; int 2 ]) );
    ( "a waiting miss another decides is saved once" >:: fun _ ->
      assert_that
        (saved_after [ [ exact ]; [ unown_1 ]; [ exact ] ])
        (elements_are [ int 1; int 2; int 1 ]) );
    ( "a run's own tie is saved beside a waiting miss" >:: fun _ ->
      assert_that
        (saved_after [ [ unown_1 ]; [ tie; exact ] ])
        (elements_are [ int 1; int 1; int 2 ]) );
    ( "a full history drops its oldest miss" >:: fun _ ->
      let waiting i =
        [ miss ~pid:(Int32.of_int i) [ 100 * i; (100 * i) + 50 ] ]
      in
      assert_that
        (saved_after ([ exact ] :: List.init H.max_samples waiting))
        (elements_are (List.init H.max_samples (fun _ -> int 2))) );
  ]

let () = run_test_tt_main ("saved miss history" >::: tests)
