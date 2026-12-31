(** The game's {!Capture.game_steps}, as the fork's
    Programs/AutoStory/PokemonFRLG_AutoStoryCaptureConsole.cpp presses and
    reads, on the battle's {!Frlg_battle.Battle_steps}. The caller subscribes
    {!Frlg_battle.Battle_look.probes} and {!Menu_input.probes}. Unlike the fork,
    the flee settles with {!Menu_input.settle_back}, the species is read off the
    English line ["Wild SPEAROW appeared!"] rather than the HP box, and the
    foe's caught mark and the plan's ball are new. *)

val throw_poll_ms : int
(** 500 ms between looks after a throw; every fourth look with neither answer
    presses B, as the fork's wait for the throw does. *)

val throw_timeout_ms : int
(** 60 s for a throw to end. *)

val finish_quiet_ms : int
(** 5 s with no battle screen while B is pressed: the catch's messages, its
    Pokédex page and the nickname question are all behind. *)

val finish_timeout_ms : int
(** 30 s for them, as the fork mashes B until the overworld. *)

val player_down : Effects.measurements -> bool
(** The player's Pokémon fainted: the battle's text box over the foe's HP box,
    the player's HP box gone. A throw that shows it for {!player_down_ms} ends
    [Player_fainted], before a B could answer "Use next POKéMON?" NO and run. *)

val player_down_ms : int
(** 1 s. *)

val poll_throw : Effects.measurements -> Capture.throw_end option
(** How the throw ended by this frame, if it did: the nickname question
    ({!Battle_catch_end.nickname_question}) is a catch, the action menu a
    break-free, {!player_down} held for {!player_down_ms} a faint. *)

val opening_line : Frlg_text.Species_names.t -> string -> string
(** ["Wild SPEAROW appeared!"] for ["spearow"], ["Wild NIDORAN♂ appeared!"] for
    ["nidoran-m"]: the name as the game shows it. *)

val read_foe_species : ?among:string list -> unit -> string option
(** The species on the battle's opening page ("Wild GYARADOS appeared!") once
    the page waits for its button (within 3 s): only [among] when given, or
    every species, whose hundreds of probes hold the page for seconds. [None]
    when no page waits or none of those reads. *)

val mark_timeout_ms : int
(** 2 s for the caught mark's probes to measure on the action menu; a mark not
    measured in time reads as not caught. *)

val finish_catch : log:(string -> unit) -> Capture.destination -> bool
(** From the catch's first message: answers NO to the nickname prompt and mashes
    B through the post-catch messages and Pokédex entry until the overworld
    settles. *)

val make :
  log:(string -> unit) ->
  spot:Pacing.spot ref ->
  Capture_plan.t ->
  Capture.game_steps
(** A wild battle is found by pacing the plan's [pace] and back from [spot],
    which the steps keep from one search to the next ({!Pacing_steps}). *)

val sweet_scent_battle : log:(string -> unit) -> from_last:int -> bool
(** Sweet Scent by the member [from_last] places before the party's last
    ({!Sweet_scent_use.use}), then the wait for its battle, 15 s; [false] if
    none came. *)

val with_sweet_scent :
  battle:(from_last:int -> bool) ->
  slot:int ->
  party:int ->
  Capture.game_steps ->
  (Capture.game_steps, string) result
(** The steps with every encounter found by [battle] ({!sweet_scent_battle}) for
    the member in party [slot], not by pacing. [party] is the party's size at
    the start; each catch that joins it is counted. An error names a [slot] past
    the party, before anything is pressed. *)
