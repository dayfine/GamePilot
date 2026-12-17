(** One scene of the meadow simulator run over many seeds, with and without
    avoidance, and its outcome counted: the numbers the avoidance design's
    simulator validators read (docs/design/sv/SV-Wild-Pokemon-Avoidance.md). *)

type settings = {
  pitch_deg : float;  (** the game's camera pitch, when not the fitted one *)
  fall : float;  (** how much the lawn falls per second along the last leg *)
  lag_frames : int;  (** how many 50 ms frames late a reading is *)
  turn_spread : float;  (** how far a run's camera turn rate is off, a share *)
  noise : Meadow_noise.t;  (** what the reader gets wrong *)
  fled_camera : bool;
      (** a fled battle leaves the camera at a random heading
          ({!Meadow_run.play}) *)
  reaim : bool;
      (** a leg that follows a landmark turns back to it after a flee *)
  curious : bool;  (** the walk is shown the "?" marks *)
  edges : bool;
      (** the walk is shown where the ground ends by sector
          ({!Meadow_view.edge_sectors}) *)
  drift_deg : float;
      (** every leg's sticks turned by this much, > 0 right: a recording held
          off its line *)
}
(** What a sweep varies besides the scene. *)

val fitted : settings
(** The walk's own fit: no fall, 3 frames of lag, the turn rate exact, clean
    readings, the camera kept through a flee, re-aim on, "?" marks shown, no
    ground edges shown, no drift. *)

type summary = {
  scene : string;
  avoid : bool;
  seeds : int;
  pass : int;  (** no battle, fall, wedge, and ended near the target *)
  arrived : int;
      (** no fall or wedge, and ended near the target, battles or not *)
  battle : int;
  fall : int;
  wedged : int;
  astray : int;  (** ended farther than 1.5 s from the target *)
  turns_per_run : float;
  near_seen : float;  (** share of frames with a wild Pokémon within 3 s seen *)
  false_per_run : float;
  battles_unseen : int * int;  (** battles never seen before, of all *)
  end_miss : float;  (** median distance from the target at the end *)
  clear_p5 : float;
      (** the nearest a wild Pokémon came beyond contact, its 5th percentile
          over the runs *)
  time_ratio : float;
      (** median of a run's walking time over its legs' recorded time *)
  deg_per_run : float;  (** degrees of turn asked, a run *)
  switches_per_run : float;  (** turns from one side to the other, a run *)
  first_turn_range : float;
      (** median distance of the nearest wild Pokémon when a run's first turn
          started *)
  far_turns_per_run : float;  (** turns started with none within 4 s, a run *)
}
(** A scene's outcome over its seeds. *)

val run :
  Meadow_scene.plane ->
  Meadow_run.leg list ->
  target:Meadow_world.vec ->
  seeds:int ->
  ?trace_dir:string ->
  settings ->
  avoid:bool ->
  Meadow_scene.scene ->
  summary
(** The legs walked [seeds] times in the scene, each seed its own placement
    jitter, speed and turn rate. [trace_dir] keeps the first three runs' paths.
*)

val line : summary -> string
(** One summary as a line of the report. *)
