(* Egg_history_persistence: the place a run keeps its egg histories, nothing
   loaded or saved without one, a side loaded from the saved entry, and a
   side saved to a temporary file and loaded back. *)

open OUnit2
open Matchers
open Frlg_actions
module C = Frlg_rng.Switch_rng_calibration
module EH = Frlg_rng.Egg_calibration_histories
module H = Frlg_rng.Rng_calibration_history
module P = Egg_history_persistence

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

let egg : Frlg_rng.Egg_target.t =
  {
    held = st 0x1234 1000;
    pickup = st 0xbeef 2500;
    pid = 0;
    shiny = Star;
    shiny_advances = [ 2500 ];
  }

let c0 = Frlg_rng.Rng_timings.no_calibrations

let c1 : H.calibrations =
  { seed_offset = 2.; csf_offset = 0.5; ingame_offset = -3. }

(* A held side after one attempt: a hit and new calibrations. *)
let held_hist : EH.t =
  {
    (EH.make c0) with
    calibrations = c1;
    held = { entries = [ (c1, { seed = 0x1234; advance = 1002 }) ] };
  }

let persistence ?path ?saved_entry () =
  Rng_miss_calibration.persistence ?path ?saved_entry ~console_id:"console-b"
    ~press_sequence:Wild ~now_s:0.0 ()

let place = P.make (persistence ()) ~compatibility:Low egg

let place_with_side f hist =
  let target = place.target in
  let egg_histories =
    Frlg_rng.Egg_calibration_store.with_side [] target f
      (Frlg_rng.Egg_calibration_store.side_of hist f)
  in
  P.make
    (persistence ~saved_entry:{ C.empty_entry with egg_histories } ())
    ~compatibility:Low egg

let place_with hist = place_with_side Held hist
let saved_place = place_with held_hist

(* Offsets saved after attempts that hit nothing. *)
let no_hits : EH.t = { (EH.make c0) with calibrations = c1 }
let load ?(log = ignore) ?(initial = c0) t f = P.load ~log t f ~initial

let offsets =
  equal_to ~printer:(fun (c : H.calibrations) ->
      Printf.sprintf "%.1f %.1f %.1f" c.seed_offset c.csf_offset c.ingame_offset)

let loaded_offsets ?(initial = c0) ?(f = EH.Held) hist =
  load ~initial (Some (place_with_side f hist)) f
  |> Option.map (fun (h : EH.t) -> h.calibrations)

(* The held side saved to a temporary file, then read back as a new run. *)
let saved_and_loaded ctxt =
  let path, oc = bracket_tmpfile ~prefix:"gp_egg_hist_" ~suffix:".json" ctxt in
  close_out oc;
  Sys.remove path;
  let t = P.make (persistence ~path ()) ~compatibility:Low egg in
  P.save ~log:(fun e -> assert_failure e) (Some t) Held held_hist;
  let saved_entry =
    match C.load ~path () with
    | Ok store -> C.find store ~console_id:"console-b"
    | Error e -> assert_failure e
  in
  load
    (Some (P.make (persistence ~path ?saved_entry ()) ~compatibility:Low egg))
    Held

(* Another target's pickup, aimed at 2001: hits at 2003 and 2005 on resets
   timed with csf 0.5 and in-game -30, so the in-game offset that would have
   landed on it is 3 less. *)
let other_target =
  {
    place.target with
    held = { H.seed = 0x2EC0; advance = 602 };
    pickup = { H.seed = 0x4AA3; advance = 2001 };
  }

let pickup_hist : EH.t =
  let used : H.calibrations =
    { seed_offset = 4.; csf_offset = 0.5; ingame_offset = -30. }
  in
  let hit advance = (used, { H.seed = 0x4AA3; advance }) in
  { (EH.make c0) with pickup = { entries = [ hit 2003; hit 2005 ] } }

let taught : H.calibrations =
  { seed_offset = 4.; csf_offset = 0.5; ingame_offset = -33. }

(* [place]'s target new, [other_target]'s pickup side saved; then [own] saved
   for [place]'s too. *)
let after_other_target ?own () =
  let module S = Frlg_rng.Egg_calibration_store in
  let store =
    S.with_side [] other_target Pickup (S.side_of pickup_hist Pickup)
  in
  let egg_histories =
    match own with
    | None -> store
    | Some h -> S.with_side store place.target Pickup (S.side_of h Pickup)
  in
  Some
    (P.make
       (persistence ~saved_entry:{ C.empty_entry with egg_histories } ())
       ~compatibility:Low egg)

let pickup_offsets ?own () =
  load (after_other_target ?own ()) Pickup
  |> Option.map (fun (h : EH.t) -> h.calibrations)

let own_hit : EH.t = { held_hist with pickup = held_hist.held; held = H.empty }

let carry_tests =
  [
    ( "a new target starts from the offsets of the last one hit" >:: fun _ ->
      assert_that (pickup_offsets ()) (is_some_and (offsets taught)) );
    ( "a new target takes none of the other's hits" >:: fun _ ->
      assert_bool "no hits"
        (Option.map
           (fun (h : EH.t) -> h.pickup)
           (load (after_other_target ()) Pickup)
        = Some H.empty) );
    ( "a target saved before its first hit starts from them too" >:: fun _ ->
      assert_that
        (pickup_offsets ~own:no_hits ())
        (is_some_and (offsets taught)) );
    ( "a target with wild hits only keeps its wild seed offset and carries \
       csf/in-game"
    >:: fun _ ->
      let own = { no_hits with wild = held_hist.held } in
      assert_that (pickup_offsets ~own ())
        (is_some_and (offsets { taught with seed_offset = c1.seed_offset })) );
    ( "a target with hits of its own loads as it was saved" >:: fun _ ->
      assert_bool "own"
        (load (after_other_target ~own:own_hit ()) Pickup = Some own_hit) );
    ( "the held side learns nothing from a pickup side" >:: fun _ ->
      assert_bool "none" (load (after_other_target ()) Held = None) );
  ]

let tests =
  [
    ( "the place keeps the egg's held frame" >:: fun _ ->
      assert_bool "held"
        (place.target.held = { H.seed = 0x1234; advance = 1000 }) );
    ( "the place keeps the egg's pickup frame" >:: fun _ ->
      assert_bool "pickup"
        (place.target.pickup = { H.seed = 0xbeef; advance = 2500 }) );
    ( "no place loads nothing" >:: fun _ ->
      assert_bool "none" (load None Held = None) );
    ( "a place with no saved entry loads nothing" >:: fun _ ->
      assert_bool "none" (load (Some place) Held = None) );
    ( "a saved side loads as it was saved" >:: fun _ ->
      assert_bool "restored" (load (Some saved_place) Held = Some held_hist) );
    ( "saved offsets with no hit: the plan's are used" >:: fun _ ->
      assert_that (loaded_offsets no_hits) (is_some_and (offsets c0)) );
    ( "saved offsets with only wild hits keep seed_offset and take plan \
       csf/in-game"
    >:: fun _ ->
      let plan : H.calibrations =
        { seed_offset = 0.; csf_offset = 0.5; ingame_offset = -133. }
      in
      let saved : EH.t =
        {
          (EH.make c0) with
          calibrations =
            { seed_offset = 1.5; csf_offset = 0.; ingame_offset = -10. };
          wild = held_hist.held;
        }
      in
      let logged = ref [] in
      let loaded =
        load
          ~log:(fun line -> logged := line :: !logged)
          ~initial:plan
          (Some (place_with_side Pickup saved))
          Pickup
        |> Option.map (fun (h : EH.t) -> h.calibrations)
      in
      assert_that loaded
        (is_some_and
           (offsets
              { seed_offset = 1.5; csf_offset = 0.5; ingame_offset = -133. }));
      assert_that (List.length !logged) (equal_to ~printer:string_of_int 2) );
    ( "saved offsets with only wild hits log no replacement when plan \
       csf/in-game already match"
    >:: fun _ ->
      let plan : H.calibrations =
        { seed_offset = 0.; csf_offset = 0.5; ingame_offset = -3. }
      in
      let logged = ref [] in
      ignore
        (load
           ~log:(fun line -> logged := line :: !logged)
           ~initial:plan
           (Some (place_with_side Pickup { no_hits with wild = held_hist.held }))
           Pickup);
      assert_that (List.length !logged) (equal_to ~printer:string_of_int 1) );
    ( "saved offsets with pickup hits keep saved csf/in-game over plan"
    >:: fun _ ->
      let plan : H.calibrations =
        { seed_offset = 0.; csf_offset = 0.; ingame_offset = -133. }
      in
      assert_that
        (loaded_offsets ~initial:plan ~f:Pickup own_hit)
        (is_some_and (offsets c1)) );
    ( "a side saved at another compatibility loads nothing" >:: fun _ ->
      let target = { saved_place.target with compatibility = Medium } in
      assert_bool "none" (load (Some { saved_place with target }) Held = None)
    );
    ( "the other side, not saved, loads nothing" >:: fun _ ->
      assert_bool "none" (load (Some saved_place) Pickup = None) );
    ( "a loaded side is logged" >:: fun _ ->
      let lines = ref 0 in
      ignore (load ~log:(fun _ -> incr lines) (Some saved_place) Held);
      assert_equal ~printer:string_of_int 1 !lines );
    ( "a side saved to the file loads back" >:: fun ctxt ->
      assert_bool "loaded back" (saved_and_loaded ctxt = Some held_hist) );
  ]

let () = run_test_tt_main ("egg_history_persistence" >::: tests @ carry_tests)
