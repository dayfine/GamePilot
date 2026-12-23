(* The egg RNG's held phase over fake game steps: the no-egg reset and its
   advance bump, the pond seed ID's retry and shiny, the wild history, the
   held check's egg search into the held history, and the fork's commit
   rule with a save or only a log line, and the return to the save after a
   lock-in. *)

open OUnit2
open Frlg_actions
module P = Egg_held_phase
module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings

let target_seed = 0x5A0E
let target_advance = 1000

let target ?(commit = P.Save_and_check) () : P.target =
  {
    seed = target_seed;
    advance = target_advance;
    seed_values = [ 0x1111; target_seed; 0x2222 ];
    seed_position = 1;
    model = T.switch;
    egg_slot = 6;
    rare_candies = 0;
    commit;
    iv_read = None;
  }

let c0 = T.no_calibrations
let stub = Ok (Egg_seed_id.Retry "no wild RNG match")

let found ?(advance = 700) seed =
  Ok
    (Egg_seed_id.Seed
       { seed; hits = [ { Frlg_rng.Rng_calibration_history.seed; advance } ] })

let st seed advance = Frlg_rng.Rng_state.of_seed ~seed ~advance Any

let pair ~seed held : Frlg_rng.Egg_miss_search.hit =
  let held = st seed held and pickup = st seed (held + 3000) in
  {
    held;
    pickup;
    egg = Frlg_rng.Egg_search.generate ~held ~pickup;
    held_delta = 0;
    pickup_delta = 0;
    shiny = Normal;
  }

let obs : MS.observation =
  { nature = None; gender = Unknown; level = 5; stats = None }

(* [eggs]: reset by reset, whether the man shows an egg; [seeds]: what each
   seed ID gives (the last repeats); [held_at]: the held advance each egg
   search finds (the last repeats); [calibs] collects each reset's
   calibrations. *)
let fake ?(black = true) ?(hatched = P.Hatched obs) ?(held_at = []) ?fits
    ?(calibs = ref []) ?(shown = ref []) ~eggs ~seeds calls =
  let resets = ref 0 and seed_ids = ref 0 and searches = ref 0 in
  let nth l i = List.nth l (min i (List.length l - 1)) in
  ({
     reset =
       (fun c ->
         incr resets;
         calibs := c :: !calibs;
         calls := "reset" :: !calls;
         Ok ());
     leave_house = (fun () -> black);
     egg_waiting =
       (fun () ->
         calls := "man" :: !calls;
         List.nth_opt eggs (!resets - 1) = Some true);
     identify_seed =
       (fun () ->
         calls := "seed" :: !calls;
         incr seed_ids;
         nth seeds (!seed_ids - 1));
     return_to_man = (fun () -> calls := "back" :: !calls);
     save =
       (fun () ->
         calls := "save" :: !calls;
         Ok ());
     take_egg =
       (fun () ->
         calls := "egg" :: !calls;
         60_000.);
     hatch =
       (fun ~on_steps ->
         calls := "hatch" :: !calls;
         on_steps 38;
         true);
     read_egg =
       (fun () ->
         calls := "read" :: !calls;
         hatched);
     candies =
       {
         use_rare_candy = (fun ~slot:_ -> false);
         read_miss = (fun ~slot:_ -> None);
       };
     egg_search =
       (fun ~held ~pickup:_ _ ->
         incr searches;
         match (fits, held_at) with
         | Some all, _ -> List.map (pair ~seed:held.target_seed) all
         | None, [] -> []
         | None, l -> [ pair ~seed:held.target_seed (nth l (!searches - 1)) ]);
     indistinguishable = (fun _ -> true);
     return_to_save =
       (fun () ->
         calls := "reload" :: !calls;
         Ok ());
     show_counters = (fun items -> shown := items :: !shown);
     log = ignore;
   }
    : P.game_steps)

let check name ok = assert_bool name ok
let int = assert_equal ~printer:string_of_int
let str = assert_equal ~printer:Fun.id
let opt = assert_equal ~printer:(Option.fold ~none:"None" ~some:Fun.id)

(* One reset with no egg at the man. *)
let no_egg =
  lazy
    (let calls = ref [] in
     let g = fake ~eggs:[ false ] ~seeds:[ stub ] calls in
     let r = P.reset_and_check_seed g (target ()) (P.start c0) in
     (r, List.rev !calls))

let not_held_state () =
  match fst (Lazy.force no_egg) with
  | Ok (P.Not_held, state) -> state
  | _ -> assert_failure "egg not ready"

(* Five resets, never an egg: the calibrations each reset used. *)
let never_held =
  lazy
    (let calls = ref [] and calibs = ref [] in
     let g = fake ~calibs ~eggs:[] ~seeds:[ stub ] calls in
     let r = P.run g (target ()) c0 ~max_resets:5 in
     (r, List.rev !calibs, !calls))

let never_held_state () =
  match Lazy.force never_held with
  | Ok (P.Out_of_resets, state), _, _ -> state
  | _ -> assert_failure "out of resets"

let first_and_fifth () =
  match Lazy.force never_held with
  | _, first :: _ :: _ :: _ :: fifth :: _, _ -> (first, fifth)
  | _ -> assert_failure "five calibrations"

let no_egg_tests =
  [
    ( "no egg at the man: a not-held reset" >:: fun _ ->
      int 1 (not_held_state ()).times_not_held );
    ( "no egg at the man: one reset" >:: fun _ ->
      int 1 (not_held_state ()).resets );
    ( "no seed ID without an egg" >:: fun _ ->
      assert_equal [ "reset"; "man" ] (snd (Lazy.force no_egg)) );
    ( "never an egg: out of resets after five" >:: fun _ ->
      int 5 (never_held_state ()).resets );
    ( "never an egg: five not held" >:: fun _ ->
      int 5 (never_held_state ()).times_not_held );
    ( "the first reset on the plan's calibrations" >:: fun _ ->
      let first, _ = first_and_fifth () in
      check "plan's" (first.ingame_offset = c0.ingame_offset) );
    ( "four not-held resets bump the advances" >:: fun _ ->
      let first, fifth = first_and_fifth () in
      check "bumped"
        (fifth.ingame_offset +. fifth.csf_offset
        <> first.ingame_offset +. first.csf_offset) );
    ( "never an egg: never saved" >:: fun _ ->
      let _, _, calls = Lazy.force never_held in
      check "no save" (not (List.mem "save" calls)) );
    ( "no black out of the house is an error" >:: fun _ ->
      let g = fake ~black:false ~eggs:[ true ] ~seeds:[ stub ] (ref []) in
      check "error"
        (Result.is_error (P.reset_and_check_seed g (target ()) (P.start c0))) );
  ]

let target_seed_found () =
  let g = fake ~eggs:[ true ] ~seeds:[ found target_seed ] (ref []) in
  match P.reset_and_check_seed g (target ()) (P.start c0) with
  | Ok (P.Seed s, state) -> (s, state)
  | _ -> assert_failure "a seed goes on to the check"

let seed_id_tests =
  [
    ( "a pond shiny stops the phase at once" >:: fun _ ->
      let g = fake ~eggs:[ true ] ~seeds:[ Ok Egg_seed_id.Shiny ] (ref []) in
      match P.run g (target ()) c0 ~max_resets:3 with
      | Ok (P.Shiny_at_pond, state) -> int 1 state.resets
      | _ -> assert_failure "a pond shiny stops the phase" );
    ( "five searches with no match stop the phase" >:: fun _ ->
      let g =
        fake
          ~eggs:(List.init 6 (fun _ -> true))
          ~seeds:[ Ok Egg_seed_id.No_match ]
          (ref [])
      in
      check "error" (Result.is_error (P.run g (target ()) c0 ~max_resets:9)) );
    ( "a seed-ID error stops the phase" >:: fun _ ->
      let g =
        fake ~eggs:[ true ] ~seeds:[ Error "Sweet Scent failed" ] (ref [])
      in
      check "error"
        (P.run g (target ()) c0 ~max_resets:3 = Error "Sweet Scent failed") );
    ( "the seed found is the target's" >:: fun _ ->
      int target_seed (fst (target_seed_found ())) );
    ( "the seed's hits feed the wild history" >:: fun _ ->
      int 1 (List.length (snd (target_seed_found ())).hist.wild.entries) );
  ]

let hit_before = { (P.start c0) with previously_hit_held_frame = true }

let at_target =
  {
    Frlg_rng.Rng_calibration_history.seed = target_seed;
    advance = target_advance;
  }

let off_target = { at_target with advance = target_advance + 9 }

(* [g]'s held check on the target seed from [state], with the calls made. *)
let held_check ?(commit = P.Save_and_check) ?hatched
    ?(held_at = [ target_advance ]) ?fits state =
  let calls = ref [] in
  let g = fake ?hatched ?fits ~eggs:[] ~seeds:[ stub ] ~held_at calls in
  let r = P.held_frame_check g (target ~commit ()) state ~seed:target_seed in
  (r, List.rev !calls)

let check_state = function
  | Ok (_, state), _ -> state
  | Error e, _ -> assert_failure e

let check_end = function Ok (c, _), _ -> Some c | Error _, _ -> None

let held_check_tests =
  [
    ( "the commit rule: a held hit before, on the target seed" >:: fun _ ->
      check "commits" (P.commits hit_before ~target_seed ~seed:target_seed) );
    ( "the commit rule: not on another seed" >:: fun _ ->
      check "no commit" (not (P.commits hit_before ~target_seed ~seed:0x1234))
    );
    ( "the commit rule: not without a held hit before" >:: fun _ ->
      check "no commit"
        (not (P.commits (P.start c0) ~target_seed ~seed:target_seed)) );
    ( "no hit before: not locked in" >:: fun _ ->
      check "not locked"
        (check_end (held_check (P.start c0)) = Some P.Not_locked) );
    ( "no hit before: a hit on the target confirms the held frame" >:: fun _ ->
      check "confirmed"
        (check_state (held_check (P.start c0))).previously_hit_held_frame );
    ( "no hit before: the hit joins the held history" >:: fun _ ->
      int 1
        (List.length (check_state (held_check (P.start c0))).hist.held.entries)
    );
    ( "no hit before: back, egg, hatch, read, no save" >:: fun _ ->
      assert_equal
        [ "back"; "egg"; "hatch"; "read" ]
        (snd (held_check (P.start c0))) );
    ( "a hit before: locked in after the save" >:: fun _ ->
      check "locked in"
        (check_end (held_check hit_before)
        = Some (P.Locked_in { frame = at_target; verified = true })) );
    ( "a hit before: saved before the egg" >:: fun _ ->
      assert_equal
        [ "back"; "save"; "egg"; "hatch"; "read" ]
        (snd (held_check hit_before)) );
    ( "after a save, an egg that fits no held frame is an error" >:: fun _ ->
      check "error" (Result.is_error (fst (held_check ~held_at:[] hit_before)))
    );
    ( "after a save, an egg that fits another frame only names it" >:: fun _ ->
      check "the other frame"
        (check_end (held_check ~held_at:[ target_advance + 9 ] hit_before)
        = Some (P.Locked_in { frame = off_target; verified = true })) );
    ( "after a save, an egg that fits the target and others: unverified"
    >:: fun _ ->
      check "unverified"
        (check_end
           (held_check ~fits:[ target_advance; target_advance + 9 ] hit_before)
        = Some (P.Locked_in { frame = at_target; verified = false })) );
    ( "after a save, several frames without the target is an error" >:: fun _ ->
      check "error"
        (Result.is_error
           (fst
              (held_check
                 ~fits:[ target_advance + 8; target_advance + 9 ]
                 hit_before))) );
    ( "after a save, an old target hit in the history does not confirm"
    >:: fun _ ->
      (* 12-20: the saved histories held an earlier run's target hit; this
         egg's search found nothing, and the fork's newest-entry check said
         "Hit the target held frame!". *)
      let old =
        {
          hit_before with
          hist =
            { hit_before.hist with held = { entries = [ (c0, at_target) ] } };
        }
      in
      check "error" (Result.is_error (fst (held_check ~held_at:[] old))) );
    ( "missed after a logged commit: a reset" >:: fun _ ->
      check "reset"
        (check_end (held_check ~commit:Log_only ~held_at:[] hit_before)
        = Some P.Missed_after_log) );
    ( "missed after a logged commit clears the held hit" >:: fun _ ->
      check "cleared"
        (not
           (check_state (held_check ~commit:Log_only ~held_at:[] hit_before))
             .previously_hit_held_frame) );
    ( "a logged commit does not save" >:: fun _ ->
      check "no save"
        (not
           (List.mem "save"
              (snd (held_check ~commit:Log_only ~held_at:[] hit_before)))) );
    ( "a shiny egg ends the check" >:: fun _ ->
      check "shiny"
        (check_end (held_check ~hatched:P.Hatched_shiny (P.start c0))
        = Some P.Shiny_egg) );
    ( "an empty search: not locked in" >:: fun _ ->
      check "not locked"
        (check_end (held_check ~held_at:[] (P.start c0)) = Some P.Not_locked) );
    ( "an empty search is counted" >:: fun _ ->
      int 1 (check_state (held_check ~held_at:[] (P.start c0))).failed_searches
    );
  ]

(* The fork's loop: the first seed's egg confirms the held frame, the second
   reset commits. *)
let committed ?(commit = P.Save_and_check) () =
  let calls = ref [] in
  let g =
    fake ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] calls
  in
  let r = P.run g (target ~commit ()) c0 ~max_resets:5 in
  (r, !calls)

let saved = lazy (committed ())
let logged = lazy (committed ~commit:Log_only ())
let unchecked = lazy (committed ~commit:P.Save ())

(* A plain save: the test egg is left to the pickup. *)
let save_only_tests =
  [
    ( "a save: locked in on the target, not verified" >:: fun _ ->
      check "unverified"
        (check_end (held_check ~commit:Save hit_before)
        = Some (P.Locked_in { frame = at_target; verified = false })) );
    ( "a save: no egg taken after it" >:: fun _ ->
      assert_equal [ "back"; "save" ] (snd (held_check ~commit:Save hit_before))
    );
    ( "a save on an IV read: the egg is hatched for its IVs" >:: fun _ ->
      let calls = ref [] in
      let g = fake ~eggs:[] ~seeds:[ stub ] calls in
      let zero : Frlg_rng.Base_stats.stats =
        { hp = 1; atk = 1; def = 1; spa = 1; spd = 1; spe = 1 }
      in
      let iv_read = Some { P.base = zero; max_candies = 0 } in
      let t = { (target ~commit:Save ()) with iv_read } in
      let r = P.held_frame_check g t hit_before ~seed:target_seed in
      check "ivs read" (check_end (r, []) = Some P.Ivs_read) );
    ( "no hit before: a save run hatches to calibrate" >:: fun _ ->
      assert_equal
        [ "back"; "egg"; "hatch"; "read" ]
        (snd (held_check ~commit:Save (P.start c0))) );
    ( "a save run: committed, not verified" >:: fun _ ->
      check "the target"
        (match fst (Lazy.force unchecked) with
        | Ok (P.Committed s, _) -> s = { frame = at_target; verified = false }
        | _ -> false) );
    ( "a save run: one hatch, the calibration's" >:: fun _ ->
      int 1
        (List.length (List.filter (( = ) "hatch") (snd (Lazy.force unchecked))))
    );
    ( "a save run ends back on the save" >:: fun _ ->
      check "reload"
        (match snd (Lazy.force unchecked) with
        | "reload" :: "save" :: _ -> true
        | _ -> false) );
  ]

let run_tests =
  [
    ( "committed on the second reset" >:: fun _ ->
      match fst (Lazy.force saved) with
      | Ok (P.Committed _, state) -> int 2 state.resets
      | _ -> assert_failure "committed" );
    ( "committed on the target, verified" >:: fun _ ->
      check "the target"
        (match fst (Lazy.force saved) with
        | Ok (P.Committed { frame; verified }, _) ->
            verified && frame.seed = target_seed
            && frame.advance = target_advance
        | _ -> false) );
    ( "one save" >:: fun _ ->
      assert_equal [ "save" ]
        (List.filter (( = ) "save") (snd (Lazy.force saved))) );
    ( "back on the save after the check's hatch" >:: fun _ ->
      check "reload"
        (match snd (Lazy.force saved) with
        | "reload" :: "read" :: "hatch" :: _ -> true
        | _ -> false) );
    ( "a logged commit ends the run" >:: fun _ ->
      check "logged"
        (match fst (Lazy.force logged) with
        | Ok (P.Commit_logged, _) -> true
        | _ -> false) );
    ( "never saved when logging" >:: fun _ ->
      check "no save" (not (List.mem "save" (snd (Lazy.force logged)))) );
    ( "back on the booted save when logging" >:: fun _ ->
      str "reload" (List.hd (snd (Lazy.force logged))) );
  ]

module EH = Frlg_rng.Egg_calibration_histories

(* A saved held side: the run starts on it (its wild seed kept in the
   history) and saves the histories after each reset and at the end. *)
let saved_hit = { Frlg_rng.Rng_calibration_history.seed = 0x1111; advance = 3 }

let resumed =
  lazy
    (let hist =
       { (EH.make c0) with wild = { entries = [ (c0, saved_hit) ] } }
     in
     let saves = ref [] in
     let g =
       fake ~eggs:[ true; true ]
         ~seeds:[ found target_seed ]
         ~held_at:[ target_advance ] (ref [])
     in
     let save h = saves := h :: !saves in
     let r = P.run ~hist ~save g (target ()) c0 ~max_resets:5 in
     (r, !saves))

(* A saved held hit at the target: the first egg on the target seed commits,
   with no hatched check before it. *)
let resumed_hit =
  lazy
    (let at_target =
       {
         Frlg_rng.Rng_calibration_history.seed = target_seed;
         advance = target_advance;
       }
     in
     let hist =
       { (EH.make c0) with held = { entries = [ (c0, at_target) ] } }
     in
     let calls = ref [] in
     let g =
       fake ~eggs:[ true ]
         ~seeds:[ found target_seed ]
         ~held_at:[ target_advance ] calls
     in
     let r = P.run ~hist g (target ()) c0 ~max_resets:5 in
     (r, !calls))

let resume_tests =
  [
    ( "a resumed run commits" >:: fun _ ->
      check "committed"
        (match fst (Lazy.force resumed) with
        | Ok (P.Committed _, _) -> true
        | _ -> false) );
    ( "saved after the first reset and at the end" >:: fun _ ->
      int 2 (List.length (snd (Lazy.force resumed))) );
    ( "the saved wild seed carried into the first save" >:: fun _ ->
      check "carried"
        (match List.rev (snd (Lazy.force resumed)) with
        | first :: _ ->
            List.exists (fun (_, s) -> s = saved_hit) first.wild.entries
        | [] -> false) );
    ( "the held hit saved" >:: fun _ ->
      check "saved"
        (match snd (Lazy.force resumed) with
        | h :: _ -> h.held.entries <> []
        | [] -> false) );
    ( "a saved hit commits on the first egg" >:: fun _ ->
      match fst (Lazy.force resumed_hit) with
      | Ok (P.Committed _, state) -> int 1 state.resets
      | _ -> assert_failure "committed" );
    ( "a saved hit: saved once" >:: fun _ ->
      assert_equal [ "save" ]
        (List.filter (( = ) "save") (snd (Lazy.force resumed_hit))) );
  ]

(* [label]'s value in a counter list. *)
let value label items =
  List.find_map
    (fun (c : Wire.Watch.counter) ->
      if c.label = label then Some c.value else None)
    items

let phases shown = List.rev_map (value "phase") shown |> List.filter_map Fun.id

(* The watch counters of a run: a wrong seed, then the target's. *)
let counters_run =
  lazy
    (let shown = ref [] in
     let g =
       fake ~shown ~eggs:[ true; true; true ]
         ~seeds:[ found 0x1111; found target_seed ]
         ~held_at:[ target_advance ] (ref [])
     in
     ignore (P.run g (target ()) c0 ~max_resets:5);
     !shown)

let first_shown () =
  let shown = Lazy.force counters_run in
  List.nth shown (List.length shown - 1)

let last_shown () = List.hd (Lazy.force counters_run)

let ever label v =
  List.exists (fun i -> value label i = Some v) (Lazy.force counters_run)

let phase_test step =
  let label = Egg_rng_counters.step_label step in
  "phase shown: " ^ label >:: fun _ ->
  check label (List.mem label (phases (Lazy.force counters_run)))

let counter_tests =
  List.map phase_test Egg_rng_counters.held_steps
  @ [
      ( "off by comes right after the phase" >:: fun _ ->
        match first_shown () with
        | _ :: (c : Wire.Watch.counter) :: _ -> str "held off by" c.label
        | _ -> assert_failure "two counters" );
      ( "off by unknown before the first ID" >:: fun _ ->
        opt (Some "seed ?, adv ?") (value "held off by" (first_shown ())) );
      ( "first: reset 1/8" >:: fun _ ->
        opt (Some "1/8 reset") (value "phase" (first_shown ())) );
      ( "first: attempt 1/5" >:: fun _ ->
        opt (Some "1/5") (value "attempt" (first_shown ())) );
      ( "the held target" >:: fun _ ->
        opt (Some "seed 5A0E adv 1000") (value "held target" (first_shown ()))
      );
      ( "no seed before the first ID" >:: fun _ ->
        opt None (value "last seed" (first_shown ())) );
      ( "the seed offset shown" >:: fun _ ->
        opt (Some "+0.0 frames") (value "seed offset" (first_shown ())) );
      ( "the csf offset shown" >:: fun _ ->
        check "csf" (value "csf offset" (first_shown ()) <> None) );
      ( "the in-game offset shown" >:: fun _ ->
        check "in-game" (value "in-game offset" (first_shown ()) <> None) );
      ( "a wrong seed shown" >:: fun _ ->
        check "wrong" (ever "last seed" "wrong 1111") );
      ( "the target seed shown" >:: fun _ ->
        check "target" (ever "last seed" "target 5A0E") );
      ("hatch steps shown" >:: fun _ -> check "steps" (ever "hatch steps" "38"));
      ( "last: off by nothing" >:: fun _ ->
        opt (Some "seed 0, adv 0") (value "held off by" (last_shown ())) );
      ( "last: the egg search" >:: fun _ ->
        opt (Some "8/8 egg search") (value "phase" (last_shown ())) );
      ( "last: a held hit" >:: fun _ ->
        opt (Some "yes") (value "held frame hit" (last_shown ())) );
      ( "last: held hits counted" >:: fun _ ->
        check "hits" (value "held hits" (last_shown ()) <> Some "0") );
    ]

(* [l] without its runs of one value: one entry per step entered. *)
let rec entered = function
  | a :: (b :: _ as rest) when a = b -> entered rest
  | a :: rest -> a :: entered rest
  | [] -> []

(* The steps come in their order, each reset from 2.1: the first reset, with
   no hit before, skips the save (2.5); the second commits and saves. *)
let steps_entered () =
  let shown = ref [] in
  let g =
    fake ~shown ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] (ref [])
  in
  ignore (P.run g (target ()) c0 ~max_resets:5);
  entered (phases !shown)

let label = Egg_rng_counters.step_label

let step_tests =
  [
    ( "held steps: 2.1-2.4, 2.6-2.8, then 2.1-2.8" >:: fun _ ->
      let all = List.map label Egg_rng_counters.held_steps in
      let first_reset = List.filter (( <> ) (label Held_save)) all in
      assert_equal ~printer:(String.concat ", ") (first_reset @ all)
        (steps_entered ()) );
    ("the hatch's label" >:: fun _ -> str "7/8 hatch ride" (label Held_hatch));
    ( "the pickup reset's label" >:: fun _ ->
      str "1/7 reset" (label Pickup_reset) );
    ( "the pickup egg search's label" >:: fun _ ->
      str "7/7 egg search" (label Pickup_egg_search) );
  ]

(* The "off by" counter: seed rows in the table's window and advances from
   the target; 0, 0 is a hit. *)
module C = Egg_rng_counters

let window_target =
  { Frlg_rng.Rng_calibration_history.seed = target_seed; advance = 1000 }

let off last_seed last_advance =
  C.off_by
    ~seed_window:([ 0xEDDE; target_seed; 0x2222 ], 1)
    ~target:window_target ~last_seed ~last_advance

let off_by_tests =
  [
    ("nothing yet" >:: fun _ -> str "seed ?, adv ?" (off None None));
    ( "a hit" >:: fun _ ->
      str "seed 0, adv 0" (off (Some target_seed) (Some 1000)) );
    ( "late" >:: fun _ ->
      str "seed 0, adv +3" (off (Some target_seed) (Some 1003)) );
    ( "a row early, advance unknown" >:: fun _ ->
      str "seed -1 (EDDE), adv ?" (off (Some 0xEDDE) None) );
    ( "a row late, early" >:: fun _ ->
      str "seed +1 (2222), adv -2" (off (Some 0x2222) (Some 998)) );
    ( "outside the window" >:: fun _ ->
      str "seed ? (1234), adv ?" (off (Some 0x1234) None) );
    ( "one advance found" >:: fun _ ->
      check "1000" (C.found_advance [ window_target; window_target ] = Some 1000)
    );
    ( "several advances: unknown" >:: fun _ ->
      check "none"
        (C.found_advance
           [ window_target; { window_target with advance = 1001 } ]
        = None) );
    ("none: unknown" >:: fun _ -> check "none" (C.found_advance [] = None));
  ]

let () =
  run_test_tt_main
    ("egg_held_phase"
    >::: off_by_tests @ no_egg_tests @ counter_tests @ step_tests
         @ seed_id_tests @ held_check_tests @ run_tests @ save_only_tests
         @ resume_tests)
