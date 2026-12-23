(** Fallback trainer IDs ([tid] and [sid], 0..65535) loaded from
    [GAMEPILOT_FRLG_TID] / [GAMEPILOT_FRLG_SID] or [trainer_ids.json] in the
    FRLG config directory. The file's top-level [tid] and [sid] are the save
    every console shares by default; a console's own entry for a game, under
    [consoles.<console>.<game>] (written by {!record}, as the SID Finder does
    after a new game), wins on that console for that game. A console holds one
    save per game, so FireRed and LeafGreen keep their ids apart:
    {[
      { "tid": 15287, "sid": 51290,
        "consoles": { "console-a": { "leafgreen": { "tid": 1, "sid": 2 } } } }
    ]} *)

type t = {
  tid : int option;  (** Trainer ID, 0..65535. *)
  sid : int option;  (** Secret ID, 0..65535. *)
}
(** Fallback trainer IDs loaded from environment or config file. *)

val none : t
(** Both [tid] and [sid] unset. *)

val max_id : int
(** Maximum valid 16-bit ID ([65535]). *)

val env_var : string -> string
(** [env_var "tid"] is ["GAMEPILOT_FRLG_TID"]. *)

val config_file : string
(** ["trainer_ids.json"]. *)

val consoles_key : string
(** ["consoles"]: the file's object of per-console entries, by console id. *)

val default_game : string
(** ["firered"]: the game {!load} assumes when none is given. *)

val load : ?console_id:string -> ?game:string -> unit -> (t, string) result
(** Reads fallback trainer IDs from environment variables, falling back to
    [trainer_ids.json] inside the FRLG config directory: [console_id]'s entry
    for [game] ([firered] or [leafgreen], default {!default_game}) under
    {!consoles_key} when it has one, else the top-level ids. *)

val record :
  console_id:string ->
  game:string ->
  tid:int ->
  sid:int ->
  (unit, string) result
(** Writes [console_id]'s entry for [game] under {!consoles_key} in
    [trainer_ids.json], keeping the file's other fields, consoles and games. *)
