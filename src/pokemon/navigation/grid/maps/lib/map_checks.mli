(** The rules a map holds beyond its JSON shape. Each returns an [Error] naming
    [where] (the file, as ["Test.json: "]) and the record that breaks it. *)

val places_inside : where:string -> Map_data.t -> (unit, string) result
(** Every point, region tile, warp, object, wander box, trigger box and patch
    lies inside the tiles. *)

val gates_fit : where:string -> Map_data.t -> (unit, string) result
(** Every gate tile is a [Gate] tile in one gate, and every [Gate] tile is in
    one; a switch gate's switch is listed and its floors name this map; a statue
    is faced from a tile next to it, the way it says; a button is a
    [Strength_button] tile; a warp on a [Fall_hole] is one way. *)
