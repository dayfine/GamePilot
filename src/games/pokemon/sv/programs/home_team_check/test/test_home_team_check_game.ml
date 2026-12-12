(* Sv_home_team_check.Home_team_check_game: the team file as the program reads
   it (the late-game SV team, as a set), run-option parsing and the session's
   slots and template boxes. *)

module G = Sv_home_team_check.Home_team_check_game
module T = Pokemon_home.Team_check

let decls : Run_options.declared list =
  [
    Sv_actions.Game_choice.decl;
    {
      key = G.box_key;
      value = Int_range (1, 300);
      presence = Default (string_of_int G.default_box);
      doc = "box";
    };
  ]

let parse pairs =
  match Run_options.check decls pairs with
  | Ok opts -> G.config_of_options opts
  | Error e -> Error e

let test_team_file () =
  match G.load_team () with
  | Ok team ->
      let dex =
        List.sort compare (List.map (fun (m : T.member) -> m.national_dex) team)
      in
      assert (dex = [ 184; 700; 911; 979; 992; 1000 ]);
      assert (
        List.sort compare (List.map (fun (m : T.member) -> m.species) team)
        = [
            "Annihilape";
            "Azumarill";
            "Gholdengo";
            "Iron Hands";
            "Skeledirge";
            "Sylveon";
          ])
  | Error e -> failwith e

let test_defaults () =
  match parse [] with
  | Ok cfg ->
      assert (cfg.game = Sv_actions.Game_choice.Scarlet);
      assert (cfg.box = 91);
      let s = G.session_config cfg in
      assert (s.box = 91);
      assert (s.slots = [ 1; 2; 3; 4; 5; 6 ]);
      assert (List.length s.template_boxes = 35)
  | Error e -> failwith e

let test_custom () =
  match parse [ ("game", "violet"); ("box", "92") ] with
  | Ok cfg ->
      assert (cfg.game = Sv_actions.Game_choice.Violet);
      assert (cfg.box = 92)
  | Error e -> failwith e

(* Every member's living-dex slot is in a harvested box. *)
let test_members_harvested () =
  match G.load_team () with
  | Ok team ->
      let boxes = Pokemon_home.Team_check_session.living_dex_boxes in
      List.iter
        (fun (m : T.member) ->
          let box, _ =
            Pokemon_home.Team_check_session.living_dex_place m.national_dex
          in
          assert (List.mem box boxes))
        team
  | Error e -> failwith e

let () =
  test_team_file ();
  test_defaults ();
  test_custom ();
  test_members_harvested ();
  print_endline "home_team_check_game: ok"
