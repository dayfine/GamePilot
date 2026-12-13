(* The roamer catch: its plan's decode, the catch policy's choice at each
   state of a trap-chip-sleep-ball catch, and the action's steps in order on
   fakes (what fails before the search, what a lost catch leaves for a
   retry). *)

open OUnit2
open Matchers
open Frlg_actions
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let args =
  {|{"species": "raikou", "species_option": "target", "ball": "luxury-ball",
     "balls": 60, "catcher": "haunter", "catcher_level": 100,
     "trap_move": "mean-look",
     "chip_move": "night-shade", "status_move": "hypnosis",
     "lost_battles": 2}|}

let options pairs =
  Result.get_ok
    (Run_options.check [ Static_targets.roamer_target_declared ] pairs)

let plan ?(pairs = []) ?(extra = "") () =
  let json =
    if extra = "" then args
    else String.sub args 0 (String.length args - 1) ^ ", " ^ extra ^ "}"
  in
  match Roamer_catch_plan.decode ~options:(options pairs) (obj json) with
  | Ok p -> p
  | Error c -> assert_failure (Pokemon_engine.Failure.cause_to_string c)

let known = [ "hypnosis"; "night-shade"; "mean-look"; "curse" ]

let moves () =
  match Roamer_catch_plan.moves (plan ()) known with
  | Ok m -> m
  | Error e -> assert_failure e

let decode_tests =
  [
    ( "the chip stops at 67% by default" >:: fun _ ->
      assert_that (plan ()).chip_above (equal_to 0.67) );
    ( "the target option names the roamer" >:: fun _ ->
      assert_that
        (Capture_plan.target_name
           (plan ~pairs:[ ("target", "entei") ] ()).capture.target)
        (equal_to "entei") );
    ( "the ball is the plan's" >:: fun _ ->
      assert_that (plan ()).capture.ball (equal_to "luxury-ball") );
    ( "the trap move's slot" >:: fun _ ->
      assert_that (moves ()).trap (equal_to 3) );
    ( "the chip move's slot" >:: fun _ ->
      assert_that (moves ()).chip (equal_to 2) );
    ( "the status move's slot" >:: fun _ ->
      assert_that (moves ()).status (equal_to 1) );
    ( "a move not known fails" >:: fun _ ->
      assert_that
        (Result.is_error
           (Roamer_catch_plan.moves (plan ()) [ "hypnosis"; "curse" ]))
        (equal_to true) );
  ]

let state ?(setup = 0) ?(balls = 0) ?(misses = 0) ~foe status : CS.t =
  {
    (CS.observed ~turn:(setup + balls) ~active_slot:1
       ~active_hp_ratio:(Some 1.0) ~foe_hp_ratio:(Some foe)
       ~foe_status:(Some status) ~balls_thrown:balls)
    with
    setup_uses_done = setup;
    status_misses = misses;
  }

(* Through the plan's own [decide]: catch mode is the shared policy. *)
let decide_in p s =
  CS.describe_command
    (Roamer_catch_plan.decide p (Roamer_catch_plan.policy p (moves ())) s)

let decide = decide_in (plan ())
let bank_plan () = plan ~extra:{|"mode": "bank"|} ()
let bank = decide_in (bank_plan ())
let describe = CS.describe_command

let policy_tests =
  [
    ( "turn 1: the trap" >:: fun _ ->
      assert_that
        (decide (state ~foe:1.0 Healthy))
        (equal_to (describe (Use_move 3))) );
    ( "trapped at full HP: the chip" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~foe:1.0 Healthy))
        (equal_to (describe (Use_move 2))) );
    ( "chipped: the status move" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~foe:0.35 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "at 60%: no chip a fixed 100 could knock out" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~foe:0.6 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "a status miss at low HP: the status move again" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~misses:1 ~foe:0.35 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "asleep: the plan's ball" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~foe:0.35 Asleep))
        (equal_to (describe (Throw_ball "luxury-ball"))) );
    ( "awake after balls: the status move again" >:: fun _ ->
      assert_that
        (decide (state ~setup:1 ~balls:5 ~foe:0.35 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "catch mode is the default" >:: fun _ ->
      assert_that ((plan ()).mode = Catch) (equal_to true) );
    ( "catch mode asleep at 35% is the shared policy's ball" >:: fun _ ->
      let s = state ~setup:1 ~foe:0.35 Asleep in
      assert_that (decide s)
        (equal_to
           (describe
              (Pokemon_catch.Catch_policy.decide
                 (Roamer_catch_plan.policy (plan ()) (moves ()))
                 s))) );
  ]

(* One battle's decide, asked at each state in turn. *)
let decides p states =
  let d = Roamer_catch_plan.decide p (Roamer_catch_plan.policy p (moves ())) in
  List.map (fun s -> describe (d s)) states

let accuracy_plan () = plan ~extra:{|"x_accuracy": 2|} ()

let accuracy_tests =
  [
    ( "x_accuracy is 0 by default" >:: fun _ ->
      assert_that (plan ()).x_accuracy (equal_to 0) );
    ( "x_accuracy decodes" >:: fun _ ->
      assert_that (accuracy_plan ()).x_accuracy (equal_to 2) );
    ( "x_accuracy below 0 is refused" >:: fun _ ->
      let json = String.sub args 0 (String.length args - 1) in
      assert_that
        (Result.is_error
           (Roamer_catch_plan.decode ~options:(options [])
              (obj (json ^ {|, "x_accuracy": -1}|}))))
        (equal_to true) );
    ( "the X Accuracies go where the first balls would, then balls" >:: fun _ ->
      let trap = state ~foe:1.0 Healthy
      and status = state ~setup:1 ~foe:0.35 Healthy
      and asleep = state ~setup:1 ~foe:0.35 Asleep in
      assert_that
        (decides (accuracy_plan ()) [ trap; status; asleep; asleep; asleep ])
        (equal_to
           [
             describe (Use_move 3);
             describe (Use_move 1);
             "use x-accuracy";
             "use x-accuracy";
             describe (Throw_ball "luxury-ball");
           ]) );
    ( "awake and our member paralysed: Hypnosis, the cure while it sleeps; at \
       low HP the cure first"
    >:: fun _ ->
      let paralysed status hp =
        {
          (state ~setup:1 ~balls:3 ~foe:0.42 status) with
          active_status = Some Paralyzed;
          active_hp_ratio = Some hp;
          medicines_left = [ ("parlyz-heal", 1); ("full-restore", 1) ];
        }
      in
      assert_that
        (decides (plan ())
           [
             paralysed Healthy 0.7; paralysed Asleep 0.7; paralysed Healthy 0.2;
           ])
        (equal_to
           [
             describe (Use_move 1);
             describe (Use_medicine "parlyz-heal");
             describe (Use_medicine "parlyz-heal");
           ]) );
    ( "from a banked save, asleep: the trap, then the X Accuracies" >:: fun _ ->
      let asleep = state ~foe:0.42 Asleep
      and trapped = state ~setup:1 ~foe:0.42 Asleep in
      assert_that
        (decides (accuracy_plan ()) [ asleep; trapped; trapped; trapped ])
        (equal_to
           [
             describe (Use_move 3);
             "use x-accuracy";
             "use x-accuracy";
             describe (Throw_ball "luxury-ball");
           ]) );
    ( "each battle starts its X Accuracies again" >:: fun _ ->
      let asleep = state ~setup:1 ~foe:0.35 Asleep in
      let p = accuracy_plan () in
      ignore (decides p [ asleep; asleep ]);
      assert_that (decides p [ asleep ]) (equal_to [ "use x-accuracy" ]) );
  ]

let bank_tests =
  [
    ( "mode bank decodes" >:: fun _ ->
      assert_that ((bank_plan ()).mode = Bank) (equal_to true) );
    ( "another mode fails" >:: fun _ ->
      assert_that
        (Result.is_error
           (Roamer_catch_plan.decode
              (obj
                 (String.sub args 0 (String.length args - 1)
                 ^ {|, "mode": "keep"}|}))))
        (equal_to true) );
    ( "bank, turn 1 above 67%: the chip, no trap" >:: fun _ ->
      assert_that
        (bank (state ~foe:1.0 Healthy))
        (equal_to (describe (Use_move 2))) );
    ( "bank, asleep above 67%: the chip first" >:: fun _ ->
      assert_that
        (bank (state ~foe:0.9 Asleep))
        (equal_to (describe (Use_move 2))) );
    ( "bank, chipped and awake: the status move, no trap" >:: fun _ ->
      assert_that
        (bank (state ~foe:0.42 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "bank, a status miss: the status move again" >:: fun _ ->
      assert_that
        (bank (state ~misses:1 ~foe:0.42 Healthy))
        (equal_to (describe (Use_move 1))) );
    ( "bank, asleep at 42%: run" >:: fun _ ->
      assert_that (bank (state ~foe:0.42 Asleep)) (equal_to (describe Run_away))
    );
    ( "bank, from a banked save: run on turn 1" >:: fun _ ->
      assert_that (bank (state ~foe:0.42 Asleep)) (equal_to (describe Run_away))
    );
    ( "bank, asleep with HP unread: no ball, a pause" >:: fun _ ->
      let s = { (state ~setup:1 ~foe:0.42 Asleep) with foe_hp_ratio = None } in
      assert_that (String.starts_with ~prefix:"pause" (bank s)) (equal_to true)
    );
    ( "bank, paralyzed: no ball, a pause" >:: fun _ ->
      assert_that
        (String.starts_with ~prefix:"pause"
           (bank (state ~setup:1 ~foe:0.42 Paralyzed)))
        (equal_to true) );
  ]

(* A bank's battle through the shared catch loop: the foe as each action menu
   reads it, the commands the loop gave. *)
let banked_battle menus =
  let queue = Queue.of_seq (List.to_seq menus) in
  let given = ref [] in
  let steps : CR.game_steps =
    {
      next_event =
        (fun () ->
          match Queue.take_opt queue with
          | Some s -> Ok (CR.Action_menu s)
          | None -> Ok CR.Got_away);
      execute =
        (fun cmd ->
          given := describe cmd :: !given;
          Ok CR.Done);
      send_in = (fun _ -> Ok ());
    }
  in
  let p = bank_plan () in
  let policy = Roamer_catch_plan.policy p (moves ()) in
  let outcome =
    CR.run ~decide:(Roamer_catch_plan.decide p policy) steps policy
  in
  (List.rev !given, outcome)

let menu ~foe status =
  CS.observed ~turn:0 ~active_slot:1 ~active_hp_ratio:(Some 1.0)
    ~foe_hp_ratio:(Some foe) ~foe_status:(Some status) ~balls_thrown:0

let ran_asleep_at hp = function
  | CR.Got_away { foe_status = Some CS.Asleep; foe_hp_ratio = Some h; _ } ->
      h = hp
  | _ -> false

let bank_loop_tests =
  [
    ( "bank: Night Shade, Hypnosis until asleep, then RUN; no Mean Look"
    >:: fun _ ->
      let given, outcome =
        banked_battle
          [
            menu ~foe:1.0 Healthy;
            menu ~foe:0.42 Healthy;
            menu ~foe:0.42 Healthy;
            menu ~foe:0.42 Asleep;
          ]
      in
      assert_that given
        (elements_are
           (List.map equal_to
              [
                describe (Use_move 2);
                describe (Use_move 1);
                describe (Use_move 1);
                describe Run_away;
              ]));
      assert_that (ran_asleep_at 0.42 outcome) (equal_to true) );
    ( "bank from a banked save: RUN at once" >:: fun _ ->
      let given, outcome = banked_battle [ menu ~foe:0.42 Asleep ] in
      assert_that given (elements_are [ equal_to (describe Run_away) ]);
      assert_that (ran_asleep_at 0.42 outcome) (equal_to true) );
    ( "bank never throws a ball" >:: fun _ ->
      let given, _ =
        banked_battle
          [
            menu ~foe:1.0 Healthy;
            menu ~foe:1.0 Healthy;
            menu ~foe:0.42 Paralyzed;
            menu ~foe:0.42 Healthy;
            menu ~foe:0.42 Asleep;
          ]
      in
      assert_that
        (List.exists (String.starts_with ~prefix:"throw") given)
        (equal_to false) );
  ]

(* The fake game: the lead read, the ball's row, the search's find and the
   catch's outcome scripted; the steps taken recorded in order. *)
type fake = { mutable steps : string list }

(* [outcome] for every catch, or [outcomes] in turn (the last kept); [fled]:
   whether each battle that ended showed the flight. *)
let fake ?(lead_moves = known) ?lead_level ?(row = Some 2)
    ?(found = Roamer_catch.Shiny_intro) ?(outcome = CR.Caught CR.empty_summary)
    ?(outcomes = []) ?(fled = false) ?fled_asleep ?(status_out = false) () =
  let f = { steps = [] } in
  let left = ref outcomes in
  let next_outcome () =
    match !left with
    | [] -> outcome
    | [ last ] -> last
    | o :: rest ->
        left := rest;
        o
  in
  let did s = f.steps <- f.steps @ [ s ] in
  let steps : Roamer_catch.game_steps =
    {
      read_lead =
        (fun () ->
          did "lead";
          Ok
            {
              slot = 1;
              species = "haunter";
              level = lead_level;
              moves = Some lead_moves;
            });
      ball_row =
        (fun _ ->
          did "ball";
          Ok row);
      find_roamer =
        (fun ~from_fly_spot ->
          did (if from_fly_spot then "find from the fly spot" else "find");
          found);
      catch =
        (fun ~ball_row ~decide:_ _ ->
          did (Printf.sprintf "catch row %d" ball_row);
          next_outcome ());
      foe_fled = (fun () -> fled);
      foe_fled_asleep = (fun () -> fled_asleep);
      status_move_out = (fun () -> status_out);
      finish_catch =
        (fun () ->
          did "finish";
          true);
      finish_run =
        (fun () ->
          did "settle";
          Ok ());
      shiny_at =
        (fun slot ->
          did (Printf.sprintf "star %d" slot);
          true);
      hand_over = (fun _ -> did "hand over");
      log = ignore;
    }
  in
  (f, steps)

let run ?lead_moves ?lead_level ?row ?found ?outcome ?outcomes ?fled
    ?fled_asleep ?status_out ?extra () =
  let f, steps =
    fake ?lead_moves ?lead_level ?row ?found ?outcome ?outcomes ?fled
      ?fled_asleep ?status_out ()
  in
  (f, Roamer_catch.run steps (plan ?extra ()) ~party:4)

let code = function
  | Ok () -> "ok"
  | Error (c : Pokemon_engine.Failure.cause) -> c.code

let repeats = function
  | Ok () -> false
  | Error (c : Pokemon_engine.Failure.cause) -> c.repeats

let steps_are expected f =
  assert_that f.steps (elements_are (List.map equal_to expected))

let run_tests =
  [
    ( "a catch: its steps in order" >:: fun _ ->
      let f, _ = run () in
      steps_are [ "lead"; "ball"; "find"; "catch row 2"; "finish"; "star 5" ] f
    );
    ( "a catch passes" >:: fun _ ->
      let _, r = run () in
      assert_that (code r) (equal_to "ok") );
    ( "a lead without the moves: nothing searched" >:: fun _ ->
      let f, _ = run ~lead_moves:[ "hypnosis"; "curse" ] () in
      steps_are [ "lead" ] f );
    ( "a lead without the moves repeats" >:: fun _ ->
      let _, r = run ~lead_moves:[ "hypnosis"; "curse" ] () in
      assert_that (repeats r) (equal_to true) );
    ( "a lead below catcher_level: nothing searched" >:: fun _ ->
      let f, r = run ~lead_level:64 () in
      steps_are [ "lead" ] f;
      assert_that (code r) (equal_to "catcher_level") );
    ( "a lead at catcher_level: caught" >:: fun _ ->
      let _, r = run ~lead_level:100 () in
      assert_that (code r) (equal_to "ok") );
    ( "no ball: nothing searched" >:: fun _ ->
      let f, _ = run ~row:None () in
      steps_are [ "lead"; "ball" ] f );
    ( "a plain intro: no catch" >:: fun _ ->
      let f, _ = run ~found:Plain_intro () in
      steps_are [ "lead"; "ball"; "find" ] f );
    ( "a plain intro repeats" >:: fun _ ->
      let _, r = run ~found:Plain_intro () in
      assert_that (code r) (equal_to "roamer_not_shiny") );
    ( "from_fly_spot: the first search does not fly, a later one does"
    >:: fun _ ->
      let f, _ =
        run ~extra:{|"from_fly_spot": true|} ~fled:true
          ~outcomes:
            [ CR.Foe_ended CR.empty_summary; CR.Caught CR.empty_summary ]
          ()
      in
      steps_are
        [
          "lead";
          "ball";
          "find from the fly spot";
          "catch row 2";
          "find";
          "catch row 2";
          "finish";
          "star 5";
        ]
        f );
    ( "from_fly_spot is false by default" >:: fun _ ->
      assert_that (plan ()).from_fly_spot (equal_to false) );
    ( "the plan's lost_battles" >:: fun _ ->
      assert_that (plan ()).lost_battles (equal_to 2) );
    ( "a flight: hunted again, then caught, no reload" >:: fun _ ->
      let f, r =
        run ~fled:true
          ~outcomes:
            [ CR.Foe_ended CR.empty_summary; CR.Caught CR.empty_summary ]
          ()
      in
      assert_that (code r) (equal_to "ok");
      steps_are
        [
          "lead";
          "ball";
          "find";
          "catch row 2";
          "find";
          "catch row 2";
          "finish";
          "star 5";
        ]
        f );
    ( "flights past lost_battles are lost" >:: fun _ ->
      let f, r = run ~fled:true ~outcome:(CR.Foe_ended CR.empty_summary) () in
      assert_that (code r) (equal_to "roamer_catch_lost");
      assert_that
        (List.length (List.filter (( = ) "find") f.steps))
        (equal_to 3) );
    ( "a Roar (no flight read) is not hunted again" >:: fun _ ->
      let f, _ = run ~outcome:(CR.Foe_ended CR.empty_summary) () in
      steps_are [ "lead"; "ball"; "find"; "catch row 2" ] f );
    ( "the status move out of PP: reloaded as status_move_out" >:: fun _ ->
      let f, r =
        run ~status_out:true
          ~outcome:(CR.Failed { reason = "no PP"; summary = CR.empty_summary })
          ()
      in
      assert_that (code r) (equal_to "status_move_out");
      assert_that (repeats r) (equal_to false);
      steps_are [ "lead"; "ball"; "find"; "catch row 2" ] f );
    ( "a roared battle is lost" >:: fun _ ->
      let _, r = run ~outcome:(CR.Foe_ended CR.empty_summary) () in
      assert_that (code r) (equal_to "roamer_catch_lost") );
    ( "a lost catch is retried" >:: fun _ ->
      let _, r = run ~outcome:(CR.Foe_ended CR.empty_summary) () in
      assert_that (repeats r) (equal_to false) );
    ( "no battle is retried" >:: fun _ ->
      let _, r = run ~found:No_battle () in
      assert_that (code r) (equal_to "roamer_not_found") );
  ]

let got_away ?(hp = Some 0.42) status =
  CR.Got_away
    { summary = CR.empty_summary; foe_hp_ratio = hp; foe_status = Some status }

let bank_run ?fled ?outcome () = run ?fled ?outcome ~extra:{|"mode": "bank"|} ()

let bank_run_tests =
  [
    ( "a bank: no ball row, run from asleep, settled, passes" >:: fun _ ->
      let f, r = bank_run ~outcome:(got_away Asleep) () in
      assert_that (code r) (equal_to "ok");
      steps_are [ "lead"; "find"; "catch row 0"; "settle" ] f );
    ( "a bank that ran from an awake roamer is lost" >:: fun _ ->
      let _, r = bank_run ~outcome:(got_away Healthy) () in
      assert_that (code r) (equal_to "roamer_catch_lost") );
    ( "a bank that ran with the HP unread is lost" >:: fun _ ->
      let _, r = bank_run ~outcome:(got_away ~hp:None Asleep) () in
      assert_that (code r) (equal_to "roamer_catch_lost") );
    ( "a flight in a bank: hunted again, then banked, no reload" >:: fun _ ->
      let f, r =
        run ~fled:true ~extra:{|"mode": "bank"|}
          ~outcomes:[ CR.Foe_ended CR.empty_summary; got_away Asleep ]
          ()
      in
      assert_that (code r) (equal_to "ok");
      steps_are
        [ "lead"; "find"; "catch row 0"; "find"; "catch row 0"; "settle" ]
        f );
    ( "Hypnosis lands, then it flees asleep: banked, no second hunt" >:: fun _ ->
      let f, r =
        run ~fled:true ~fled_asleep:0.42 ~extra:{|"mode": "bank"|}
          ~outcome:(CR.Foe_ended CR.empty_summary) ()
      in
      assert_that (code r) (equal_to "ok");
      steps_are [ "lead"; "find"; "catch row 0" ] f );
    ( "flights in a bank past lost_battles are lost" >:: fun _ ->
      let f, r =
        bank_run ~fled:true ~outcome:(CR.Foe_ended CR.empty_summary) ()
      in
      assert_that (code r) (equal_to "roamer_catch_lost");
      assert_that
        (List.length (List.filter (( = ) "find") f.steps))
        (equal_to 3) );
    ( "a getaway in catch mode is lost" >:: fun _ ->
      let _, r = run ~outcome:(got_away Asleep) () in
      assert_that (code r) (equal_to "roamer_catch_lost") );
  ]

(* The flight's watch on frames whose first message line scores each
   candidate as given (a template match's fraction of differing pixels). *)
let line_frame scores : Effects.measurements =
  {
    Wire.seq = 1;
    t_ms = 0.;
    probes =
      List.map
        (fun (text, score) ->
          ( "battle_message.0/" ^ text,
            Wire.Template_match { score; x = 0.; y = 0. } ))
        scores;
  }

let fled_frame =
  line_frame
    [
      (Foe_flight.fled_line "RAIKOU", 0.005);
      (Foe_flight.used_line "RAIKOU", 0.08);
    ]

let used_frame =
  line_frame
    [
      (Foe_flight.fled_line "RAIKOU", 0.07);
      (Foe_flight.used_line "RAIKOU", 0.004);
    ]

let watched frames =
  let w = Foe_flight.of_probes ~shown_name:"RAIKOU" [] in
  List.iter (Foe_flight.see w) frames;
  Foe_flight.fled w

let flight_tests =
  [
    ( "the flight's line on two frames: fled" >:: fun _ ->
      assert_that
        (watched [ fled_frame; used_frame; fled_frame ])
        (equal_to true) );
    ( "one frame is not enough" >:: fun _ ->
      assert_that (watched [ used_frame; fled_frame ]) (equal_to false) );
    ( "Wild RAIKOU used (ROAR!): not fled" >:: fun _ ->
      assert_that (watched [ used_frame; used_frame ]) (equal_to false) );
    ( "a flight read on line frames alone: no asleep HP" >:: fun _ ->
      let w = Foe_flight.of_probes ~shown_name:"RAIKOU" [] in
      List.iter (Foe_flight.see w) [ fled_frame; fled_frame ];
      assert_that (Foe_flight.fled_asleep w) (equal_to None) );
    ( "nothing read: not fled" >:: fun _ ->
      assert_that (watched [ line_frame [] ]) (equal_to false) );
  ]

(* The battle's steps with the game's answer to each command scripted. *)
let battle_steps answer : CR.game_steps =
  {
    next_event = (fun () -> Ok CR.Foe_ended);
    execute = (fun cmd -> Ok (answer cmd));
    send_in = (fun _ -> Ok ());
  }

let executed_with ~answer cmd =
  let out = ref false in
  let steps =
    Roamer_catch.stopping_at_status_out ~status_slot:1 ~out
      (battle_steps answer)
  in
  let result = steps.execute cmd in
  (result, !out)

let refused _ = CR.Move_refused

let status_out_tests =
  [
    ( "Hypnosis refused for no PP: the battle stops" >:: fun _ ->
      assert_that
        (executed_with ~answer:refused (CS.Use_move 1))
        (equal_to (Error "the status move has no PP left", true)) );
    ( "another move refused: the policy chooses again" >:: fun _ ->
      assert_that
        (executed_with ~answer:refused (CS.Use_move 2))
        (equal_to (Ok CR.Move_refused, false)) );
    ( "Hypnosis used: as the game answered" >:: fun _ ->
      assert_that
        (executed_with ~answer:(fun _ -> CR.Done) (CS.Use_move 1))
        (equal_to (Ok CR.Done, false)) );
  ]

let () =
  run_test_tt_main
    ("roamer_catch"
    >::: decode_tests @ policy_tests @ accuracy_tests @ bank_tests
         @ bank_loop_tests @ run_tests @ bank_run_tests @ flight_tests
         @ status_out_tests)
