(* A made-up game that plays a walk's batches frame by frame, and what the walk
   asked of it. *)
module Dodge_sticks = Sv_dodging.Dodge_sticks
module Interrupt = Sv_actions.Walk_interrupt
module Seen = Sv_avoid.Seen_on_run
module Failure = Engine_run.Failure
module Estimate = Sv_place.Walk_estimate

let frame_ms = 100.

(* From a race asked for to its sticks, as the walk's delays have it. *)
let swap_ms = float_of_int Sv_motion.Loop_delays.on_console.swap_ms

type batch = {
  at_ms : float;  (** when its sticks went out *)
  stick : float * float;  (** its first left stick *)
  camera : float * float;  (** its first right stick *)
  ms : int;  (** how long it would run *)
}

(* What happens in it. *)
type script = {
  sees : float -> Seen.t;  (** at a frame of this time *)
  stops : (float * (Interrupt.t, Failure.cause) result) list;
      (** when something else comes up, and what the check then says *)
  gone : float -> bool;  (** the overworld is not in the pictures *)
  fell_at : float option;
      (** when a separation dialog on a black screen appears *)
}

let shows things = { Known_after_a_run.unread with things = Some things }
let nothing = shows Known_after_a_run.nothing_seen

(* The overworld, with nothing in view. *)
let quiet =
  {
    sees = (fun _ -> nothing);
    stops = [];
    gone = (fun _ -> false);
    fell_at = None;
  }

(* What came of the walk. *)
type outcome = {
  result : (unit, Failure.cause) result;
  batches : batch list;
  waits : int list;  (** the races with no stick in them, ms *)
  kept : bool list;  (** whether the sticks ran on, at each turn stop *)
  courses : float option list;  (** the course at each race's start *)
  downhill : bool list;  (** whether each race was told it runs downhill *)
  log : string list;
  ended_ms : float;
  estimate : Estimate.t;
}

let failed code detail : Failure.cause = { code; detail; repeats = false }

type game = {
  mutable clock : float;
  mutable stops : (float * (Interrupt.t, Failure.cause) result) list;
  mutable answer : (Interrupt.t, Failure.cause) result;
  mutable sent : batch list;
  mutable waited : int list;
  mutable ran_on : bool list;
  mutable headed : float option list;
  mutable falls : bool list;
  mutable lines : string list;
}

let tilted =
  Option.fold ~none:(0., 0.) ~some:(fun (s : Wire.stick) ->
      (s :> float * float))

let notes_batch game (cs : Wire.command list) ~course =
  let ms =
    List.fold_left
      (fun ms -> function
        | Wire.Press { hold_ms; _ } -> ms + hold_ms
        | Wire.Wait { wait_ms } -> ms + wait_ms)
      0 cs
  in
  (match cs with
  | Press { left_stick; right_stick; _ } :: _ ->
      let batch =
        {
          at_ms = game.clock;
          stick = tilted left_stick;
          camera = tilted right_stick;
          ms;
        }
      in
      game.sent <- batch :: game.sent
  | _ -> game.waited <- ms :: game.waited);
  game.headed <- course ~t_ms:game.clock :: game.headed;
  float_of_int ms

(* The next frame: a stop, a turn asked for, or neither. What else comes up is
   told a frame after its first. *)
let frame game (script : script) ~turn : Dodge_sticks.stop option =
  game.clock <- game.clock +. frame_ms;
  match game.stops with
  | (at, answer) :: rest when game.clock >= at ->
      game.stops <- rest;
      game.answer <- answer;
      let first_ms = game.clock in
      game.clock <- first_ms +. frame_ms;
      Some (Battle first_ms)
  | _
    when Option.fold ~none:false ~some:(fun t -> game.clock >= t) script.fell_at
    ->
      Some Fell
  | _ when script.gone game.clock -> None
  | _ ->
      let m : Effects.measurements =
        { seq = 0; t_ms = game.clock; probes = [] }
      in
      if turn m (script.sees game.clock) then Some (Turn game.clock) else None

let race game (script : script) cs ~course ~downhill ~started ~turn ~keep =
  game.falls <- downhill :: game.falls;
  game.clock <- game.clock +. swap_ms;
  let ends_ms = game.clock +. notes_batch game cs ~course in
  started game.clock;
  let rec frames () =
    if game.clock +. frame_ms > ends_ms then (
      game.clock <- ends_ms;
      None)
    else
      match frame game script ~turn with
      | None -> frames ()
      | Some stop -> Some stop
  in
  let stop = frames () in
  (match (stop, keep) with
  | Some (Dodge_sticks.Turn _), Some keep ->
      game.ran_on <- keep () :: game.ran_on
  | _ -> ());
  stop

(* A walk played by [play] in this game, from the origin up the plane. *)
let walk ?(estimate = Made_up_walk.standing) (script : script) play =
  let game =
    {
      clock = 0.;
      stops = script.stops;
      answer = Ok Interrupt.Continue;
      sent = [];
      waited = [];
      ran_on = [];
      headed = [];
      falls = [];
      lines = [];
    }
  in
  let steps : Dodge_sticks.game_steps =
    {
      race = race game script;
      check_interrupt = (fun () -> game.answer);
      now = (fun () -> game.clock);
      failed;
      log = (fun line -> game.lines <- line :: game.lines);
    }
  in
  let estimate = ref estimate in
  let result = play steps ~estimate in
  {
    result;
    batches = List.rev game.sent;
    waits = List.rev game.waited;
    kept = List.rev game.ran_on;
    courses = List.rev game.headed;
    downhill = List.rev game.falls;
    log = List.rev game.lines;
    ended_ms = game.clock;
    estimate = !estimate;
  }

let given ?(room = Known_after_a_run.unknown) moves steps ~estimate =
  Dodge_sticks.play steps ~room ~estimate moves

let asking ?(room = Known_after_a_run.unknown) ?(scene = Dodge_sticks.Must_come)
    source opening steps ~estimate =
  Dodge_sticks.play_asking steps ~room ~estimate ~scene source
    (Sv_dodging.Way_source.Moves opening)

(* It ends well. *)
let ends_ok outcome =
  Matchers.(assert_that outcome.result is_ok);
  outcome

(* It fails by this code, and says this among the rest. *)
let fails ?(saying = "") outcome code =
  Matchers.(
    assert_that outcome.result
      (is_error_and_holds
         (all_of
            [
              field
                (fun (c : Failure.cause) -> c.code)
                (equal_to ~printer:Fun.id code);
              field
                (fun (c : Failure.cause) -> c.detail)
                (contains_substring saying);
            ])))

(* A batch whose sticks went out at this time, by its left stick and its ms. *)
let went at_ms (x, y) ms =
  let near = Matchers.float_equal ~epsilon:0.006 in
  Matchers.(
    all_of
      [
        field (fun b -> b.at_ms) (float_equal ~epsilon:0.6 at_ms);
        field (fun b -> b.stick) (pair (near x) (near y));
        field (fun b -> b.ms) (equal_to ~printer:string_of_int ms);
      ])

let sends outcome batches =
  Matchers.(assert_that outcome.batches (elements_are batches))

let lines expected = Matchers.equal_to ~printer:(String.concat " | ") expected
let says outcome said = Matchers.assert_that outcome.log (lines said)

(* {1 Scripts} *)

let stops_at stops = { quiet with stops }
let over at_ms = (at_ms, Ok Interrupt.Battle_over)
let calm at_ms = (at_ms, Ok Interrupt.Continue)

(* This shows in the first frame from then on, and in no other. *)
let seen_at from_ms things =
  let one t_ms = t_ms >= from_ms && t_ms < from_ms +. frame_ms in
  { quiet with sees = (fun t_ms -> if one t_ms then things else nothing) }

let one_ahead = shows Known_after_a_run.one_ahead

(* A Pokémon believed in at once, so many run-seconds ahead and to the right. *)
let certain ahead side =
  shows { Known_after_a_run.nothing_seen with certain = [ { ahead; side } ] }
