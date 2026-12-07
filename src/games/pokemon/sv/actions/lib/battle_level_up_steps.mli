(** {!Pokemon_battle.Level_up}'s game steps for what SV shows after a won
    battle, a scripted one ({!Battle_steps}) or a walk's wild one: evolution
    scenes ({!Sv_readers.Evolution_scene}) and the Yes/No of a move to learn.
    {!Pokemon_battle.Level_up} decides; these steps only read and press.

    Ported from PokemonSV_WorldNavigation.cpp, whose battles press A on a dialog
    and B never, which lets an evolution run. Here A is pressed every second in
    a scene, so its messages go by; A does not stop an evolution, B does. Where
    this differs: the fork has no evolution reader, and a policy that cancels
    ({!Pokemon_battle.Level_up_policy.policy}[.evolve] false) gets B held while
    the backdrop before the evolution shows.

    A move to learn is answered by the policy too. SV's default ({!policy})
    learns none: AutoStory turns Skip Move Learning on, and a plan sets its
    moves with [remember_moves]. A decline is B (No), then A (Yes) if a second
    Yes/No follows ("give up on learning?"). Opening the list to forget a move
    is not supported: a rule that learns a move fails the level-up.

    SV shows no stats window, so its scenes go to the party's slots in order
    ({!party}). A Yes/No that follows no scene is first reported as the next
    member's EXP ({!Pokemon_battle.Level_up.Exp}[ None]): SV's EXP lines were in
    the battle, and {!Pokemon_battle.Level_up} gives a question to the member
    whose screens came before it. *)

type screen = {
  scene : Sv_readers.Evolution_scene.t;
  dialog : Sv_readers.Dialog_box.t;
  yes_no : bool;  (** {!Sv_readers.Yes_no.read} other than [Not_shown]. *)
}
(** What the steps read. *)

type timing = {
  ended_ms : int;
      (** How long no scene must show for the scene to have ended: 1.5 s, past a
          frame between the backdrop and the flash. *)
  look_ms : int;
      (** The longest a scene, or a declined Yes/No's going, is waited out: 60
          s. *)
  second_prompt_ms : int;
      (** How long a decline watches for a second Yes/No: 2 s. *)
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
(** The steps. [next] reports a Yes/No over a message as
    {!Pokemon_battle.Level_up.Move_prompt}, a scene
    ({!Sv_readers.Evolution_scene.Before} or [Lit]) as
    {!Pokemon_battle.Level_up.Evolving}, anything else at once as
    {!Pokemon_battle.Level_up.Back}: the caller goes on from there. *)
