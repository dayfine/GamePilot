(** Where to run instead when rock stands close ahead with open ground beside it
    ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the grounds read so far say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.near -> wanted:float -> t
(** After this ground, [wanted] being the heading he is to run but for the rock.
    Two in a row, at most a second apart, that show rock within two seconds of
    running, little grass and an opening beside it set the player off round the
    rock, through the opening nearest to [wanted]. *)

val heading : t -> at_ms:float -> float option
(** The heading round the rock, until the player has run as far as it stood off;
    [None]: on as the leg leads. *)
