(* Frlg_rng.Egg_calibration_store and its place in the console's entry
   (Switch_rng_calibration): a side's histories saved and restored, targets
   kept newest first, the JSON round trip, a version 3 file with no egg data
   still loading, and record_egg_side keeping the wild calibration in a
   temporary file. *)

open Frlg_rng
module C = Switch_rng_calibration
module EH = Egg_calibration_histories
module H = Rng_calibration_history
module S = Egg_calibration_store

let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let check label ok = if not ok then fail label
let json = Yojson.Safe.from_string

let c0 : H.calibrations =
  { seed_offset = 0.; csf_offset = 1.; ingame_offset = 0. }

let c1 : H.calibrations =
  { seed_offset = 2.; csf_offset = 0.5; ingame_offset = -3. }

let st seed advance : H.state = { seed; advance }
let target : S.target = { held = st 0x1234 1000; pickup = st 0xbeef 2500 }

(* A held side after some attempts: a hit, a wild seed, an uncertain one. *)
let held_hist : EH.t =
  {
    (EH.make c0) with
    calibrations = c1;
    wild = { entries = [ (c1, st 0x1235 40) ] };
    held = { entries = [ (c1, st 0x1234 1002) ] };
    egg_uncertain = { attempts = [ (c0, [ st 0x1234 998; st 0x1234 1001 ]) ] };
  }

let test_side_round_trip () =
  let side = S.side_of held_hist Held in
  check "side keeps the held history" (side.history = held_hist.held);
  let back = S.restore side Held ~initial:c0 in
  check "restored as saved" (back = held_hist);
  let pickup = S.restore side Pickup ~initial:c0 in
  check "a pickup restore leaves the held history empty"
    (pickup.held = H.empty && pickup.pickup = held_hist.held)

let test_targets () =
  let side = S.side_of held_hist Held in
  let t = S.with_side [] target Held side in
  check "found on its side" (S.find t target Held = Some side);
  check "not on the other side" (S.find t target Pickup = None);
  let t = S.with_side t target Pickup side in
  check "both sides on one target" (List.length t = 1);
  let other n : S.target = { target with pickup = st n 1 } in
  let t =
    List.fold_left
      (fun t n -> S.with_side t (other n) Held side)
      t [ 1; 2; 3; 4 ]
  in
  check "at most max_targets" (List.length t = S.max_targets);
  check "the oldest dropped" (S.find t target Held = None);
  check "newest first" ((List.hd t).target = other 4)

let test_json () =
  let side = S.side_of held_hist Held in
  let t = S.with_side [] target Held side in
  check "round trip" (S.of_json ~where:"e" (S.to_json t) = Ok t);
  check "not an array is an error"
    (Result.is_error (S.of_json ~where:"e" (`Int 1)));
  let entry = { C.empty_entry with boot_offset_ms = 5; egg_histories = t } in
  check "the console entry round trip"
    (C.of_json (C.to_json [ ("b", entry) ]) = Ok [ ("b", entry) ])

(* A version 3 file from before the egg histories: it loads with none, and
   writing it back adds no "egg_histories" key. *)
let v3_without_eggs =
  {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
     "seed_shift": 0, "ingame_offsets": {"wild": -22},
     "locations": {"wild": {"victory_road_2f": {"ingame_offset": -22}}},
     "updated_at": "2026-12-01T00:00:00Z"}}}|}

let test_v3_without_eggs () =
  match C.of_json (json v3_without_eggs) with
  | Error e -> fail ("v3 without eggs: " ^ e)
  | Ok store ->
      let e = Option.get (C.find store ~console_id:"console-b") in
      check "no egg histories" (e.egg_histories = []);
      check "wild offset kept" (C.ingame_offset e Wild = -22);
      check "written back unchanged" (C.to_json store = json v3_without_eggs)

let with_temp_path f =
  let path = Filename.temp_file "gp_egg_cal_" ".json" in
  f path;
  if Sys.file_exists path then Sys.remove path

let test_record_keeps_wild () =
  with_temp_path (fun path ->
      Yojson.Safe.to_file path (json v3_without_eggs);
      let before = Result.get_ok (C.load ~path ()) in
      let r =
        C.record_egg_side ~path ~console_id:"console-b" target Held held_hist
      in
      check "recorded" (Result.is_ok r);
      let after = Result.get_ok (C.load ~path ()) in
      let e = Option.get (C.find after ~console_id:"console-b") in
      let old = Option.get (C.find before ~console_id:"console-b") in
      check "wild data kept" ({ e with egg_histories = [] } = old);
      check "held side saved"
        (S.find e.egg_histories target Held = Some (S.side_of held_hist Held));
      let r =
        C.record_egg_side ~path ~console_id:"console-b" target Pickup
          (EH.make c0)
      in
      check "pickup recorded" (Result.is_ok r);
      let e =
        Option.get
          (C.find (Result.get_ok (C.load ~path ())) ~console_id:"console-b")
      in
      check "held side still there"
        (S.find e.egg_histories target Held = Some (S.side_of held_hist Held));
      check "pickup side there"
        (S.find e.egg_histories target Pickup
        = Some (S.side_of (EH.make c0) Pickup)))

let () =
  test_side_round_trip ();
  test_targets ();
  test_json ();
  test_v3_without_eggs ();
  test_record_keeps_wild ();
  print_endline "OK"
