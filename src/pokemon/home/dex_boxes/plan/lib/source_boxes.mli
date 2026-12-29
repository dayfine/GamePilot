(** The HOME boxes the planner takes spares from, in the order it prefers them
    (the first box holding a copy that fits wins), written as a list of boxes
    and ranges: ["241-260,22-88/2"] is boxes 241 to 260, then the even boxes 22
    to 88. *)

val default : string
(** ["241-260,22-88/2"]: the save this layout was planned on keeps its spares in
    boxes 241–260 and in the even boxes 22 to 88, beside the living dex. *)

val parse : string -> (int list, string) result
(** The boxes [text] lists, in order: items separated by commas, each a box [N],
    a range [A-B] or a range with a step [A-B/S]. An error names an item that is
    not one of these, a box outside HOME, or a box listed twice. *)
