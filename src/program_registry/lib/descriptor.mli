(** Types of a game and a registered program descriptor, shared by the per-game
    program lists and {!Program_registry}. *)

(** Where a program can run. *)
type backend =
  | Mgba  (** The mGBA emulator. *)
  | Switch  (** A Nintendo Switch console via capture card and PABotBase2. *)

(** Where the game picture sits in a Switch capture: the daemon's [--viewport]
    (daemon/src/viewport.h). *)
type viewport =
  | Nso_gba  (** A GBA game in the Switch's GBA app (FRLG). *)
  | Native  (** A full-screen Switch game, the whole frame. *)

(** The rules a program's checkpoint plans are written over, which pick the
    library that loads and runs them. *)
type rules =
  | Sv_story  (** SV AutoStory checkpoint series. *)
  | Swsh_story  (** SwSh AutoStory checkpoint series. *)
  | Pokemon_grid
      (** The Pokémon grid rules (Pokemon_engine, the FRLG runner). *)
  | Plza_story  (** PLZA's story rules (Plza_engine, Plza_autostory_series). *)
  | Pokemon_home
      (** Pokémon HOME plans run from the Switch's HOME menu (Plza_engine,
          Plza_bank_home_series). *)
  | Pokemon_home_dex_sync_sv
      (** Pokémon HOME round-trip box sync for Scarlet and Violet (Sv_engine,
          Sv_dex_sync_series). *)
  | Pokemon_home_team_check_sv
      (** Pokémon HOME's check of the SV team in a box row (Sv_engine,
          Sv_home_team_check_series). *)
  | Sv_dex_rewards
      (** SV's Pokédex rewards and Exp. Candies, run from the overworld
          (Sv_engine, Sv_dex_rewards_series). *)
  | Plza_gifts
      (** PLZA's plans run from its main menu's Mystery Gift (Plza_engine,
          Plza_claim_gifts_series). *)
  | Switch_delete_save
      (** Switch System Settings delete-save plan (Switch_delete_save_series).
      *)
  | Bdsp_underground
      (** BDSP's Grand Underground checkpoint series (Bdsp_engine,
          Bdsp_underground_series). *)
  | Bdsp_static_rng
      (** BDSP's static legendary RNG checkpoint series (Bdsp_engine,
          Bdsp_static_rng_series). *)
  | Bdsp_battle_catch
      (** BDSP's standalone wild-battle catcher checkpoint series (Bdsp_engine,
          Bdsp_battle_catch_series). *)
  | Bdsp_story
      (** BDSP AutoStory's plans, over the Pokémon grid rules (Pokemon_engine)
          for game bdsp. Walked on BDSP's maps in tests (Bdsp_overworld); no
          console runner yet. *)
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
      (** Colour bounds of the game's tile on the Switch HOME menu. *)
  lab_panel : string;  (** ["PokemonFRLG:AutoStory"]. *)
  game_tiles : (string * Switch.Home_screen.tile_color) list;
      (** Another title's tile, by the run's [--options game=...] value:
          LeafGreen's for [leafgreen]. *)
}
(** A game on the lab's Switch: the title the HOME steps (park, resume,
    close-game, start-game, delete-save) go back to and look for by its tile's
    colour, and the lab app's program panel whose console setup has the
    controller board and capture card it runs with ([gamepilot switch-devices]).
*)

type game = {
  game_id : string;  (** ["frlg"], as plans and the games/ folder name it. *)
  game_name : string;  (** Full display name of the game. *)
  delete_save_icons : (string * string) list;
      (** Its Switch titles' icons on their "Delete Save Data for <user>" page
          (Switch.Delete_save), each a repo path, by the key
          [gamepilot ctl delete-save] takes: [firered] for FRLG. *)
  switch : switch option;
      (** [None] while none of its HOME tiles was measured. *)
}
(** A game known to GamePilot. *)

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
  game : game;  (** The game this program belongs to. *)
  name : string;  (** Display name. *)
  category : category;  (** Shared group this program is listed under. *)
  description : string;  (** One line. *)
  doc : string;  (** Its page, from the repo root. *)
  checkpoints : string option;
      (** Its checkpoint plans' folder from the repo root; [None] for a one-shot
          program ([gamepilot run]). *)
  backends : backend list;  (** Backends this program supports. *)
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
(** A registered program's descriptor. *)

val in_game_states :
  first_checkpoint:string option -> Run_options.t -> Console_state.endpoints
(** Default console states: starts [In_game] and leaves [In_game]. *)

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

val category_name : category -> string
(** Display name of a category, e.g. ["Glitch Setup"], ["Shiny Hunting"]. *)
