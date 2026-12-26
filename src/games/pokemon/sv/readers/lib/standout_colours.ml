let red = 1
let pink = 2
let light_violet = 7
let yellow = 8
let orange = 9
let light_blue = 10
let hot_pink = 11
let olive = 12
let wall_paint = 13
let filter = Switch.Find_probe.filter

(* The player's brown hair is hue 10 to 18, V under 110: the yellow starts past
   its hue, the orange over its V. A shaded Girafarig is hue 22 to 27, V 78 and
   more. *)
let vivid =
  [
    filter { min = 0xff137846; max = 0xff1cffff };
    filter { min = 0xff047878; max = 0xff12ffff };
    filter { min = 0xff5f55c8; max = 0xff6dbeff };
    filter { min = 0xffa555c8; max = 0xffb3aaff };
    filter { min = 0xff1d7896; max = 0xff21ffff };
  ]
