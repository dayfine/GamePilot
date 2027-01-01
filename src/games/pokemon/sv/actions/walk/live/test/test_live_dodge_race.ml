(* Sv_walk_live.Live_dodge_race: the batch raced with the readers' probes held.
   Fake: [race_over] handles [Effects] with a daemon that takes 400 ms to
   subscribe, then answers the race with one
   frame at 500 ms: the frame stops the batch when [stop] says so, else the
   batch runs out. *)

open OUnit2
open Matchers
module Estimate = Sv_place.Walk_estimate
module Floor = Sv_readers.Floor_underfoot
module Settled = Sv_walk_live.Settled_floor

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let subscribed_ms = 400.

(* How far down the walk's camera looks. *)
let tilt = 24.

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

(* The same picture before the probes gave a result. *)
let unlooked = { frame with probes = [] }

type raced = {
  stopped : bool;
  started_at : float list;
  held : string list;  (** the probes held when the batch went out *)
  left : string list;  (** the probes held after it *)
  swapped : bool;  (** the batch was left to run on until the next *)
}

let at_the_start =
  Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot ~tilt
    { x = 0.; y = 0.; heading = 0. }

let race_over ?(floor = ref Settled.start) ?(frame = frame)
    ?(screen = Sv_walk.Walk_and_talk.nothing) ?keep ?(listeners = [])
    ?(probes = []) ?(sent = []) ?(downhill = false) ~stop () =
  let own = probes in
  let clock = ref 0. and probes = ref [] in
  let started_at = ref [] and held = ref [] in
  let swapped = ref false in
  let race_one stop : Effects.raced =
    held := !probes;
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
    | Effects.Race_swapped { stop; swap; _ } ->
        Some (fun k -> Effect.Deep.continue k (race_to_swap stop swap))
    | Effects.Race (_, stop) ->
        Some (fun k -> Effect.Deep.continue k (race_one stop))
    | _ -> None
  in
  let race () =
    Sv_walk_live.Live_dodge_race.race ~listeners ~picture
      ~screen_of:(fun _ -> screen)
      ~floor
      [ Wire.Wait { wait_ms = 1000 } ]
      ~walk:
        {
          estimate = ref (List.fold_left Estimate.sent at_the_start sent);
          course = (fun ~t_ms:_ -> None);
          downhill;
        }
      ~probes:own
      ~started:(fun t -> started_at := t :: !started_at)
      ~stop ~keep
  in
  let stopped = Effect.Deep.try_with race () { effc } in
  let left = !probes in
  { swapped = !swapped; stopped; started_at = !started_at; held = !held; left }

let bool_is = equal_to ~printer:string_of_bool

let test_stop_sees_the_frame's_pokemon_and_marks _ =
  let seen = ref None in
  let r =
    race_over
      ~stop:(fun f s ->
        seen := Some (f.measured.t_ms, s);
        true)
      ()
  in
  assert_that r.stopped (bool_is true);
  match !seen with
  | None -> assert_failure "stop was not asked"
  | Some (t_ms, (s : Sv_avoid.Seen_on_run.t)) ->
      assert_that t_ms (float_equal 500.);
      let shown =
        Sv_walk_live.Picture_on_ground.things ~tilt
          ~pokemon:
            (Sv_readers.Standout_pokemon.sightings Sv_readers.Standout_lawn.area
               frame)
          ~marks:(Sv_readers.Alert_mark.marks frame)
          ~walkable_ground:(Sv_readers.Walkable_ground.read frame)
          ()
      in
      assert_that shown.pokemon (size_is 1);
      assert_that shown.alert (is_some_and __);
      assert_that s.ground
        (is_some_and
           (equal_to
              (Sv_walk_live.Picture_on_ground.ground
                 (Sv_readers.Walkable_ground.read frame))));
      assert_that s.things (is_some_and (equal_to shown))

let things_seen ?sent ?downhill frame =
  let seen = ref None in
  let stop _ (s : Sv_avoid.Seen_on_run.t) =
    seen := s.things;
    true
  in
  ignore (race_over ~frame ?sent ?downhill ~stop () : raced);
  Option.get !seen

let test_stop_sees_them_farther_off_downhill _ =
  let ahead downhill =
    List.map
      (fun (p : Sv_avoid.Overworld_camera.pokemon) -> p.ahead)
      (things_seen ~downhill frame).pokemon
  in
  let level = ahead false in
  assert_that level (size_is 1);
  assert_that (ahead true) (each (gt (module Float_ord) (List.hd level)))

(* One near the player that may be a Pokémon, and a "?" with none under it. *)
let test_stop_sees_what_is_doubtful_and_certain _ =
  let hook = { (blob (1300., 300.) (40., 50.)) with fill = 0.4 } in
  let frame =
    {
      frame with
      probes =
        [
          ( "sv.standout_pokemon",
            Wire.Find { blobs = [ blob (700., 640.) (90., 90.) ] } );
          ( "sv.curious_mark",
            Wire.Find { blobs = [ { hook with stray = Some 0.1 } ] } );
        ];
    }
  in
  let things = things_seen frame in
  assert_that things.doubtful (size_is 1);
  assert_that things.certain (size_is 1)

(* The camera is pushed up 330 ms in. The picture of 500 ms shows what stood
   there at 320: the camera as it was. *)
let test_a_picture_is_placed_by_the_tilt_it_shows _ =
  let up : Sv_rules.Walk_args.stick_move =
    {
      x = 0.;
      y = 1.;
      right_stick = (0., 1.);
      hold_ms = 500;
      jump = false;
      dash = false;
    }
  in
  let push : Sv_motion.Sent_sticks.batch =
    { asked_ms = 330.; from_ms = 330.; moves = [ up ] }
  in
  let pushed = Estimate.sent at_the_start push in
  assert_that (Estimate.tilt pushed ~t_ms:500.) (lt (module Float_ord) 20.);
  let things = things_seen ~sent:[ push ] frame in
  assert_that things.pokemon (size_is 1);
  assert_that things.pokemon (equal_to (things_seen frame).pokemon)

let test_batch_that_runs_out_is_not_stopped _ =
  assert_that (race_over ~stop:(fun _ _ -> false) ()).stopped (bool_is false)

let test_started_once_the_probes_are_set_up _ =
  assert_that (race_over ~stop:(fun _ _ -> false) ()).started_at
    (elements_are [ float_equal subscribed_ms ])

let overworld = { Sv_walk.Walk_and_talk.nothing with overworld = true }
let size = equal_to ~printer:string_of_int
let id_list = equal_to ~printer:(String.concat " ")

let test_every_picture_is_looked_at _ =
  let r = race_over ~stop:(fun _ _ -> true) () in
  assert_that r.held
    (id_list
       (ids
          (Sv_readers.Battle_menu.probes ~picture
          @ Sv_readers.Dialog_box.edge_probes ~picture
          @ Sv_walk.Ground_flow.probes ~picture
          @ Sv_readers.Standout_pokemon.probes Sv_readers.Standout_lawn.area
              ~picture
          @ Sv_readers.Standout_pokemon.probes Sv_readers.Standout_cave.area
              ~picture
          @ Floor.probes ~picture
          @ Sv_readers.Alert_mark.probes ~picture
          @ Sv_readers.Curious_mark.probes ~picture
          @ Sv_readers.Walkable_ground.probes ~picture)))

(* A walk that has read cave stone from the first picture to the last before the
   race's own. *)
let nearly_in_the_cave () =
  let t_ms = frame.t_ms in
  let saw t ago = Settled.saw t ~t_ms:(t_ms -. ago) (Some Floor.Cave_stone) in
  ref (List.fold_left saw Settled.start [ Settled.settle_ms; 600.; 100. ])

let settled_in_the_cave () =
  let floor = nearly_in_the_cave () in
  floor := Settled.saw !floor ~t_ms:frame.t_ms (Some Floor.Cave_stone);
  floor

(* Blue stone all round the feet, no grass above them and black overhead. *)
let on_stone =
  let stone = { (blob (480., 670.) (960., 334.)) with filter = 1; fill = 1. } in
  let black = { (blob (0., 0.) (1920., 180.)) with fill = 1. } in
  [
    ("sv.floor_underfoot.feet", Wire.Find { blobs = [ stone ] });
    ("sv.floor_underfoot.view", Wire.Find { blobs = [] });
    ("sv.floor_underfoot.overhead", Wire.Find { blobs = [ black ] });
  ]

(* How many wild Pokémon a race sees with one body found by the lawn's search and
   two by the cave's. *)
let pokemon_on ?screen ?(probes = []) floor =
  let body x = blob (x, 440.) (40., 60.) in
  let probes =
    [
      ("sv.standout_pokemon", Wire.Find { blobs = [ body 400. ] });
      ("sv.cave_pokemon", Wire.Find { blobs = [ body 400.; body 1400. ] });
    ]
    @ probes
  in
  let seen = ref None in
  let stop _ (s : Sv_avoid.Seen_on_run.t) =
    seen := s.things;
    true
  in
  ignore
    (race_over ~floor ~frame:{ frame with probes } ?screen ~stop () : raced);
  Option.map (fun t -> List.length t.Sv_avoid.Things_seen.pokemon) !seen

let test_wild_pokemon_are_looked_for_by_the_floor _ =
  assert_that (pokemon_on (ref Settled.start)) (is_some_and (size 1));
  assert_that (pokemon_on (settled_in_the_cave ())) (is_some_and (size 2))

(* The picture that settles the floor is read by it, and the walk keeps it. *)
let test_an_overworld_picture_tells_the_floor _ =
  let floor = nearly_in_the_cave () in
  assert_that
    (pokemon_on ~screen:overworld ~probes:on_stone floor)
    (is_some_and (size 2));
  assert_that (pokemon_on floor) (is_some_and (size 2))

let test_no_other_picture_tells_the_floor _ =
  assert_that
    (pokemon_on ~probes:on_stone (nearly_in_the_cave ()))
    (is_some_and (size 1))

let test_nothing_is_held_after_the_batch _ =
  assert_that (race_over ~stop:(fun _ _ -> true) ()).left (id_list [])

(* To the dodge it would else say that no Pokémon and no "!" is there. *)
let test_a_picture_not_looked_at_says_so _ =
  let looked frame =
    let seen = ref None in
    let stop _ (s : Sv_avoid.Seen_on_run.t) =
      assert_that (Option.is_some s.ground) (bool_is (Option.is_some s.things));
      seen := Some (Option.is_some s.things);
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

(* Each hears of the batch and of its frame in the list's order, the walk last;
   what they read comes after the dodge's own. *)
let test_every_listener_hears _ =
  let heard = ref [] in
  let say text = heard := text :: !heard in
  let probe_of name =
    { (List.hd (Sv_readers.Grass_edge.probes ~picture)) with id = name }
  in
  let listener name : Sv_dodging.Frame_listener.t =
    {
      probes =
        (fun () ->
          say (name ^ " asked");
          [ probe_of name ]);
      begins = (fun _ -> say (name ^ " begins"));
      saw = (fun m -> say (Printf.sprintf "%s saw %.0f" name m.t_ms));
      ended = (fun () -> say (name ^ " ended"));
    }
  in
  let r =
    race_over
      ~listeners:[ listener "a"; listener "b" ]
      ~stop:(fun _ _ ->
        say "stop";
        true)
      ()
  in
  assert_that (List.rev !heard)
    (id_list
       [
         "a begins";
         "b begins";
         "a asked";
         "b asked";
         "a saw 500";
         "b saw 500";
         "stop";
         "a ended";
         "b ended";
       ]);
  assert_that
    (List.filter (fun id -> id = "a" || id = "b") r.held)
    (id_list [ "a"; "b" ])

let test_the_walk's_own_probes_are_held _ =
  let own =
    { (List.hd (Sv_readers.Grass_edge.probes ~picture)) with id = "own" }
  in
  let r = race_over ~probes:[ own ] ~stop:(fun _ _ -> true) () in
  assert_that (List.mem "own" r.held) (bool_is true);
  assert_that r.left (id_list [])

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
           "stop sees them farther off downhill"
           >:: test_stop_sees_them_farther_off_downhill;
           "stop sees what is doubtful and what is certain"
           >:: test_stop_sees_what_is_doubtful_and_certain;
           "wild Pokémon are looked for by the floor"
           >:: test_wild_pokemon_are_looked_for_by_the_floor;
           "an overworld picture tells the floor"
           >:: test_an_overworld_picture_tells_the_floor;
           "no other picture tells the floor"
           >:: test_no_other_picture_tells_the_floor;
           "a picture is placed by the tilt it shows"
           >:: test_a_picture_is_placed_by_the_tilt_it_shows;
           "the walk's own probes are held"
           >:: test_the_walk's_own_probes_are_held;
           "a batch that runs out is not stopped"
           >:: test_batch_that_runs_out_is_not_stopped;
           "started is called once the probes are set up"
           >:: test_started_once_the_probes_are_set_up;
           "every picture is looked at" >:: test_every_picture_is_looked_at;
           "nothing is held after the batch"
           >:: test_nothing_is_held_after_the_batch;
           "a picture not looked at says so"
           >:: test_a_picture_not_looked_at_says_so;
           "every listener hears" >:: test_every_listener_hears;
           "a kept stop lets nothing go" >:: test_a_kept_stop_lets_nothing_go;
           "a battle is seen between two looks"
           >:: test_a_battle_is_seen_between_two_looks;
           "a dialog is seen between two looks"
           >:: test_a_dialog_is_seen_between_two_looks;
           "the overworld gone is seen between two looks"
           >:: test_the_overworld_gone_is_seen_between_two_looks;
         ])
