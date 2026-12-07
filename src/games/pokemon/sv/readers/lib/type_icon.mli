(** Reader: the type icon beside a move in SV's summary and move lists, a
    rounded square of the type's colour with a white symbol (about 60 px a side
    at 1080p). Its colour is read at its top-left corner, clear of the symbol;
    the symbol spreads the whole icon's colours, which an empty row does not.
    Reads no text: any language. *)

val probes :
  picture:Wire.box -> id:string -> x:int -> y:int -> Wire.probe_spec list
(** The corner's and the whole icon's colours, for an icon whose top-left is at
    ([x], [y]) in a 1080p frame; their ids start with [id]. *)

val read : Effects.measurements -> id:string -> Wire.rgb option
(** The icon's colour (its corner's mean); [None] when no icon shows (the whole
    icon's channel stddevs sum under 45: no symbol). *)

val shows : Sv_rules.Move_type.t -> Wire.rgb -> bool
(** Whether an icon of that colour can be the type's: within 50 (Euclidean, 0 to
    255 a channel) of the type's icon colour (Packages'
    Resources/Pokemon/Types/Gen9 icons). Types whose colours lie closer than
    that are not told apart: Normal and Rock (37), Dark and Ghost (39). *)
