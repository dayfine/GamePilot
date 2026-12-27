(* Sv_avoid.Planned_dodge in small scenes: wild Pokémon that stand or walk on
   the ground, seen from where a fake walk has got to. *)
open OUnit2
open Matchers
open Fake_run
module Frame = Sv_motion.Plane_frame

(* On the walk's plane at its start, and seconds of running it walks in one. *)
type wild = { at : float * float; speed : float * float; until : int }

let stands at = { at; speed = (0., 0.); until = max_int }
let walks at speed = { at; speed; until = max_int }

(* The first wild's "!" shows from this look on, for [mark_looks]. *)
type scene = { wilds : wild list; off : float; mark : int option }

let scene ?(off = 0.) ?mark wilds = { wilds; off; mark }
let mark_looks = 4

let seen_at walk i { at = a, c; speed = va, vc; _ } =
  let t = step_ms /. 1000. *. float_of_int i in
  let pose = Line.pose walk in
  Frame.seen_from
    { at = Pose.at pose; heading = Pose.heading pose }
    (a +. (va *. t), c +. (vc *. t))

(* The picture is this wide. *)
let in_picture (ahead, side) =
  ahead > 0.2 && Float.abs side < (0.9 *. ahead) +. 0.2

let things scene walk i : Sv_avoid.Things_seen.t =
  let shown w =
    let at = seen_at walk i w in
    if in_picture at && i < w.until then Some (place at) else None
  in
  let alert =
    match (scene.mark, List.map shown scene.wilds) with
    | Some first, Some under :: _ when i >= first && i < first + mark_looks ->
        let bearing_deg =
          Float.atan2 under.side under.ahead *. 180. /. Float.pi
        in
        Some { Sv_avoid.Things_seen.bearing_deg; under = Some under }
    | _ -> None
  in
  { nothing with pokemon = List.filter_map shown scene.wilds; alert }

let beside off =
  if off = 0. then Line.on_line
  else
    Line.moved Line.on_line
      ~dt_ms:(1000. *. Float.abs off)
      ~deg:(Float.copy_sign 90. off)

let run ?ground ?(looks = 45) scene =
  let one (run, most) i =
    let run = look ?ground run (things scene run.walk i) in
    (run, Float.max most (Float.abs (Line.off_line run.walk)))
  in
  List.fold_left one (start (beside scene.off), 0.) (List.init looks Fun.id)

(* The turns made from Pokémon, each once for as long as it is held. *)
let turns run =
  let add turns deg =
    match turns with last :: _ when last = deg -> turns | _ -> deg :: turns
  in
  List.rev (List.fold_left add [] (List.rev run.dodged))

let show_turns turns = String.concat " " (List.map string_of_float turns)
let is want = equal_to ~printer:string_of_bool want
let near v = float_equal ~epsilon:0.01 v

let turned_by want =
  field (fun (run, _) -> turns run) (equal_to ~printer:show_turns want)

(* The most it was off its line. *)
let went_off_by far = field snd (float_equal ~epsilon:0.05 far)
let narrow = free_by ~left:0.6 ~right:0.6 ()

(* (what it shows, the ground, the scene, the turns, how far off the line) *)
let cases =
  [
    ( "beside its line it runs along it: past one the way back would meet",
      wide,
      scene ~off:0.2 [ stands (2.6, -0.4) ],
      [],
      0.2 );
    ( "of two, the way between is taken once the nearer is near",
      wide,
      scene [ stands (1.6, -1.2); stands (2.4, 0.3) ],
      [ 0.; -15. ],
      0.49 );
    ( "a held turn also clears one too far for a new turn",
      wide,
      scene [ stands (1., 0.); stands (3.8, 1.2) ],
      [ -45. ],
      1.48 );
    ( "a held turn ends for one that comes later than a new turn is made from",
      wide,
      scene ~off:(-0.4)
        [ walks (1.4, -0.7) (0.2, 0.4); walks (4., 0.) (0.4, 0.2) ],
      [ 45.; 0. ],
      1.75 );
    ( "a dodge goes on for the next one, farther than a turn is judged",
      wide,
      scene ~off:0.25 [ walks (1.8, 0.3) (0., 1.2); stands (4.8, 0.) ],
      [ -15. ],
      0.86 );
    ( "none once all are passed",
      wide,
      scene [ stands (1.8, 0.1) ],
      [ -30. ],
      1.10 );
    ( "behind one that crosses from the left",
      wide,
      scene [ walks (2.6, -1.2) (0., 0.6) ],
      [ -45. ],
      1.63 );
    ( "behind one that crosses from the right",
      wide,
      scene [ walks (2.6, 1.2) (0., -0.6) ],
      [ 45. ],
      1.63 );
    ( "not to the other side for two gone from the picture",
      wide,
      scene
        [
          { (walks (2.2, -1.2) (0., 0.4)) with until = 11 };
          { (walks (2., 1.1) (0., -0.5)) with until = 10 };
        ],
      [ 0.; -15.; 0. ],
      0.08 );
    ( "from a mark, not into another one",
      wide,
      scene ~mark:2 [ stands (1.6, 0.4); stands (1.4, -0.6) ],
      [ 0.; -15.; 0.; -15. ],
      0.28 );
    ( "from a mark, no farther than its room",
      narrow,
      scene ~mark:4 [ stands (2.8, -0.3) ],
      [ 15.; 45.; 0.; 15.; 0. ],
      0.44 );
  ]

let case (name, ground, scene, want, far) =
  name >:: fun _ ->
  assert_that (run ~ground scene) (all_of [ turned_by want; went_off_by far ])

(* The mark is over one straight ahead: away from it is back over the line. *)
let from_a_mark_dead_ahead _ =
  let first off =
    let near = place (1.5, 0.) in
    let alert : Sv_avoid.Things_seen.alert =
      { bearing_deg = 0.; under = Some near }
    in
    let one = { nothing with pokemon = [ near ]; alert = Some alert } in
    List.hd (look (start (beside off)) one).turns
  in
  assert_that (first 0.2) (lt (module Float_ord) 0.);
  assert_that (first (-0.2)) (gt (module Float_ord) 0.)

(* The walk runs to the right of the camera: one there is on its way, one
   straight ahead of the camera is beside it. *)
let to_the_right = (1., 0.)

let seen_running_right ?alert places =
  let things = { nothing with certain = List.map place places; alert } in
  look ~stick:to_the_right (start Line.on_line) things

let dodged_where_the_stick_leads _ =
  let dodging places = Planned.dodging (seen_running_right places).plan in
  assert_that (dodging [ (0.1, 1.5) ]) (is true);
  assert_that (dodging [ (1.5, 0.1) ]) (is false)

let marked_where_the_stick_leads _ =
  let turn under =
    let under = Some (place under) in
    let run = seen_running_right ~alert:{ bearing_deg = 0.; under } [] in
    List.hd run.turns
  in
  (* Ahead of the camera is to the left of the way. *)
  assert_that (turn (0.4, 1.)) (gt (module Float_ord) 0.);
  assert_that (turn (-0.4, 1.)) (lt (module Float_ord) 0.)

(* Certain ones are believed from one picture, and told from the way run. *)
let certain_ones_at_once _ =
  let plan =
    Planned.seen (start Line.on_line).plan ~ground:wide ~walk:Line.on_line
      ~t_ms:0. ~stick:to_the_right ~held:0.
      { nothing with certain = [ place (0.3, 1.5) ] }
  in
  match Planned.believed plan ~walk:Line.on_line with
  | [ p ] -> assert_that (p.ahead, p.side) (pair (near 1.5) (near (-0.3)))
  | other -> assert_that other (size_is 1)

(* The camera points along the line, the new stick 30 degrees to its left. *)
let told_from_the_way_run _ =
  let run =
    look (start Line.on_line) { nothing with certain = [ place (1.5, 0.5) ] }
  in
  let line = Path.of_points [ (1., -1.); (4., 2.) ] in
  let believed deg =
    let walk = Line.onto run.walk ~stick:(Line.turned deg (0., 1.)) line in
    match Planned.believed run.plan ~walk with
    | [ p ] -> Float.atan2 p.side p.ahead *. 180. /. Float.pi
    | _ -> Float.nan
  in
  assert_that (believed 0. -. believed 30.) (float_equal ~epsilon:0.1 30.)

(* The next look after a new stretch goes on with the same way over the ground:
   the stick is 20 degrees to the left, the turn 20 more to the right. *)
let held_on_a_new_stretch _ =
  let one = scene [ stands (1.8, -0.2) ] in
  let before, _ = run ~looks:3 one in
  let stick = Line.turned (-20.) (0., 1.) in
  let line = Path.of_points [ (1., -1.); (6., -1.) ] in
  let under = place (seen_at before.walk 0 (stands (1.8, -0.2))) in
  let after =
    look ~stick
      { before with walk = Line.onto before.walk ~stick line }
      { nothing with pokemon = [ under ] }
  in
  assert_that (List.hd before.turns) (near 15.);
  assert_that (List.hd after.turns) (near 35.)

let marked ?ground ?(certain = []) at =
  let under = place at in
  let bearing_deg = Float.atan2 under.side under.ahead *. 180. /. Float.pi in
  look ?ground (start Line.on_line)
    {
      nothing with
      certain = List.map place certain;
      alert = Some { bearing_deg; under = Some under };
    }

(* A mark is placed a little off the Pokémon it is over. That one is not another
   to keep clear of, which would leave no turn away from the mark. *)
let a_mark_off_its_own_pokemon _ =
  let run = marked (1.2, -0.05) ~certain:[ (0.92, 0.2) ] in
  assert_that run.dodged (elements_are [ near 45. ])

(* With 0.4 beside the line a turn of 30 is soon over, and that Pokémon catches
   the walk: the widest puts it off longest. *)
let from_a_mark_where_the_ground_is_narrow _ =
  let at = (1.8, -0.7) in
  assert_that (marked at).dodged (elements_are [ near 30. ]);
  assert_that (marked at ~ground:(free_by ~left:2. ~right:0.5 ())).dodged
    (elements_are [ near 45. ])

let no_mark_kept_from_its_stand _ =
  let near = place (1.4, 0.2) in
  let alert : Sv_avoid.Things_seen.alert =
    { bearing_deg = 8.; under = Some near }
  in
  let run =
    look (start Line.on_line)
      { nothing with pokemon = [ near ]; alert = Some alert }
  in
  let escaping plan = Planned.escaping plan ~t_ms:run.at_ms in
  assert_that (escaping run.plan) (is true);
  assert_that (escaping (Planned.standing run.plan)) (is false)

(* Its stick was turned to follow a bend: the way back to the line may be steep,
   and beside the line it is not taken steeper than this. *)
let no_steep_way_back_beside_a_bend _ =
  let bend = Path.of_points [ (0., 0.); (2., 0.); (4., 2.); (8., 6.) ] in
  let one run i =
    let run = look run (things (scene [ stands (1.4, -0.4) ]) run.walk i) in
    let beside = Float.abs (Line.off_line run.walk) <= 0.25 in
    let own =
      Planned.turn run.plan ~ground:wide ~walk:run.walk ~t_ms:run.at_ms = None
    in
    ( run,
      if beside && own then
        Planned.own_turn run.plan ~ground:wide ~walk:run.walk
      else 0. )
  in
  let run, own =
    List.fold_left_map one (start (Line.on_path bend)) (List.init 45 Fun.id)
  in
  assert_that run.dodged (not_ is_empty);
  assert_that own (each (field Float.abs (le (module Float_ord) 10.)))

let () =
  run_test_tt_main
    ("Sv_avoid.Planned_dodge in scenes"
    >::: [
           "scenes" >::: List.map case cases;
           "from a mark dead ahead" >:: from_a_mark_dead_ahead;
           "dodged where the stick leads" >:: dodged_where_the_stick_leads;
           "marked where the stick leads" >:: marked_where_the_stick_leads;
           "certain ones at once" >:: certain_ones_at_once;
           "told from the way run" >:: told_from_the_way_run;
           "held on a new stretch" >:: held_on_a_new_stretch;
           "a mark off its own Pokémon" >:: a_mark_off_its_own_pokemon;
           "from a mark where the ground is narrow"
           >:: from_a_mark_where_the_ground_is_narrow;
           "no mark kept from its stand" >:: no_mark_kept_from_its_stand;
           "no steep way back beside a bend" >:: no_steep_way_back_beside_a_bend;
         ])
