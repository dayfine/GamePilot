(* Unit tests for the fork's calibration history (Rng_calibration_history)
   and the egg RNG's use of it (Egg_calibration_histories): the bump orders,
   the advance radius, update_history's decisions and the held commit's
   confirmation. *)

open OUnit2
open Matchers
open Frlg_rng
module H = Rng_calibration_history
module EH = Egg_calibration_histories

let cal ?(seed = 0.) ?(csf = 0.) ?(ingame = 0.) () : H.calibrations =
  { seed_offset = seed; csf_offset = csf; ingame_offset = ingame }

let st seed advance : H.state = { seed; advance }

let floats =
  equal_to ~printer:(fun l -> String.concat ";" (List.map string_of_float l))

let ints =
  equal_to ~printer:(fun l -> String.concat ";" (List.map string_of_int l))

let quiet _ = ()
let uncertain n = { H.attempts = List.init n (fun _ -> (cal (), [ st 1 1 ])) }
let history n = { H.entries = List.init n (fun i -> (cal (), st 1 i)) }

let update ?(force = false) u h hits =
  H.update ~log:quiet u h ~max_length:3 (cal ()) ~max_advance_possibilities:1
    ~advance_radius:2 ~force_finish:force hits

let tests =
  [
    ( "the seed bump cycles 0, +1, -1, +2, -2 with the uncertain attempts"
    >:: fun _ ->
      assert_that
        (List.init 6 (fun n ->
             (H.apply_seed_bump (cal ~seed:10. ()) (uncertain n)).seed_offset))
        (floats [ 10.; 11.; 9.; 12.; 8.; 10. ]) );
    ( "the advance bump runs 0, -1, +1, -2, +2 every two uncertain attempts"
    >:: fun _ ->
      assert_that
        (List.init 10 (fun n ->
             EH.advances_bump ~times_not_held:0 ~uncertain_attempts:n))
        (floats [ 0.; 0.; -1.; -1.; 1.; 1.; -2.; -2.; 2.; 2. ]) );
    ( "four resets without an egg bump the advance as two uncertain attempts"
    >:: fun _ ->
      assert_that
        (List.map
           (fun t -> EH.advances_bump ~times_not_held:t ~uncertain_attempts:0)
           [ 3; 4; 8 ])
        (floats [ 0.; -1.; 1. ]) );
    ( "the radius halves per hit, down to 4" >:: fun _ ->
      assert_that
        (List.map
           (fun n -> H.advances_radius (history n) ~initial:128)
           [ 0; 1; 2; 5; 9 ])
        (ints [ 128; 64; 32; 4; 4 ]) );
    ( "one hit is decided and the uncertain attempts cleared" >:: fun _ ->
      let r = update H.empty_uncertain H.empty [ st 7 100 ] in
      assert_that
        (r.finished, r.history.entries, r.uncertain.attempts)
        (equal_to (true, [ (cal (), st 7 100) ], [])) );
    ( "two distinct hits wait for a candy unless forced" >:: fun _ ->
      let r = update H.empty_uncertain H.empty [ st 7 100; st 7 140 ] in
      assert_that (r.finished, r.history.entries) (equal_to (false, [])) );
    ( "a forced pair with no earlier attempt is a tie: kept uncertain"
    >:: fun _ ->
      let r =
        update ~force:true H.empty_uncertain H.empty [ st 7 100; st 7 140 ]
      in
      assert_that
        (r.finished, r.history.entries, List.length r.uncertain.attempts)
        (equal_to (true, [], 1)) );
    ( "an earlier uncertain attempt breaks the tie toward its advance"
    >:: fun _ ->
      let u = { H.attempts = [ (cal (), [ st 7 141; st 7 60 ]) ] } in
      let r = update ~force:true u H.empty [ st 7 100; st 7 140 ] in
      assert_that
        (List.map snd r.history.entries)
        (equal_to [ st 7 141; st 7 140 ]) );
    ( "the history keeps the newest max_length hits" >:: fun _ ->
      let r = update H.empty_uncertain (history 3) [ st 1 9 ] in
      assert_that
        (List.map (fun (_, (s : H.state)) -> s.advance) r.history.entries)
        (ints [ 1; 2; 9 ]) );
    ( "no hits finish with nothing kept" >:: fun _ ->
      let r = update H.empty_uncertain H.empty [] in
      assert_that (r.finished, r.history.entries) (equal_to (true, [])) );
    ( "a hit one advance late nudges the CSF half a frame earlier" >:: fun _ ->
      let h = { H.entries = [ (cal ~csf:1. ~ingame:4. (), st 5 101) ] } in
      let c =
        H.calibrations_of h ~seed_values:[ 5 ] ~seed_position:0 ~advances:100
          ~csf_first:false
      in
      assert_that (c.csf_offset, c.ingame_offset) (equal_to (0.5, 3.5)) );
    ( "the seed offset averages rows from the target plus the offset used"
    >:: fun _ ->
      let h =
        {
          H.entries =
            [ (cal ~seed:2. (), st 0xB 0); (cal ~seed:0. (), st 0xC 0) ];
        }
      in
      assert_that
        (H.seed_calibration_frames h ~seed_values:[ 0xA; 0xB; 0xC ]
           ~seed_position:1)
        (equal_to 0.5) );
    ( "the pickup frame takes the seed bump, the held frame the advance bump"
    >:: fun _ ->
      let t =
        { (EH.make (cal ~seed:3. ())) with egg_uncertain = uncertain 2 }
      in
      let select f =
        (EH.select ~log:quiet t ~seed_values:[ 1 ] ~seed_position:0 ~advances:0
           f ~previously_hit_held_frame:false ~times_not_held:0)
          .calibrations
      in
      assert_that
        (select Pickup, select Held)
        (equal_to (cal ~seed:2. (), cal ~csf:(-1.) ())) );
    ( "after a held hit the held frame is not bumped" >:: fun _ ->
      let t = { (EH.make (cal ())) with egg_uncertain = uncertain 2 } in
      assert_that
        (EH.select ~log:quiet t ~seed_values:[ 1 ] ~seed_position:0 ~advances:0
           Held ~previously_hit_held_frame:true ~times_not_held:0)
          .calibrations
        (equal_to (cal ())) );
    ( "before the save, a hit on the target confirms and prunes the misses"
    >:: fun _ ->
      let h = { H.entries = [ (cal (), st 1 5); (cal ~seed:1. (), st 1 9) ] } in
      assert_that
        (EH.confirm_held_frame_hit h H.empty_uncertain ~locked_in:false
           ~target_seed:1 ~target_advance:9)
        (equal_to (true, { H.entries = [ (cal ~seed:1. (), st 1 9) ] })) );
    ( "an uncertain attempt holds the confirmation back" >:: fun _ ->
      let h = { H.entries = [ (cal (), st 1 9) ] } in
      assert_that
        (fst
           (EH.confirm_held_frame_hit h (uncertain 1) ~locked_in:false
              ~target_seed:1 ~target_advance:9))
        (equal_to false) );
    ( "after the save only the newest hit counts" >:: fun _ ->
      let h = { H.entries = [ (cal (), st 1 9); (cal (), st 1 5) ] } in
      assert_that
        (fst
           (EH.confirm_held_frame_hit h (uncertain 1) ~locked_in:true
              ~target_seed:1 ~target_advance:9))
        (equal_to false) );
    ( "pairs give one side, sorted and de-duplicated" >:: fun _ ->
      assert_that
        (EH.states_from_pairs ~take_first:true
           [ (st 2 1, st 9 9); (st 1 1, st 9 8); (st 2 1, st 9 7) ])
        (equal_to [ st 1 1; st 2 1 ]) );
  ]

let () = run_test_tt_main ("rng_calibration_history" >::: tests)
