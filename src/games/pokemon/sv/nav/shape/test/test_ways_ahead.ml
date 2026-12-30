open OUnit2
open Matchers
open Sv_ground_shape
open Made_up_scene

type found = Ways_ahead.found = Blocked | Drop | Edge | Clear | Unseen
[@@deriving show]

type way = Ways_ahead.way = { turn : float; found : found; at : float }
[@@deriving show, test_matcher]

let camera : Ground_points.camera = { behind; height }

let looks ?foot n rocks =
  List.init n (fun i ->
      let back = float_of_int (n - 1 - i) in
      let nearer r = { r with ahead = r.ahead +. (back *. ran) } in
      shifts
        ~t_ms:(1000. +. (float_of_int i *. dt_ms))
        ?foot:(Option.map (fun foot -> foot +. (back *. ran)) foot)
        (List.map nearer rocks))

let ways ?foot rocks =
  List.filter_map Seen_points.read (looks ?foot 4 rocks)
  |> List.fold_left
       (Last_second.add ~camera_at:(fun _ -> camera))
       Last_second.nothing
  |> Last_second.points |> Ways_ahead.read

let between from until =
  List.filter (fun (w : Ways_ahead.way) -> w.turn >= from && w.turn <= until)

let is what far =
  match_way ~turn:__ ~found:(equal_to ~printer:show_found what) ~at:far

let is_found what far = is what (float_equal ~epsilon:0.2 far)
let is_blocked_at = is_found Blocked

let goes_on_for far =
  field (fun (w : Ways_ahead.way) -> w.at) (gt (module Float_ord) far)

let test_open _ =
  assert_that (between (-30.) 30. (ways [])) (each (goes_on_for 2.9))

let test_rock_ahead _ =
  let ways = ways [ { from = -0.6; until = 0.6; ahead = 1.6 } ] in
  assert_that (between (-10.) 10. ways) (each (is_blocked_at 1.6));
  assert_that (between 35. 45. ways) (each (goes_on_for 2.9));
  assert_that (between (-45.) (-35.) ways) (each (goes_on_for 2.9))

let test_rock_on_the_right _ =
  let ways = ways [ { from = 0.5; until = 3.; ahead = 1.4 } ] in
  assert_that (between 30. 40. ways)
    (each (is Blocked (gt (module Float_ord) 1.4)));
  assert_that (between (-30.) 0. ways) (each (goes_on_for 2.9))

(* The camera sees less far over ground that rises. *)
let test_foot_of_a_slope _ =
  assert_that (between (-30.) 30. (ways ~foot:0.8 [])) (each (goes_on_for 1.9))

let test_rock_past_a_foot _ =
  let ways = ways ~foot:0.9 [ { from = -0.6; until = 0.6; ahead = 1.1 } ] in
  assert_that (between (-10.) 10. ways) (each (is_blocked_at 1.1));
  assert_that (between 40. 50. ways) (each (goes_on_for 1.9))

(* Ground seen every 2 degrees and 0.1 of a length, [rise_of] high; [None]
   where none shows. *)
let ground rise_of =
  let along turn =
    let turned = radians turn in
    List.init 45 (fun i ->
        let far = 0.1 *. float_of_int (i + 1) in
        rise_of ~turn ~far
        |> Option.map (fun rise : Ground_points.point ->
               { right = far *. sin turned; ahead = far *. cos turned; rise }))
    |> List.filter_map Fun.id
  in
  List.concat_map along (List.init 65 (fun i -> (2. *. float_of_int i) -. 64.))

(* The ground ends 1.5 off on the right; the left goes on. *)
let ends_on_the_right beyond ~turn ~far =
  if turn > 0. && far > 1.5 then beyond far else Some 0.

let far_below _ = Some (-1.)
let hidden _ = None
let hidden_for_a_while far = if far > 2.5 then Some 0. else None

let ends_as what beyond _ =
  let ways = Ways_ahead.read (ground (ends_on_the_right beyond)) in
  assert_that (between 25. 55. ways) (each (is_found what 1.5));
  assert_that (between (-55.) (-25.) ways) (each (goes_on_for 2.7))

(* It falls by this much for each length; no step of it is steep. *)
let test_long_gentle_way_down _ =
  let ways =
    Ways_ahead.read (ground (fun ~turn:_ ~far -> Some (-0.2 *. far)))
  in
  assert_that (between (-50.) 50. ways) (each (is_found Drop 2.25))

let test_farthest _ =
  let ways = Ways_ahead.read (ground (fun ~turn:_ ~far:_ -> Some 0.)) in
  assert_that (between (-50.) 50. ways) (each (is_found Clear 3.8))

let turns = List.init 25 (fun i -> (5. *. float_of_int i) -. 60.)

let test_nothing_seen _ =
  let is_unseen turn =
    match_way ~turn:(float_equal turn)
      ~found:(equal_to ~printer:show_found Unseen)
      ~at:(float_equal 0.)
  in
  assert_that (Ways_ahead.read []) (elements_are (List.map is_unseen turns))

let suite =
  "ways ahead"
  >::: [
         "open ground" >:: test_open;
         "a rock ahead" >:: test_rock_ahead;
         "a rock on the right" >:: test_rock_on_the_right;
         "level ground from the slope before it" >:: test_foot_of_a_slope;
         "a rock on level ground from the slope before it"
         >:: test_rock_past_a_foot;
         "ground far below is a drop" >:: ends_as Drop far_below;
         "ground that shows again after a while is an edge"
         >:: ends_as Edge hidden_for_a_while;
         "ground that shows no more is clear until there"
         >:: ends_as Clear hidden;
         "a long gentle way down ends as a drop" >:: test_long_gentle_way_down;
         "no further than it looks" >:: test_farthest;
         "no ground at all" >:: test_nothing_seen;
       ]

let () = run_test_tt_main suite
