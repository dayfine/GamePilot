(* The egg RNG's held phase over fake game steps: the no-egg reset and its
   advance bump, the pond seed ID's retry and shiny, the wild history, the
   held check's egg search into the held history, and the fork's commit
   rule with a save or only a log line, and the return to the save after a
   lock-in. *)

open Frlg_actions
module P = Egg_held_phase
module MS = Frlg_rng.Rng_miss_search
module T = Frlg_rng.Rng_timings

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let target_seed = 0x5A0E
let target_advance = 1000

let target ?(commit = P.Save) () : P.target =
  {
    seed = target_seed;
    advance = target_advance;
    seed_values = [ 0x1111; target_seed; 0x2222 ];
    seed_position = 1;
    model = T.switch;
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
let fake ?(black = true) ?(hatched = P.Hatched obs) ?(held_at = [])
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
         use_rare_candy = (fun () -> false);
         read_again = (fun () -> None);
         log = ignore;
       };
     egg_search =
       (fun ~held ~pickup:_ _ ->
         incr searches;
         match held_at with
         | [] -> []
         | l -> [ pair ~seed:held.target_seed (nth l (!searches - 1)) ]);
     indistinguishable = (fun _ -> true);
     return_to_save =
       (fun () ->
         calls := "reload" :: !calls;
         Ok ());
     show_counters = (fun items -> shown := items :: !shown);
     log = ignore;
   }
    : P.game_steps)

let test_no_egg () =
  let calls = ref [] in
  let g = fake ~eggs:[ false ] ~seeds:[ stub ] calls in
  (match P.reset_and_check_seed g (target ()) (P.start c0) with
  | Ok (P.Not_held, state) ->
      check "not held counted" (state.times_not_held = 1 && state.resets = 1)
  | _ -> check "egg not ready" false);
  check "no seed ID without an egg" (!calls = [ "man"; "reset" ]);
  let calls = ref [] and calibs = ref [] in
  let g = fake ~calibs ~eggs:[] ~seeds:[ stub ] calls in
  (match P.run g (target ()) c0 ~max_resets:5 with
  | Ok (P.Out_of_resets, state) ->
      check "five resets, none held"
        (state.resets = 5 && state.times_not_held = 5)
  | _ -> check "out of resets" false);
  (match List.rev !calibs with
  | first :: _ :: _ :: _ :: fifth :: _ ->
      check "the first four on the plan's calibrations"
        (first.ingame_offset = c0.ingame_offset);
      check "four not-held resets bump the advances"
        (fifth.ingame_offset +. fifth.csf_offset
        <> first.ingame_offset +. first.csf_offset)
  | _ -> check "five calibrations" false);
  check "never saved" (not (List.mem "save" !calls));
  let g = fake ~black:false ~eggs:[ true ] ~seeds:[ stub ] (ref []) in
  check "no black is an error"
    (Result.is_error (P.reset_and_check_seed g (target ()) (P.start c0)))

let test_seed_ids () =
  let g = fake ~eggs:[ true ] ~seeds:[ Ok Egg_seed_id.Shiny ] (ref []) in
  (match P.run g (target ()) c0 ~max_resets:3 with
  | Ok (P.Shiny_at_pond, state) -> check "stops at once" (state.resets = 1)
  | _ -> check "a pond shiny stops the phase" false);
  let g =
    fake
      ~eggs:(List.init 6 (fun _ -> true))
      ~seeds:[ Ok Egg_seed_id.No_match ]
      (ref [])
  in
  check "five searches with no match stop the phase"
    (Result.is_error (P.run g (target ()) c0 ~max_resets:9));
  let g = fake ~eggs:[ true ] ~seeds:[ Error "Sweet Scent failed" ] (ref []) in
  check "a seed-ID error stops the phase"
    (P.run g (target ()) c0 ~max_resets:3 = Error "Sweet Scent failed");
  let g = fake ~eggs:[ true ] ~seeds:[ found target_seed ] (ref []) in
  match P.reset_and_check_seed g (target ()) (P.start c0) with
  | Ok (P.Seed s, state) ->
      check "target seed" (s = target_seed);
      check "the seed's hits fed the wild history"
        (List.length state.hist.wild.entries = 1)
  | _ -> check "a seed goes on to the check" false

let hit_before = { (P.start c0) with previously_hit_held_frame = true }

let test_held_check () =
  check "commit rule"
    (P.commits hit_before ~target_seed ~seed:target_seed
    && (not (P.commits hit_before ~target_seed ~seed:0x1234))
    && not (P.commits (P.start c0) ~target_seed ~seed:target_seed));
  (* No hit before: no save, the egg taken, hatched, read and searched; a hit
     on the target confirms the held frame. *)
  let calls = ref [] in
  let g = fake ~eggs:[] ~seeds:[ stub ] ~held_at:[ target_advance ] calls in
  (match P.held_frame_check g (target ()) (P.start c0) ~seed:target_seed with
  | Ok (P.Not_locked, state) ->
      check "confirmed hit before a save"
        (state.previously_hit_held_frame
        && List.length state.hist.held.entries = 1)
  | _ -> check "no lock-in without a save" false);
  check "back, egg, hatch, read: no save"
    (List.rev !calls = [ "back"; "egg"; "hatch"; "read" ]);
  (* A held hit before, on the target seed: saved, then the hit confirmed. *)
  let calls = ref [] in
  let g = fake ~eggs:[] ~seeds:[ stub ] ~held_at:[ target_advance ] calls in
  check "locked in after the save"
    (match P.held_frame_check g (target ()) hit_before ~seed:target_seed with
    | Ok (P.Locked_in, _) -> true
    | _ -> false);
  check "saved before the egg"
    (List.rev !calls = [ "back"; "save"; "egg"; "hatch"; "read" ]);
  (* Missed after a save is an error; after a logged commit, a reset. *)
  let g =
    fake ~eggs:[] ~seeds:[ stub ] ~held_at:[ target_advance + 9 ] (ref [])
  in
  check "missed after a save stops"
    (Result.is_error
       (P.held_frame_check g (target ()) hit_before ~seed:target_seed));
  let calls = ref [] in
  let g = fake ~eggs:[] ~seeds:[ stub ] ~held_at:[ target_advance + 9 ] calls in
  (match
     P.held_frame_check g
       (target ~commit:Log_only ())
       hit_before ~seed:target_seed
   with
  | Ok (P.Missed_after_log, state) ->
      check "the miss clears the held hit" (not state.previously_hit_held_frame)
  | _ -> check "a logged commit's miss resets" false);
  check "no save when logging" (not (List.mem "save" !calls));
  let g = fake ~hatched:P.Hatched_shiny ~eggs:[] ~seeds:[ stub ] (ref []) in
  check "a shiny egg"
    (match P.held_frame_check g (target ()) (P.start c0) ~seed:target_seed with
    | Ok (P.Shiny_egg, _) -> true
    | _ -> false);
  let g = fake ~eggs:[] ~seeds:[ stub ] (ref []) in
  match P.held_frame_check g (target ()) (P.start c0) ~seed:target_seed with
  | Ok (P.Not_locked, state) ->
      check "an empty search counted" (state.failed_searches = 1)
  | _ -> check "empty search resets" false

(* The fork's loop: the first seed's egg confirms the held frame, the second
   reset commits. *)
let test_run () =
  let calls = ref [] in
  let g =
    fake ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] calls
  in
  (match P.run g (target ()) c0 ~max_resets:5 with
  | Ok (P.Committed, state) -> check "two resets" (state.resets = 2)
  | _ -> check "committed on the second reset" false);
  check "one save" (List.filter (( = ) "save") !calls = [ "save" ]);
  check "back on the save after the check's hatch"
    (match !calls with
    | "reload" :: "read" :: "hatch" :: _ -> true
    | _ -> false);
  let calls = ref [] in
  let g =
    fake ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] calls
  in
  (match P.run g (target ~commit:Log_only ()) c0 ~max_resets:5 with
  | Ok (P.Commit_logged, _) -> ()
  | _ -> check "commit logged" false);
  check "never saved when logging" (not (List.mem "save" !calls));
  check "back on the booted save when logging" (List.hd !calls = "reload")

(* A saved held side: the run starts on it (its wild seed kept in the
   history) and saves the histories after each reset and at the end. *)
let test_resume_and_save () =
  let module EH = Frlg_rng.Egg_calibration_histories in
  let saved_hit =
    { Frlg_rng.Rng_calibration_history.seed = 0x1111; advance = 3 }
  in
  let hist = { (EH.make c0) with wild = { entries = [ (c0, saved_hit) ] } } in
  let saved = ref [] in
  let g =
    fake ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] (ref [])
  in
  let save h = saved := h :: !saved in
  (match P.run ~hist ~save g (target ()) c0 ~max_resets:5 with
  | Ok (P.Committed, _) -> ()
  | _ -> check "resumed run commits" false);
  check "saved after the first reset and at the end" (List.length !saved = 2);
  check "the saved wild seed carried into the first save"
    (match List.rev !saved with
    | first :: _ -> List.exists (fun (_, s) -> s = saved_hit) first.wild.entries
    | [] -> false);
  check "the held hit saved"
    (match !saved with h :: _ -> h.held.entries <> [] | [] -> false)

(* A saved held hit at the target: the first egg on the target seed commits,
   with no hatched check before it. *)
let test_resume_hit () =
  let module EH = Frlg_rng.Egg_calibration_histories in
  let at_target =
    {
      Frlg_rng.Rng_calibration_history.seed = target_seed;
      advance = target_advance;
    }
  in
  let hist = { (EH.make c0) with held = { entries = [ (c0, at_target) ] } } in
  let calls = ref [] in
  let g =
    fake ~eggs:[ true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] calls
  in
  (match P.run ~hist g (target ()) c0 ~max_resets:5 with
  | Ok (P.Committed, state) -> check "one reset" (state.resets = 1)
  | _ -> check "a saved hit commits on the first egg" false);
  check "saved once" (List.filter (( = ) "save") !calls = [ "save" ])

(* [label]'s value in a counter list. *)
let value label items =
  List.find_map
    (fun (c : Wire.Watch.counter) ->
      if c.label = label then Some c.value else None)
    items

let phases shown = List.rev_map (value "phase") shown |> List.filter_map Fun.id

(* The watch counters: each step's phase, the attempt out of the limit, the
   target, the seed found, the calibrations and the hatch's steps. *)
let test_counters () =
  let shown = ref [] in
  let g =
    fake ~shown ~eggs:[ true; true; true ]
      ~seeds:[ found 0x1111; found target_seed ]
      ~held_at:[ target_advance ] (ref [])
  in
  ignore (P.run g (target ()) c0 ~max_resets:5);
  let all = phases !shown in
  List.iter
    (fun p -> check ("phase " ^ p) (List.mem p all))
    (List.map Egg_rng_counters.step_label Egg_rng_counters.held_steps);
  let first = List.nth !shown (List.length !shown - 1) in
  check "off by right after the phase"
    (match first with
    | _ :: (c : Wire.Watch.counter) :: _ ->
        c.label = "held off by" && c.value = "seed ?, adv ?"
    | _ -> false);
  check "first: reset 1/5"
    (value "phase" first = Some "2.1/8 reset"
    && value "attempt" first = Some "1/5");
  check "held target" (value "held target" first = Some "seed 5A0E adv 1000");
  check "no seed before the first ID" (value "last seed" first = None);
  check "calibrations shown"
    (value "seed offset" first = Some "+0.0 frames"
    && value "csf offset" first <> None
    && value "in-game offset" first <> None);
  check "a wrong seed shown"
    (List.exists (fun i -> value "last seed" i = Some "wrong 1111") !shown);
  check "the target seed shown"
    (List.exists (fun i -> value "last seed" i = Some "target 5A0E") !shown);
  check "hatch steps shown"
    (List.exists (fun i -> value "hatch steps" i = Some "38") !shown);
  let last = List.hd !shown in
  check "last: off by nothing" (value "held off by" last = Some "seed 0, adv 0");
  check "last: the egg search, a held hit"
    (value "phase" last = Some "2.8/8 egg search"
    && value "held frame hit" last = Some "yes"
    && value "held hits" last <> Some "0")

(* [l] without its runs of one value: one entry per step entered. *)
let rec entered = function
  | a :: (b :: _ as rest) when a = b -> entered rest
  | a :: rest -> a :: entered rest
  | [] -> []

(* The steps come in their order, each reset from 2.1: the first reset, with
   no hit before, skips the save (2.5); the second commits and saves. *)
let test_steps_in_order () =
  let shown = ref [] in
  let g =
    fake ~shown ~eggs:[ true; true ]
      ~seeds:[ found target_seed ]
      ~held_at:[ target_advance ] (ref [])
  in
  ignore (P.run g (target ()) c0 ~max_resets:5);
  let label = Egg_rng_counters.step_label in
  let all = List.map label Egg_rng_counters.held_steps in
  let first_reset = List.filter (( <> ) (label Held_save)) all in
  check "held steps: 2.1-2.4, 2.6-2.8, then 2.1-2.8"
    (entered (phases !shown) = first_reset @ all);
  check "step labels"
    (label Held_hatch = "2.7/8 hatch ride"
    && label Pickup_reset = "3.1/7 reset"
    && label Pickup_egg_search = "3.7/7 egg search")

(* The "off by" counter: seed rows in the table's window and advances from
   the target; 0, 0 is a hit. *)
let test_off_by () =
  let module C = Egg_rng_counters in
  let seed_window = ([ 0xEDDE; target_seed; 0x2222 ], 1) in
  let target =
    { Frlg_rng.Rng_calibration_history.seed = target_seed; advance = 1000 }
  in
  let off last_seed last_advance =
    C.off_by ~seed_window ~target ~last_seed ~last_advance
  in
  check "nothing yet" (off None None = "seed ?, adv ?");
  check "a hit" (off (Some target_seed) (Some 1000) = "seed 0, adv 0");
  check "late" (off (Some target_seed) (Some 1003) = "seed 0, adv +3");
  check "a row early, advance unknown"
    (off (Some 0xEDDE) None = "seed -1 (EDDE), adv ?");
  check "a row late, early"
    (off (Some 0x2222) (Some 998) = "seed +1 (2222), adv -2");
  check "outside the window" (off (Some 0x1234) None = "seed ? (1234), adv ?");
  check "one advance found" (C.found_advance [ target; target ] = Some 1000);
  check "several advances: unknown"
    (C.found_advance [ target; { target with advance = 1001 } ] = None);
  check "none: unknown" (C.found_advance [] = None)

let () =
  test_off_by ();
  test_no_egg ();
  test_counters ();
  test_steps_in_order ();
  test_seed_ids ();
  test_held_check ();
  test_run ();
  test_resume_and_save ();
  test_resume_hit ();
  print_endline "egg_held_phase: ok"
