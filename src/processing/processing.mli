(* Basic monad operations *)
module type BASIC = sig
  type 'a m
  val bind : 'a m -> ('a -> 'b m) -> 'b m
  val return : 'a -> 'a m
end

(* Result monad *)
module ResultM : BASIC with type 'a m = ('a, string) result

(* The let* operator for the Result monad *)
val ( let* ) :
  ('a, string) result -> ('a -> ('b, string) result) -> ('b, string) result

(* Cell operations *)
module Cell : sig
  type t =
    | IntCell of int option
    | FloatCell of float option
    | BoolCell of bool option
    | StringCell of string option
  
  type kind = Int | Float | Bool | String

  val is_missing : string -> bool
  val is_present : t -> bool
  val kind_to_string : kind -> string
  val kind_of_value : string -> kind
  val infer_kind : string -> string list -> (kind, string) result
  val parse_as : kind -> string -> string list -> (t iarray, string) result
  val to_string : t -> string
end

(* CSV operations *)
module Csv : sig
  val read_columns :
    string -> (string list * string list list, string) result
end

(* Table operations *)
module Table : sig
  type t = {
    headers : string iarray;
    columns : Cell.t iarray iarray;
    rows : Cell.t iarray iarray;
    kinds : Cell.kind iarray;
  }
  module PosMap : Map.S with type key = int * int
  val table_to_pos_map : t -> Cell.t PosMap.t
  val missing_cells : Cell.t PosMap.t -> PosMap.key list

  val get_columns :
    (int -> 'a -> ('b, string) result) -> 'a list -> ('b list, string) result
  val load : string -> (t, string) result
  val table_to_csv : t -> string
  val map_to_csv : string iarray -> Cell.t PosMap.t -> string
  val save : string -> t -> (unit, string) result
  val save_csv_string : string -> string -> (unit, string) result
  val table_to_string :
    t -> string iarray * string iarray iarray * string iarray iarray
  val extract_table : (t, string) result -> t
  val column_types : t -> string iarray
  val complete_rows_table : t -> t
end

(* Grouping operations *)
module Grouping : sig
  module BoolArrayMap : Map.S with type key = bool iarray

  val present_mask : Cell.t iarray iarray -> bool iarray iarray
  val group_by_key : bool iarray iarray -> int list BoolArrayMap.t
  val mapping_of_table : Table.t -> int list BoolArrayMap.t
  val mapping_of_path : string -> (int list BoolArrayMap.t, string) result
end
(* graph csv, adjacency matrix *)