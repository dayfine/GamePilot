(** The Pokémon actions, the event kinds Pokémon games run beside the engine's
    own: walks on the tile grid, battles, healing, shopping, and the opening's
    new game and options, as FireRed runs them. Each kind's args are typed here;
    [Pokemon_action_decode] fills in the format's fallbacks. *)

type leg = { direction : Grid_geometry.Direction.t; tiles : int }
(** A straight walk of [tiles] tiles. *)

type item = { item : string; quantity : int }
(** [quantity] of the bag item [item] (a slug), to buy. *)

type route = {
  target : Pose.grid;
  fight_wild : bool;
  fight_trainers : bool;
  avoid_holes : bool;
}
(** A planned walk to [target]; [fight_wild] fights wild encounters on the way
    instead of running; [fight_trainers] watches each tile a trainer of the maps
    may see the player from, and fights a trainer who does, where without it a
    trainer's battle stops the walk (a save past them has beaten them);
    [avoid_holes] ([true] unless the plan says [false]) keeps the walk off the
    holes that drop the player a floor, so only a route that means to drop does.
*)

(** A Pokémon action, with its args. *)
type t =
  | New_game
  | Game_settings
      (** Set the game's own settings (its Options menu: text speed and the
          like). Declared for plans; no game runs it yet. *)
  | Route of route
  | Ready of Pose.grid  (** Walk to the pose and stand ready there. *)
  | Legs of { legs : leg list; fight_wild : bool }
      (** Walk these legs as written, without planning. *)
  | Step of Grid_geometry.Direction.t
      (** One step or turn toward the direction. *)
  | Battle of { may_lose : bool }
  | Train of int  (** Fight this many trainer battles. *)
  | Heal
  | Shop of item list

val to_string : t -> string
(** The action with its typed args, its name first:
    ["route to Town (4, 0) north"], ["battle (may lose)"],
    ["shop 2 retro-mail"]. *)
