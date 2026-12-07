module Level_up = Pokemon_battle.Level_up
module F = Pokemon_engine.Failure

let stones =
  [
    "fire-stone";
    "water-stone";
    "thunder-stone";
    "leaf-stone";
    "moon-stone";
    "sun-stone";
  ]

module J = Json_field

let ( let* ) = Result.bind

type use = {
  stone : string;
  member : Action_args.member;
  expect_species : string option;
}

let ( let+ ) = J.( let+ )

let read_use ~where args =
  let* expect_species = J.string_opt ~where "expect_species" args in
  let* member = Action_args.member ~where args in
  let+ stone = J.string ~where "item" args in
  { stone; member; expect_species }

let not_a_stone stone =
  Printf.sprintf "use_evolution_stone: item is %s, not a stone (%s)." stone
    (String.concat ", " stones)

let check_stone (u : use) =
  if List.mem u.stone stones then Ok u
  else Error (F.cause ~repeats:true "bad_args" (not_a_stone u.stone))

let decode args =
  Result.bind
    (Action_args.decode ~action:"use_evolution_stone" read_use args)
    check_stone

let describe u =
  Printf.sprintf "%s on %s%s" u.stone
    (Action_args.member_to_string u.member)
    (Option.fold ~none:"" ~some:(( ^ ) ", to ") u.expect_species)

type game_steps = {
  open_bag : stone:string -> (bool, F.cause) result;
  use_on : stone:string -> slot:int -> (unit, F.cause) result;
  level_up : Level_up.game_steps;
  close_bag : unit -> (unit, F.cause) result;
  log : string -> unit;
}

(* The screens after USE: a stone evolves its member without a level, so
   Level_up's run, which gives a scene to a member that levelled, does not
   fit; each look is answered here instead. *)
let max_looks = 20

type seen = { evolved : bool; declined : int }

(* The scene cannot be stopped ([canStopEvo] FALSE) and prints on its own; the
   evolved species' moves are asked as after a Rare Candy, each declined; then
   back to the bag, the stone gone. A stone with no effect shows only "It won't
   have any effect.". *)
let rec answer game_steps seen looks =
  let (steps : Level_up.game_steps) = game_steps.level_up in
  if looks = 0 then Error "too many screens"
  else
    match steps.next () with
    | Back -> Ok seen
    | Evolving _ ->
        ignore (steps.evolution ~cancel:false);
        answer game_steps { seen with evolved = true } (looks - 1)
    | Move_prompt when steps.decline () ->
        answer game_steps { seen with declined = seen.declined + 1 } (looks - 1)
    | Forget_list when steps.leave_list () ->
        answer game_steps { seen with declined = seen.declined + 1 } (looks - 1)
    | Move_prompt | Forget_list -> Error "a move prompt did not take NO"
    | Exp _ | Stats _ -> Error "a level-up screen after a stone"
    | Timed_out -> Error "nothing to answer showed"

let describe_seen seen =
  Printf.sprintf "%s; declined %d move%s"
    (if seen.evolved then "evolved" else "no evolution")
    seen.declined
    (if seen.declined = 1 then "" else "s")

let no_evolution stone slot =
  F.cause "no_evolution"
    (Printf.sprintf "%s on slot %d: no evolution" stone slot)

let after_use game_steps ~stone ~slot =
  match answer game_steps { evolved = false; declined = 0 } max_looks with
  | Error why -> Error (F.cause "stone_failed" why)
  | Ok seen ->
      let* () = game_steps.close_bag () in
      game_steps.log ("Stone: " ^ describe_seen seen ^ ".");
      if seen.evolved then Ok seen.declined else Error (no_evolution stone slot)

let run game_steps ~stone ~(member : Level_up.member) =
  if not (List.mem stone stones) then
    Error (F.cause ~repeats:true "not_a_stone" (stone ^ " is not a stone"))
  else (
    game_steps.log
      (Printf.sprintf "Stone: %s on slot %d (%s)." stone member.slot
         member.species);
    let* opened = game_steps.open_bag ~stone in
    if not opened then
      Error (F.cause "not_in_bag" (stone ^ ": none in the bag"))
    else
      let* () = game_steps.use_on ~stone ~slot:member.slot in
      after_use game_steps ~stone ~slot:member.slot)
