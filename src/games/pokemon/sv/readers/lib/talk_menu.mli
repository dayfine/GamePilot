(** Reader: the menu a talk opens at the right of the screen, its cursor on the
    top row: the top row yellow and the row below it light grey (1080p). A Poké
    Mart clerk's menu ("I'd like to buy" over "I'd like to sell", English
    Violet) and the Glaseado Gym test staff's menu (挑戰 over 聽說明 and 還是算了,
    Traditional Chinese Scarlet) read the same. GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The top two rows' colours, right of their text. *)

val on_top_row : Effects.measurements -> bool
(** The top row yellow ({!Menu_colors.yellow}) and the row below it light grey
    ({!Menu_colors.light_grey}), both solid. A Yes/No prompt (a Team Star
    bell's) lights a lower row; a Poké Mart list's pay prompt lights these same
    rows ({!Mart_screens.clerk_on_buy} tells it apart). *)
