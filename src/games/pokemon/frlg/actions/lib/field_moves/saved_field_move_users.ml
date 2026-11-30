type t = {
  mutable users : Field_move_users.t;
  keep : (Field_move_users.t -> unit) option;
}

let create ?keep users = { users; keep }

let save t users =
  t.users <- users;
  Option.iter (fun keep -> keep users) t.keep

let users t = t.users
