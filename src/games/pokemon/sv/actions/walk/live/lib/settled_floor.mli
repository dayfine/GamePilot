(** The floor a walk runs over, by {!Sv_readers.Floor_underfoot} on one picture
    after another: a single picture may show the shade of a rock or a river's
    bed as the cave's stone. GamePilot's own. *)

type t
(** The floor last settled on, and the other one while it is read. *)

val start : t
(** On grass. *)

val floor : t -> Sv_readers.Floor_underfoot.floor
(** The floor last settled on. *)

val settle_ms : float
(** How long the other floor is read before it counts. *)

val saw : t -> t_ms:float -> Sv_readers.Floor_underfoot.floor option -> t
(** What the overworld's picture of daemon time [t_ms] read. The other floor
    counts once each picture for {!settle_ms} has read it; [None], the settled
    floor or as long without a picture begins the wait anew. *)
