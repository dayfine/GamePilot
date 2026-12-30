(** A wild battle's first sign: the overworld flashes dark twice within half a
    second of the step that set the battle off, seconds before the battle's own
    wipe and screen. Ported from the fork's
    Inference/PokemonFRLG_BattleFlashWatcher, on the fade probe
    ({!Frlg_readers.Screen_facts.fade_id}); a warp's fade only darkens, so it
    does not count. Where it differs: the dip is an eighth, not a fifth, and a
    twentieth back up is enough, not a tenth, since Viridian Forest's flash is
    shallower. *)

type t
(** A watcher: the brightness of the last {!window_ms} of frames it saw. *)

val window_ms : float
(** 400 ms: a flash goes dark and comes back within this. *)

val create : unit -> t

(** What a frame shows of a battle's start. *)
type sign =
  | Flash  (** the flash, dark and back *)
  | Going_black
      (** the screen below two fifths of the brightest frame of the last
          {!window_ms}: the battle's wipe, seconds after its flash, or a warp's
          fade *)

val sign : t -> Effects.measurements -> sign option
(** Feeds the watcher one frame, as {!seen}: the flash, or the screen going
    black, by it. *)

val brightness : Effects.measurements -> float option
(** The fade box's brightness: the sum of its mean R, G and B. *)

val seen : t -> Effects.measurements -> bool
(** Feeds the watcher one frame: whether a flash shows by it. Frames go in
    order; one without the fade probe is skipped. A flash fires once: the
    watcher forgets the frames before it. *)
