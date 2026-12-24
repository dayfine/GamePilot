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

(* A seed window of rows 100..112, the target the middle row (106). *)
let window = List.init 13 (fun i -> 100 + i)
let target_row = 6

(* Two target hits in the held history, so the fork's wild branch is off. *)
let held_hits =
  let h = EH.make (cal ()) in
  { h with held = { H.entries = [ (cal (), st 106 5); (cal (), st 106 5) ] } }

let select_held h =
  EH.select ~log:quiet h ~seed_values:window ~seed_position:target_row
    ~advances:5 EH.Held ~previously_hit_held_frame:true ~times_not_held:0

(* One pond catch landing [rows] off the target row, timed with what
   [select] chose; the next reset's seed offset. *)
let catch h rows =
  let h = select_held h in
  let h = EH.update_wild ~log:quiet h [ st (106 + rows) 9 ] in
  (h, (select_held h).calibrations.seed_offset)

let offsets_after rows_list =
  List.fold_left
    (fun (h, acc) rows ->
      let h, o = catch h rows in
      (h, o :: acc))
    (held_hits, []) rows_list
  |> snd |> List.rev

(* Before any held-frame hit: no held history, the held frame not yet hit,
   so each reset also takes the held advance bump. *)
(* Console B, 12-24: a pickup with one uncertain attempt kept from an earlier
   run, on a console whose row is the seed offset. The rows of [tries] resets. *)
let pickup_rows ~start ~tries =
  let select h =
    EH.select ~log:quiet h ~seed_values:window ~seed_position:target_row
      ~advances:0 Pickup ~previously_hit_held_frame:true ~times_not_held:0
  in
  let eggs =
    { H.entries = List.init 5 (fun _ -> (cal ~seed:start (), st 106 0)) }
  in
  let kept =
    { (EH.make (cal ())) with egg_uncertain = uncertain 1; pickup = eggs }
  in
  let rec go h n =
    if n = 0 then []
    else
      let h = select h in
      let row = Float.to_int (Float.round h.calibrations.seed_offset) in
      row :: go (EH.update_wild ~log:quiet h [ st (106 + row) 9 ]) (n - 1)
  in
  go kept tries

let select_unheld h =
  EH.select ~log:quiet h ~seed_values:window ~seed_position:target_row
    ~advances:5 EH.Held ~previously_hit_held_frame:false ~times_not_held:0

let held_cal seed_offset csf_offset ingame_offset : H.calibrations =
  { seed_offset; csf_offset; ingame_offset }

(* Two console eggs of seed 2EC0 with target 602: a compatibility of 20% gives
   an egg only on frames 599, 602 and 605 there, so both read all three. *)
let tied_eggs ~history_settles_ties resolved =
  let egg c (r : H.update) =
    H.update ~history_settles_ties ~log:quiet r.uncertain r.history
      ~max_length:10 c ~max_advance_possibilities:1 ~advance_radius:1
      ~force_finish:true
      (List.map (st 0x2EC0) [ 599; 602; 605 ])
  in
  {
    H.finished = true;
    uncertain = uncertain 0;
    history = { entries = resolved };
  }
  |> egg (held_cal 0.8333 0.1004 (-2.2799))
  |> egg (held_cal 0.9625 0.1004 (-2.2799))

let resolved_eggs =
  [
    (held_cal 0.5833 (-0.3406) (-2.25), st 0xE665 600);
    (held_cal 0.0833 (-0.3996) (-2.25), st 0x7899 601);
    (held_cal (-0.1667) (-0.3996) (-2.25), st 0x9C28 601);
  ]

(* Console B, 12-23: four Farfetch'd test eggs, each with its seed, its
   calibrations and the held advances it fits. All four have one within a frame
   of the same place, but the fourth's own advance is not the middle of it. *)
let farfetchd_eggs =
  [
    ( 0x7899,
      held_cal 0.3073 (-1.3996) (-14.2799),
      [
        1775;
        1778;
        1783;
        1787;
        1805;
        1834;
        1841;
        1847;
        1848;
        1857;
        1872;
        1874;
        1884;
        1887;
        1893;
        1902;
        1908;
        1913;
        1918;
        1921;
        1957;
        1969;
        1971;
        1984;
        1988;
        1996;
        2008;
      ] );
    ( 0xE665,
      held_cal (-0.1927) (-1.3996) (-14.2799),
      [ 1775; 1814; 1893; 1913; 1933; 1967; 2003; 2015 ] );
    ( 0x2EC0,
      held_cal 0.0573 (-0.3996) (-16.2799),
      [
        1779;
        1780;
        1787;
        1796;
        1799;
        1811;
        1813;
        1819;
        1830;
        1831;
        1835;
        1837;
        1845;
        1850;
        1858;
        1889;
        1892;
        1893;
        1897;
        1914;
        1919;
        1920;
        1923;
        1956;
        1960;
        1963;
        1979;
        2005;
        2013;
        2024;
      ] );
    ( 0x7899,
      held_cal 0.4323 0.6004 (-16.2799),
      [ 1792; 1859; 1895; 1924; 1935; 1954; 1981; 1982; 1989 ] );
  ]

let hatch ?(attempts_settle_ties = true) eggs =
  List.fold_left
    (fun (r : H.update) (seed, c, advances) ->
      H.update ~history_settles_ties:true ~attempts_settle_ties ~log:quiet
        r.uncertain r.history ~max_length:10 c ~max_advance_possibilities:1
        ~advance_radius:1 ~force_finish:true
        (List.map (st seed) advances))
    { H.finished = true; uncertain = H.empty_uncertain; history = H.empty }
    eggs

let settled (r : H.update) =
  List.map (fun (_, (s : H.state)) -> s.advance) r.history.entries

let first n = List.filteri (fun i _ -> i < n)

(* Three eggs that all fit two advances 20 apart. *)
let two_places = List.init 3 (fun _ -> (0x2EC0, cal (), [ 1893; 1913 ]))

let confirmed (r : H.update) =
  fst
    (EH.confirm_held_frame_hit r.history r.uncertain ~locked_in:false
       ~target_seed:0x2EC0 ~target_advance:602)

let tests =
  [
    ( "eggs that always tie on the same frames never confirm by themselves"
    >:: fun _ ->
      assert_that
        (confirmed (tied_eggs ~history_settles_ties:false resolved_eggs))
        (equal_to false) );
    ( "the resolved hits settle a tie the target seed's eggs repeat" >:: fun _ ->
      let r = tied_eggs ~history_settles_ties:true resolved_eggs in
      assert_that (List.length r.uncertain.attempts) (equal_to 0);
      assert_that (confirmed r) (equal_to true) );
    ( "resolved hits near another tied frame choose that one" >:: fun _ ->
      let early =
        List.map
          (fun (c, (s : H.state)) -> (c, st s.seed (s.advance - 3)))
          resolved_eggs
      in
      assert_that
        (confirmed (tied_eggs ~history_settles_ties:true early))
        (equal_to false) );
    ( "with no resolved hit the tie stays" >:: fun _ ->
      let r = tied_eggs ~history_settles_ties:true [] in
      assert_that (List.length r.uncertain.attempts) (equal_to 2) );
    ( "four eggs near one advance settle on it" >:: fun _ ->
      assert_that
        (settled (hatch farfetchd_eggs))
        (ints [ 1893; 1893; 1893; 1895 ]) );
    ( "without the rule the same four stay tied" >:: fun _ ->
      assert_that
        (settled (hatch ~attempts_settle_ties:false farfetchd_eggs))
        (ints []) );
    ( "two eggs that agree are too few to settle" >:: fun _ ->
      assert_that (settled (hatch (first 2 farfetchd_eggs))) (ints []) );
    ( "eggs that all fit two places far apart stay tied" >:: fun _ ->
      assert_that (settled (hatch two_places)) (ints []) );
    ( "before a held hit, a wild hit a row early still moves the seed offset"
    >:: fun _ ->
      (* Console B, 12-21: the log printed a new seed calibration after each
         pond read, but the held advance bump rebuilt the calibrations from
         the base ones, so every reset aimed at the starting offset again. *)
      let h = select_unheld (EH.make (cal ())) in
      let h = EH.update_wild ~log:quiet h [ st 105 9 ] in
      assert_that (select_unheld h).calibrations.seed_offset (equal_to 1.) );
    ( "wrong-seed hits a row late move the seed offset earlier each time"
    >:: fun _ ->
      assert_that (offsets_after [ 1; 1; 1 ]) (floats [ -0.5; -0.75; -1.125 ])
    );
    ( "wrong-seed hits straddling the target probe the gap half a row each way"
    >:: fun _ ->
      (* Console B, 12-21: the target row never came up; pond catches read a
         row early and a row late in turn (rows 69, 71, 69, 71 around 70).
         Averaging the two cancels to the same aim each reset; the newest
         read alone steps the aim half a row into the gap. *)
      let o = offsets_after [ 1; -1; 1; -1; 1; -1 ] in
      List.iteri
        (fun i x ->
          if i > 0 then
            assert_bool
              (Printf.sprintf "reset %d moved by half a row" i)
              (Float.abs (x -. List.nth o (i - 1)) >= 0.5))
        o;
      assert_bool "stays within a row of the target"
        (List.for_all (fun x -> Float.abs x <= 1.) o) );
    ( "late pickup seeds reach the target row with an uncertain attempt kept"
    >:: fun _ ->
      let rows = pickup_rows ~start:1.8 ~tries:8 in
      assert_bool
        (String.concat " " (List.map string_of_int rows))
        (List.mem 0 rows) );
    ( "wrong-seed hits more than five rows off are ignored" >:: fun _ ->
      assert_that (offsets_after [ 6; -6 ]) (floats [ 0.; 0. ]) );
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
