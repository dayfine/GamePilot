(** The Mail Glitch's item duplication (mg-06, proof B): a port of upstream's
    Programs/Farming/PokemonFRLG_ItemDuplication.cpp, its loop as it is. Start
    state: the bag open on the Items pocket, Retro Mail on the top row, party
    slot 1 holding the item to copy. Each {!round} gives slot 1 the mail, swaps
    it for the held item and leaves the mail editor with PLUS, YES. Unlike the
    C++ it checks the editor's word, the Retro Mail left and the item's count
    before and after (docs/mail-glitch-use.md, section 4). The word check
    matches English Easy Chat words only. *)

val wait_ms : int
(** Every wait of the C++'s loop: 4000. *)

val min_mail : int
(** Retro Mail a round needs on the top row: 2, so one is left. *)

type plan = { item : string; rounds : int; word : string }
(** The item slot 1 holds (a slug), how many rounds, and the word the editor
    must read in field 1. *)

val editor_verdict :
  word:string -> Frlg_text.Line_reading.reading -> string option
(** [None] when field 1 read [word]; else what the editor showed, for the
    failure: a blank field (the record was freed: the glitch is off), ["???"]
    (the member's mail index is 0xFF) or no editor. *)

val counted : plan -> before:int -> after:int -> string option
(** [None] when the count went up by [rounds]; else the failure's detail. *)

val check_editor : frame:string -> word:string -> unit
(** The editor's field 1 read until a candidate (the word, ["???"], blank)
    reads, for up to {!wait_ms}, and that frame kept in the run folder as
    [frame] ({!Effects.save_run_frame}); anything but the word fails as
    [mail_glitch_not_active] ({!editor_verdict}). *)

val round : frame:string -> word:string -> unit
(** One round of the C++'s loop, from the bag with the cursor on Retro Mail at
    the top; the editor's frame is kept as [frame]. Fails as [no_mail_arrow],
    [no_held_item], [no_item_message], [no_switch_question],
    [mail_glitch_not_active] (the editor's word) or [no_mail_confirmation]. *)

val run : log:(string -> unit) -> plan -> unit
(** From the overworld: Retro Mail checked on the Items pocket's top, the item
    counted, the rounds (editors kept as [proof-a-round<i>.png]), the count
    again ([proof-b.png]). Fails as {!round}, or [retro_mail_not_on_top],
    [retro_mail_low], [count_not_read] or [duplication_failed]. *)
