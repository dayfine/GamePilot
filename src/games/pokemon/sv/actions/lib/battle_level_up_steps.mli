(** {!Pokemon_battle.Level_up}'s game steps for SV after a won battle: evolution
    scenes, a move's Yes/No or "Forget a move" / "Keep current moves" choice,
    and the list to forget from. Ported from PokemonSV_WorldNavigation.cpp,
    whose battles press A and never B (B cancels an evolution); the fork has no
    evolution reader or move-learning steps. The default {!policy} learns no
    move (plans set moves with [remember_moves]): the choice gets "Keep current
    moves", a list shown all the same its last row, the move offered. SV shows
    no stats window, so scenes go to {!party}'s slots in order. *)

type screen = {
  scene : Sv_readers.Evolution_scene.t;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : bool;  (** {!Sv_readers.Yes_no.read} other than [Not_shown]. *)
  choice : Sv_readers.Move_learn_choice.t;
      (** {!Sv_readers.Move_learn_choice.read}. *)
  forget_cursor : int option;
      (** The cursor's row (0 to 4) when {!Sv_readers.Move_list} reads the list
          to forget from. *)
}
(** What the steps read. *)

type timing = {
  ended_ms : int;
      (** How long no scene must show for the scene to have ended, past a frame
          between the backdrop and the flash. *)
  look_ms : int;
      (** The longest a scene, or a declined Yes/No's going, is waited out. *)
  second_prompt_ms : int;
      (** How long a decline watches for a second Yes/No. *)
  cursor_ms : int;
      (** How long the decline waits for the cursor on "Keep current moves". *)
}
(** The steps' waits. *)

val timing : timing
(** The timings above. *)

val party : Pokemon_battle.Level_up.member list
(** Slots 1 to 6, species unknown. *)

val policy : Pokemon_battle.Level_up_policy.t
(** SV's default: every evolution let run, no move learned. *)

val make :
  read_screen:(unit -> screen) ->
  submit:Story_input.submit ->
  now:(unit -> float) ->
  log:(string -> unit) ->
  Pokemon_battle.Level_up.game_steps
(** The steps. [next] reports a question as [Move_prompt], the list to forget
    from as [Forget_list], a scene as [Evolving] and anything else at once as
    [Back]: the caller goes on from there. *)
