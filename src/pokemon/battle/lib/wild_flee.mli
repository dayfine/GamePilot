(** Running from a wild battle on any {!Battle.game_steps}: RUN at each action
    menu, the battle's text played on by the steps, until no battle screen
    shows; whether the overworld then takes input is the caller's to read. A
    trainer's refusal reads like "Can't escape!", so after {!max_runs} refusals
    it gives up and reports. Ported from the fork's flee
    (PokemonFRLG_Navigation.cpp, [frlg/lean]); where it differs, each screen
    decides the next press instead of the fork's fixed timeouts. *)

(** How a wild-flee attempt ended. *)
type outcome =
  | Fled of int  (** the battle is over after this many RUNs *)
  | Not_fled of string  (** why the battle is still on *)

val max_runs : int
(** 5, the fork's attempts before it gives up. A wild foe's escape odds rise
    with every attempt, so 5 refusals mean a trainer's battle or a foe that bars
    escape. *)

val event_timeout_ms : int
(** 20 s: the battle's opening (its wipe, "Wild ... appeared!", the send-out)
    before the first action menu. *)

val run : 'pocket Battle.game_steps -> log:(string -> unit) -> outcome
(** Runs from a wild battle until it ends or gives up after {!max_runs}
    refusals. *)

val describe : outcome -> string
(** One-line summary of {!outcome}. *)
