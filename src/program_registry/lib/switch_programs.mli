(** Nintendo Switch system programs registered in {!Program_registry}. *)

val game : Descriptor.game
(** The Nintendo Switch system descriptor. *)

val delete_save : games:Descriptor.game list -> Descriptor.t
(** [switch.delete-save]: deletes one game's save data from System Settings and
    returns to HOME, taking [--options game=GAME] from [games]'
    [delete_save_icons]. *)

val all : games:Descriptor.game list -> Descriptor.t list
(** Every Nintendo Switch system program. *)
