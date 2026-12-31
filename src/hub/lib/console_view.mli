(** Watching a console's live picture from the hub without driving it: the View
    action on a console's card. Nothing here sends input, takes the console's
    claim or opens its serial port. The picture comes from a GamePilot daemon
    already up on the console, else the window of the app outside GamePilot
    holding it ({!Console_occupant}, so its capture card is never opened twice),
    else the free Switch's capture card. A view the hub started lives while the
    page renews it, and is stopped before the console is driven. *)

type facts = {
  console : Console_config.console;
  watch_port : int option;
      (** the watch page of a GamePilot daemon up on the console now *)
  occupant : Console_occupant.t option;
      (** an app outside GamePilot holding it *)
  held : bool;
      (** its claim is held, or a GamePilot run (the hub's, or one started
          outside it) is on it, perhaps still starting or with no watch page *)
}
(** What decides where a console's picture comes from. *)

(** Where the picture comes from. *)
type source =
  | Running of int  (** a GamePilot daemon's watch page, at that port *)
  | Window of Console_occupant.t  (** the outside app's window *)
  | Capture of {
      device : string;  (** the capture card device name or index *)
      fourcc : string option;
          (** optional 4-character pixel format for [--capture-fourcc] *)
    }  (** the capture card, with no controller board *)

val choose : facts -> (source, string) result
(** The source for the facts, in the order above; [Error] for an mGBA console
    with no daemon up (its bridge takes one client, the run's), and for a held
    console whose daemon is not up yet (its capture card is the run's). *)

val daemon_argv :
  daemon:string -> listen:string -> watch_port:int -> source -> string list
(** The view daemon's command line ([daemon] first) for a source the hub starts;
    [[]] for {!Running}, which needs none. *)

val port_of_url : string -> int option
(** The port of a watch page URL: ["http://127.0.0.1:47911/"] is 47911. *)

type view_steps = {
  facts : string -> (facts, string) result;  (** by console ID *)
  free_port : unit -> (int, string) result;
      (** a free TCP port for the view's watch page *)
  start_daemon : console:string -> string list -> (int, string) result;
      (** starts the command line in the background; its pid *)
  stop_daemon : int -> unit;  (** SIGTERM *)
  daemon_alive : int -> bool;  (** reaps it when it has exited *)
  now_ms : unit -> int;
}
(** What viewing reads and starts. *)

type t
(** The consoles being viewed. *)

val default_lease_ms : int
(** 30 s: a view the hub started and nobody renewed this long is stopped. *)

val create : ?lease_ms:int -> daemon:string -> listen:string -> view_steps -> t
(** No console viewed yet; view daemons run [daemon] and bind [listen]. *)

(** What a request asks of a console's view. *)
type action =
  | Start  (** start the console's view, or renew it *)
  | Stop  (** stop it *)

val action_of_path : string -> (string * action) option
(** The console ID and action of [/api/consoles/<id>/view/start] or
    [.../view/stop]. *)

val handle : t -> string -> action -> (Yojson.Safe.t, int * string) result
(** Start (or renew) the console's view, or stop it. The view as JSON:
    [console], [source] (["daemon"], ["window"] or ["capture"]), [watch_port],
    [ours] (the hub started its daemon) and [text]; stop answers [console] and
    [stopped]. [Error]: 404 for no console to view, 500 when no daemon starts.
*)

val release : t -> string -> unit
(** Stops the console's view daemon, if the hub started one: before Take Control
    or a launch, so only the driving daemon reads the capture card. *)

val sweep : t -> unit
(** Stops each view not renewed within the lease, forgets one whose daemon has
    exited, and reaps the daemons it stopped. *)
