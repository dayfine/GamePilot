module Choices = Plza_story.New_game_choices
module Args = Pokemon_new_game.New_game_args

type t = Choices.language Args.t

let none = Args.none
let given = Args.given

let over (t : t) (c : Choices.t) =
  {
    Choices.language = Option.value t.language ~default:c.language;
    look = Option.value t.look ~default:c.look;
    name = Option.value t.name ~default:c.name;
  }

let of_run_options = Args.of_run_options ~of_tag:Choices.of_tag

let describe (c : Choices.t) =
  Printf.sprintf "%s, look %d, \"%s\"" (Choices.info c.language).tag c.look
    c.name
