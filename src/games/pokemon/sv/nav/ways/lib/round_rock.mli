(** Where to run instead when rock or a close drop/edge stands ahead with clear
    ground beside it ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the grounds read so far say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.near -> wanted:float -> t
(** After this ground, [wanted] being the heading he is to run otherwise. Two in
    a row, at most a second apart, showing rock (on little grass) or a close
    drop/edge ahead with a clear opening beside it turn him round it. *)

val heading : t -> at_ms:float -> float option
(** The heading round the rock, until the player has run as far as it stood off;
    [None]: on as the leg leads. *)
