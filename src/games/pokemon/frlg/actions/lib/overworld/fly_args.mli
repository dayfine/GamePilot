(** A ["fly"] game action's args: the town, and the member a plan may name. *)

type user = {
  slot : int;  (** From 1. *)
  menu_row : int;  (** FLY's row on its menu, from 1 (SUMMARY is 1). *)
}
(** The Fly user a plan names: the fork's Fly with a slot and a row
    ([open_fly_map()], PokemonFRLG_AutoStoryFieldMoves.cpp). *)

type request = {
  town : Fly_towns.town;
  user : user option;
      (** The plan's ["slot"] and ["menu_row"] (default 2); [None] when it gives
          no slot, and the first member whose menu lists FLY flies
          ({!Fly.fly_any_user}). *)
}
(** A decoded ["fly"] action. *)

val decode : Json_field.obj -> (request, string) result
(** A ["fly"] action's args: ["town"] (a town of {!Fly_towns.load}) and,
    optionally, the Fly user's ["slot"] (from 1) and ["menu_row"]. A ["species"]
    is refused: the user is any member whose menu lists FLY. *)

val plan : request -> user -> Fly.plan
(** The Fly to the request's town by this user. *)
