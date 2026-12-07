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

let script =
  B.Battle_script.make ~use_next:false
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
  B.Battle_script.make ~use_next:false
    (Attack { slots = plan.lead; target = Default; backups })

let fight_one (g : game_steps) ~script ~battle ~battles =
  Result.map
    (fun () ->
      let outcome = g.fight script in
      g.log
        (Printf.sprintf "Trainer battle %d/%d: %s" battle battles
           (B.Scripted_battle.describe outcome));
      outcome)
    (g.await_battle ())

(* A battle that leaves the screen is won: a lost one shows the party list
   first, which fails the script. A whiteout with no member left would count
   as won; the checkpoint's money and position catch it. *)
let rec from (g : game_steps) ~script ~battle ~battles =
  if battle > battles then Result.map (fun () -> Won battles) (g.settle ())
  else
    match fight_one g ~script ~battle ~battles with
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
