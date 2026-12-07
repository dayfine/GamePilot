(** A plan's [mash_until_white_triangle]: mash a button until the white triangle
    at the top right shows ({!Sv_readers.White_triangle}, held 250 ms), as
    PokemonSV_AutoStory_Segment_22.cpp's checkpoint 52 runs [pbf_mash_button]
    under [run_until] with its WhiteTriangleWatcher: A into the Levincia gym's
    hide-and-seek (200 s), B after each of its battles (100 s). The mash running
    out first is the fork's OperationFailedException, here a failure the
    checkpoint's retry sees. *)

val run :
  picture:Wire.box ->
  template_png:string ->
  button:Wire.button ->
  limit_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Mash [button] for at most [limit_ms] with the triangle's probe subscribed
    ([template_png]: the bytes of {!Sv_readers.White_triangle.template}); [Ok]
    once the triangle holds, else the cause ["white_triangle"]. *)
