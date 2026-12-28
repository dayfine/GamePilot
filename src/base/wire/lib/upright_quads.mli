(** The params and quads of [core.upright_quads@1] (protocol v1.37): four-sided
    figures with upright sides near a line, each a region at least as pale as
    some level (a pixel's paleness is its darkest channel). Lengths are game
    pixels. The daemon leaves out figures under 5 columns wide or within 2
    columns of the box's sides, counted in the picture as searched. It searches
    in its frame loop: many levels on much of the picture at full size hold the
    frames up. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type point = float * float
(** x and y in the game picture. *)

type params = {
  line : point list;
      (** x ascending: straight between the points, level beyond them *)
  above : float;  (** how far above the line is searched *)
  below : float;  (** and how far below it *)
  first_level : int;  (** the lowest paleness level, 1..255 *)
  level_step : int;  (** from one level to the next *)
  min_height : float;  (** of a region, above 0 *)
  min_fit : float;  (** least {!quad.fit}, 0..1 *)
  scale : float;
      (** the searched picture's size, a share above 0 and at most 1 *)
  over : Blob_find.filter list;
      (** non-empty: asks for the share of these colours over each quad *)
  hsv : bool;  (** [over] is the pixel's (h, s, v), not its (r, g, b) *)
}
(** What a [core.upright_quads@1] probe asks the daemon for. *)

type quad = {
  left : float;  (** the upright sides *)
  right : float;
  top : float * float;  (** y at the left and at the right side *)
  bottom : float * float;  (** the same *)
  level : int;  (** the region's pixels are at least this pale *)
  fit : float;
      (** the region with its holes filled against the quad: pixels in both over
          pixels in either *)
  over : float option;
      (** the share of the params' [over] colours in the quad's own height right
          above it *)
}
(** A figure not cut by the box's sides or the search's bottom, nor by its top
    under the figure's middle; elsewhere the top may cut it where the line
    jumps. *)

type t = quad list
(** The palest level first; one figure can come at several levels. *)

val kind : string
(** ["core.upright_quads@1"]. *)

val params :
  ?over:Blob_find.filter list ->
  ?hsv:bool ->
  line:point list ->
  above:float ->
  below:float ->
  first_level:int ->
  level_step:int ->
  min_height:float ->
  min_fit:float ->
  scale:float ->
  unit ->
  (params, string) result
(** The params, or why the daemon would refuse them: a line with no point or
    whose x does not ascend, a negative [above] or [below], a level or step off
    1..255, a [min_height] or [scale] not above 0, a [min_fit] or [scale] above
    1, or a range of [over] off 0..255. An empty [over] asks for none. *)

val params_of_json : string -> json -> (params, string) result
(** From the probe object, checked; [what] names it in an [Error]. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** A result object's [quads]; [what] names it in an [Error]. *)

val to_json : t -> json
(** The result object, [kind] included. *)
