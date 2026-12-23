(** The held frame an egg RNG commit saved, per console, for the pickup to aim
    at: [egg_held_commit.json] beside the calibration file
    ({!Switch_rng_calibration.default_path}).

    GamePilot's own: the fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) runs the
    held and pickup phases in one program, so its pickup knows the held frame in
    memory; here they are two checkpoints (02-egg-held, 03-egg-pickup), so 02
    writes the frame and 03 reads it. *)

type t = {
  species : string;  (** The egg's species, as the plan names it. *)
  seed : int;  (** The held frame's initial seed. *)
  advance : int;  (** Its advance. *)
  verified : bool;
      (** A test egg fit this frame alone; [false]: none was hatched, or it fit
          several and the target was assumed, or the pickup's eggs named the
          frame. *)
  aim : Egg_target.aim;
      (** How 02 picked its target, so that 03 picks its pickup the same way. *)
}
(** One console's commit: the egg and the held frame its save holds. *)

val file : string
(** [egg_held_commit.json]. *)

val path_beside : string option -> string
(** The file in the calibration file's folder: the given one's, else the
    default's. *)

val of_json : Yojson.Safe.t -> (t, string) result
(** A console's entry: species, held_seed (hex), held_advance, verified and aim
    ([Single] when left out: a file from before it was kept). *)

val to_json : t -> Yojson.Safe.t
(** The entry {!of_json} reads. *)

val load : path:string -> console_id:string -> (t option, string) result
(** The console's commit; [None] when the file or the console has none. *)

val record : path:string -> console_id:string -> t -> (unit, string) result
(** The console's commit replaced by [t], other consoles' kept. *)

val describe : t -> string
(** ["pichu held 2EC0 advance 599 (verified)"], or ["(verified, for a pair)"].
*)
