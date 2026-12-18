open Data

(** Basic monad operations *)
module type BASIC = sig
  type 'a m
  val bind : 'a m -> ('a -> 'b m) -> 'b m
  val return : 'a -> 'a m
end

(** Result monad *)
module ResultM : BASIC with type 'a m = ('a, string) result

(** The let* operator for the Result monad *)
val ( let* ) :
  ('a, string) result -> ('a -> ('b, string) result) -> ('b, string) result

module Cell : sig
  (** Cell types *)
  (* type datum = Data.datum *)
   (* =
    | IntCell of int
    | StringCell of string
    | BoolCell of bool
    | FloatCell of float *)

  (** A cell can contain a value of any of the four types, or be missing. Same type as in Model *)
  type t = datumopt
  
  (** The type of a column in the table *)
  type kind = Int | Float | Bool | String
  
  (** [is_missing value] Check if a value in a cell is missing when initially brought in from csv *)
  val is_missing : string -> bool

  (** [is_present cell] Check if a cell is present in map or table*)
  val is_present : t -> bool

  (** [kind_to_string kind] Convert a column kind to a string *)
  val kind_to_string : kind -> string

  (** [kind_of_value value] Infer the kind of a value for a column type*)
  val kind_of_value : string -> kind

  (** [infer_kind header values] Infer the kind of a column based on the first non-missing value *)
  val infer_kind : string -> string list -> (kind, string) result
 
  (** [parse_as kind header values] Parse a column of values as a specific cell kind *)  
  val parse_as : kind -> string -> string list -> (t iarray, string) result
 
  (** [to_string cell] Convert a cell kind to a string representation *)
  val to_string : t -> string

end

(** CSV operations *)
module Csv : sig
  (** [read_columns filename] Read a CSV file and return the headers and columns *)
  val read_columns :
    string -> (string list * string list list, string) result
end

(** Table operations *)
module Table : sig

  (** A table with headers, columns, and column types, record *)
  type t = {
    headers : string iarray;
    columns : Cell.t iarray iarray;
    kinds : Cell.kind iarray;
  }
  (** Get a number or rows from a table *)
  val nrows : t -> int

  (** Get a cell from a table using row and column indices *)
  val cell : t -> int -> int -> Cell.t

  (** Get the rows of a table as an iarray of iarrays *)
  val rows : t -> Cell.t iarray iarray

  (** A map from positions (row, column) to cells *)
  module PosMap : Map.S with type key = int * int

  (** [table_to_pos_map table] Convert a table to a position map *)
  val table_to_pos_map : t -> Cell.t PosMap.t

  (** [missing_cells pos_map] Get the list of positions of missing cells in a position map *)
  val missing_cells : Cell.t PosMap.t -> PosMap.key list

  (** [get_columns f values] Apply a function to each column of a table *)
  val get_columns :
    (int -> 'a -> ('b, string) result) -> 'a list -> ('b list, string) result

  (** [load filename] Load a CSV file and return a table *)
  val load : string -> (t, string) result

  (** [table_to_csv table] Convert a table to a CSV string *)
  val table_to_csv : t -> string

  (** [map_to_csv headers pos_map] Convert a position map to a CSV string.
    Raises [Invalid_argument] if the number of cells in [pos_map] is not a multiple of the number of [headers]. Raises [Not_found] if a position is missing.*)
  val map_to_csv : string iarray -> Cell.t PosMap.t -> string

  (** [save filename table] Save a table to a CSV file *)
  val save : string -> t -> (unit, string) result

  (** [save_csv_string filename csv_string] Save a CSV string to a file *)
  val save_csv_string : string -> string -> (unit, string) result

  (** [table_to_string table] Convert a table to a tuple of headers, columns, and rows as string arrays *)
  val table_to_string :
    t -> string iarray * string iarray iarray * string iarray iarray
 
  (** [extract_table result] Extract a table from a result. Raises [Invalid_argument] if the result is an error *)  
  val extract_table : (t, string) result -> t

  (** [column_types table] Get the column types of a table as a string array *)
  val column_types : t -> string iarray

  (** [complete_rows_table table] Return a new table with only the complete rows (no missing cells).
    Raises [Invalid_argument] if no row is complete. *)
  val complete_rows_table : t -> t

  (* * Get the list of column names of the table
  val columns : t -> string list

  (** Get the list of row indices of the table *)
  val rows : t -> int list

  (** Given a list [l] of column names, returns a new table with only those columns. *)
  val colslice : string list -> t -> t

  (** Given a list [l] of row indices, returns a new table with only those rows. *)
  val rowslice : int list -> t -> t *)

end

(** Grouping operations *)
module Grouping : sig
  (** A map from boolean arrays to values *)
  module BoolArrayMap : Map.S with type key = bool iarray

  (** [present_mask rows] Create a mask indicating which cells are present in the rows *)
  val present_mask : Cell.t iarray iarray -> bool iarray iarray
 
  (** [group_by_key mask] Group rows by their presence mask and return a map from masks to row indices *)  
  val group_by_key : bool iarray iarray -> int list BoolArrayMap.t

  (** [mapping_of_table table] Create a mapping of the table based on the presence of cells *) 
  val mapping_of_table : Table.t -> int list BoolArrayMap.t

  (** [mapping_of_path path] Create a mapping of the table at the given path based on the presence of cells *) 
  val mapping_of_path : string -> (int list BoolArrayMap.t, string) result
 
end

module Vmap : module type of Map.Make(Mgraph.Vertex)
type datamap = data Vmap.t
type dataopt_map = dataopt Vmap.t

