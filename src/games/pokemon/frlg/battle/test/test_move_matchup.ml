(* Unit tests for Move_matchup, Type_chart, Kanto_types, and Species_battle:
   uses the committed FireRed move_powers.txt asset alongside a minimal
   3-column table (omitting move types) to cover the fallback path. *)

open OUnit2
open Matchers
open Frlg_battle

type poke_type = Kanto_types.poke_type =
  | Normal
  | Fire
  | Water
  | Electric
  | Grass
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon
  | Dark
  | Steel
[@@deriving show]

let all_types =
  [
    Normal;
    Fire;
    Water;
    Electric;
    Grass;
    Ice;
    Fighting;
    Poison;
    Ground;
    Flying;
    Psychic;
    Bug;
    Rock;
    Ghost;
    Dragon;
    Dark;
    Steel;
  ]

let physical_types =
  [ Normal; Fighting; Flying; Poison; Ground; Rock; Bug; Ghost; Steel ]

let special_types = [ Water; Grass; Fire; Ice; Electric; Psychic; Dragon; Dark ]
let ints = [%show: int list]
let strings = [%show: string list]
let types = [%show: poke_type list]
let near x = float_equal ~epsilon:1e-9 x

let real_powers =
  let text = In_channel.with_open_text "move_powers.txt" In_channel.input_all in
  match Move_powers.of_string text with Ok t -> t | Error e -> failwith e

let untyped_powers =
  let text = "tackle 35 hit\nsurf 95 hit\nbite 60 flinch-hit\n" in
  match Move_powers.of_string text with Ok t -> t | Error e -> failwith e

let rank ?spa_stage ?acc_stage ?(table = real_powers) ?lead_species ~foes moves
    =
  Move_matchup.rank_moves ?spa_stage ?acc_stage table ~lead_species ~foes moves

(* Moves present in move_powers.txt (e.g. bubble-beam, double-kick, mega-drain,
   thunder-punch, submission, twineedle, sludge, mud-shot) use their listed
   Gen 3 type rather than defaulting to Normal. *)
let test_bubble_beam_uses_water_type _ =
  assert_that
    (rank ~lead_species:"blastoise" ~foes:[ "gastly" ]
       [ "strength"; "bubble-beam" ])
    (equal_to ~msg:"Water hits Ghost while Normal is immune" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~lead_species:"blastoise" ~foes:[ "onix" ]
       [ "strength"; "bubble-beam" ])
    (equal_to ~msg:"Water 4x beats Normal 0.5x on Onix" ~printer:ints [ 1; 0 ]);
  assert_that
    (rank ~lead_species:"blastoise" ~foes:[] [ "strength"; "bubble-beam" ])
    (equal_to ~msg:"Water STAB (97.5) beats Strength (80)" ~printer:ints
       [ 1; 0 ])

let test_fighting_moves_use_fighting_type _ =
  assert_that
    (rank ~foes:[ "onix" ] [ "tackle"; "double-kick" ])
    (equal_to ~msg:"Fighting 2x beats Normal 0.5x on Rock/Ground" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "magnemite" ] [ "tackle"; "double-kick" ])
    (equal_to ~msg:"Fighting 2x beats Normal 0.5x on Electric/Steel"
       ~printer:ints [ 1; 0 ]);
  assert_that
    (Move_matchup.hits_all real_powers ~foes:[ "gastly" ] "double-kick")
    (equal_to ~msg:"Fighting immune to Ghost" ~printer:string_of_bool false);
  assert_that
    (rank ~foes:[ "gastly" ] [ "submission"; "bubble-beam" ])
    (equal_to ~msg:"Water hits Gastly while Fighting is immune" ~printer:ints
       [ 1; 0 ])

let test_mega_drain_and_thunder_punch _ =
  assert_that
    (rank ~foes:[ "geodude" ] [ "headbutt"; "mega-drain" ])
    (equal_to ~msg:"Grass 4x beats Normal 0.5x on Geodude" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~lead_species:"parasect" ~foes:[] [ "cut"; "mega-drain" ])
    (equal_to ~msg:"Grass STAB on Parasect (60) beats Cut (50)" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "gyarados" ] [ "strength"; "thunder-punch" ])
    (equal_to ~msg:"Electric 4x beats Normal 1x on Gyarados" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "diglett" ] [ "thunder-punch"; "strength" ])
    (equal_to ~msg:"Electric immune to Ground" ~printer:ints [ 1; 0 ])

let test_twineedle_sludge_mud_shot _ =
  assert_that
    (rank ~foes:[ "exeggutor" ] [ "strength"; "twineedle" ])
    (equal_to ~msg:"Bug 4x (100) beats Strength (80) on Exeggutor" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "magnemite" ] [ "sludge"; "tackle" ])
    (equal_to ~msg:"Poison immune to Steel while Normal hits at 0.5x"
       ~printer:ints [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "pidgey" ] [ "mud-shot"; "tackle" ])
    (equal_to ~msg:"Ground immune to Flying" ~printer:ints [ 1; 0 ]);
  assert_that
    (rank ~foes:[ "gastly" ] [ "mud-shot"; "bubble-beam" ])
    (equal_to ~msg:"Ground immune to Levitate" ~printer:ints [ 1; 0 ])

let test_spa_stage_uses_gen3_split _ =
  assert_that
    (rank ~spa_stage:2 ~foes:[] [ "strength"; "bubble-beam" ])
    (equal_to ~msg:"SpA +2 doubles Special Water (130 > 80)" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~spa_stage:2 ~foes:[] [ "strength"; "thunder-punch" ])
    (equal_to ~msg:"Electric is Special in Gen 3 (150 > 80)" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (rank ~spa_stage:2 ~foes:[] [ "submission"; "bubble-beam" ])
    (equal_to ~msg:"Fighting is Physical so SpA +2 does not boost it"
       ~printer:ints [ 1; 0 ])

let test_fallback_when_move_type_omitted _ =
  assert_that
    (rank ~table:untyped_powers ~foes:[ "gastly" ] [ "tackle"; "bite" ])
    (equal_to ~msg:"untyped table falls back to Dark for Bite" ~printer:ints
       [ 1; 0 ]);
  assert_that
    (Move_matchup.hits_all untyped_powers ~foes:[ "gastly" ] "tackle")
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Move_matchup.hits_all untyped_powers ~foes:[ "gastly" ] "surf")
    (equal_to ~printer:string_of_bool true)

let test_unified_type_chart_and_split _ =
  assert_that
    (Type_chart.multiplier ~move_type:"water" ~defender:[ "rock"; "ground" ])
    (near 4.0);
  assert_that
    (Type_chart.multiplier ~move_type:"grass" ~defender:[ "fire"; "flying" ])
    (near 0.25);
  assert_that
    (Type_chart.multiplier ~move_type:"normal" ~defender:[ "ghost" ])
    (near 0.0);
  assert_that
    (Type_chart.multiplier ~move_type:"water" ~defender:[ "fire"; "fire" ])
    (near 2.0);
  List.iter
    (fun atk ->
      let atk_name = Kanto_types.name_of_type atk in
      assert_that
        (Kanto_types.type_of_name atk_name)
        (equal_to ~printer:[%show: poke_type option] (Some atk));
      List.iter
        (fun def ->
          let def_name = Kanto_types.name_of_type def in
          assert_that (Kanto_types.eff atk def)
            (near
               (Type_chart.multiplier ~move_type:atk_name ~defender:[ def_name ])))
        all_types)
    all_types;
  List.iter
    (fun t ->
      assert_that
        (Type_chart.is_physical (Kanto_types.name_of_type t))
        (equal_to ~msg:(show_poke_type t) ~printer:string_of_bool true))
    physical_types;
  List.iter
    (fun t ->
      assert_that
        (Type_chart.is_physical (Kanto_types.name_of_type t))
        (equal_to ~msg:(show_poke_type t) ~printer:string_of_bool false))
    special_types

let test_embedded_species_table _ =
  assert_that (Species_battle.of_string Species_battle_data.text) is_ok;
  assert_that
    (List.length Kanto_types.species)
    (equal_to ~msg:"all 151 Kanto species" ~printer:string_of_int 151);
  assert_that
    (List.hd Kanto_types.species)
    (equal_to ~printer:Fun.id "bulbasaur");
  assert_that
    (List.hd (List.rev Kanto_types.species))
    (equal_to ~printer:Fun.id "mew")

let test_previously_missing_kanto_species _ =
  let expected =
    [
      ("nidoran-f", [ Poison ]);
      ("nidoran-m", [ Poison ]);
      ("nidoran", [ Poison ]);
      ("clefable", [ Normal ]);
      ("wigglytuff", [ Normal ]);
      ("parasect", [ Bug; Grass ]);
      ("farfetchd", [ Normal; Flying ]);
      ("lickitung", [ Normal ]);
      ("chansey", [ Normal ]);
      ("tauros", [ Normal ]);
      ("magikarp", [ Water ]);
      ("ditto", [ Normal ]);
      ("porygon", [ Normal ]);
      ("articuno", [ Ice; Flying ]);
      ("zapdos", [ Electric; Flying ]);
      ("moltres", [ Fire; Flying ]);
      ("mewtwo", [ Psychic ]);
      ("mew", [ Psychic ]);
      ("mr-mime", [ Psychic ]);
      ("houndoom", [ Dark; Fire ]);
    ]
  in
  List.iter
    (fun (slug, want) ->
      assert_that
        (Kanto_types.known_species slug)
        (equal_to ~msg:slug ~printer:string_of_bool true);
      assert_that
        (Kanto_types.species_types slug)
        (equal_to ~msg:slug ~printer:types want))
    expected;
  assert_that
    (Move_matchup.foes_from_text
       "Nidoran-F, Nidoran-M, Nidoran, Farfetchd, Mr-Mime, Articuno, Mewtwo, \
        Houndoom")
    (equal_to ~printer:strings
       [
         "nidoran-f";
         "nidoran-m";
         "nidoran";
         "farfetchd";
         "mr-mime";
         "articuno";
         "mewtwo";
         "houndoom";
       ])

let () =
  run_test_tt_main
    ("move_matchup"
    >::: [
           "bubble-beam uses Water type" >:: test_bubble_beam_uses_water_type;
           "Fighting moves use Fighting type"
           >:: test_fighting_moves_use_fighting_type;
           "mega-drain and thunder-punch" >:: test_mega_drain_and_thunder_punch;
           "twineedle, sludge, and mud-shot" >:: test_twineedle_sludge_mud_shot;
           "SpA stage uses Gen 3 split" >:: test_spa_stage_uses_gen3_split;
           "fallback when move type omitted"
           >:: test_fallback_when_move_type_omitted;
           "unified type chart and physical/special split"
           >:: test_unified_type_chart_and_split;
           "embedded species table" >:: test_embedded_species_table;
           "previously missing Kanto species"
           >:: test_previously_missing_kanto_species;
         ])
