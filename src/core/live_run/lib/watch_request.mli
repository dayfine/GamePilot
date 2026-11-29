(** Requests to a daemon's watch page on this machine (Watch-Page.md), from
    #389's [Watch_request]: [POST /stop?token=...], the page's Stop, which
    releases every button at once and tells the program to end. *)

val post_stop : port:int -> token:string -> (bool, string) result
(** The watch page's Stop: [Ok true] when a program was told, [Ok false] when
    none was connected (the buttons are released either way); [Error] when the
    page did not answer or refused the token. *)
