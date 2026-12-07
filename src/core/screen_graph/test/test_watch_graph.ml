(* Watch_graph.check and Screen_watch.run tested on toy state machines with
   fake_game_steps feeding scripted sights on a fake clock and recording
   submitted buttons, waits, and state-change logs. *)

open OUnit2
open Matchers
open Screen_graph
module WG = Watch_graph
module SW = Screen_watch

type state = Watching | Fading
type sight = Dialog | Black | Overworld | Other
type verdict = Landed | Cancelled | Timed_out of string [@@deriving show]

let show_state = function Watching -> "Watching" | Fading -> "Fading"

let press b : Wire.command list =
  [
    Wire.Press
      {
        buttons = [ b ];
        left_stick = None;
        right_stick = None;
        hold_ms = 80;
        cooldown_ms = 200;
      };
  ]

let hold duration_ms poll_ms = WG.Hold_ms { duration_ms; poll_ms }

let toy_node = function
  | Watching ->
      {
        WG.edges =
          [
            WG.edge ~hold:(hold 300. 50) (( = ) Black) (WG.Goto Fading);
            WG.edge ~log:"cancelled" (( = ) Dialog) (WG.Finish Cancelled);
          ];
        advance = WG.Press (press Wire.B);
        poll_ms = 200;
      }
  | Fading ->
      {
        WG.edges =
          [
            WG.edge ~hold:(hold 200. 50) ~after_ms:100 (( = ) Overworld)
              (WG.Finish Landed);
          ];
        advance = WG.Wait;
        poll_ms = 100;
      }

let make_graph ?(initial = Watching) ?(states = [ Watching; Fading ])
    ?(node = toy_node) ?(timeout_ms = 5000.) () : (state, sight, verdict) WG.t =
  {
    name = "toy_watch";
    probes = [];
    classify = (fun _ -> Other);
    initial;
    states;
    node;
    timeout_ms;
    on_timeout = (fun s -> Timed_out (show_state s));
    show = show_state;
  }

type run_result = {
  verdict : verdict;
  presses : int;
  waits : int list;
  logs : string list;
  looks : float list;
}

let run_watch ?(press_ms = 100.) graph sight_at =
  let now = ref 0. in
  let presses = ref 0 in
  let waits = ref [] in
  let logs = ref [] in
  let looks = ref [] in
  let fake_game_steps : sight SW.game_steps =
    {
      read_sight =
        (fun ~timeout_ms ->
          looks := !now :: !looks;
          match sight_at !now with
          | Some s -> Some (s, !now)
          | None ->
              now := !now +. float_of_int timeout_ms;
              None);
      now = (fun () -> !now);
      wait =
        (fun ms ->
          waits := ms :: !waits;
          now := !now +. float_of_int ms);
      send =
        (fun cmds ->
          List.iter
            (function
              | Wire.Press _ ->
                  incr presses;
                  now := !now +. press_ms
              | Wire.Wait { wait_ms } -> now := !now +. float_of_int wait_ms)
            cmds);
      log = (fun line -> logs := line :: !logs);
    }
  in
  let verdict = SW.run graph fake_game_steps in
  {
    verdict;
    presses = !presses;
    waits = List.rev !waits;
    logs = List.rev !logs;
    looks = List.rev !looks;
  }

let check_tests =
  [
    ( "check accepts valid watch graph" >:: fun _ ->
      assert_that (WG.check (make_graph ())) (equal_to (Ok ())) );
    ( "check rejects non-positive timeout_ms" >:: fun _ ->
      assert_that
        (WG.check (make_graph ~timeout_ms:0. ()))
        (equal_to (Error "toy_watch: timeout_ms must be positive")) );
    ( "check rejects initial state not in states" >:: fun _ ->
      assert_that
        (WG.check (make_graph ~states:[ Fading ] ()))
        (equal_to (Error "toy_watch: initial state Watching is not in states"))
    );
    ( "check rejects Goto target outside states" >:: fun _ ->
      assert_that
        (WG.check (make_graph ~states:[ Watching ] ()))
        (equal_to
           (Error
              "toy_watch: edge from Watching leads to Fading, which is not in \
               states")) );
    ( "check rejects negative hold duration" >:: fun _ ->
      let bad_node _ =
        {
          WG.edges =
            [ WG.edge ~hold:(hold (-1.) 50) (fun _ -> true) (Finish Landed) ];
          advance = WG.Wait;
          poll_ms = 100;
        }
      in
      assert_that
        (WG.check (make_graph ~states:[ Watching ] ~node:bad_node ()))
        (equal_to (Error "toy_watch: negative hold duration on state Watching"))
    );
    ( "check rejects negative node poll_ms" >:: fun _ ->
      let bad_node _ =
        {
          WG.edges = [ WG.edge (fun _ -> true) (Finish Landed) ];
          advance = WG.Wait;
          poll_ms = -10;
        }
      in
      assert_that
        (WG.check (make_graph ~states:[ Watching ] ~node:bad_node ()))
        (equal_to (Error "toy_watch: negative poll_ms on state Watching")) );
    ( "check rejects state that cannot reach any Finish" >:: fun _ ->
      let dead_node = function
        | Watching ->
            {
              WG.edges = [ WG.edge (( = ) Black) (WG.Goto Fading) ];
              advance = WG.Wait;
              poll_ms = 100;
            }
        | Fading -> { WG.edges = []; advance = WG.Wait; poll_ms = 100 }
      in
      assert_that
        (WG.check (make_graph ~node:dead_node ()))
        (equal_to
           (Error "toy_watch: state Watching cannot reach any Finish verdict"))
    );
  ]

let run_tests =
  [
    ( "immediate edge finishes without pressing" >:: fun _ ->
      let r = run_watch (make_graph ()) (fun _ -> Some Dialog) in
      assert_that r.verdict (equal_to ~printer:show_verdict Cancelled);
      assert_that r.presses (equal_to ~printer:string_of_int 0);
      assert_that r.logs (elements_are [ equal_to "cancelled" ]) );
    ( "multi-state transitions log state changes and apply after_ms" >:: fun _ ->
      let sight ms =
        if ms < 400. then Some Other
        else if ms < 800. then Some Black
        else Some Overworld
      in
      let r = run_watch (make_graph ()) sight in
      assert_that r.verdict (equal_to ~printer:show_verdict Landed);
      assert_that r.presses (equal_to ~printer:string_of_int 2);
      assert_that r.logs
        (elements_are [ equal_to "toy_watch: Watching -> Fading" ]);
      assert_that
        (List.rev r.waits |> List.hd)
        (equal_to ~printer:string_of_int 100) );
    ( "flicker shorter than hold duration does not fire" >:: fun _ ->
      let sight ms =
        if ms >= 200. && ms < 350. then Some Black else Some Other
      in
      let r = run_watch (make_graph ~timeout_ms:1000. ()) sight in
      assert_that r.verdict
        (equal_to ~printer:show_verdict (Timed_out "Watching"));
      assert_that r.logs (elements_are []) );
    ( "no advance press while holding an edge" >:: fun _ ->
      let sight ms = if ms < 400. then Some Black else Some Overworld in
      let r = run_watch (make_graph ()) sight in
      assert_that r.verdict (equal_to ~printer:show_verdict Landed);
      assert_that r.presses (equal_to ~printer:string_of_int 0) );
    ( "timeout reports the state currently being watched" >:: fun _ ->
      let sight ms = if ms < 400. then Some Black else Some Black in
      let r = run_watch (make_graph ~timeout_ms:1000. ()) sight in
      assert_that r.verdict
        (equal_to ~printer:show_verdict (Timed_out "Fading")) );
    ( "read_sight returning None retries until timeout" >:: fun _ ->
      let r = run_watch (make_graph ~timeout_ms:1200. ()) (fun _ -> None) in
      assert_that r.verdict
        (equal_to ~printer:show_verdict (Timed_out "Watching")) );
    ( "Step advance supports Continue, Immediate_recheck, and Stop" >:: fun _ ->
      let polls_seen = ref [] in
      let step_node _ =
        {
          WG.edges = [ WG.edge (( = ) Dialog) (WG.Finish Cancelled) ];
          advance =
            WG.Step
              (fun ~poll ->
                polls_seen := poll :: !polls_seen;
                if poll = 1 then WG.Continue
                else if poll = 2 then WG.Immediate_recheck
                else WG.Stop Landed);
          poll_ms = 200;
        }
      in
      let g = make_graph ~states:[ Watching ] ~node:step_node () in
      let r = run_watch g (fun _ -> Some Other) in
      assert_that r.verdict (equal_to ~printer:show_verdict Landed);
      assert_that (List.rev !polls_seen)
        (elements_are (List.map (equal_to ~printer:string_of_int) [ 1; 2; 3 ]));
      assert_that r.looks
        (elements_are (List.map float_equal [ 0.; 200.; 200. ])) );
  ]

let () = run_test_tt_main ("watch_graph" >::: check_tests @ run_tests)
