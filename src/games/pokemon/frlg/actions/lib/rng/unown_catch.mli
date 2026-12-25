(** Which letter a caught shiny Unown is. The Summary does not say: its nature
    and stats give the RNG states near the target that fit, and the shiny ones'
    PIDs give the letter ({!Frlg_rng.Unown_letter.of_pid}). GamePilot's own. *)

(** What the Summary says of the letter. *)
type reading =
  | Letter of Frlg_rng.Unown_letter.t
      (** Every shiny candidate has this letter. *)
  | Letters_disagree of Frlg_rng.Unown_letter.t list
      (** The shiny candidates have these letters: none is picked. *)
  | Unknown of string  (** No shiny candidate, or no reading: why. *)

val of_hits : tid_xor_sid:int -> Frlg_rng.Rng_miss_search.hit list -> reading
(** The letter of the hits that are shiny for this trainer. *)

val read :
  Wild_rng_plan.t ->
  Rng_miss_calibration.target ->
  Frlg_rng.Rng_miss_search.observation ->
  reading
(** The letter of the catch whose Summary showed [observation], searched around
    the attempt's target over the widest advances
    ({!Frlg_rng.Rng_miss_search.max_advances_radius}). *)

val to_text : plan:Wild_rng_plan.t -> reading -> string
(** The reading for the log; a letter other than the one hunted says so. *)

val species : reading -> string
(** What the catch is called: ["unown-c"] once its letter is known, else
    ["unown"], which no living-dex deposit takes ({!Deposit_target.choice}). *)

val check_caught : Wild_rng_plan.t -> Rng_calibrated_steps.read_summary
(** {!Summary_shiny_check.check_caught}, a shiny Unown's letter read from its
    open Summary and logged, and its {!species} the one caught. A letter that
    does not read leaves ["unown"]: the catch is a shiny all the same, and the
    Summary closes as usual. *)
