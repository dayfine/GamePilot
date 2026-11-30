let max_rows = 8
let left = 160
let bottom_glyph_top = 138
let pitch = 16
let width = 70

let row k : Text_lines.t =
  {
    id = Printf.sprintf "member_menu_name.%d" k;
    left;
    indent = 2;
    glyph_top = bottom_glyph_top - (pitch * k);
    width;
  }

let field_moves =
  [
    "flash";
    "cut";
    "fly";
    "strength";
    "surf";
    "rock-smash";
    "waterfall";
    "teleport";
    "dig";
    "milk-drink";
    "soft-boiled";
    "sweet-scent";
  ]
