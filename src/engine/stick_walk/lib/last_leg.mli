(** Holds the final direction in slices of up to 250 ms, reading the screen
    after each slice. The caller decides which observations end the walk. The
    slicing and screen clock come from [PokemonLZA_AutoStoryWalks.cpp]. *)

(** The clock policy for the hold. *)
type budget =
  | Command_time  (** Stop once the requested durations reach the budget. *)
  | Command_and_screen_time
      (** Also wait for the read clock to reach the budget while it advances. A
          game with a run speedup may send shorter holds than requested. *)

(** How the sliced hold ended. *)
type 'a verdict =
  | Ended of 'a  (** The screen check returned a verdict. *)
  | Spent of Last_leg_hold.t  (** The time budget ran out. *)

type 'screen game_steps = {
  hold_direction : int -> (unit, Engine_run.Failure.cause) result;
      (** Submit a stick hold and wait for it to finish. *)
  read_screen : unit -> 'screen;  (** Observe the screen after the hold. *)
  read_at_ms : 'screen -> float;  (** Time of the observation, in ms. *)
}
(** What the sliced hold does in the game. *)

val play :
  'screen game_steps ->
  budget:budget ->
  duration_ms:int ->
  check:('screen -> held_ms:int -> 'a option) ->
  ('a verdict, Engine_run.Failure.cause) result
(** Stop on the first check that returns a verdict, on an input failure, or when
    the budget runs out. *)
