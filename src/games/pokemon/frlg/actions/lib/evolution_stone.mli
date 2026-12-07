(** The ["use_evolution_stone"] game action: one evolution stone from the bag on
    a party member, its evolution let run, back to the overworld. New: the fork
    has no stone use; the bag and party steps are the Rare Candy's
    ({!Rare_candy}), whose evolution scene is the same (pokefirered
    src/party_menu.c [ItemUseCB_EvolutionStone], src/evolution_scene.c). The
    decisions run on {!game_steps}, so they run on a fake in tests;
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
(** The stone on the member, from the overworld back to it: the count of moves
    the evolved species offered, each declined. Fails as [not_a_stone] (not in
    {!stones}), [not_in_bag], [stone_failed], [no_evolution] (the member came
    back unevolved), or a game step's cause. *)

val max_looks : int
(** 20: the screens answered after USE before it fails. *)
