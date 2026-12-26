(* Sv_walk.Planned_dodge on what the readers gave in our own console runs: the
   time of each picture, the width of the player's pack and the Pokémon's boxes.
   The walk is a fake that runs the turns the console ran. *)
open OUnit2
open Matchers
module Dodge = Sv_walk.Pokemon_dodge
module Planned = Sv_walk.Planned_dodge

type look = {
  t_ms : float;
  pack_width : float option;
  boxes : (float * float * float * float) list;
  curious : Sv_readers.Curious_mark.mark list;
}

let look t_ms pack boxes = { t_ms; pack_width = Some pack; boxes; curious = [] }
let no_pack t_ms boxes = { t_ms; pack_width = None; boxes; curious = [] }

let sighting (x, y, w, h) : Sv_readers.Overworld_pokemon.sighting =
  { x; y; w; h; grass = 0.8 }

let picture ~held look : Planned.picture =
  {
    t_ms = look.t_ms;
    stick = (0., 1.);
    held;
    pokemon = List.map sighting look.boxes;
    marks = [];
    doubtful = [];
    curious = look.curious;
    ground = { left_blocked = false; right_blocked = false };
    pack_width = look.pack_width;
  }

type run = { walk : Dodge.t; plan : Planned.t; at_ms : float }

(* The turn run at this time, [sticks] saying from when each was. *)
let held sticks t_ms =
  List.filter (fun (from, _) -> from <= t_ms) sticks
  |> List.fold_left (fun _ (_, deg) -> deg) 0.

(* In steps so short that each holds one turn. *)
let step_ms = 10.

let rec run_to sticks t_ms run =
  if run.at_ms >= t_ms then run
  else
    let dt_ms = Float.min step_ms (t_ms -. run.at_ms) in
    let walk = Dodge.moved run.walk ~dt_ms ~deg:(held sticks run.at_ms) in
    let plan = Planned.moved run.plan ~walk ~dt_ms in
    run_to sticks t_ms { walk; plan; at_ms = run.at_ms +. dt_ms }

(* When each turn was asked for, and which. *)
let turns ?(sticks = []) ?(tilt = 24.) looks =
  let leg : Planned.leg = { tilt; room = Sv_walk.Free_way.not_measured } in
  let see run look =
    let run = run_to sticks look.t_ms run in
    let picture = picture ~held:(held sticks look.t_ms) look in
    let plan = Planned.seen run.plan ~leg ~walk:run.walk picture in
    let turn = Planned.turn plan ~leg ~walk:run.walk ~t_ms:look.t_ms in
    ({ run with plan }, Option.map (fun deg -> (look.t_ms, deg)) turn)
  in
  let at_ms = (List.hd looks).t_ms in
  List.fold_left_map see
    { walk = Dodge.on_line; plan = Planned.calm; at_ms }
    looks
  |> snd |> List.filter_map Fun.id

(* Two Girafarig with a big red bird at the left. The pack was read wrong twice
   (71 and 67 wide), the camera as it was. *)
let between_two =
  [
    look 46_988. 42.
      [
        (1031., 289., 22., 37.);
        (707., 293., 32., 26.);
        (1440., 149., 256., 149.);
      ];
    look 47_021. 41.
      [
        (1026., 288., 30., 40.);
        (723., 284., 22., 36.);
        (1448., 151., 266., 121.);
      ];
    look 47_324. 39. [ (1028., 289., 33., 39.) ];
    look 47_356. 42. [ (1036., 298., 25., 29.) ];
    look 47_693. 42. [ (1017., 287., 42., 56.) ];
    look 47_726. 46. [ (696., 285., 32., 58.); (1016., 286., 42., 53.) ];
    look 48_029. 45. [ (1010., 296., 42., 57.); (682., 281., 42., 52.) ];
    look 48_396. 40.
      [
        (29., 144., 466., 352.); (1002., 298., 51., 66.); (665., 282., 47., 71.);
      ];
    look 48_428. 71.
      [
        (7., 144., 488., 354.); (1006., 302., 52., 64.); (668., 280., 47., 56.);
      ];
    no_pack 48_765.
      [
        (0., 138., 532., 426.); (1109., 303., 54., 80.); (757., 279., 49., 67.);
      ];
    no_pack 48_797. [ (0., 138., 537., 429.); (1116., 307., 51., 79.) ];
    look 49_116. 67. [ (58., 420., 276., 222.); (1167., 317., 58., 94.) ];
  ]

let one_side_between_two _ =
  let sticks = [ (0., 0.); (48_199., -45.); (48_596., -15.) ] in
  let turned = List.filter (fun (_, deg) -> deg <> 0.) in
  assert_that
    (turned (turns ~sticks between_two))
    (all_of [ not_ is_empty; each (field snd (lt (module Float_ord) 0.)) ])

(* A Volcarona flying ahead of the walk, met at 121.6 to 122.0 s. The looks
   before it tell the camera's tilt by the pack. *)
let flying =
  List.map (fun t_ms -> look t_ms 79. []) [ 119_100.; 119_300.; 119_500. ]
  @ List.map
      (fun (t_ms, box) -> look t_ms 79. [ box ])
      [
        (119_817., (834., 437., 80., 78.));
        (119_850., (838., 439., 80., 77.));
        (120_155., (886., 425., 75., 89.));
        (120_186., (888., 423., 77., 90.));
        (120_521., (942., 478., 24., 26.));
        (120_553., (940., 475., 26., 33.));
        (120_867., (874., 399., 96., 120.));
      ]

let in_time_from_one_that_flies _ =
  assert_that (turns ~tilt:14. flying) (not_ is_empty)

let mark (x, y, w, h) : Sv_readers.Curious_mark.mark =
  { x; y; w; h; solid = 0.4; ring = 0.35 }

let asking t_ms marks = { (no_pack t_ms []) with curious = List.map mark marks }
let wide = field snd (field Float.abs (ge (module Float_ord) 30.))

(* A Floette straight ahead, too small and pale for the readers: its "?" was
   read in one look alone, 0.6 s before it was met. *)
let from_a_question_mark_read_in_one_look _ =
  let looks =
    [
      asking 0. [];
      asking 369. [ (928., 351., 38., 44.) ];
      asking 401. [ (928., 356., 38., 44.) ];
    ]
  in
  assert_that (turns ~tilt:14. looks) (all_of [ not_ is_empty; each wide ])

(* The camera level: the feet guessed under the mark stand over the horizon. *)
let from_a_question_mark_with_the_camera_level _ =
  let looks =
    [
      asking 0. [ (987., 364.5, 34.5, 91.5) ];
      asking 205. [ (991.5, 313.5, 36., 94.5) ];
      asking 471. [ (990., 292.5, 73.5, 82.5) ];
    ]
  in
  assert_that (turns ~tilt:0.4 looks) (not_ is_empty)

let () =
  run_test_tt_main
    ("Sv_walk.Planned_dodge, looks of console runs"
    >::: [
           "one side between two" >:: one_side_between_two;
           "in time from one that flies" >:: in_time_from_one_that_flies;
           "from a question mark read in one look"
           >:: from_a_question_mark_read_in_one_look;
           "from a question mark with the camera level"
           >:: from_a_question_mark_with_the_camera_level;
         ])
