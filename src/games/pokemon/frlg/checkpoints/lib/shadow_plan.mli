(** The plans of the runs that are not story checkpoints, so they run through
    the checkpoint runner ({!Checkpoint_run.run}) like one and show their steps
    and story lines on the watch page: the pre-flight of a save and the
    make-room party read. Each event is a game action the caller supplies
    ([Checkpoint_run.run ~actions]), named by the event's id. Generated, never
    written to a plan folder, as {!Make_room}'s 00-make-room. *)

val preflight_steps : string list
(** ["soft_reset"], ["check_start"] (the place, on the frame the reload left),
    ["read_party"], ["read_trainer_card"] (money, badges, coins, bag items) and
    ["verdict"] (the table). *)

val make_room_steps : string list
(** ["soft_reset"], ["read_party"], ["plan_deposit"] (the room policy's pick and
    00-make-room's plans). *)

val plan : id:string -> title:string -> string list -> Pokemon_engine.Plan.t
(** A checkpoint [id] whose events are game actions named by these ids. *)
