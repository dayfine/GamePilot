(** The last box census of each save ({!Frlg_actions.Box_census}), kept in the
    local FRLG config folder
    ([Repo_io.Repo_files.data_dir "GAMEPILOT_FRLG_CONFIG" "frlg"], [census/]): a
    run may reuse it instead of walking the boxes again while it is fresh. A
    pass whose box changes are all known deposits into named slots updates it
    and keeps it fresh; any other pass marks it out of date
    ({!Census_after_pass}). GamePilot's own. *)

val config_env : string
(** ["GAMEPILOT_FRLG_CONFIG"]: the local FRLG config folder, when set. *)

val ensure_dir : string -> (unit, string) result
(** Makes a folder and its parents when missing. *)

(** Which save a census is of. *)
type save =
  | Console of string  (** The configured console's id: its one save. *)
  | Mgba_state of string  (** An mGBA start state's path. *)

val key : save -> string
(** ["console-<id>"], or ["mgba-<md5 of the path>"]. *)

val store : ?dir:string -> save -> Yojson.Safe.t -> (unit, string) result
(** Keeps a census file ({!Frlg_actions.Census_ledger.to_census_json}) as the
    save's census. *)

val mark_pass : ?dir:string -> save -> (unit, string) result
(** A checkpoint passed on the save: its census is out of date. *)

val fresh : ?dir:string -> save -> string option
(** The save's census file when it was kept after the save's last pass (and, on
    mGBA, after its start state was written); else [None]. *)

val load : string -> (Frlg_actions.Box_census_steps.entry list, string) result
(** A census file's entries. *)

val pending_path : ?dir:string -> save -> string
(** Path for a living-dex batch's in-flight [pending.json] beside the save's
    kept census. *)

val beside : ?dir:string -> save -> string -> string
(** Path of a file kept beside the save's census: [<key><suffix>]. *)

val ensure_folder : ?dir:string -> unit -> (unit, string) result
(** Makes the census folder when it is missing. *)

val changed_since : ?dir:string -> save -> float list
(** What a file kept for the save must be newer than: the save's last pass, and
    on mGBA its start state. *)
