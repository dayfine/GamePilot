(* The egg RNG's held phase over fake game steps: the no-egg reset, the egg
   with the pond seed-ID stub, and the fork's commit rule. *)

open Frlg_actions
module H = Egg_held_phase

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let target_seed = 0x5A0E
let stub = Error "pond seed-ID not ported yet"

(* [eggs] says, reset by reset, whether the man shows an egg; [seed] is what
   the seed ID gives. *)
let fake ?(black = true) ~eggs ~seed calls =
  let resets = ref 0 in
  ({
     reset_and_leave =
       (fun () ->
         incr resets;
         calls := "reset" :: !calls;
         black);
     egg_waiting =
       (fun () ->
         calls := "man" :: !calls;
         List.nth_opt eggs (!resets - 1) = Some true);
     identify_seed =
       (fun () ->
         calls := "seed" :: !calls;
         seed);
     save =
       (fun () ->
         calls := "save" :: !calls;
         Ok ());
     log = ignore;
   }
    : H.game_steps)

let test_no_egg () =
  let calls = ref [] in
  let g = fake ~eggs:[ false ] ~seed:stub calls in
  (match H.reset_and_check_seed g H.start ~target_seed with
  | Ok (H.Not_held, state) ->
      check "not held counted" (state.times_not_held = 1 && state.resets = 1)
  | _ -> check "egg not ready" false);
  check "no seed ID without an egg" (!calls = [ "man"; "reset" ]);
  let calls = ref [] in
  let g = fake ~eggs:[ false; false; false ] ~seed:stub calls in
  (match H.run g ~target_seed ~max_resets:3 with
  | Ok (H.Out_of_resets, state) ->
      check "three resets, none held"
        (state.resets = 3 && state.times_not_held = 3)
  | _ -> check "out of resets" false);
  check "never saved" (not (List.mem "save" !calls));
  check "no black is an error"
    (Result.is_error
       (H.reset_and_check_seed
          (fake ~black:false ~eggs:[ true ] ~seed:stub (ref []))
          H.start ~target_seed))

let test_egg_and_stub () =
  let calls = ref [] in
  let g = fake ~eggs:[ false; true ] ~seed:stub calls in
  (match H.run g ~target_seed ~max_resets:5 with
  | Error e -> check "the stub's error" (e = "pond seed-ID not ported yet")
  | Ok _ -> check "stub stops the phase" false);
  check "no egg, reset, egg, seed ID"
    (List.rev !calls = [ "reset"; "man"; "reset"; "man"; "seed" ])

let hit = { H.start with previously_hit_held_frame = true }

let test_commit_rule () =
  check "commit: hit before, target seed"
    (H.commits hit ~target_seed ~seed:target_seed);
  check "no commit: another seed"
    (not (H.commits hit ~target_seed ~seed:0x1234));
  check "no commit: no hit before"
    (not (H.commits H.start ~target_seed ~seed:target_seed));
  let calls = ref [] in
  let g = fake ~eggs:[] ~seed:stub calls in
  check "saves on the rule"
    (H.held_frame_check g hit ~target_seed ~seed:target_seed = Ok true
    && !calls = [ "save" ]);
  let calls = ref [] in
  let g = fake ~eggs:[] ~seed:stub calls in
  check "no save off the rule"
    (H.held_frame_check g H.start ~target_seed ~seed:target_seed = Ok false
    && !calls = []);
  (* Before a hit a wrong seed goes on to the check; after one it resets. *)
  let g = fake ~eggs:[ true ] ~seed:(Ok 0x1234) (ref []) in
  (match H.reset_and_check_seed g H.start ~target_seed with
  | Ok (H.Seed 0x1234, _) -> ()
  | _ -> check "wrong seed checked before a hit" false);
  let g = fake ~eggs:[ true ] ~seed:(Ok 0x1234) (ref []) in
  (match H.reset_and_check_seed g hit ~target_seed with
  | Ok (H.Wrong_seed 0x1234, state) ->
      check "egg resets the not-held count" (state.times_not_held = 0)
  | _ -> check "wrong seed resets after a hit" false);
  let g = fake ~eggs:[ true ] ~seed:(Ok target_seed) (ref []) in
  match H.reset_and_check_seed g H.start ~target_seed with
  | Ok (H.Seed s, state) ->
      check "a seed with no hit before: no commit, the check is not ported"
        (H.held_frame_check g state ~target_seed ~seed:s = Ok false
        && Result.is_error
             (H.run
                (fake ~eggs:[ true ] ~seed:(Ok target_seed) (ref []))
                ~target_seed ~max_resets:1))
  | _ -> check "target seed" false

let () =
  test_no_egg ();
  test_egg_and_stub ();
  test_commit_rule ();
  print_endline "egg_held_phase: ok"
