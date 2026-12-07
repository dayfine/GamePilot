(** Reader: the moves page of SV's summary (from the party, "Summary", then
    Right once): the page's own icon lit yellow in the tab bar at the top (x 957
    to 969, y 112 to 121), and the four move slots listed with their type icons
    ({!Type_icon}, the slots 80 px apart from y 378). Reads no text: any
    language. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The tab icon and the four slots' type icons. *)

val read : Effects.measurements -> Wire.rgb option list option
(** The four slots' type icon colours ({!Type_icon.read}), top first ([None] for
    an empty slot), when the moves page's tab icon is yellow
    ({!Menu_colors.yellow}); [None] on any other screen, the summary's other
    pages included. *)
