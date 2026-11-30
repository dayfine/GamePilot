(** Mash a button until a visual cue, as the [run_until] around
    [pbf_mash_button] in PokemonSV_AutoStory_Segment_00.cpp. A timeout is an
    error so the checkpoint cannot walk on an unrecognised screen. *)

val mash :
  Wire.button ->
  duration_ms:int ->
  stop:(Effects.measurements -> bool) ->
  (unit, string) result
(** The caller subscribes the prompt's probes and supplies a fresh watcher. *)
