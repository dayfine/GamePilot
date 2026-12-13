(* Unit tests for Sv_dex_sync.Dex_sync_game: run-option parsing, defaults,
   custom game/range overrides, out-of-range HOME box rejection, and
   home_boxes lists (ranges, bad lists, not with home_start/box_count), and
   keep_in_game (true, false, absent, a bad value, two ranges), and the log
   lines of a sync's observations. *)

open Matchers
module G = Sv_dex_sync.Dex_sync_game

let decls : Run_options.declared list =
  Sv_actions.Game_choice.decl
  :: Pokemon_home.Box_sync_options.decls ~game_boxes:G.sv_game_boxes

let parse pairs =
  match Run_options.check decls pairs with
  | Ok opts -> G.config_of_options opts
  | Error e -> Error e

let test_defaults () =
  match parse [] with
  | Ok { game; ranges = [ sync ]; _ } ->
      assert (game = Sv_actions.Game_choice.Scarlet);
      assert (sync.home_start = 241);
      assert (sync.box_count = 10);
      assert (sync.game_boxes = 32)
  | Ok _ -> failwith "expected one range"
  | Error e -> failwith ("unexpected error: " ^ e)

let test_custom () =
  match
    parse [ ("game", "violet"); ("home_start", "100"); ("box_count", "5") ]
  with
  | Ok { game; ranges = [ sync ]; _ } ->
      assert (game = Sv_actions.Game_choice.Violet);
      assert (sync.home_start = 100);
      assert (sync.box_count = 5)
  | Ok _ -> failwith "expected one range"
  | Error e -> failwith ("unexpected error: " ^ e)

let test_overflow_rejected () =
  assert (Result.is_error (parse [ ("home_start", "295"); ("box_count", "10") ]))

let starts_and_counts (cfg : G.config) =
  List.map
    (fun (r : Pokemon_home.Box_sync.config) -> (r.home_start, r.box_count))
    cfg.ranges

(* The odd living-dex boxes: five one-box ranges; consecutive boxes join. *)
let test_home_boxes () =
  (match parse [ ("home_boxes", "61,63,65,67,69") ] with
  | Ok cfg ->
      assert (
        starts_and_counts cfg = [ (61, 1); (63, 1); (65, 1); (67, 1); (69, 1) ])
  | Error e -> failwith ("unexpected error: " ^ e));
  match parse [ ("home_boxes", "61, 62,63,70") ] with
  | Ok cfg -> assert (starts_and_counts cfg = [ (61, 3); (70, 1) ])
  | Error e -> failwith ("unexpected error: " ^ e)

(* More consecutive boxes than the game has are cut at 32. *)
let test_home_boxes_cut () =
  let boxes =
    String.concat "," (List.init 40 (fun i -> string_of_int (i + 1)))
  in
  match parse [ ("home_boxes", boxes) ] with
  | Ok cfg -> assert (starts_and_counts cfg = [ (1, 32); (33, 8) ])
  | Error e -> failwith ("unexpected error: " ^ e)

let test_home_boxes_rejected () =
  List.iter
    (fun pairs -> assert (Result.is_error (parse pairs)))
    [
      [ ("home_boxes", "63,61") ];
      [ ("home_boxes", "61,61") ];
      [ ("home_boxes", "61,x") ];
      [ ("home_boxes", "0") ];
      [ ("home_boxes", "301") ];
      [ ("home_boxes", "61,") ];
      [ ("home_boxes", "61"); ("home_start", "61") ];
      [ ("home_boxes", "61"); ("box_count", "1") ];
    ]

let after_deposit pairs =
  Result.map (fun (cfg : G.config) -> cfg.after_deposit) (parse pairs)

(* The Lv100 team's box, taken out into Violet to stay; the default returns. *)
let test_keep_in_game () =
  let team = [ ("game", "violet"); ("home_start", "91"); ("box_count", "1") ] in
  assert_that
    (List.map after_deposit
       [
         ("keep_in_game", "true") :: team;
         ("keep_in_game", "false") :: team;
         team;
         ("keep_in_game", "1") :: team;
         [ ("keep_in_game", "true"); ("home_boxes", "91,93") ];
       ])
    (elements_are
       [
         is_ok_and_holds (equal_to Pokemon_home.Box_sync.Keep_in_game);
         is_ok_and_holds (equal_to Pokemon_home.Box_sync.Return_to_home);
         is_ok_and_holds (equal_to Pokemon_home.Box_sync.Return_to_home);
         is_error;
         is_error;
       ])

(* One line per box, under the run's game, as home-sync-plan --fold reads. *)
let test_observation_lines () =
  let seen : Pokemon_home.Box_observation.t =
    { home_box = 1; moved = [ 1; 2 ]; marked = [ 3 ]; refused = []; empty = [] }
  in
  match parse [ ("game", "violet"); ("home_boxes", "1") ] with
  | Ok cfg ->
      assert (
        G.observation_lines cfg [ seen ]
        = [
            {|home-sync-observations: {"game":"violet","boxes":[{"box":1,"moved":[1,2],"marked":[3],"refused":[],"empty":[]}]}|};
          ])
  | Error e -> failwith ("unexpected error: " ^ e)

let () =
  test_observation_lines ();
  test_keep_in_game ();
  test_defaults ();
  test_custom ();
  test_overflow_rejected ();
  test_home_boxes ();
  test_home_boxes_cut ();
  test_home_boxes_rejected ()
