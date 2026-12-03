(** The params and result of [core.motion_flow@1] (protocol v1.27): grid
    phase-correlation optical flow between consecutive evaluated frames. All
    displacement fields are normalized to the game picture; the daemon judges
    nothing. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type grid = { cols : int; rows : int }
(** Cell grid over the scaled ROI, each dimension in [1..4]. *)

type params = {
  scale : float;
      (** ROI downscale factor in [0 < scale <= 1], default [0.25] *)
  grid : grid;  (** cell grid, default [{ cols = 2; rows = 2 }] *)
  min_dt_ms : float;
      (** minimum elapsed time in ms before evaluating a new frame ([>= 0],
          default [0.0]) *)
  include_cells : bool;
      (** include row-major per-cell readings in the result, default [false] *)
}
(** Settings for a [core.motion_flow@1] probe. *)

type cell = {
  dx : float;  (** picture-normalized horizontal shift (> 0 right) *)
  dy : float;  (** picture-normalized vertical shift (> 0 down) *)
  response : float;  (** phase-correlation peak response in [0..1] *)
}
(** One grid cell's optical-flow reading, row-major. *)

type t = {
  dx : float;  (** median per-cell horizontal shift (> 0 right) *)
  dy : float;  (** median per-cell vertical shift (> 0 down) *)
  speed : float;  (** median per-cell displacement magnitude *)
  div : float;
      (** radial divergence across grid halves (> 0 expanding, < 0 contracting)
      *)
  response : float;  (** median per-cell correlation peak in [0..1] *)
  coherence : float;  (** directional agreement across cells in [0..1] *)
  dt_ms : float;
      (** elapsed ms since the previous evaluated frame ([0.0] on warm-up) *)
  cells : cell list option;
      (** row-major per-cell readings when [include_cells] is [true] *)
}
(** One [core.motion_flow@1] probe result. *)

val default_params : params
(** Default settings: [scale = 0.25], [grid = { cols = 2; rows = 2 }],
    [min_dt_ms = 0.0], [include_cells = false]. *)

val params :
  ?scale:float ->
  ?grid:grid ->
  ?min_dt_ms:float ->
  ?include_cells:bool ->
  unit ->
  (params, string) result
(** Validates and builds params; returns [Error] when [scale] is outside
    [0 < scale <= 1], [grid] has [cols] or [rows] outside [1..4], or [min_dt_ms]
    is negative or non-finite. *)

val params_of_json : string -> json -> (params, string) result
(** Decodes optional motion-flow settings from a probe object; [what] names it
    in an [Error]. Missing fields take {!default_params}. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** Decodes a [core.motion_flow@1] result object; [what] names it in an [Error].
*)

val to_json : t -> json
(** Encodes a [core.motion_flow@1] result object, [kind] included. *)
