(* Sv_walk.Live_meadow_race: the batch raced with the readers' probes held.
   Fake: [race_over] handles [Effects] with a daemon that takes 400 ms to
   subscribe, then answers the race with one frame at 500 ms: the frame stops
   the batch when [stop] says so, else the batch runs out. *)

open OUnit2
open Matchers

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let subscribed_ms = 400.

(* A blob as the daemon finds it, well ringed by what it asks for. *)
let blob (x, y) (w, h) : Wire.Blob_find.blob =
  {
    filter = 0;
    x;
    y;
    w;
    h;
    fill = 0.82;
    stray = None;
    score = None;
    overlap = None;
    ground = Some 0.85;
  }

(* A wild Pokémon left of the player and a "!" over another at the right. *)
let frame : Effects.measurements =
  {
    seq = 1;
    t_ms = 500.;
    probes =
      [
        ( "sv.overworld_pokemon",
          Wire.Find { blobs = [ blob (400., 440.) (40., 60.) ] } );
        ( "sv.alert_mark",
          Wire.Find { blobs = [ blob (1362., 286.) (14., 49.) ] } );
      ];
  }

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)

type raced = {
  stopped : bool;
  started_at : float list;
  held : string list;  (** the probes held when the batch went out *)
  left : string list;  (** the probes held after it *)
}

let race_over ~stop =
  let clock = ref 0. and probes = ref [] in
  let started_at = ref [] and held = ref [] in
  let race_one stop : Effects.raced =
    held := !probes;
    if stop frame then Stopped frame
    else Finished { batch_id = "b"; seq = 1; t_ms = frame.t_ms }
  in
  let effc : type a.
      a Effect.t -> ((a, 'b) Effect.Deep.continuation -> 'b) option = function
    | Effects.Now -> Some (fun k -> Effect.Deep.continue k !clock)
    | Effects.Subscribe ps ->
        Some
          (fun k ->
            clock := !clock +. subscribed_ms;
            probes := !probes @ ids ps;
            Effect.Deep.continue k (ids ps))
    | Effects.Unsubscribe gone ->
        Some
          (fun k ->
            probes := List.filter (fun p -> not (List.mem p gone)) !probes;
            Effect.Deep.continue k gone)
    | Effects.Race (_, stop) ->
        Some (fun k -> Effect.Deep.continue k (race_one stop))
    | _ -> None
  in
  let race () =
    Sv_walk.Live_meadow_race.race ~picture
      ~screen_of:(fun _ -> Sv_walk.Walk_and_talk.nothing)
      [ Wire.Wait { wait_ms = 1000 } ]
      ~started:(fun t -> started_at := t :: !started_at)
      ~stop
  in
  let stopped = Effect.Deep.try_with race () { effc } in
  { stopped; started_at = !started_at; held = !held; left = !probes }

let bool_is = equal_to ~printer:string_of_bool

let test_stop_sees_the_frame's_pokemon_and_marks _ =
  let seen = ref None in
  let r =
    race_over ~stop:(fun f s ->
        seen := Some (f.t_ms, s);
        true)
  in
  assert_that r.stopped (bool_is true);
  match !seen with
  | None -> assert_failure "stop was not asked"
  | Some (t_ms, s) ->
      assert_that t_ms (float_equal 500.);
      assert_that (List.length s.pokemon) (equal_to ~printer:string_of_int 1);
      assert_that (List.length s.marks) (equal_to ~printer:string_of_int 1);
      assert_that (Option.is_some s.walkable_ground) (bool_is true)

let test_batch_that_runs_out_is_not_stopped _ =
  assert_that (race_over ~stop:(fun _ _ -> false)).stopped (bool_is false)

let test_started_once_the_probes_are_set_up _ =
  assert_that (race_over ~stop:(fun _ _ -> false)).started_at
    (elements_are [ float_equal subscribed_ms ])

let test_probes_held_for_the_batch_alone _ =
  let r = race_over ~stop:(fun _ _ -> true) in
  assert_that r.held
    (equal_to ~printer:(String.concat " ")
       (ids
          Sv_readers.(
            Battle_menu.probes ~picture
            @ Overworld_pokemon.probes ~picture
            @ Alert_mark.probes ~picture
            @ Curious_mark.probes ~picture
            @ Walkable_ground.probes ~picture)));
  assert_that r.left (equal_to ~printer:(String.concat " ") [])

let () =
  run_test_tt_main
    ("Live_meadow_race"
    >::: [
           "stop sees the frame's Pokémon, marks and ground"
           >:: test_stop_sees_the_frame's_pokemon_and_marks;
           "a batch that runs out is not stopped"
           >:: test_batch_that_runs_out_is_not_stopped;
           "started is called once the probes are set up"
           >:: test_started_once_the_probes_are_set_up;
           "the probes are held for the batch alone"
           >:: test_probes_held_for_the_batch_alone;
         ])
