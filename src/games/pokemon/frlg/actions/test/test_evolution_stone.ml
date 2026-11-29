(* The evolution stone action: its args (pure), and one stone on Level_up's
   fake game steps (test_level_up has the level-up decisions). *)

open Frlg_actions
open Frlg_level_up_fake
open Level_up_fake

let case name input expectation = { Table_test.name; input; expectation }

let obj json =
  Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json))

let cause = Pokemon_engine.Failure.cause_to_string

let decode json () =
  match Evolution_stone.decode (obj json) with
  | Ok u -> Evolution_stone.describe u
  | Error c -> cause c

let decoding =
  [
    case "a slot, expecting a species"
      (decode
         {|{"item": "leaf-stone", "target_slot": 6, "expect_species": "vileplume"}|})
      "leaf-stone on slot 6, to vileplume";
    case "a species"
      (decode {|{"item": "fire-stone", "species": "growlithe"}|})
      "fire-stone on growlithe";
    case "not a stone"
      (decode {|{"item": "rare-candy", "target_slot": 1}|})
      "bad_args: use_evolution_stone: item is rare-candy, not a stone \
       (fire-stone, water-stone, thunder-stone, leaf-stone, moon-stone).";
    case "no member"
      (decode {|{"item": "water-stone"}|})
      "bad_args: use_evolution_stone: needs species or target_slot.";
  ]

let gloom : Frlg_battle.Level_up.member =
  { slot = 6; species = "gloom"; nickname = None }

let fake_stone_game_steps ?(in_bag = true) g : Evolution_stone.game_steps =
  {
    open_bag =
      (fun ~stone ->
        note g ("open_bag " ^ stone);
        Ok in_bag);
    use_on = (fun ~stone:_ ~slot -> Ok (note g (Printf.sprintf "use %d" slot)));
    level_up = fake_game_steps g;
    close_bag = (fun () -> Ok (note g "close_bag"));
    log = ignore;
  }

let stone ?in_bag ?(item = "leaf-stone") looks () =
  let g = game looks in
  let r =
    Evolution_stone.run
      (fake_stone_game_steps ?in_bag g)
      ~stone:item ~member:gloom
  in
  traced g (match r with Ok text -> text | Error c -> cause c)

let evolving = Frlg_battle.Level_up.Evolving None

let uses =
  [
    case "the scene runs, nothing pressed, back to the bag"
      (stone [ evolving; Back ])
      "evolved; declined 0 moves [open_bag leaf-stone, use 6, wait, close_bag]";
    case "a move offered after it: declined"
      (stone [ evolving; Move_prompt; Back ])
      "evolved; declined 1 move [open_bag leaf-stone, use 6, wait, no, \
       close_bag]";
    case "no scene: no evolution, the bag closed" (stone [ Back ])
      "no_evolution: leaf-stone on slot 6: no evolution [open_bag leaf-stone, \
       use 6, close_bag]";
    case "nothing showed: failed, the bag left open" (stone [])
      "stone_failed: nothing to answer showed [open_bag leaf-stone, use 6]";
    case "none in the bag" (stone ~in_bag:false [])
      "not_in_bag: leaf-stone: none in the bag [open_bag leaf-stone]";
    case "a stats window: failed, the bag left open" (stone [ stats ])
      "stone_failed: a level-up screen after a stone [open_bag leaf-stone, use \
       6]";
    case "not a stone"
      (stone ~item:"rare-candy" [])
      "not_a_stone: rare-candy is not a stone []";
  ]

let () = Table_test.run "evolution stone" (decoding @ uses)
