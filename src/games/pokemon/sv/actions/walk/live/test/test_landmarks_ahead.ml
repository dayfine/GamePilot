(* Sv_walk_live.Landmarks_ahead with two made-up kinds of landmark. *)

open OUnit2
open Matchers
module Ahead = Sv_walk_live.Landmarks_ahead
module Sight = Sv_walk_live.Landmark_sight

let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let probe id =
  { (List.hd (Sv_readers.Grass_ahead.probes ~picture)) with Wire.id }

(* Holds a probe of its own from the first race on, and one that every kind
   holds. It is sure of what a picture with its own shows, straight ahead. *)
module Made_up (Kind : sig
  val name : string
end) : Sv_walk_live.Landmark_reader.S = struct
  type t = { begun : bool; seen : Sight.t option }

  let read_by = Kind.name
  let none = { begun = false; seen = None }
  let begins t = { t with begun = true }

  let probes t ~picture:_ =
    probe "of every kind" :: (if t.begun then [ probe Kind.name ] else [])

  let look t ~camera (m : Effects.measurements) =
    if List.mem_assoc Kind.name m.probes then
      { t with seen = Some { left = camera; right = camera; at_ms = m.t_ms } }
    else t

  let last t = t.seen
end

module Trees = Made_up (struct
  let name = "tree_reader"
end)

module Beams = Made_up (struct
  let name = "beam_reader"
end)

let cue name read_by : Sv_rules.Described_route.cue =
  { name; looks = ""; read_by }

let start () =
  Ahead.start
    [ (module Trees); (module Beams) ]
    [
      cue "old tree" (Some "tree_reader");
      cue "beam" (Some "beam_reader");
      cue "river" (Some "no_such_reader");
      cue "rock" None;
    ]

let everything = [ "old tree"; "beam"; "river"; "rock" ]

(* A picture that shows these kinds. *)
let shot t_ms kinds : Effects.measurements =
  let shown kind = (kind, Wire.Color_count { fraction = 1.; mean = None }) in
  { seq = int_of_float t_ms; t_ms; probes = List.map shown kinds }

let text = equal_to ~printer:Fun.id

let asks expected ~named t =
  let ids =
    List.map
      (fun (p : Wire.probe_spec) -> p.id)
      (Ahead.probes t ~named ~picture)
  in
  assert_that ids (elements_are (List.map text expected))

let test_only_the_readers_of_those_named _ =
  let t = Ahead.begins (start ()) in
  asks [ "of every kind"; "tree_reader" ] ~named:[ "old tree"; "rock" ] t;
  asks
    [ "of every kind"; "tree_reader"; "of every kind"; "beam_reader" ]
    ~named:everything t;
  asks [] ~named:[ "river"; "rock" ] t;
  asks [] ~named:[] t

let test_a_reader_asks_nothing_of_its_own_before_a_race _ =
  asks [ "of every kind"; "of every kind" ] ~named:everything (start ())

let sight name heading at_ms (seen, (sight : Sight.t)) =
  assert_that seen (text name);
  assert_that sight.left (float_equal ~epsilon:0. heading);
  assert_that sight.at_ms (float_equal ~epsilon:0. at_ms)

let both = [ "tree_reader"; "beam_reader" ]

let test_only_those_named_are_looked_for _ =
  let news, _ =
    Ahead.news
      (Ahead.look (start ()) ~named:[ "beam" ] ~camera:30. (shot 200. both))
  in
  assert_that news (elements_are [ sight "beam" 30. 200. ])

let test_news_is_told_once _ =
  let look t t_ms kinds =
    Ahead.look t ~named:everything ~camera:30. (shot t_ms kinds)
  in
  let first, t = Ahead.news (look (start ()) 200. both) in
  assert_that first
    (elements_are [ sight "old tree" 30. 200.; sight "beam" 30. 200. ]);
  let again, t = Ahead.news t in
  assert_that again is_empty;
  let later, _ = Ahead.news (look t 400. [ "beam_reader" ]) in
  assert_that later (elements_are [ sight "beam" 30. 400. ])

let () =
  run_test_tt_main
    ("the landmarks ahead of a run"
    >::: [
           "only the readers of those named"
           >:: test_only_the_readers_of_those_named;
           "a reader asks nothing of its own before a race"
           >:: test_a_reader_asks_nothing_of_its_own_before_a_race;
           "only those named are looked for"
           >:: test_only_those_named_are_looked_for;
           "news is told once" >:: test_news_is_told_once;
         ])
