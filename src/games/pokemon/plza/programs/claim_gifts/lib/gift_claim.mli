(** Claiming one Mystery Gift, from the main menu back to the main menu
    ({!Mystery_gift}'s presses): an Internet gift found by its name in the
    Internet list, or a code gift by its code typed (already received, with no
    claim, when the game says the code was used before). After the claim the
    gift's card means received, the "received before" info card
    ({!already_received}) already received, and any other screen is unknown, its
    frame kept in the run folder. Then back to the main menu ({!Leave_gifts}).
*)

(** How one claim came out. *)
type claim =
  | Received  (** Its card showed: the gift is the save's (not saved yet). *)
  | Already_received
      (** The game says the save already has it: counted as done. *)
  | Not_received of string
      (** Nothing claimed, or no card after the claim; why. Back on the main
          menu. *)
  | Lost of string
      (** No main menu after the claim or after the way back: the run cannot go
          on to the next gift. *)

val already_received : Effects.measurements -> bool
(** The game's info card after the claim's A, taken for its message that the
    gift was received before ({!Plza_readers.Info_card}: read by its layout, in
    any language). *)

val after_claim_read :
  log:(string -> unit) -> Plza_gift_catalog.Gift_catalog.gift -> claim
(** {!claim}'s second half, after the claim's A: the screen read as above (an
    unknown screen's frame kept and named in the log), then back to the main
    menu ({!Leave_gifts}). The probes must be subscribed
    ({!Mystery_gift.probes}). *)

val claim :
  log:(string -> unit) ->
  picture:Wire.box ->
  assets:Plza_readers.Blob_assets.t ->
  gift_name:string option ->
  Plza_gift_catalog.Gift_catalog.gift ->
  claim
(** One gift claimed as above, from the main menu. [gift_name]: the uploaded
    template of an Internet gift's name in the game's language; an Internet gift
    without one, a code gift without its code and a HOME gift are [Not_received]
    before any press. *)
