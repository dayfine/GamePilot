(** Reading typed fields of a JSON object, naming the field in errors.

    Every reader takes [where], the file and the path to the object being read,
    written as a prefix the field name follows: ["Test.json: "] for the top
    level, ["Test.json: warps[2]."] inside a list item. A field that is missing
    or of the wrong type is an [Error] with a message such as
    ["Test.json: warps[2].x is missing."]. A decoder chains the readers with
    [let*] and [let+], reading fields in the order whose first error it should
    report. Readers of grid types are in [Grid_maps.Grid_field]. *)

type obj = (string * Yojson.Safe.t) list
(** A JSON object's fields, in file order. *)

val error : ('a, unit, string, ('b, string) result) format4 -> 'a
(** [Error] with the formatted message, as [error "%s%s is missing." where key].
*)

val ( let* ) : ('a, 'e) result -> ('a -> ('b, 'e) result) -> ('b, 'e) result
(** [Result.bind]: the next read, once this one succeeded. *)

val ( let+ ) : ('a, 'e) result -> ('a -> 'b) -> ('b, 'e) result
(** [Result.map]: the value made from a successful read. *)

val map_list : ('a -> ('b, 'e) result) -> 'a list -> ('b list, 'e) result
(** Each item read in order; the first item's error stops the reading. *)

val mapi_list :
  (int -> 'a -> ('b, 'e) result) -> 'a list -> ('b list, 'e) result
(** {!map_list}, the reader also given the item's index. *)

val iter_list : ('a -> (unit, 'e) result) -> 'a list -> (unit, 'e) result
(** Each item checked in order; the first item's error stops the checking. *)

val map_option : ('a -> ('b, 'e) result) -> 'a option -> ('b option, 'e) result
(** The value read when there is one, [Ok None] otherwise. *)

val item_where : string -> string -> int -> string
(** [item_where where key i] is the prefix for item [i] of list [key]:
    ["<where><key>[<i>]."]. *)

val as_object : string -> Yojson.Safe.t -> (obj, string) result
(** The value's fields; an error if it is not an object ([where] names the value
    itself). *)

val find : string -> obj -> Yojson.Safe.t option
(** The field, or [None] when the object leaves it out. *)

val has : string -> obj -> bool
(** Whether the object has the field. *)

val field : where:string -> string -> obj -> (Yojson.Safe.t, string) result
(** The field; an error if it is missing. *)

val int : where:string -> string -> obj -> (int, string) result
(** The integer field; an error if it is missing or not an integer. *)

val number_value : string -> Yojson.Safe.t -> (float, string) result
(** A finite number, written as an integer or not; [where] names the value
    itself. *)

val number : where:string -> string -> obj -> (float, string) result
(** The field's {!number_value}; an error if it is missing or no such number. *)

val string : where:string -> string -> obj -> (string, string) result
(** The string field; an error if it is missing or not a string. *)

val string_opt : where:string -> string -> obj -> (string option, string) result
(** The string field, or [None] when it is left out. *)

val bool_or :
  where:string -> default:bool -> string -> obj -> (bool, string) result
(** The boolean field, or [default] when it is left out. *)

val list_opt :
  where:string -> string -> obj -> (Yojson.Safe.t list option, string) result
(** The array field, or [None] when it is left out. *)

val object_opt : where:string -> string -> obj -> (obj option, string) result
(** The object field, or [None] when it is left out. *)

val entries :
  where:string ->
  string ->
  obj ->
  ((string * Yojson.Safe.t) list, string) result
(** The fields of the object field [key], or [[]] when it is left out. *)

val records :
  where:string ->
  string ->
  obj ->
  (where:string -> obj -> ('a, string) result) ->
  ('a list, string) result
(** Each object of the array field [key] read by the function, which gets the
    item's prefix; [[]] when the field is left out. The first item that fails is
    the error. *)

val required_records :
  where:string ->
  string ->
  obj ->
  (where:string -> obj -> ('a, string) result) ->
  ('a list, string) result
(** {!records}, but an error if the field is missing. *)

val strings : string -> Yojson.Safe.t -> (string list, string) result
(** An array of strings; [where] names the array itself. *)
