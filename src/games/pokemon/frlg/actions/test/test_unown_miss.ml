(* Rng_miss_calibration on an Unown miss in Monean Chamber, a seed row late: its
   Summary fits one Pokémon at many advances, so the run and the console's file
   get the seed's correction alone. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Frlg_rng
module RC = Frlg_rng.Rolling_calibrator
module C = Frlg_rng.Switch_rng_calibration

let get = function Ok v -> v | Error e -> assert_failure e

let decoded = function
  | Ok plan -> plan
  | Error _ -> assert_failure "the plan does not decode"

let some = function Some v -> v | None -> assert_failure "expected a value"
let location = "tanoby_ruins_monean_chamber"
let console_id = "console-b"
let now_s = 0.0
let one_frame_ms = 17
let int = equal_to ~printer:string_of_int

let plan () =
  Printf.sprintf
    {|{"species": "unown", "location": "%s", "tid": 15287, "sid": 51290,
       "frame_model": "switch"}|}
    location
  |> Yojson.Safe.from_string |> Json_field.as_object "" |> get
  |> Wild_rng_plan.decode |> decoded

(* The Summary of the Unown one seed row after the target's, 15 advances late. *)
let late_miss plan slots (tgt : R.Wild_target.t) : R.Rng_miss_search.observation
    =
  let delays, seeds =
    get
      (Wild_rng_plan.seed_column_of ~seeds:plan.Wild_rng_plan.seeds
         ~seed_shift:plan.seed_shift)
  in
  let row =
    some
      (R.Rng_miss_search.find_seed_index ~delays ~seeds ~seed:tgt.seed
         ~table_delay_ms:tgt.table_delay_ms)
  in
  let state =
    R.Rng_state.of_seed
      ~seed:seeds.(row + 1)
      ~advance:(tgt.advance + 15) Method1
  in
  let e = R.Wild_encounter.pokemon_of_state state slots ~super_rod:false in
  let base = some (R.Base_stats.find (get (R.Base_stats.load ())) "unown") in
  {
    nature = Some e.pokemon.nature;
    gender = Genderless;
    level = e.level;
    stats =
      Some
        (R.Base_stats.compute_stats ~base:base.base ~nature:e.pokemon.nature
           ~ivs:e.pokemon.ivs ~level:e.level);
  }

(* The miss calibrated from no offsets, saving to [path]. *)
let calibrate ~path =
  let plan = plan () in
  let slots = get (Wild_rng_plan.slots plan) in
  let tgt = get (Wild_rng_plan.target plan) in
  Rng_miss_calibration.report_and_calibrate ~log:ignore ~label:"Wild RNG"
    ~species:"unown"
    ~encounter:(Wild { slots; super_rod = false })
    ~target:
      {
        seeds = plan.seeds;
        seed_shift = plan.seed_shift;
        seed = tgt.seed;
        delay_ms = tgt.table_delay_ms;
        advance = tgt.advance;
      }
    ~persistence:
      (Rng_miss_calibration.persistence ~path ~location ~console_id
         ~press_sequence:Wild ~now_s ())
    (Rng_miss_calibration.rolling ~calibrator:RC.empty ~used_boot_offset_ms:0
       ~used_ingame_offset:0 ~used_csf_offset:0.0)
    (late_miss plan slots tgt)

let tests =
  [
    ( "an Unown miss corrects the seed alone, in the run and the file"
    >:: fun ctxt ->
      let path = Filename.concat (bracket_tmpdir ctxt) "calibration.json" in
      let state, estimate = calibrate ~path in
      let e = some estimate in
      assert_that e.boot_offset_ms (int (-one_frame_ms));
      assert_that e.ingame_offset (int 0);
      assert_that
        (List.exists
           (fun (s : RC.sample) -> List.length s.candidates > 1)
           (RC.samples state))
        (equal_to true);
      let saved = some (get (C.load_console ~path ~console_id ())) in
      assert_that saved.boot_offset_ms (int (-one_frame_ms));
      assert_that (C.ingame_offset ~location saved Wild) (int 0);
      assert_that
        (List.length (C.miss_history ~location ~now_s saved Wild))
        (int 1) );
  ]

let () = run_test_tt_main ("unown miss" >::: tests)
