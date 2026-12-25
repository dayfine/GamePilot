(** The tiles a walk went over since it last knew where the player stood. A
    walking person who blocks a step leaves the player behind the reckoning, on
    one of them; a trainer's battle mid-leg places the player on the one a
    trainer not yet beaten may see. GamePilot's own: the fork reckons on. *)

open Grid_maps

type t
(** The tiles, newest first, kept from one walk to the next. *)

val create : unit -> t
(** None yet: the next walk begins them from its start. *)

val start_from : t -> Connected_maps.place -> unit
(** A walk from the place: the tiles stand when they end there, else they begin
    again from it (something else, a Fly or a ferry, put the player). *)

val knows : t -> Connected_maps.place -> unit
(** The player is known to stand on the place: the tiles begin again. *)

val walked :
  Frlg_steps.world -> t -> Connected_maps.place Grid_planning.Leg.t -> unit
(** The leg was held: its tiles are added; a warp's end is known. *)

val place_by_battle :
  log:(string -> unit) ->
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  before_leg:bool ->
  t ->
  Connected_maps.place Grid_planning.Leg.t ->
  (Connected_maps.place * Trainer_sight.trainer list) option
(** After a trainer's battle during the leg: where the player stands, with the
    trainers who may see it. The leg's start when the battle was set off
    [before_leg]'s first step ({!Trainer_text_timing}) and it is in sight; else
    the one tile of {!in_sight}, [None] when none or several. Each is logged. *)

val in_sight :
  Frlg_steps.world ->
  beaten:Trainer_sight.trainer list ->
  t ->
  Connected_maps.place Grid_planning.Leg.t ->
  (Connected_maps.place * Trainer_sight.trainer list) list
(** The tiles, and the leg's, that a trainer not in [beaten] may see, each with
    those trainers. *)

val leg_tiles :
  Frlg_steps.world ->
  Connected_maps.place Grid_planning.Leg.t ->
  Connected_maps.place list
(** The tiles a walk leg steps onto, in order; none for a turn or a special
    step. *)
