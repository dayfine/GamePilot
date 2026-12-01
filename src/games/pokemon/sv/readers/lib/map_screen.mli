(** Reader: the Rotom Phone's map app (console A, English, 2026-11-30, 1080p),
    for the fork's map opened from the overworld
    (Programs/PokemonSV_MenuNavigation.cpp), read as the map and its fixed view
    are there (Inference/Map/PokemonSV_MapDetector.cpp). Three reads:
    - the map: the orange Y exit button at the top right (cut as
      {!exit_template}, searched in x 1500 to 1700, y 110 to 210 with ink red
      180 up, green 90 to 170, blue 90 at most); grey, so unmatched, while a
      place's menu (Fly here, ...) is open;
    - the rotating view: the footer's "Rotate Map" hint ({!rotate_template},
      searched in x 1150 to 1500, y 880 to 960 with ink every channel 0 to 100),
      which the fixed view does not show;
    - the app's first-use tutorial, four cream pages over the map: its footer (x
      1190 to 1480, y 885 to 935) cream (red 210 up, green 200 up, blue 150 to
      235 and 20 under red, stddevs summing to 30 at most). On console A's
      frames, and with their colours shifted as another capture card might show
      them (regen_fixture.sh), the exit scores 0.056 at most on the map and its
      tutorial and 0.336 at least on any other; the hint 0.009 at most in
      rotating view and 0.196 at least on any other; the footer reads at least
      (228, 222, 187), spread 16 at most, on the tutorial, and is cream nowhere
      else. The hint is cut per language: with another language's template a
      rotating map reads as fixed (Scarlet in Traditional Chinese with the
      English hint, 2026-11-30).

    Where it differs: the fork tells the fixed view by an orange north arrow in
    the minimap's corner, which the rotating view's orange arcs share at that
    size; this reads the hint. It also tells the tutorial apart, which the fork
    clears with the A it presses on any rotating map. *)

(** What the map app shows. *)
type t =
  | Not_shown  (** No map: the overworld, a dialog, or a place's menu. *)
  | Tutorial  (** A page of the first-use tutorial; A turns it. *)
  | Rotating  (** The map in rotating view; the right stick's click fixes it. *)
  | Fixed  (** The map in fixed view (north up). *)

val exit_template : string
(** ["src/games/pokemon/sv/assets/map/exit.png"] from the repo root. *)

val rotate_template : language:string -> string
(** ["src/games/pokemon/sv/assets/map/<tag>/rotate-hint.png"], in the game's
    language (its tag, as ["en"]): English's "Rotate Map" and Traditional
    Chinese's 旋轉地圖, each with the right stick's icon before it. *)

val probes :
  picture:Wire.box ->
  exit:Effects.template_hash ->
  rotate:Effects.template_hash ->
  Wire.probe_spec list
(** The two searches and the footer's colour. *)

val read : Effects.measurements -> t
(** What shows: no map unless the exit scores 0.1 or less; then the tutorial
    when the footer is cream, else rotating when the hint scores 0.1 or less,
    else fixed. *)
