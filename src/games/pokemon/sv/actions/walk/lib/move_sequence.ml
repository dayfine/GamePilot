let ( let* ) = Result.bind

let rec play_rest ~stop ~on_stop play = function
  | [] -> Ok ()
  | _ :: _ when stop () ->
      on_stop ();
      Ok ()
  | x :: xs ->
      let* () = play x in
      play_rest ~stop ~on_stop play xs

let play ~stop ~on_stop play = function
  | [] -> Ok ()
  | first :: rest ->
      let* () = play first in
      play_rest ~stop ~on_stop play rest
