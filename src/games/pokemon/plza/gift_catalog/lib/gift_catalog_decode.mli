(** Reading the Mystery Gift catalog, [gifts.json] beside this library, into a
    {!Gift_catalog.t}, and checking it. The file is
    [{"format": "gamepilot-gifts/1", "gifts": [...]}], each gift with [id],
    [name], [how] (["code"], ["internet"] or ["home"]), [code] (a code gift
    only), [expires] (a day), [source] (a URL) and, for a Pokémon, all of
    [box_slot] ([{"box", "slot"}]), [home_boxes] and [home_order]
    (["left_to_right"] or ["right_to_left"]); items leave those three out. *)

val path : string
(** [gifts.json]'s path from the repo root. *)

val of_json : Yojson.Safe.t -> (Gift_catalog.t, string) result
(** The catalog in the file's JSON, checked; [Error] naming the gift and field
    at fault. *)
