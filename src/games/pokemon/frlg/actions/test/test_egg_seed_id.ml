(* The egg RNG's pond seed ID over fake game steps: the fork's order (walk,
   wait, Sweet Scent, estimate, catch, search), Rare Candies until one seed,
   the catch's ends, and the pond walks' holds. *)

open Frlg_actions
module Id = Egg_seed_id
module MS = Frlg_rng.Rng_miss_search

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let obs level : MS.observation =
  { nature = Some 3; gender = MS.Male; level; stats = None }

let hit seed advance : MS.hit =
  {
    seed_index = 0;
    seed;
    delay_ms = 0;
    advance;
    pid = 0l;
    seed_delta_frames = 0;
    delay_delta_ms = 0;
    advance_delta = 0;
  }

let caught =
  Id.Caught
    { slot = 5; reading = { species = Some "wooper"; observation = obs 20 } }

(* [candy_ok] says, candy by candy, whether it worked. *)
let fake ?(catch = caught) ?(surfed = true) ?(scent = true)
    ?(candy_ok = fun _ -> true) calls =
  let candies = ref 0 in
  let note c = calls := c :: !calls in
  ({
     walk_to_pond =
       (fun () ->
         note "walk";
         surfed);
     rng_wait = (fun () -> note "wait");
     sweet_scent =
       (fun () ->
         note "scent";
         scent);
     elapsed_ms =
       (fun () ->
         note "clock";
         1000.);
     catch =
       (fun () ->
         note "catch";
         catch);
     use_rare_candy =
       (fun ~species ~slot ->
         note (Printf.sprintf "candy %s %d" species slot);
         incr candies;
         candy_ok !candies);
     read_again =
       (fun ~species:_ ~slot:_ ->
         note "read";
         Some (obs (20 + !candies)));
     log = ignore;
   }
    : Id.game_steps)

(* The first search finds [first]; each later reading keeps [narrowed] of
   them, by level. *)
let search ?(narrowed = fun _ hits -> hits) first estimates =
  {
    Id.hits =
      (fun ~species:_ ~estimate _ ->
        estimates := estimate :: !estimates;
        first);
    narrow = (fun ~species:_ (o : MS.observation) hits -> narrowed o.level hits);
  }

let switch = Frlg_rng.Rng_timings.switch

let test_estimate () =
  (* 1000 ms on the Switch: 2 advances a frame at 60 fps. *)
  let e = Id.advances_estimate switch ~advances:500 ~elapsed_ms:1000. in
  check "estimate" (e >= 619 && e <= 620);
  check "radius doubles three times" (Id.max_advances_radius = 32768);
  check "same seeds"
    (Id.same_seeds []
    && Id.same_seeds [ hit 1 2 ]
    && Id.same_seeds [ hit 1 2; hit 1 9 ]
    && not (Id.same_seeds [ hit 1 2; hit 3 2 ]))

let test_one_seed () =
  let calls = ref [] and estimates = ref [] in
  let s = search [ hit 0x5A0E 600; hit 0x5A0E 700 ] estimates in
  (match Id.run (fake calls) s switch ~advances:500 ~max_rare_candies:5 with
  | Ok (Id.Seed { seed = 0x5A0E; hits }) ->
      check "both hits kept for the wild history"
        (hits
        = [ { seed = 0x5A0E; advance = 600 }; { seed = 0x5A0E; advance = 700 } ]
        )
  | _ -> check "one seed" false);
  check "the fork's order, no candy"
    (List.rev !calls = [ "walk"; "wait"; "scent"; "clock"; "catch" ]);
  check "searched near the estimate" (List.length !estimates = 1)

let test_candies () =
  let calls = ref [] and estimates = ref [] in
  let narrowed level hits = if level >= 22 then [ List.nth hits 1 ] else hits in
  let s = search ~narrowed [ hit 0x1111 600; hit 0x2222 650 ] estimates in
  (match Id.run (fake calls) s switch ~advances:500 ~max_rare_candies:5 with
  | Ok (Id.Seed { seed = 0x2222; hits = [ _ ] }) -> ()
  | _ -> check "candies narrow to one seed" false);
  check "two candies on the caught slot"
    (List.filter (( = ) "candy wooper 5") !calls |> List.length = 2);
  let calls = ref [] in
  let s = search [ hit 0x1111 600; hit 0x2222 650 ] (ref []) in
  (match Id.run (fake calls) s switch ~advances:500 ~max_rare_candies:0 with
  | Ok (Id.Seed { seed = 0x1111; _ }) -> ()
  | _ -> check "no candies: the nearest" false);
  let calls = ref [] in
  let candy_ok n = n < 2 in
  let s = search [ hit 0x1111 600; hit 0x2222 650 ] (ref []) in
  match
    Id.run (fake ~candy_ok calls) s switch ~advances:500 ~max_rare_candies:5
  with
  | Ok (Id.Seed { seed = 0x1111; _ }) ->
      check "a failed candy stops"
        (List.filter (( = ) "candy wooper 5") !calls |> List.length = 2)
  | _ -> check "failed candy decides" false

let test_ends () =
  let run ?catch ?surfed ?scent first =
    Id.run
      (fake ?catch ?surfed ?scent (ref []))
      (search first (ref []))
      switch ~advances:500 ~max_rare_candies:5
  in
  check "no hits: no match" (run [] = Ok Id.No_match);
  (match run ~catch:Id.No_battle [] with
  | Ok (Id.Retry _) -> ()
  | _ -> check "no battle: retry" false);
  (match run ~surfed:false [] with
  | Ok (Id.Retry "Failed to detect surf dialog") -> ()
  | _ -> check "no surf: retry" false);
  check "no scent: error" (Result.is_error (run ~scent:false []));
  check "a shiny stops" (run ~catch:Id.Shiny_wild [] = Ok Id.Shiny);
  check "not caught: retry"
    (run ~catch:(Id.Not_caught "x") [] = Ok (Id.Retry "x"));
  let unread =
    Id.Caught { slot = 5; reading = { species = None; observation = obs 20 } }
  in
  match run ~catch:unread [ hit 1 1 ] with
  | Ok (Id.Retry _) -> ()
  | _ -> check "species unread: retry" false

let total legs =
  List.fold_left (fun a (l : Egg_pond_walk.leg) -> a + l.hold_ms) 0 legs

let test_walks () =
  check "door to pond" (total Egg_pond_walk.daycare_to_pond = 3040);
  check "man to pond" (total Egg_pond_walk.daycare_man_to_pond = 2020);
  check "pond to man" (total Egg_pond_walk.pond_to_daycare_man = 2680);
  check "a press per leg"
    (List.length (Egg_pond_walk.presses Egg_pond_walk.daycare_to_pond) = 3);
  check "surf: nine Down and A taps in 10 s"
    (List.length Egg_pond_walk.surf_presses = 18);
  check "last member" (Sweet_scent_use.up_presses ~from_last:0 = 2);
  check "third from last" (Sweet_scent_use.up_presses ~from_last:2 = 4)

let () =
  test_estimate ();
  test_one_seed ();
  test_candies ();
  test_ends ();
  test_walks ();
  print_endline "egg_seed_id: ok"
