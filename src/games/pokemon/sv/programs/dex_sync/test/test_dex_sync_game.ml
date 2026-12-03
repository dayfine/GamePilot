(* Unit tests for Sv_dex_sync.Dex_sync_game: run-option parsing, defaults,
   custom game/range overrides, and out-of-range HOME box rejection. *)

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
  | Ok cfg ->
      assert (cfg.game = Sv_actions.Game_choice.Scarlet);
      assert (cfg.sync.home_start = 241);
      assert (cfg.sync.box_count = 10);
      assert (cfg.sync.game_boxes = 32)
  | Error e -> failwith ("unexpected error: " ^ e)

let test_custom () =
  match
    parse [ ("game", "violet"); ("home_start", "100"); ("box_count", "5") ]
  with
  | Ok cfg ->
      assert (cfg.game = Sv_actions.Game_choice.Violet);
      assert (cfg.sync.home_start = 100);
      assert (cfg.sync.box_count = 5)
  | Error e -> failwith ("unexpected error: " ^ e)

let test_overflow_rejected () =
  assert (Result.is_error (parse [ ("home_start", "295"); ("box_count", "10") ]))

let () =
  test_defaults ();
  test_custom ();
  test_overflow_rejected ()
