(** SV AutoStory 01.08: rescue Koraidon/Miraidon on the beach, feed Mom's
    Sandwich from Key Items, and navigate Inlet Grotto past the Houndour wave
    and Houndoom cutscene back to the overworld outside the cave exit. Ported
    from PokemonSV_AutoStory_Segment_04.cpp (checkpoint 008, lines 89 to 196).

    Where it differs: selects Mom's Sandwich by the Bag screen's orange header
    and row 2 yellow highlight ({!Sv_readers.Bag_menu}) rather than a red
    gradient arrow template, and flees unexpected wild battles inside the cave
    via {!Sv_readers.Battle_menu} instead of a separate battle watcher. *)

type screen = {
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read}. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  bag : Sv_readers.Bag_menu.t;  (** {!Sv_readers.Bag_menu.read}. *)
  battle_slot : int option;  (** {!Sv_readers.Battle_menu.read}. *)
}
(** What the rescue sequence reads on screen. *)

val nothing : screen
(** Empty screen reading. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Wire.command list -> unit;
  race : Wire.command list -> stop:(screen -> bool) -> bool;
      (** The inputs run until [stop] reads on a frame: [true] when it did. *)
  now : unit -> float;
  log : string -> unit;
}
(** What the rescue sequence reads and does in the game. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Run the beach fall, Mom's Sandwich feed, Inlet Grotto cave navigation, and
    Houndoom escape until the overworld returns outside the cave exit. *)
