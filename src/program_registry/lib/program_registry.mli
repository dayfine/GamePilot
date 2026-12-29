(** The programs GamePilot can run, as PA/CC's program list has them: each under
    its game and a group path, with a name, a one-line description and a doc
    page (the fork's [ProgramDescriptor] in
    SerialPrograms/Source/CommonFramework/Panels/PanelDescriptor.h). Unlike the
    fork, nothing registers itself at start-up: {!all} is a plain list. What a
    program needs of the save is not declared here but derived from its
    checkpoint plans. *)

module Console_state = Console_state
(** Console screen states for static sequence-handoff checks. *)

type backend = Mgba | Switch

(** Where the game picture sits in a Switch capture: the daemon's [--viewport]
    (daemon/src/viewport.h). [Nso_gba]: a GBA game in the Switch's GBA app
    (FRLG); [Native]: a full-screen Switch game, the whole frame. *)
type viewport = Nso_gba | Native

(** The rules a program's checkpoint plans are written over, which pick the
    engine and series library that load and run them (bin's
    Checkpoint_families). *)
type rules =
  | Sv_story
  | Swsh_story
  | Pokemon_grid
  | Plza_story
  | Pokemon_home
  | Pokemon_home_dex_sync_sv
  | Pokemon_home_team_check_sv
      (** Pokémon HOME's check of the SV team in a box row
          (Sv_home_team_check_series). *)
  | Sv_dex_rewards
  | Plza_gifts
  | Switch_delete_save
      (** Switch System Settings delete-save plan (Switch_delete_save_series).
      *)
  | Bdsp_underground
  | Bdsp_static_rng
  | Bdsp_battle_catch
  | Bdsp_story
      (** BDSP AutoStory: Pokémon grid plans, no console runner yet. *)
  | Octopath0  (** Octopath Traveler 0's programs: no plans or runner yet. *)

(** Shared program grouping across games, shown by [gamepilot programs] and
    recorded in [run.json]. *)
type category =
  | Testing  (** Proofs of concept and bring-up harnesses. *)
  | Story  (** Story progression checkpoints. *)
  | Glitch_setup  (** Glitch activation, ACE setup, and ACE execution. *)
  | Farming  (** Repeatable supply, item, or training loops. *)
  | Dex_collection  (** Pokédex completion catches. *)
  | Shiny_hunting  (** RNG manipulation and shiny hunts. *)
  | Gifts  (** Mystery Gift claiming. *)
  | Storage  (** Pokémon HOME box transfers. *)
  | System  (** Nintendo Switch system utilities. *)

type switch = {
  title : string;  (** As the ctl usage names it: ["FireRed"]. *)
  home_tile : Switch.Home_screen.tile_color;
  lab_panel : string;  (** ["PokemonFRLG:AutoStory"]. *)
  game_tiles : (string * Switch.Home_screen.tile_color) list;
      (** Another title's tile, by [--options game=...]: [leafgreen]'s. *)
}
(** A game on the lab's Switch: the title the HOME steps (park, resume,
    close-game, start-game, delete-save) go back to and look for by its tile's
    colour, and the lab app's program panel whose console setup has the
    controller board and capture card it runs with ([gamepilot switch-devices]).
*)

type game = {
  game_id : string;  (** ["frlg"], as plans and the games/ folder name it. *)
  game_name : string;
  delete_save_icons : (string * string) list;
      (** Its Switch titles' icons on their "Delete Save Data for <user>" page
          (Switch.Delete_save), each a repo path, by the key
          [gamepilot ctl delete-save] takes: [firered] for FRLG. *)
  switch : switch option;
      (** [None] while none of its HOME tiles was measured. *)
}

(** How many consoles a program drives concurrently. *)
type console_spec =
  | Single  (** Standard single-console program. *)
  | Multi of {
      min_consoles : int;  (** Minimum number of consoles required. *)
      max_consoles : int;  (** Maximum number of consoles supported. *)
      roles : string list;  (** Ordered role labels for each console slot. *)
    }  (** Multi-console program driving multiple consoles together. *)

type t = {
  id : string;  (** [<game>.<program>]: ["frlg.mail_glitch"]. *)
  game : game;
  name : string;  (** Display name. *)
  category : category;  (** Shared group this program is listed under. *)
  description : string;  (** One line. *)
  doc : string;  (** Its page, from the repo root. *)
  checkpoints : string option;
      (** Its checkpoint plans' folder from the repo root; [None] for a one-shot
          program ([gamepilot run]). *)
  backends : backend list;
  viewport : viewport;
      (** The Switch's game picture, which every daemon of its runs takes. *)
  rules : rules;  (** What its plans are written over. *)
  options : Run_options.declared list;
      (** The keys its runs take in [gamepilot run --options KEY=VALUE], each
          with the values it takes and a line of what it chooses; [[]]: none.
          [gamepilot programs] and its guide page's [options] block list them.
      *)
  console_states :
    first_checkpoint:string option -> Run_options.t -> Console_state.endpoints;
      (** Entry and exit console states for static sequence-handoff checks. *)
  consoles : console_spec;
      (** Whether this program drives one console or several together. *)
}

val games : game list
(** Every game with a program or a Switch title GamePilot knows, PLZA (no
    program yet) first, as [gamepilot ctl delete-save] lists their keys. *)

val lab_game : string option -> (game * switch, string) result
(** The game the lab's console runs, by its id; with none, the one game that has
    Switch HOME data. An unknown id, a game without it, or (no id) not exactly
    one such game is an error naming the ids to pick from. *)

val lab_game_named : unit -> string option
(** $GAMEPILOT_LAB_GAME (unset or empty: none). *)

val lab_game_of_env : unit -> (game * switch, string) result
(** {!lab_game} of {!lab_game_named}. *)

val all : t list
(** By game, then group, then name. *)

val make :
  id:string ->
  game:game ->
  name:string ->
  category:category ->
  description:string ->
  doc:string ->
  ?checkpoints:string ->
  backends:backend list ->
  viewport:viewport ->
  rules:rules ->
  ?options:Run_options.declared list ->
  ?console_states:
    (first_checkpoint:string option -> Run_options.t -> Console_state.endpoints) ->
  ?consoles:console_spec ->
  unit ->
  t
(** Builds a program descriptor with defaults for optional fields
    ([checkpoints = None], [options = []], [console_states = in_game_states],
    [consoles = Single]). Prefer {!make} over record literals so adding future
    optional fields touches one place. *)

val short_id : t -> string
(** The part of {!t.id} after [<game>.] (["mail_glitch"] for
    ["frlg.mail_glitch"]). *)

val find : string -> t option
(** By id, or by the part after the game ([mail_glitch]) when only one program
    has it. *)

val of_plan_dir : string -> t option
(** The program whose checkpoints folder this is: the folder's path (absolute or
    relative, with or without a trailing [/]) ends with the program's. *)

val of_checkpoint : string -> t option
(** The program with a plan for this checkpoint id ([04-grind-farfetchd] is the
    Mail Glitch's), its folder found from the working directory up. *)

val category_name : category -> string
(** Display name of a category, e.g. ["Glitch Setup"], ["Shiny Hunting"]. *)

val backend_name : backend -> string
(** [mgba], [switch]: as [--backend] takes it. *)

val viewport_name : viewport -> string
(** [nso-gba], [native]: as the daemon's [--viewport] takes it. *)

val check_viewport : t option -> string option -> (string option, string) result
(** The daemon's [--viewport] for a run: the program's ({!viewport_name}), or
    the [--viewport] given when no program is known. A given one that differs
    from the program's is an error. [None]: neither, the daemon's default. *)

val check_options :
  t option -> (string * string) list -> (Run_options.t, string) result
(** A run's [--options] pairs ({!Run_options.check}) against the program's
    {!t.options}, before anything runs; with no program (a plan folder no
    program registers) any option is refused. *)

val run_fields : t -> (string * string) list
(** What a run's run.json says of its program: [game], [game_name], [program]
    (the id), [program_name], [group] (the {!category_name}). *)
