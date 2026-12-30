(** The ["capture"] game action's plan: what it catches, with which ball, and
    its bounds. Pure. Ported from the fork's CapturePlan and its reading of a
    plan's args (Programs/AutoStory/PokemonFRLG_AutoStoryCaptureStep,
    _AutoStoryCapture). Unlike the fork, the target may be any species the
    Pokédex has not caught ([uncaught]) and the ball is the plan's; the fork's
    weakening move (["move"], ["turns"]) is left out, for want of a reader of
    the wild Pokémon's HP bar, so an action that names one fails as [bad_args].
*)

(** What the capture throws at. *)
type target =
  | Species of string  (** a slug: ["spearow"] *)
  | Uncaught of string list
      (** any species without the caught mark ({!Frlg_readers.Caught_mark}); the
          list is the patch's species, which the battle's first line is read
          against to name the catch (one not in it is caught unnamed) *)

type t = {
  target : target;
  catches : int;  (** how many to catch: of the species, or new species *)
  fewest : int;
      (** the catches that still pass when the encounters run out: [catches]
          unless named; 0 for a stop that takes what it meets *)
  max_encounters : int;  (** wild battles, of any species, before giving up *)
  max_balls : int;  (** balls thrown before giving up *)
  ball : string;  (** the ball's slug: one of {!balls} *)
  pace : Grid_geometry.Direction.t;
      (** the way to step for a battle, and back ({!Pacing}) *)
  sweet_scent_slot : int option;
      (** the party slot (1..6) whose Sweet Scent starts each battle, in place
          of pacing; an RNG hunt that names one is refused *)
  skip_other_shinies : bool;
      (** ["skip_other_shinies"] (default [false]): an RNG hunt resets a
          possible shiny it does not list away, instead of leaving it on the
          screen for a person *)
}

val default_ball : string
(** ["poke-ball"], the fork's: a plain capture's. *)

val shiny_ball : string
(** ["luxury-ball"], a shiny hunt's. *)

val balls : string list
(** The supported Poké Balls: ["poke-ball"], ["great-ball"], ["ultra-ball"],
    ["luxury-ball"], ["master-ball"]. *)

val max_ball_bound : int
(** The most ["balls"] may be: a whole stack, 999. *)

val read : where:string -> Json_field.obj -> (t, string) result
(** {!decode}'s reader; its error names the field. *)

val read_hunt : where:string -> Json_field.obj -> (t, string) result
(** {!read} for a shiny hunt (["wild_rng"], ["static_rng"]), whose ["ball"] is
    {!shiny_ball} unless its args name one. *)

val decode : Json_field.obj -> (t, Pokemon_engine.Failure.cause) result
(** ["species"] or ["uncaught"] (a list of slugs, maybe empty), not both;
    ["catches"] (1, 1..999), ["fewest"] (["catches"], 0..["catches"]),
    ["encounters"] (20, 1..9999), ["balls"] (99, 1..999), ["ball"]
    (["poke-ball"]), ["pace"] (east), ["sweet_scent_slot"] (1..6; none: pacing).
*)

val decode_hunt :
  action:string -> Json_field.obj -> (t, Pokemon_engine.Failure.cause) result
(** {!decode} by {!read_hunt}, for the hunt [action]. *)

val apply_options : Run_options.t -> t -> t
(** Overrides [ball] and [max_balls] when the run's [--options] give ["ball"]
    (one of {!balls}) or ["balls"] (1..999); a ["safari-ball"] plan keeps its
    ball, the only one the Safari Zone throws. *)

val max_cal_ball_row : int
(** The last Poké Balls pocket row a calibration catch may throw from ([20]). *)

val cal_ball_row :
  where:string ->
  options:Run_options.t ->
  Json_field.obj ->
  (int option, string) result
(** The pocket row an RNG miss's calibration catch throws from:
    [--options cal_ball_row=N], then ["cal_ball_row"] in the args ([0..20]);
    [None] where neither names one, for the plan's ball by name. *)

val target_name : target -> string
(** ["spearow"], or ["uncaught species"]. *)

val describe : t -> string
(** ["1 spearow, 50 encounters, 10 poke-ball"], and the Sweet Scent slot if one
    is named. *)
