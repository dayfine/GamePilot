(* Frlg_rng.Egg_calibration_store and its place in the console's entry
   (Switch_rng_calibration): a side's histories saved and restored, targets
   kept newest first, the JSON round trip, a version 3 file with no egg data
   still loading, and record_egg_side keeping the rest of the entry in a
   temporary file. *)

open OUnit2
open Frlg_rng
module C = Switch_rng_calibration
module EH = Egg_calibration_histories
module H = Rng_calibration_history
module S = Egg_calibration_store

let json = Yojson.Safe.from_string

let c0 : H.calibrations =
  { seed_offset = 0.; csf_offset = 1.; ingame_offset = 0. }

let c1 : H.calibrations =
  { seed_offset = 2.; csf_offset = 0.5; ingame_offset = -3. }

let st seed advance : H.state = { seed; advance }

let target : S.target =
  { held = st 0x1234 1000; pickup = st 0xbeef 2500; compatibility = Low }

(* A held side after some attempts: a hit, a wild seed, an uncertain one. *)
let held_hist : EH.t =
  {
    (EH.make c0) with
    calibrations = c1;
    wild = { entries = [ (c1, st 0x1235 40) ] };
    held = { entries = [ (c1, st 0x1234 1002) ] };
    egg_uncertain = { attempts = [ (c0, [ st 0x1234 998; st 0x1234 1001 ]) ] };
  }

let held_side = S.side_of held_hist Held
let one_target = S.with_side [] target Held held_side
let both_sides = S.with_side one_target target Pickup held_side
let other n : S.target = { target with pickup = st n 1 }

(* Five targets saved in turn: [target] first, then 1 to 4. *)
let five_targets =
  List.fold_left
    (fun t n -> S.with_side t (other n) Held held_side)
    one_target [ 1; 2; 3; 4 ]

let side_tests =
  [
    ( "a side keeps its own frame's history" >:: fun _ ->
      assert_bool "held history" (held_side.history = held_hist.held) );
    ( "a side restores as it was saved" >:: fun _ ->
      assert_bool "restored" (S.restore held_side Held ~initial:c0 = held_hist)
    );
    ( "a pickup restore leaves the held history empty" >:: fun _ ->
      assert_bool "held empty"
        ((S.restore held_side Pickup ~initial:c0).held = H.empty) );
    ( "a pickup restore puts the side's history on the pickup" >:: fun _ ->
      assert_bool "pickup history"
        ((S.restore held_side Pickup ~initial:c0).pickup = held_hist.held) );
  ]

let target_tests =
  [
    ( "a saved side is found on its frame" >:: fun _ ->
      assert_bool "found" (S.find one_target target Held = Some held_side) );
    ( "a saved side is not found on the other frame" >:: fun _ ->
      assert_bool "not found" (S.find one_target target Pickup = None) );
    ( "a side saved at one compatibility is not found at another" >:: fun _ ->
      assert_bool "not found"
        (S.find one_target { target with compatibility = Medium } Held = None)
    );
    ( "both sides of one target share one record" >:: fun _ ->
      assert_equal ~printer:string_of_int 1 (List.length both_sides) );
    ( "at most max_targets targets are kept" >:: fun _ ->
      assert_equal ~printer:string_of_int S.max_targets
        (List.length five_targets) );
    ( "the oldest target is dropped" >:: fun _ ->
      assert_bool "dropped" (S.find five_targets target Held = None) );
    ( "the newest target comes first" >:: fun _ ->
      assert_bool "first" ((List.hd five_targets).target = other 4) );
  ]

(* A version 3 file from before the egg histories. *)
let v3_without_eggs =
  {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
     "seed_shift": 0, "ingame_offsets": {"wild": -22},
     "updated_at": "2026-12-01T00:00:00Z"}}}|}

let v3_store () =
  match C.of_json (json v3_without_eggs) with
  | Ok store -> store
  | Error e -> assert_failure ("v3 without eggs: " ^ e)

let console_b store =
  match C.find store ~console_id:"console-b" with
  | Some e -> e
  | None -> assert_failure "console-b missing"

(* [one_target] as an older build wrote it, with no compatibility. *)
let without_compatibility =
  match S.to_json one_target with
  | `List [ `Assoc fields ] ->
      `List [ `Assoc (List.remove_assoc "compatibility" fields) ]
  | _ -> assert_failure "one_target is not one record"

let json_tests =
  [
    ( "a record with no compatibility is left out" >:: fun _ ->
      assert_bool "left out" (S.of_json ~where:"e" without_compatibility = Ok [])
    );
    ( "the store round-trips through JSON" >:: fun _ ->
      assert_bool "round trip"
        (S.of_json ~where:"e" (S.to_json one_target) = Ok one_target) );
    ( "a JSON value that is not an array is an error" >:: fun _ ->
      assert_bool "error" (Result.is_error (S.of_json ~where:"e" (`Int 1))) );
    ( "a console entry with egg histories round-trips" >:: fun _ ->
      let entry =
        { C.empty_entry with boot_offset_ms = 5; egg_histories = one_target }
      in
      assert_bool "round trip"
        (C.of_json (C.to_json [ ("b", entry) ]) = Ok [ ("b", entry) ]) );
    ( "a version 3 file without egg histories loads with none" >:: fun _ ->
      assert_bool "none" ((console_b (v3_store ())).egg_histories = []) );
    ( "a version 3 file without egg histories writes back unchanged" >:: fun _ ->
      assert_equal ~printer:Yojson.Safe.to_string (json v3_without_eggs)
        (C.to_json (v3_store ())) );
  ]

(* The file at [path] after saving the held side, then an empty pickup side. *)
let recorded path =
  Yojson.Safe.to_file path (json v3_without_eggs);
  let save frame h =
    match C.record_egg_side ~path ~console_id:"console-b" target frame h with
    | Ok _ -> ()
    | Error e -> assert_failure ("record_egg_side: " ^ e)
  in
  save Held held_hist;
  save Pickup (EH.make c0);
  match C.load ~path () with
  | Ok store -> console_b store
  | Error e -> assert_failure ("load: " ^ e)

let with_recorded f ctxt =
  let path, oc = bracket_tmpfile ~prefix:"gp_egg_cal_" ~suffix:".json" ctxt in
  close_out oc;
  f (recorded path)

let record_tests =
  [
    "recording an egg side keeps the rest of the entry"
    >:: with_recorded (fun e ->
            assert_bool "kept"
              ({ e with egg_histories = [] } = console_b (v3_store ())));
    "recording the pickup side keeps the held side"
    >:: with_recorded (fun e ->
            assert_bool "held"
              (S.find e.egg_histories target Held = Some held_side));
    "the pickup side is recorded"
    >:: with_recorded (fun e ->
            assert_bool "pickup"
              (S.find e.egg_histories target Pickup
              = Some (S.side_of (EH.make c0) Pickup)));
  ]

let () =
  run_test_tt_main
    ("egg_calibration_store"
    >::: side_tests @ target_tests @ json_tests @ record_tests)
