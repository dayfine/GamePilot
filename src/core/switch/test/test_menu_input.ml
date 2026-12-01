(* Menu_input's poll and grid step, and Launch_from_home's HOME check, wake and
   launch, on a scripted screen: a list of reads (the last repeated) and a clock
   that moves only with the waits and presses sent. *)

open OUnit2
open Matchers

type input = Waited of int | Pressed of string * int [@@deriving show]

type outcome = Switch.Launch_from_home.error =
  | Not_on_home
  | Launch_failed of string
[@@deriving show]

type console = {
  mutable reads : bool list;
  mutable clock : float;
  mutable inputs : input list;
  mutable logged : string list;
}

let input_of = function
  | Wire.Wait { wait_ms } -> Waited wait_ms
  | Press { buttons; cooldown_ms; _ } ->
      Pressed
        (String.concat "+" (List.map Wire.string_of_button buttons), cooldown_ms)

let duration = function
  | Wire.Wait { wait_ms } -> wait_ms
  | Press { hold_ms; cooldown_ms; _ } -> hold_ms + cooldown_ms

let console reads = { reads; clock = 0.; inputs = []; logged = [] }

let steps c : bool Switch.Menu_input.game_steps =
  {
    read_screen =
      (fun () ->
        match c.reads with
        | [ last ] -> last
        | r :: rest ->
            c.reads <- rest;
            r
        | [] -> false);
    submit =
      (fun cs ->
        List.iter
          (fun cmd ->
            c.inputs <- c.inputs @ [ input_of cmd ];
            c.clock <- c.clock +. float_of_int (duration cmd))
          cs);
    now = (fun () -> c.clock);
  }

let is_inputs = equal_to ~printer:[%show: input list]
let is_move = equal_to ~printer:[%show: string option]

let move from to_ =
  Option.map Wire.string_of_button (Switch.Menu_input.first_move ~from ~to_)

let test_first_move _ =
  assert_that (move (0, 0) (2, 1)) (is_move (Some "Right"));
  assert_that (move (2, 0) (1, 1)) (is_move (Some "Left"));
  assert_that (move (1, 0) (1, 1)) (is_move (Some "Down"));
  assert_that (move (1, 1) (1, 0)) (is_move (Some "Up"));
  assert_that (move (1, 1) (1, 1)) (is_move None)

let test_wait_for_holds _ =
  let c = console [ false; false; true ] in
  let held = Switch.Menu_input.wait_for (steps c) ~timeout_ms:1000 Fun.id in
  assert_that held (equal_to true);
  assert_that c.inputs (is_inputs [ Waited 250; Waited 250 ])

let test_wait_for_times_out _ =
  let c = console [ false ] in
  let held = Switch.Menu_input.wait_for (steps c) ~timeout_ms:600 Fun.id in
  assert_that held (equal_to false);
  assert_that c.inputs (is_inputs [ Waited 250; Waited 250; Waited 250 ])

let launch_from c ~launch =
  Switch.Launch_from_home.run (steps c)
    ~log:(fun l -> c.logged <- c.logged @ [ l ])
    ~on_home:Fun.id ~launch

let is_outcome = equal_to ~printer:[%show: (unit, outcome) result]
let launched () = Ok ()

let test_home_at_once _ =
  let c = console [ true ] in
  assert_that (launch_from c ~launch:launched) (is_outcome (Ok ()));
  assert_that c.inputs (is_inputs []);
  assert_that c.logged (equal_to [ "starting on the Switch HOME." ])

let test_dimmed_home_woken _ =
  (* 9 reads over the first 2 s, then HOME after the B. *)
  let c = console (List.init 9 (fun _ -> false) @ [ true ]) in
  assert_that (launch_from c ~launch:launched) (is_outcome (Ok ()));
  assert_that
    (List.filter (function Pressed _ -> true | Waited _ -> false) c.inputs)
    (is_inputs [ Pressed ("B", 1000) ])

let test_no_home _ =
  let c = console [ false ] in
  assert_that (launch_from c ~launch:launched) (is_outcome (Error Not_on_home));
  assert_that
    (List.filter (function Pressed _ -> true | Waited _ -> false) c.inputs)
    (is_inputs [ Pressed ("B", 1000) ])

let test_launch_fails _ =
  let c = console [ true ] in
  assert_that
    (launch_from c ~launch:(fun () -> Error "no tile"))
    (is_outcome (Error (Launch_failed "no tile")))

let () =
  run_test_tt_main
    ("menu_input"
    >::: [
           "first_move: column first, then row" >:: test_first_move;
           "wait_for: holds on the third read" >:: test_wait_for_holds;
           "wait_for: times out on the clock" >:: test_wait_for_times_out;
           "launch: HOME at once, no press" >:: test_home_at_once;
           "launch: a dimmed HOME woken by one B" >:: test_dimmed_home_woken;
           "launch: no HOME after the B" >:: test_no_home;
           "launch: the launch's error" >:: test_launch_fails;
         ])
