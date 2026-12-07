(** Reader: an A prompt in the middle of the screen (["(A) Talk"],
    ["(A) Climb Up"]): the fork's interact prompt event, a {!Button_detector}
    match of the A button over the box of PokemonLZA_AutoStoryScreenEvents.cpp.
    Whether a text box hides it is {!Story_screen}'s. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probe, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** An A button shows in the box; [false] when the probe is missing. *)

val probes_over :
  picture:Wire.box ->
  assets:Blob_assets.t ->
  id:string ->
  Switch.Native_box.t ->
  Wire.probe_spec list
(** The same A-button probe over another box, named [id]: the battle HUD's
    ["A: Select Move"] hint ({!Battle_hud}). *)

val shown_over : Effects.measurements -> string -> bool
(** An A button shows in the probe [id]'s box. *)
