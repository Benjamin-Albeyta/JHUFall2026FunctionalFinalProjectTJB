type datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float

val missing_symb : datum

(** [data] can be used to represent
(i) the list of all possible values of a variable,
(ii) the table column containing all the input values for a variable, or
(iii) a table row containing values for different variables. *)
type data = datum iarray

(** Similar to type [datum], but value can be missing. *)
type datumopt = datum option

(** Similar to type [data], but value can be missing. *)
type dataopt = datumopt iarray

(** Unwrap option type [datum option] to [datum] *)
val datumopt_to_datum : datum option -> datum

module type DATUM = sig
  type t = datum
  val to_string : t -> string
  val compare : t -> t -> int
  val hash : t -> int
  val equal : t -> t -> bool
end

module Datum : (DATUM with type t = datum)

module type DATA = sig
  type d
  type t = d iarray

  val equal : t -> t -> bool
  val compare : t -> t -> int

  (** Given a list [a1;...;ai] and a list of lists [[b1;...;bj]; [c1;...;ck]; ...],
    return the list of their Cartesian products [lb x lla], i.e.,
    [[a1;b1;...;bj]; [a2;b1;...;bj]; ...; [ai;b1;...;bj];
     [a1;c1;...;ck]; [a2;c1;...;ck]; ...; [ai;c1;...;ck]; ...].
    The lists must be non-empty. They could have different lengths. *)
  val cartesian_prod : 'a iarray -> 'a iarray iarray -> 'a iarray iarray

  (** A data table [tb] can be viewed in two ways
    1. A list of [column], where each [column] is itself a list of value, ['a list].
    2. A list of [row], where each [row] is itself a list of value, ['a list].
    Given a data table in the first form, e.g., [column_list],
    [cols_to_rows column_list] returns the same data table in the second form.
    The order is preserved, i.e.,
          [[a1; a2; ...; an] ; [b1; b2; ...; bn] ; ...]
          ==> [[a1; b1; ...; z1] ; [a2; b2; ...; z2] ; ...]
    Example: if [ tb == [[1;2;3]; [4;5;6]] ] then
    [ cols_to_rows tb == [[1;4]; [2;5]; [3;6]] ]. *)
  val cols_to_rows : 'a iarray iarray -> 'a iarray iarray

  (** Let [arr] be an iarray and [mask] be a Boolean [list] of equal length,
  return a new [iarray] with only the elements corresponding to the [true] elements
  in [mask], in that exact order.
  Example: if [arr = [1;2;3;4]] then [iarray_booslice arr [true ; false ; true ; false]]
  gives [1;3] *)
  val booslice : 'a iarray -> bool list -> 'a iarray

  (** Filtering elements of [ls] corresponding to [mask] being true,
  then replace these elements with elements of [sub] *)
  val substitute : bool iarray -> 'a iarray -> 'a iarray -> 'a iarray

  (* val unwrap_opt_2darray : 'a -> ('a option) iarray iarray -> 'a iarray iarray *)

  (** [arange n] return the list [[1; ...; n]] if [n > 0] else return empty list *)
  val arange : int -> int list

  (** Return the iarray of unique values of [arr] *)
  val unique : ('a -> 'a -> int) -> 'a iarray -> 'a iarray

end

module type MAKE_DATA = functor (Datum : DATUM) -> DATA
  with type d = datum and type t = data

module Make_Data : MAKE_DATA

  
(* type t = datum option *)