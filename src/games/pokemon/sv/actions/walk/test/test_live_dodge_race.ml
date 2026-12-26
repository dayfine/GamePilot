(* Sv_walk.Live_dodge_race: the batch raced with the readers' probes held.
   Fake: [race_over] handles [Effects] with a daemon that takes 400 ms to
   subscribe, takes the sampled probes at once, then answers the race with one
   frame at 500 ms: the frame stops the batch when [stop] says so, else the
   batch runs out. *)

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
        ( "sv.standout_pokemon",
          Wire.Find { blobs = [ blob (400., 440.) (40., 60.) ] } );
        ( "sv.alert_mark",
          Wire.Find { blobs = [ blob (1362., 286.) (14., 49.) ] } );
      ];
  }

let ids = List.map (fun (p : Wire.probe_spec) -> p.id)

(* The same picture while the sampled probes rest. *)
let unlooked = { frame with probes = [] }

type raced = {
  stopped : bool;
  started_at : float list;
  held : string list;  (** the probes held when the batch went out *)
  sampled : (string list * float) option;
      (** the sampled ones then, and their rest *)
  left : string list;  (** the probes held after it *)
  swapped : bool;  (** the batch was left to run on until the next *)
}

let race_over ?(frame = frame) ?(screen = Sv_walk.Walk_and_talk.nothing) ?keep
    ~stop () =
  let clock = ref 0. and probes = ref [] in
  let started_at = ref [] and held = ref [] in
  let swapped = ref false in
  let sampling = ref None and sampled = ref None in
  let race_one stop : Effects.raced =
    held := !probes;
    sampled := !sampling;
    if stop frame then Stopped frame
    else Finished { batch_id = "b"; seq = 1; t_ms = frame.t_ms }
  in
  let race_to_swap stop swap : Effects.raced_to_swap =
    match race_one stop with
    | Finished _ when swap frame ->
        swapped := true;
        Swap_due frame
    | ended -> Ended ended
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
    | Effects.Sample { probes; rest_ms } ->
        Some
          (fun k ->
            sampling := Some (ids probes, rest_ms);
            Effect.Deep.continue k ())
    | Effects.End_sample ->
        Some
          (fun k ->
            sampling := None;
            Effect.Deep.continue k ())
    | Effects.Race_swapped { stop; swap; _ } ->
        Some (fun k -> Effect.Deep.continue k (race_to_swap stop swap))
    | Effects.Race (_, stop) ->
        Some (fun k -> Effect.Deep.continue k (race_one stop))
    | _ -> None
  in
  let race () =
    Sv_walk.Live_dodge_race.race ~picture
      ~screen_of:(fun _ -> screen)
      [ Wire.Wait { wait_ms = 1000 } ]
      ~started:(fun t -> started_at := t :: !started_at)
      ~stop ~keep
  in
  let stopped = Effect.Deep.try_with race () { effc } in
  let left =
    !probes @ Option.fold ~none:[] ~some:(fun (ids, _) -> ids) !sampling
  in
  {
    swapped = !swapped;
    stopped;
    started_at = !started_at;
    held = !held;
    sampled = !sampled;
    left;
  }

let bool_is = equal_to ~printer:string_of_bool

let test_stop_sees_the_frame's_pokemon_and_marks _ =
  let seen = ref None in
  let r =
    race_over
      ~stop:(fun f s ->
        seen := Some (f.t_ms, s);
        true)
      ()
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
  assert_that (race_over ~stop:(fun _ _ -> false) ()).stopped (bool_is false)

let test_started_once_the_probes_are_set_up _ =
  assert_that (race_over ~stop:(fun _ _ -> false) ()).started_at
    (elements_are [ float_equal subscribed_ms ])

let id_list = equal_to ~printer:(String.concat " ")

let test_the_menu_and_the_ground's_motion_on_every_picture _ =
  let r = race_over ~stop:(fun _ _ -> true) () in
  assert_that r.held
    (id_list
       (ids
          (Sv_readers.Battle_menu.probes ~picture
          @ Sv_walk.Visual_stall.probes ~picture)))

let test_the_dodge's_readers_are_sampled _ =
  let r = race_over ~stop:(fun _ _ -> true) () in
  let readers =
    ids
      Sv_readers.(
        Standout_pokemon.probes ~picture
        @ Alert_mark.probes ~picture
        @ Curious_mark.probes ~picture
        @ Walkable_ground.probes ~picture)
  in
  assert_that r.sampled
    (is_some_and (pair (id_list readers) (float_equal 230.)))

let test_nothing_is_held_after_the_batch _ =
  assert_that (race_over ~stop:(fun _ _ -> true) ()).left (id_list [])

let overworld = { Sv_walk.Walk_and_talk.nothing with overworld = true }

(* To the dodge it would else say that no Pokémon and no "!" is there. *)
let test_a_picture_not_looked_at_says_so _ =
  let looked frame =
    let seen = ref None in
    let stop _ (s : Sv_walk.Dodge_sticks.seen) =
      seen := Some s.looked;
      true
    in
    ignore (race_over ~frame ~screen:overworld ~stop () : raced);
    !seen
  in
  assert_that (looked unlooked) (is_some_and (bool_is false));
  assert_that (looked frame) (is_some_and (bool_is true))

(* The batch of a race that keeps its sticks is not stopped: the daemon runs it
   on until the next. *)
let test_a_kept_stop_lets_nothing_go _ =
  let swapped keep =
    let r = race_over ~keep:(fun () -> keep) ~stop:(fun _ _ -> true) () in
    assert_that r.stopped (bool_is true);
    r.swapped
  in
  assert_that (swapped true) (bool_is true);
  assert_that (swapped false) (bool_is false)

let test_a_dialog_is_seen_between_two_looks _ =
  let screen = { overworld with dialog = Printing } in
  let r = race_over ~frame:unlooked ~screen ~stop:(fun _ _ -> true) () in
  assert_that r.stopped (bool_is true)

(* The battle menu alone, its first row lit, over what still reads as the
   overworld: its probes are the ones held on every picture. *)
let battle_unlooked =
  let row slot : Wire.probe_result =
    let mean : Wire.rgb =
      if slot = 0 then { r = 252.; g = 211.; b = 4. }
      else { r = 41.; g = 63.; b = 82. }
    in
    Color_stats { mean; stddev = { r = 1.6; g = 1.9; b = 1.7 } }
  in
  {
    unlooked with
    probes =
      List.init 4 (fun slot -> (Sv_readers.Battle_menu.row_id slot, row slot));
  }

let test_a_battle_is_seen_between_two_looks _ =
  let slot = ref None in
  let r =
    race_over ~frame:battle_unlooked ~screen:overworld
      ~stop:(fun f _ ->
        slot := f.battle_slot;
        true)
      ()
  in
  assert_that r.stopped (bool_is true);
  assert_that !slot (is_some_and (equal_to ~printer:string_of_int 0))

let test_the_overworld_gone_is_seen_between_two_looks _ =
  let r = race_over ~frame:unlooked ~stop:(fun _ _ -> true) () in
  assert_that r.stopped (bool_is true)

let () =
  run_test_tt_main
    ("Live_dodge_race"
    >::: [
           "stop sees the frame's Pokémon, marks and ground"
           >:: test_stop_sees_the_frame's_pokemon_and_marks;
           "a batch that runs out is not stopped"
           >:: test_batch_that_runs_out_is_not_stopped;
           "started is called once the probes are set up"
           >:: test_started_once_the_probes_are_set_up;
           "the battle menu and the ground's motion are read on every picture"
           >:: test_the_menu_and_the_ground's_motion_on_every_picture;
           "the dodge's readers are sampled"
           >:: test_the_dodge's_readers_are_sampled;
           "nothing is held after the batch"
           >:: test_nothing_is_held_after_the_batch;
           "a picture not looked at says so"
           >:: test_a_picture_not_looked_at_says_so;
           "a kept stop lets nothing go" >:: test_a_kept_stop_lets_nothing_go;
           "a battle is seen between two looks"
           >:: test_a_battle_is_seen_between_two_looks;
           "a dialog is seen between two looks"
           >:: test_a_dialog_is_seen_between_two_looks;
           "the overworld gone is seen between two looks"
           >:: test_the_overworld_gone_is_seen_between_two_looks;
         ])
