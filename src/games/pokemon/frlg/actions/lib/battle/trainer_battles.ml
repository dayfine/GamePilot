module B = Pokemon_battle
module Failure = Pokemon_engine.Failure

type outcome = Won of int | Lost of { battle : int; why : string }

type game_steps = {
  await_battle : unit -> (unit, Failure.cause) result;
  fight :
    Frlg_readers.Bag_screen.pocket B.Battle_script.t ->
    B.Scripted_battle.outcome;
  settle : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let lead_moves = [ 0; 1; 2; 3 ]

(* row = -1 signals Checkpoint_battles to find the best healing item in Items
   by name (full-restore > hyper-potion > super-potion > potion). *)
let reactive_heal : Frlg_readers.Bag_screen.pocket B.Battle_script.heal =
  {
    item =
      {
        B.Battle.pocket = Frlg_readers.Bag_screen.Items;
        row = -1;
        on_slot = Some 0;
      };
    max_uses = 5;
  }

let starter_level_up : B.Level_up_policy.policy =
  {
    rules =
      [
        { learn = "water-gun"; replacing = Named "tail-whip" };
        { learn = "water-gun"; replacing = Named "bubble" };
        { learn = "bite"; replacing = Named "bubble" };
        { learn = "bite"; replacing = Named "tackle" };
        { learn = "bite"; replacing = Named "tail-whip" };
        { learn = "ember"; replacing = Named "growl" };
        { learn = "metal-claw"; replacing = Named "growl" };
        { learn = "flamethrower"; replacing = Named "ember" };
        { learn = "flamethrower"; replacing = Named "scratch" };
        { learn = "flamethrower"; replacing = Named "growl" };
        { learn = "wing-attack"; replacing = Named "mega-kick" };
        { learn = "wing-attack"; replacing = Named "metal-claw" };
        { learn = "wing-attack"; replacing = Named "scratch" };
        { learn = "wing-attack"; replacing = Named "growl" };
        { learn = "vine-whip"; replacing = Named "growl" };
        { learn = "razor-leaf"; replacing = Named "growl" };
        { learn = "razor-leaf"; replacing = Named "leech-seed" };
        { learn = "razor-leaf"; replacing = Named "tackle" };
      ];
    evolve = true;
    keep =
      [
        "surf";
        "water-pulse";
        "water-gun";
        "ice-beam";
        "bite";
        "mega-kick";
        "strength";
        "dig";
        "flamethrower";
        "fire-blast";
        "wing-attack";
        "brick-break";
        "earthquake";
        "dragon-claw";
        "vine-whip";
        "razor-leaf";
        "secret-power";
      ];
  }

let story_level_up : B.Level_up_policy.t =
  {
    by_slot = [ (1, starter_level_up) ];
    by_species =
      [
        ("squirtle", starter_level_up);
        ("wartortle", starter_level_up);
        ("blastoise", starter_level_up);
        ("charmander", starter_level_up);
        ("charmeleon", starter_level_up);
        ("charizard", starter_level_up);
        ("bulbasaur", starter_level_up);
        ("ivysaur", starter_level_up);
        ("venusaur", starter_level_up);
      ];
    default = { B.Level_up_policy.decline_all with evolve = true };
  }

let script =
  B.Battle_script.make ~level_up:story_level_up ~use_next:false
    ~heal:reactive_heal
    (Attack { slots = lead_moves; target = Default; backups = [] })

(* A party slot from 1 as the party list in battle shows it at the start. *)
let battle_slot slot = slot - 1

let damage_script (plan : Frlg_battle.Attack_choice.plan) =
  let backups =
    List.map
      (fun (a : Frlg_battle.Attack_choice.attacker) ->
        { B.Battle_script.slot = battle_slot a.slot; move_slots = a.move_slots })
      plan.backups
  in
  B.Battle_script.make ~level_up:story_level_up ~use_next:false
    ~heal:reactive_heal
    (Attack { slots = plan.lead; target = Default; backups })

(* After the battler, each backup is sent in when the one out faints, and
   attacks with its own slots, the rest its backups. *)
let send_in_with rest (b : B.Battle_script.backup) : B.Battle_script.send_in =
  let fallback : B.Battle_script.fallback =
    Attack { slots = b.move_slots; target = Default; backups = rest }
  in
  { slot = b.slot; then_ = Some fallback }

let rec send_ins = function
  | [] -> []
  | b :: rest -> send_in_with rest b :: send_ins rest

let battler_script (plan : Frlg_battle.Attack_choice.plan) =
  let script = damage_script plan in
  match script.fallback with
  | Attack { backups = _ :: after; _ } when plan.lead = [] ->
      { script with send_ins = send_ins after }
  | Attack _ | Best_of _ | Flee | Stop -> script

let fight_one (g : game_steps) ~script ~battle ~battles =
  Result.map
    (fun () ->
      let outcome = g.fight script in
      g.log
        (Printf.sprintf "Trainer battle %d/%d: %s" battle battles
           (B.Scripted_battle.describe outcome));
      outcome)
    (g.await_battle ())

(* The gap between two battles in a scene can pass unseen, and both count as
   one. The game quiet after a battle means the scene is over all the same. *)
let merged ~counted ~battles =
  Printf.sprintf
    "Trainer battles: the overworld is quiet after %d counted of %d; the scene \
     is over."
    counted battles

(* A battle that leaves the screen is won: a lost one shows the party list
   first, which fails the script. A whiteout with no member left would count
   as won; the checkpoint's money and position catch it. *)
let rec from (g : game_steps) ~script ~battle ~battles =
  if battle > battles then Result.map (fun () -> Won battles) (g.settle ())
  else
    match fight_one g ~script ~battle ~battles with
    | Error { code = "no_battle"; _ } when battle > 1 ->
        g.log (merged ~counted:(battle - 1) ~battles);
        Ok (Won (battle - 1))
    | Error e -> Error e
    | Ok (Failed { why; _ }) -> Ok (Lost { battle; why })
    | Ok (Over _) -> from g ~script ~battle:(battle + 1) ~battles

let run ?(script = script) g ~battles = from g ~script ~battle:1 ~battles

let failure = function
  | Won _ -> Ok ()
  | Lost { battle; why } ->
      Error
        (Failure.cause "battle_lost"
           (Printf.sprintf "trainer battle %d: %s" battle why))

let live_game_steps ~log ~fight =
  {
    await_battle =
      (fun () -> Scene_readings.until_battle ~label:"trainer battle" ~log);
    fight;
    settle =
      (fun () ->
        Scene_readings.settle Talk ~label:"after the battles" ~battle_ends:false
          ~log);
    log;
  }

let play ?script ~log ~fight ~battles () =
  Result.bind (run ?script (live_game_steps ~log ~fight) ~battles) failure
