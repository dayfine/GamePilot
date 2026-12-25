(** The ["wild_rng"] game action's decisions: the throw-only capture
    ({!Wild_rng_steps}) or a visual shiny check then
    {!Pokemon_catch.Catch_runner}, and the catch's summary, which must show the
    shiny star. Ported from
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_WildRng.cpp]. Where it
    differs: no audio probe, so a visual check or a catch first replaces the
    shiny sound. The catch goes to the party, so a full party fails at once. *)

(** What a caught Pokémon's summary shows. *)
type summary_reading =
  | Star of string
      (** The shiny star, on this species: another than the target's when the
          RNG landed on another slot of the table. *)
  | No_star of string option
      (** No star, on this species; [None] when its name did not read, or was
          not looked for. *)

type miss_catch = {
  reading : summary_reading;  (** Its summary's. *)
  battle : Pokemon_catch.Catch_runner.summary;  (** Its battle's counts. *)
}
(** The calibration catch of a visual miss, now in the party. *)

(** What becomes of a possible shiny whose species the hunt does not list. *)
type unlisted_shiny =
  | Skip of string  (** Not caught; the next attempt resets it away. *)
  | Hand_over of string  (** Left on the screen for a person. *)

type policy_catch_steps = {
  find_encounter : unit -> bool;
      (** Hard reset, blind presses, and wait for the wild battle screen. *)
  detect_shiny : (unit -> Frlg_readers.Shiny_encounter_reader.reading) option;
      (** Optional visual battle-intro shiny detector run before turn 1. When
          [Some f] returns [Not_shiny], [catch_battle] is skipped and [on_miss]
          runs instead. *)
  on_miss : party:int -> miss_catch option;
      (** Hook invoked on a visual [Not_shiny] miss with the current [party]
          count (for example, fast throw-only catch + Summary miss calibration
          without saving): the catch it made, back in the overworld; [None] when
          it made none. *)
  leave_shiny : unit -> unlisted_shiny option;
      (** Asked when the intro may be shiny: [Some] when the foe reads as a
          species this hunt does not list, so it is not caught; [None] catches
          it, as does a name that did not read. *)
  catch_battle : shiny:bool -> Pokemon_catch.Catch_runner.outcome;
      (** Catch the wild Pokémon via {!Pokemon_catch.Catch_runner.run}. A
          possible [shiny] is thrown balls while the bag has any, whatever the
          plan's limits. *)
  finish_catch : Capture.destination -> bool;
      (** Clear post-catch dialogs (nickname NO, Pokédex) back to the overworld.
      *)
  hand_over : string -> unit;
      (** Leave a shiny a reset would lose to a person, for this reason: caught
          but a step before the save failed, or still in its battle, uncaught.
          The game is suspended on HOME (the Switch) and the takeover logged
          loudly, nothing reset. *)
}
(** Encounter, visual shiny pre-check, and policy-based catch steps for
    {!game_steps}. *)

type game_steps = {
  catch : Capture_plan.t -> party:int -> Capture.result;
      (** {!Capture.run} on the blind steps, from the overworld (used when
          [policy_catch] is [None]). *)
  policy_catch : policy_catch_steps option;
      (** Optional visual shiny check and {!Pokemon_catch.Catch_runner} path.
          When [Some _], replaces [catch]. *)
  summary_at : int -> summary_reading;
      (** The summary of the party member in this slot. *)
  keep_plain : bool;
      (** A catch without the star ends the action too ([Plain_kept] or
          [Star_in_doubt]) when its summary names the target's species. A missed
          intro's catch with the star ends it with or without this. *)
  log : string -> unit;  (** Writes a line to the run log. *)
  show_counters : Wire.Watch.counter list -> unit;
      (** Publishes live [watch.counters] updates to the watch page. *)
}
(** Reads and inputs supplied to {!run}. *)

(** How the action ended. *)
type end_ =
  | Shiny  (** Caught, and its summary shows the star. *)
  | Plain_kept
      (** Caught without the star, of the target's species, and kept in the
          party ([keep_plain]): a success that is not a shiny. *)
  | Star_in_doubt
      (** As [Plain_kept], but the battle intro had read as shiny: kept, for a
          person to look at its summary. *)
  | Not_shiny  (** Caught, but no star: the RNG missed its target. *)
  | Not_shiny_intro
      (** Visual battle-intro detector classified the encounter as non-shiny;
          catch turns and Luxury/Ultra Balls were skipped. *)
  | Shiny_not_kept of string
      (** The intro did not read as a miss, but the foe is this species, which
          the plan skips ([Skip]): not caught, a miss. *)
  | Catch_paused of string
      (** {!Pokemon_catch.Catch_runner} paused safely for user takeover. *)
  | Capture_ended of Capture.end_  (** Anything other than [All_caught]. *)
  | Party_full  (** No slot for the catch, found before the first press. *)
  | Shiny_needs_takeover of string
      (** Caught, but its dialogs did not end or the overworld or its summary
          did not come up ({!After_shiny_catch}), or still in its battle
          uncaught (no ball left, a pause, a failed step, a species the hunt
          does not list): handed to a person ([hand_over]), never reset. *)
  | Shiny_lost of string
      (** The intro did not read as a miss, and the catch did not get it before
          its battle was over: the next attempt resets and times the same
          target; the end of the last one. *)

type result = {
  end_ : end_;  (** Terminal outcome of the action. *)
  capture : Capture.result option;
      (** [None] when the capture never ran or ended before catching. A [Shiny]
          or kept end names its last catch as the summary read it. *)
}
(** The action's end and the capture's own result. *)

val watch_counters :
  attempt:int -> total:int -> phase:string -> Wire.Watch.counter list
(** Builds the standard [attempt] ([current/total]) and [phase] counter items
    for [watch.counters]. Shared with {!Wild_rng_steps} and {!Gift_rng}. *)

val run :
  ?label:string ->
  ?attempt:int ->
  ?total:int ->
  game_steps ->
  Capture_plan.t ->
  party:int ->
  result
(** From the overworld with [party] members. [label] prefixes the visual shiny
    detector's log line (defaults to ["Wild RNG"]). [attempt] and [total]
    override the starting attempt number and total shown in [watch.counters]
    (defaulting to [1] and [max 1 plan.max_encounters]). *)

val caught_instead : Capture_plan.t -> result -> string option
(** The species a [Shiny] end caught in place of the plan's species target, when
    its summary read another; [None] otherwise. *)

val failure_code : end_ -> string option
(** [None] for [Shiny], [Plain_kept] and [Star_in_doubt]; else
    ["wild_rng_<end>"], a capture's by its {!Capture.end_name}, or
    {!Pokemon_engine.needs_takeover_code}. *)

val is_miss : end_ -> bool
(** An end the next attempt resets for: not shiny, a lost shiny, or a foe that
    ended the battle. *)

val needs_takeover : end_ -> bool
(** [Shiny_needs_takeover]: the run's failure must not reset the game. *)

val message : result -> string
(** One line for the run log saying how the action ended. *)
