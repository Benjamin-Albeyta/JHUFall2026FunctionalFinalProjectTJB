module type BASIC = sig
  type 'a m
  val bind : 'a m -> ('a -> 'b m) -> 'b m
  val return : 'a -> 'a m
end
(* Basic monad operations *)

module ResultM : BASIC with type 'a m = ('a, string) result
(* Result monad *)


val ( let* ) :
  ('a, string) result -> ('a -> ('b, string) result) -> ('b, string) result
(* The let* operator for the Result monad *)

module Cell : sig
  (* Cell types *)
  type datum =
    | IntCell of int
    | StringCell of string
    | BoolCell of bool
    | FloatCell of float

  type t = datum option
  (* A cell can contain a value of any of the four types, or be missing. Same type as in Model *)

  type kind = Int | Float | Bool | String
  (* The type of a column in the table *)

  val is_missing : string -> bool
  (** [is_missing value] Check if a value in a cell is missing when initially brought in from csv *)

  val is_present : t -> bool
  (** [is_present cell] Check if a cell is present in map or table*)

  val kind_to_string : kind -> string
  (** [kind_to_string kind] Convert a column kind to a string *)

  val kind_of_value : string -> kind
  (** [kind_of_value value] Infer the kind of a value for a column type*)

  val infer_kind : string -> string list -> (kind, string) result
  (** [infer_kind header values] Infer the kind of a column based on the first non-missing value *)

  val parse_as : kind -> string -> string list -> (t iarray, string) result
  (** [parse_as kind header values] Parse a column of values as a specific cell kind *)
  
  val to_string : t -> string
  (** [to_string cell] Convert a cell kind to a string representation *)
end

(* CSV operations *)
module Csv : sig
  val read_columns :
    string -> (string list * string list list, string) result
  (** [read_columns filename] Read a CSV file and return the headers and columns *)
end

(* Table operations *)
module Table : sig
  type t = {
    headers : string iarray;
    columns : Cell.t iarray iarray;
    rows : Cell.t iarray iarray;
    kinds : Cell.kind iarray;
  }
  (* A table with headers, columns, rows, and column types, record *)

  module PosMap : Map.S with type key = int * int
  (* A map from positions (row, column) to cells *)

  val table_to_pos_map : t -> Cell.t PosMap.t
  (** [table_to_pos_map table] Convert a table to a position map *)

  val missing_cells : Cell.t PosMap.t -> PosMap.key list
  (** [missing_cells pos_map] Get the list of positions of missing cells in a position map *)

  val get_columns :
    (int -> 'a -> ('b, string) result) -> 'a list -> ('b list, string) result
  (** [get_columns f values] Apply a function to each column of a table *)
  
  val load : string -> (t, string) result
  (** [load filename] Load a CSV file and return a table *)

  val table_to_csv : t -> string
  (** [table_to_csv table] Convert a table to a CSV string *)

  val map_to_csv : string iarray -> Cell.t PosMap.t -> string
  (** [map_to_csv headers pos_map] Convert a position map to a CSV string *)

  val save : string -> t -> (unit, string) result
  (** [save filename table] Save a table to a CSV file *)

  val save_csv_string : string -> string -> (unit, string) result
  (** [save_csv_string filename csv_string] Save a CSV string to a file *)

  val table_to_string :
    t -> string iarray * string iarray iarray * string iarray iarray
  (** [table_to_string table] Convert a table to a tuple of headers, columns, and rows as string arrays *)
  
  val extract_table : (t, string) result -> t
  (** [extract_table result] Extract a table from a result, raising an error if the result is an error *)
  
    val column_types : t -> string iarray
  (** [column_types table] Get the column types of a table as a string array *)

  val complete_rows_table : t -> t
  (* At least, one row is complete *)
  (** [complete_rows_table table] Return a new table with only the complete rows (no missing cells) *)
end

(* Grouping operations *)
module Grouping : sig
  module BoolArrayMap : Map.S with type key = bool iarray
  (** A map from boolean arrays to values *)

  val present_mask : Cell.t iarray iarray -> bool iarray iarray
  (** [present_mask rows] Create a mask indicating which cells are present in the rows *)
  
  val group_by_key : bool iarray iarray -> int list BoolArrayMap.t
  (** [group_by_key mask] Group rows by their presence mask and return a map from masks to row indices *)
  
  val mapping_of_table : Table.t -> int list BoolArrayMap.t
  (** [mapping_of_table table] Create a mapping of the table based on the presence of cells *)
  
  val mapping_of_path : string -> (int list BoolArrayMap.t, string) result
  (** [mapping_of_path path] Create a mapping of the table at the given path based on the presence of cells *)
end

