type t = Fade_white | Fade_black | Dialog | Prompt

let name = function
  | Fade_white -> "fade_white"
  | Fade_black -> "fade_black"
  | Dialog -> "dialog"
  | Prompt -> "prompt"

let of_name = function
  | "fade_white" -> Some Fade_white
  | "fade_black" -> Some Fade_black
  | "dialog" -> Some Dialog
  | "prompt" -> Some Prompt
  | _ -> None
