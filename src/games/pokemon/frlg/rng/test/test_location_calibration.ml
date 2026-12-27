(* Per-location calibration (Location_calibration in Switch_calibration_entry
   and the version 3 file's "locations"): Sweet Scent at Victory Road 2F lands
   near -22 on console B, outdoor routes near -11, so the "wild" sequence keeps
   each location's in-game offset, CSF offset, misses and landing record apart;
   a location that learned nothing falls back to its measured siblings', then to
   the plain "wild" entry, as an old file's. *)

open OUnit2
open Matchers
open Frlg_rng
module C = Switch_rng_calibration
module H = Rng_miss_history

let now_s = 1_765_400_000.0
let vr = "victory_road_2f"
let route = "route_10"

(* An old file's console: one plain "wild" offset learned outdoors. *)
let outdoor : C.entry =
  {
    C.empty_entry with
    boot_offset_ms = 754;
    ingame_offsets = [ (Wild, -11) ];
    csf_offsets = [ (Wild, 1.0) ];
    miss_history =
      [
        ( Wild,
          [
            {
              H.boot_offset_ms = 754.0;
              ingame_offset = -11;
              recorded_at_s = now_s;
              candidates = [];
            };
          ] );
      ];
  }

let miss ingame_shift : H.miss =
  {
    boot_shift_ms = 0.0;
    ingame_shift;
    candidate_shifts = [ (0.0, ingame_shift) ];
    window_size = 1;
  }

(* Victory Road's first miss: aimed with the plain -11, landed 11 late. *)
let after_vr_miss =
  C.refine_timing ~miss:(miss (-11)) ~location:vr ~now_s Wild outdoor
    ~boot_delta_ms:0 ~ingame_delta:(-11)

let show_int = string_of_int

let lookup_tests =
  [
    ( "a location with nothing learned reads the plain wild offset" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:vr outdoor Wild)
        (equal_to ~printer:show_int (-11)) );
    ( "and the plain wild CSF offset with it" >:: fun _ ->
      assert_that
        (C.csf_offset ~location:vr outdoor Wild)
        (is_some_and (float_equal 1.0)) );
    ( "but never the plain wild misses" >:: fun _ ->
      assert_that (C.miss_history ~location:vr ~now_s outdoor Wild) is_empty );
    ( "the first miss there sets the location's own offset" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:vr after_vr_miss Wild)
        (equal_to ~printer:show_int (-22)) );
    ( "and leaves the plain wild offset and misses alone" >:: fun _ ->
      assert_that
        ( C.ingame_offset after_vr_miss Wild,
          C.miss_history ~now_s after_vr_miss Wild )
        (equal_to (-11, C.miss_history ~now_s outdoor Wild)) );
    ( "the miss joins the location's history at the offset it used" >:: fun _ ->
      assert_that
        (C.miss_history ~location:vr ~now_s after_vr_miss Wild
        |> List.map (fun (s : H.sample) -> s.ingame_offset))
        (equal_to [ -22 ]) );
    ( "another location still reads the plain wild offset" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:route after_vr_miss Wild)
        (equal_to ~printer:show_int (-11)) );
    ( "a location with its own offset and no CSF starts from its parity"
    >:: fun _ ->
      assert_that (C.csf_offset ~location:vr after_vr_miss Wild) is_none );
    ( "its CSF offset is its own once saved" >:: fun _ ->
      let e = C.with_csf_offset ~location:vr after_vr_miss Wild 0.5 in
      assert_that
        (C.csf_offset ~location:vr e Wild, C.csf_offset e Wild)
        (equal_to (Some 0.5, Some 1.0)) );
    ( "landing records are per location" >:: fun _ ->
      let e =
        C.observe_landing ~location:vr after_vr_miss Wild ~aimed:101 ~landed:100
      in
      assert_that
        ( Option.is_some (C.landing_parity ~location:vr e Wild),
          C.landing_parity e Wild )
        (equal_to (true, None)) );
    ( "to_calibrations reads the location's offset" >:: fun _ ->
      assert_that
        (C.to_calibrations ~location:vr Wild after_vr_miss).ingame_offset
        (float_equal (-22.0)) );
  ]

let with_temp_path f =
  let dir = Filename.temp_file "gp_location_cal_" "" in
  Sys.remove dir;
  Sys.mkdir dir 0o755;
  let path = Filename.concat dir "cal.json" in
  Fun.protect
    ~finally:(fun () ->
      if Sys.file_exists path then Sys.remove path;
      Sys.rmdir dir)
    (fun () -> f path)

let chamber name = Printf.sprintf "tanoby_ruins_%s_chamber" name

(* Three chambers measured, one of them far off. *)
let chambers =
  List.fold_left
    (fun e (name, offset) ->
      C.with_ingame_offset ~location:(chamber name) e Wild offset)
    outdoor
    [ ("liptoo", -23); ("rixy", -40); ("scufib", -21) ]

(* The encounter table's own names for the seven. *)
let chambers_in_the_table () =
  Yojson.Safe.from_file "../../assets/encounter_slots_firered.json"
  |> Yojson.Safe.Util.member "grass"
  |> Yojson.Safe.Util.keys
  |> List.filter (String.starts_with ~prefix:"tanoby_ruins_")

let siblings_and_itself location =
  List.sort String.compare (location :: Sibling_locations.of_location location)

let sibling_tests =
  let dilford = chamber "dilford" in
  [
    ( "a new chamber starts from the middle of its siblings" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:dilford chambers Wild)
        (equal_to ~printer:show_int (-23)) );
    ( "from the lower middle of two" >:: fun _ ->
      let two =
        C.with_ingame_offset ~location:(chamber "liptoo")
          (C.with_ingame_offset ~location:(chamber "rixy") outdoor Wild (-24))
          Wild (-22)
      in
      assert_that
        (C.ingame_offset ~location:dilford two Wild)
        (equal_to ~printer:show_int (-24)) );
    ( "and from that offset's parity" >:: fun _ ->
      assert_that (C.csf_offset ~location:dilford chambers Wild) is_none );
    ( "its own offset comes first" >:: fun _ ->
      let own = C.with_ingame_offset ~location:dilford chambers Wild (-26) in
      assert_that
        (C.ingame_offset ~location:dilford own Wild)
        (equal_to ~printer:show_int (-26)) );
    ( "with no chamber measured it reads the plain wild offset" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:dilford outdoor Wild)
        (equal_to ~printer:show_int (-11)) );
    ( "the table's seven chambers are siblings of each other" >:: fun _ ->
      let all = List.sort String.compare (chambers_in_the_table ()) in
      assert_that (List.length all) (equal_to ~printer:show_int 7);
      assert_that
        (List.map siblings_and_itself all)
        (each (equal_to ~printer:(String.concat ", ") all)) );
    ( "a place without siblings is not moved by the chambers" >:: fun _ ->
      assert_that
        (C.ingame_offset ~location:route chambers Wild)
        (equal_to ~printer:show_int (-11)) );
  ]

let file_tests =
  [
    ( "locations round-trip through the version 3 file" >:: fun _ ->
      let store = C.upsert [] ~console_id:"console-b" after_vr_miss in
      assert_that
        (C.of_json (C.to_json store))
        (is_ok_and_holds (equal_to store)) );
    ( "an entry with no locations writes no locations field" >:: fun _ ->
      match C.to_json [ ("console-b", outdoor) ] with
      | `Assoc [ _; ("consoles", `Assoc [ (_, `Assoc fields) ]) ] ->
          assert_that (List.mem_assoc "locations" fields) (equal_to false)
      | _ -> assert_failure "unexpected shape" );
    ( "a file's location entry is read under its sequence" >:: fun _ ->
      let j =
        Yojson.Safe.from_string
          {|{"version": 3, "consoles": {"console-b": {"boot_offset_ms": 754,
            "seed_shift": 0, "ingame_offsets": {"wild": -11},
            "locations": {"wild": {"victory_road_2f": {"ingame_offset": -22}}},
            "updated_at": ""}}}|}
      in
      match C.of_json j with
      | Ok [ (_, e) ] ->
          assert_that
            (C.ingame_offset ~location:vr e Wild, C.ingame_offset e Wild)
            (equal_to (-22, -11))
      | _ -> assert_failure "did not decode" );
    ( "a bad location value is an error naming it" >:: fun _ ->
      let j =
        Yojson.Safe.from_string
          {|{"version": 3, "consoles": {"b": {"boot_offset_ms": 0,
            "seed_shift": 0, "ingame_offsets": {},
            "locations": {"wild": {"victory_road_2f": {"ingame_offset": "x"}}},
            "updated_at": ""}}}|}
      in
      assert_that (C.of_json j)
        (is_error_and_holds
           (equal_to
              "consoles.b.locations.wild.victory_road_2f.ingame_offset must be \
               an integer")) );
    ( "record_timing_miss at a location saves the location's entry" >:: fun _ ->
      with_temp_path (fun path ->
          ignore (C.save ~path [ ("console-b", outdoor) ]);
          ignore
            (C.record_timing_miss ~path ~console_id:"console-b"
               ~miss:(miss (-11)) ~location:vr ~now_s Wild ~boot_delta_ms:0
               ~ingame_delta:(-11) ());
          assert_that
            (C.load_console ~path ~console_id:"console-b" ())
            (is_ok_and_holds (is_some_and (equal_to after_vr_miss)))) );
  ]

module X = Excluded_targets

let day_s = 86_400.0

let exclusion_tests =
  [
    ( "an excluded target is kept at its location only" >:: fun _ ->
      let e = C.exclude_target ~now_s outdoor Wild ~location:vr (0x1234, 500) in
      assert_that
        ( C.excluded_targets ~now_s e Wild ~location:vr,
          C.excluded_targets ~now_s e Wild ~location:route )
        (equal_to ([ (0x1234, 500) ], [])) );
    ( "newest first, a repeat moved to the front, not doubled" >:: fun _ ->
      let t =
        X.add ~now_s (1, 10) [] |> X.add ~now_s (2, 20) |> X.add ~now_s (1, 10)
      in
      assert_that (X.pairs t) (equal_to [ (1, 10); (2, 20) ]) );
    ( "aged out after the misses' 14 days" >:: fun _ ->
      let old = X.add ~now_s:(now_s -. (15.0 *. day_s)) (1, 10) [] in
      let recent = X.add ~now_s:(now_s -. day_s) (2, 20) old in
      assert_that (X.pairs (X.fresh ~now_s recent)) (equal_to [ (2, 20) ]) );
    ( "at most max_targets kept" >:: fun _ ->
      let t =
        List.fold_left
          (fun t i -> X.add ~now_s (i, i) t)
          [] (List.init 15 Fun.id)
      in
      assert_that (List.length t) (equal_to ~printer:show_int X.max_targets) );
    ( "excluded targets round-trip through the file" >:: fun _ ->
      let e = C.exclude_target ~now_s outdoor Wild ~location:vr (0x1234, 500) in
      let store = [ ("console-b", e) ] in
      assert_that
        (C.of_json (C.to_json store))
        (is_ok_and_holds (equal_to store)) );
    ( "record_excluded_target saves it for the next run" >:: fun _ ->
      with_temp_path (fun path ->
          ignore
            (C.record_excluded_target ~path ~console_id:"console-b" ~now_s Wild
               ~location:vr (0x1234, 500));
          match C.load_console ~path ~console_id:"console-b" () with
          | Ok (Some e) ->
              assert_that
                (C.excluded_targets ~now_s e Wild ~location:vr)
                (equal_to [ (0x1234, 500) ])
          | _ -> assert_failure "not saved") );
  ]

let () =
  run_test_tt_main
    ("location_calibration"
    >::: lookup_tests @ sibling_tests @ file_tests @ exclusion_tests)
