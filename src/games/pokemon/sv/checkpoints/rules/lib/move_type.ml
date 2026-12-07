type t =
  | Normal
  | Fire
  | Water
  | Grass
  | Electric
  | Ice
  | Fighting
  | Poison
  | Ground
  | Flying
  | Psychic
  | Bug
  | Rock
  | Ghost
  | Dragon
  | Dark
  | Steel
  | Fairy

let all =
  [
    Normal;
    Fire;
    Water;
    Grass;
    Electric;
    Ice;
    Fighting;
    Poison;
    Ground;
    Flying;
    Psychic;
    Bug;
    Rock;
    Ghost;
    Dragon;
    Dark;
    Steel;
    Fairy;
  ]

let name = function
  | Normal -> "normal"
  | Fire -> "fire"
  | Water -> "water"
  | Grass -> "grass"
  | Electric -> "electric"
  | Ice -> "ice"
  | Fighting -> "fighting"
  | Poison -> "poison"
  | Ground -> "ground"
  | Flying -> "flying"
  | Psychic -> "psychic"
  | Bug -> "bug"
  | Rock -> "rock"
  | Ghost -> "ghost"
  | Dragon -> "dragon"
  | Dark -> "dark"
  | Steel -> "steel"
  | Fairy -> "fairy"

let of_name word = List.find_opt (fun t -> name t = word) all
