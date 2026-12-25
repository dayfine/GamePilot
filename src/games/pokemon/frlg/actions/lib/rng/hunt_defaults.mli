(** What each kind of RNG hunt gets when neither the run nor its plan says
    otherwise: the tries, and the time limit worked out from the tries it really
    has, so more tries get more time. A try is one reset, the timed presses and
    the check of what came. *)

(** The kinds of hunt, by what one try costs. *)
type kind =
  | Grass_or_surf  (** Sweet Scent in grass, a cave or on water. *)
  | Fishing  (** A cast of the Good or Super Rod. *)
  | Safari  (** Sweet Scent in the Safari Zone, entered anew each try. *)
  | Gift  (** A Pokémon handed over: a prize, a starter, a fossil. *)
  | Static  (** A Pokémon standing in the overworld. *)
  | Roaming  (** A roaming legendary, released and then found in the wild. *)
  | Egg_held  (** The step that makes the Day Care egg. *)
  | Egg_pickup  (** Taking the egg from the Day Care man, and its hatch. *)

type t = {
  tries : int;  (** Tries when neither the run nor the plan sets them. *)
  seconds_per_try : int;  (** The time budget of one try, above its mean. *)
  allowance_s : int;
      (** Time on top of the tries: the set-up, the final catch, and the held
          phase's test eggs. *)
}
(** One kind's defaults. *)

val of_kind : kind -> t
(** The kind's defaults. *)

val time_limit_s : kind -> tries:int -> int
(** The seconds a hunt of [tries] tries may take: the allowance and each try's
    budget. *)
