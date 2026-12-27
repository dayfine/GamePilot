(** The console's start check after a reload: is the game where the checkpoint
    starts? FireRed reads no map or tile, so, as the fork's
    [check_console_start()] (AutoStory/PokemonFRLG_AutoStoryStartFrames) does,
    the frame after the load is compared with the one kept when the runner saved
    there ({!Frlg_readers.Start_frame}), and the party with the one the
    checkpoint starts with. A check that cannot be made is logged and does not
    stop the run, as in the fork; a mismatch stops it. *)

type expected = {
  party : Pokemon_engine.Postconditions.party option;
      (** The previous checkpoint's promised party, else the [--party] roster.
      *)
  frame : Frlg_readers.Start_frame.t option;
      (** The frame kept when the runner last saved at this start. *)
}

type observed = {
  party_read : string option list option;
  frame_read : Frlg_readers.Start_frame.t option;
}

val check :
  expected -> observed -> Pokemon_engine.Postcondition_check.result list
(** The party, then the place; nothing for what [expected] leaves out. *)

val mismatches : Pokemon_engine.Postcondition_check.result list -> string list
(** The failed results, one line each; empty: the run may start. *)

val observe : log:(string -> unit) -> expected -> observed
(** In the effect context, from the overworld: the frame first (before a menu
    moves anything), then the party when [expected] names one. *)

val frame_file : states:string -> string -> string
(** [<states>/<id>.start.frame.json]: where the runner keeps checkpoint [id]'s
    start frame. *)

val start_file :
  states:string -> Pokemon_engine.Pose.declared option -> string option
(** [<states>/<map>.<x>_<y>.start.frame.json] for a start on tiles (its first):
    the frame kept at that start under any checkpoint's id, so a checkpoint
    renamed or split off (mg-04 to mg-04a) finds the frame kept where it starts.
    [None] for no start, a whole map or a zone. *)

val required : assume_start:bool -> Pokemon_engine.Pose.declared option -> bool
(** Whether a run must know that it stands at this start: not when it is assumed
    ([assume_start]), nor anywhere outdoors, where the first Fly is the check
    (the game will not fly from indoors). *)

val load_frame : string -> (Frlg_readers.Start_frame.t option, string) result
(** [Ok None] when the file does not exist. *)

val write_frame :
  log:(string -> unit) -> string -> Frlg_readers.Start_frame.t -> unit
(** Writes the frame to the file; logged, not fatal, when it cannot. *)

val keep_frame : log:(string -> unit) -> string -> unit
(** Reads the current frame and writes it to the file; logged, not fatal, when
    it cannot. In the effect context. *)

val read_frame : unit -> Frlg_readers.Start_frame.t option
(** The current frame's tiles, with their probes subscribed for the read. *)
