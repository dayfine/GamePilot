(** The ["use_evolution_stone"] game action: one evolution stone from the bag on
    a party member, its evolution let run, back to the overworld. New: the fork
    has no stone use; the bag and party steps are the Rare Candy's
    ({!Rare_candy}), whose evolution scene is the same.

    What a stone shows (pokefirered src/party_menu.c, [ItemUseCB_EvolutionStone]
    and [CB2_UseEvolutionStone]; src/evolution_scene.c):
    + On a member the stone does not evolve, "It won't have any effect." over
      the party, and nothing else.
    + Else the item-use animation over the party, then the evolution scene
      ([BeginEvolutionScene] with [canStopEvo] FALSE: B does not stop it). Its
      messages print on their own, without A: "What? <MON> is evolving!", the
      sprites, "Congratulations! Your <MON> evolved into <NEW>!".
    + Then the evolved species' moves at its level, asked as after a Rare
      Candy's evolution (battle-style, B is NO); none is learned here, every one
      offered is declined.
    + Then back to the bag ([gCB2_AfterEvolution], the party menu's exit
      callback), the stone gone from it.

    The decisions run on {!game_steps}, so they run on a fake in tests;
    {!Evolution_stone_steps} is the game's. *)

val stones : string list
(** The evolution stones' slugs: fire, water, thunder, leaf, moon and sun (the
    Sun Stone evolves Gloom and Sunkern; no Kanto mart sells it). *)

type use = {
  stone : string;  (** a slug of {!stones} *)
  member : Action_args.member;
  expect_species : string option;
      (** the member's species after it, read on its summary *)
}
(** A plan's stone use. *)

val decode : Json_field.obj -> (use, Pokemon_engine.Failure.cause) result
(** ["use_evolution_stone"]'s args: ["item"] (one of {!stones}), ["species"] or
    ["target_slot"], and an optional ["expect_species"]. [bad_args] naming the
    field. *)

val describe : use -> string
(** ["leaf-stone on slot 6, to vileplume"]. *)

type game_steps = {
  open_bag : stone:string -> (bool, Pokemon_engine.Failure.cause) result;
      (** From the overworld: the bag open on the stone ([true]), or none in the
          bag and the bag closed back to the overworld ([false]). *)
  use_on :
    stone:string -> slot:int -> (unit, Pokemon_engine.Failure.cause) result;
      (** In the bag on the stone: USE, then the party slot (from 1) chosen. *)
  level_up : Pokemon_battle.Level_up.game_steps;
      (** The party menu's: {!Pokemon_battle.Level_up.Back} is the bag. *)
  close_bag : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** From the bag back to the overworld. *)
  log : string -> unit;
}
(** The steps in the game this module can take: what it reads and does on the
    overworld, the bag, the party menu and the evolution scene. *)

val run :
  game_steps ->
  stone:string ->
  member:Pokemon_battle.Level_up.member ->
  (int, Pokemon_engine.Failure.cause) result
(** The stone on the member, from the overworld back to it: the moves the
    evolved species offered, each declined. The screens after USE are answered
    one by one, not by {!Pokemon_battle.Level_up.run}, which gives an evolution
    scene only to a member that levelled. Fails as [not_a_stone] (the item is
    not in {!stones}), [not_in_bag], [stone_failed] (with why the screens after
    it did not go as above) or [no_evolution] (the member came back unevolved),
    or as a game step's cause. *)

val max_looks : int
(** 20: the screens answered after USE before it fails. *)
