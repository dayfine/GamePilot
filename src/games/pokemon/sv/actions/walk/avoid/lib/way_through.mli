(** A way past several wild Pokémon at once. One turn held past them all is
    often not clear where a turn and then another is: between two, or round one
    and back before the next. GamePilot's own. *)

type t
(** The best way on from each place beside the line ahead. *)

val make : Dodge_ways.t -> Free_way.t -> t
(** From the Pokémon believed and the rocks seen now, within the walk's room. *)

val best : late_s:float -> t -> held:float -> float list -> float list
(** Of these turns, those whose best way on keeps the most room
    ({!Dodge_ways.room_at}; all that is needed is enough): first the one that is
    out of the Pokémon's way soonest for the least turning. The turn [held] now
    runs on for [late_s] until a new one is made. *)
