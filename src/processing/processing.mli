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

  (** A cell can contain a value of any of the four types, or be missing. Same type as in Model *)
  type t = datumopt
  
  (** The type of a column in the table *)
  type kind = Int | Float | Bool | String

  (** [what_kind x] returns the kind of [x]. *)
  val what_kind : datum -> kind

  (** [what_kind x] returns the kind of [x]. Raise invalid input if x is [None] *)
  val what_kind_opt : t -> kind
  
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

val iarray_unique : ('a -> 'a -> int) -> 'a iarray -> 'a iarray

(**
  - A data table is an indexed 2d array:
    - Indexed by column names
    - Indexed by row names
  - Example: Consider the following table
    |   | X1  | X2  |  A  |  B  |
    |---|-----|-----|-----|-----|
    | 1 | "a" | "e" | "i" | "m" |
    | 2 | "b" | "f" | "j" | "n" |
    | 3 | "c" | "g" | "k" | "o" |
    | 4 | "d" | "h" | "l" | "p" |
    The first column contains the row names {1,2,3,4}, type int in this case.
    The first row contains the column names {X1,X2,A,B}, type string in this case.
  - Table must support the following operations
    - ['a t]: support parametric type.
    - [find df r c]: given row name [r] and column name [c], return the table's value
    at [r, c].
    - [map_col f df]: apply function [f] to the columns of the table.
    - [map_row f df]: apply function [f] to the rows of the table.
    - [map]: apply function to the table element-wise.
    - [fold_col]: fold along columns.
    - [fold_row]: fold along rows.
    - [slice_col]: given a list [lcol] of cols, return a new table with cols are
      the only cols in [lcol], in that exact order. This function could be used to
      permute column's positions.
    - [slice_row]: Similar to [slice_row], but for rows.
  - Under the hood, table's data is represented by a ['a iarray iarray] -- the ['a iarray]
  is the column's data, and the outer iarray is the table as an aggregation of columns.
  Table comes with an iarray for column's names, corresponding to the order of the
  table data's outer iarray.
*)
module Table : sig

  (** type of the column name, e.g., [string] *)
  type col = string [@@deriving eq, ord]

  (** type of the row name, e.g., [int] *)

  (** A table with headers, columns, and column types, record *)
  type 'a t = {
    values : 'a iarray iarray ;
    col_ids : col iarray ;
    row_ids : string iarray ;
    kinds : Cell.kind iarray ;
  }

  val empty : 'a t

  val is_empty : 'a t -> bool

  (** [values df] returns the field [df.values] *)
  val values : 'a t -> 'a iarray iarray

  (** [is_normal df] returns [true] if and only if all are true:
    - the columns of [df] have the same length
    - the length of headers is exactly the number of columns *)
  val is_normal : 'a t -> bool

  (** Tranpose a 2d matrix *)
  val transpose_grid : 'a iarray iarray -> 'a iarray iarray

  (** [ncols df] returns the number or cols from the table [df] *)
  val ncols : 'a t -> int

  (** [nrows df] returns the number or rows from the table [df] *)
  val nrows : 'a t -> int

  (** [normalize df] returns a new table [df'] with columns of [df'] have the same length *)
  
  (** [index_of_col df c] returns the integer index of [c], where 0 is the first column
  and n-1 is the last column. Raise invalid_arg if [c] is not a column name in [df] *)
  val index_of_col : 'a t -> col -> int

  (** [index_of_row df r] returns the integer index of [r], where 0 is the first row
  and n-1 is the last row. Raise invalid_arg if [r] is not a row name in [df] *)
  val index_of_row : 'a t -> string -> int

  (** [get_col df c] returns the ['a iarray] corresponding to column [c] in [df] *)
  val get_col : 'a t -> col -> 'a iarray

  (** [get_row df r] returns the ['a iarray] corresponding to row [r] in [df] *)
  val get_row : 'a t -> string -> 'a iarray

  (** [get df r c] returns the value at row [r] and column [c] of the table [df] *)
  val find : 'a t -> int -> col -> 'a

  (** Get the rows of a table as an iarray of iarrays *)
  val rows : 'a t -> 'a iarray iarray

  (** A map from positions (row, column) to cells *)
  module PosMap : Map.S with type key = int * int

  (** [table_to_pos_map table] Convert a table to a position map *)
  val table_to_pos_map : 'a t -> 'a PosMap.t

  (** [missing_cells pos_map] Get the list of positions of missing cells in a position map *)
  val missing_cells : Cell.t PosMap.t -> PosMap.key list

  (** [get_columns f values] Apply a function to each column of a table *)
  val get_columns :
    (int -> 'a -> ('b, string) result) -> 'a list -> ('b list, string) result

  (** [load filename] Load a CSV file and return a table *)
  val load : string -> (Cell.t t, string) result

  (** [table_to_csv table] Convert a table to a CSV string *)
  val table_to_csv : Cell.t t -> string

  (** [map_to_csv headers pos_map] Convert a position map to a CSV string.
    Raises [Invalid_argument] if the number of cells in [pos_map] is not a multiple of the number of [headers]. Raises [Not_found] if a position is missing.*)
  val map_to_csv : string iarray -> Cell.t PosMap.t -> string

  (** [save filename table] Save a table to a CSV file *)
  val save : string -> Cell.t t -> (unit, string) result

  (** [save_csv_string filename csv_string] Save a CSV string to a file *)
  val save_csv_string : string -> string -> (unit, string) result

  (** [table_to_string table] Convert a table to a tuple of headers, columns, and rows as string arrays *)
  val table_to_string :
    Cell.t t -> string iarray * string iarray iarray * string iarray iarray
 
  (** [extract_table result] Extract a table from a result. Raises [Invalid_argument] if the result is an error *)  
  val extract_table : ('a t, string) result -> 'a t

  (** [column_types table] Get the column types of a table as a string array *)
  val column_types : Cell.t t -> string iarray

  (** [transpose df] tranposes the table
    |    | X1  | X2  |  A  |  B  |         |    |  1  |  2  |  3  |  4  |
    |----|-----|-----|-----|-----|         |----|-----|-----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | X1 | "a" | "b" | "c" | "d" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | X2 | "e" | "f" | "g" | "h" |
    | 3  | "c" | "g" | "k" | "o" |         | A  | "i" | "j" | "k" | "l" |
    | 4  | "d" | "h" | "l" | "p" |         | B  | "m" | "n" | "o" | "p" |
  *)
  val transpose : 'a t -> 'a t

  (** [map f df] apply function [f] to the table element-wise *)
  val map : ('a -> 'b) -> 'a t -> 'b t

  (** [map_col f df] apply function [f] to the columns of the table [df] *)
  val map_col : ('a iarray -> 'b iarray) -> 'a t -> 'b t

  (** [map_row f df] apply function [f] to the rows of the table [df] *)
  val map_row : ('a iarray -> 'b iarray) -> 'a t -> 'b t

  (** [fold_left_col f acc_arr df] fold [df]'s columns from left to right, element-wise.
  This means:
    + Let [row_i] be the [iarray] of [df]'s elements on row i, and [acc_i] be the
    i-th element of [acc_arr].
    + Apply [Iarray.fold_left f acc_i row_i] to get [res_i].
    + Return the array [res_1; ...; res_n]
  This looks like folding the column vector [acc_arr] onto columns of [df],
  from the left.
  *)
  val fold_left_col : ('acc -> 'a -> 'acc) -> 'acc iarray -> 'a t -> 'acc iarray

  (** [fold_down_row f acc_arr df] fold [df]'s rows from the top to bottom, element-wise.
  This means
    - Let [col_i] be the [iarray] of [df]'s elements on col i, and [acc_i] be the
    i-th element of [acc_arr].
    - Apply [Iarray.fold_left f acc_i col_i] to get [res_i].
    - Return the array [res_1; ...; res_n]
  This looks like folding the row vector [acc_arr] onto rows of [df],
  from top to bottom.
  *)
  val fold_down_row : ('acc -> 'a -> 'acc) -> 'acc iarray -> 'a t -> 'acc iarray

  (** Let [mask] be a Boolean [list] with length equal the number of columns in [df],
  [booslice_col df mask] return a new table [df'] only the cols corresponding to the
  [true] element in [mask], in that exact order.
  Example: [booslice_col df [true ; false ; true ; false]] gives
    |    | X1  | X2  |  A  |  B  |         |    | X1  |  A  |
    |----|-----|-----|-----|-----|         |----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | 1  | "a" | "i" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | 2  | "b" | "j" |
    | 3  | "c" | "g" | "k" | "o" |         | 3  | "c" | "k" |
    | 4  | "d" | "h" | "l" | "p" |         | 4  | "d" | "l" |
  *)
  val booslice_col : 'a t -> bool list -> 'a t

  (** Let [mask] be a Boolean [list] with length equal the number of rows in [df],
  [booslice_row df mask] return a new table [df'] only the rows corresponding to the
  [true] element in [mask], in that exact order.
  Example: [booslice_row df [true ; false ; true ; false]] gives
    |    | X1  | X2  |  A  |  B  |         |    | X1  | X2  |  A  |  B  |
    |----|-----|-----|-----|-----|         |----|-----|-----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | 1  | "a" | "e" | "i" | "m" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | 3  | "c" | "g" | "k" | "o" |
    | 3  | "c" | "g" | "k" | "o" |                                       
    | 4  | "d" | "h" | "l" | "p" |                                       
  *)
  val booslice_row : 'a t -> bool list -> 'a t

  (** [slice_col df lcol] return a new table [df'] with cols are the only cols in [lcol],
  in that exact order.  This function could be used to permute column's positions.
  Example: [slice_col df ["B"; "X2"]] gives
    |    | X1  | X2  |  A  |  B  |         |    |  B  | X2  |
    |----|-----|-----|-----|-----|         |----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | 1  | "m" | "e" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | 2  | "n" | "f" |
    | 3  | "c" | "g" | "k" | "o" |         | 3  | "o" | "g" |
    | 4  | "d" | "h" | "l" | "p" |         | 4  | "p" | "h" |
  *)
  val slice_col : 'a t -> col list -> 'a t

  (** [slice_row df lrow] return a new table [df'] with rows are the only rows in [lrow],
  in that exact order.  This function could be used to permute row's positions.
  Example: [slice_row df ["3"; "2"; "4"]] gives
    |    | X1  | X2  |  A  |  B  |         |    | X1  | X2  |  A  |  B  |
    |----|-----|-----|-----|-----|         |----|-----|-----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | 3  | "c" | "g" | "k" | "o" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | 2  | "b" | "f" | "j" | "n" |
    | 3  | "c" | "g" | "k" | "o" |         | 4  | "d" | "h" | "l" | "p" |
    | 4  | "d" | "h" | "l" | "p" |                                       
  *)
  val slice_row : 'a t -> string list -> 'a t

  (** [sort_col df] returns a new [df'] with the columns sorted according to the
  auto-derived compare rule of type [col]. *)
  val sort_col : 'a t -> 'a t

  (** [sort_row df] returns a new [df'] with the rows sorted according to the
  auto-derived compare rule of type [string]. *)
  val sort_row : 'a t -> 'a t

  (** [complete_rows_table table] Return a new table with only the complete rows (no missing cells).
    Raises [Invalid_argument] if no row is complete. *)
  val complete_rows_table : Cell.t t -> Cell.t t

  (** If [df] does not have missing data (complete data),
  [unwrap_missing df] returns a new table with type [datumopt] unwrapped to [datum]. *)
  (** - exn : make an error *)
  (** Deadcode analizer *)
  val unwrap_missing : Cell.t t -> datum t

  (** [add_a_col c arr df] add a new column to df if [c] is not already a column name of
    [df], or substitute the current column corresponding to [c] of [df] with [arr]. *)
  val add_a_col : col -> Cell.t iarray -> Cell.t t -> Cell.t t

  (** [substitute_a_col c mask arr df] replace a column of [df] according to the
  Boolean mask [mask] *)
  val subtitute_a_col : col -> bool iarray -> Cell.t iarray
                            -> Cell.t t -> Cell.t t

  (** [append df df'] returns a new [df] with the same columns as [df] and [df'], but
  rows are the union of rows from [df] and rows from [df'] *)
  val append : 'a t -> 'a t -> 'a t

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
  val mapping_of_table : Cell.t Table.t -> int list BoolArrayMap.t

  (** [mapping_of_path path] Create a mapping of the table at the given path based on the presence of cells *) 
  val mapping_of_path : string -> (int list BoolArrayMap.t, string) result
 
end

module Vmap : module type of Map.Make(Mgraph.Vertex)

(** [datamap] can be used to represent
(i) a statemap -- the map from vertices to the lists of all possible values,
(ii) a data table -- the map from vertices to data columns of those variables. *)
type datamap = data Vmap.t

(** Similar to type [datamap], but value in [data] can be missing. *)
type dataopt_map = dataopt Vmap.t

(** Helper function converting data table of type [dataopt_map] to data table of type
[datamap]. Fail if input table has missing data. *)
val dataoptmap_to_datamap : dataopt_map -> datamap

module Bridge : sig
  module DAG : module type of Mgraph.Make_DAG(Mgraph.Vertex)
  module UG : module type of Mgraph.Make_UG(Mgraph.Vertex)

  (** [table_to_dataopt_map t] Convert a table to a dataopt_map. *)
  val table_to_dataopt_map : Cell.t Table.t -> dataopt_map

  (** [datamap_to_csv headers datamap] Convert a datamap to a CSV string. The columns are written in the order of [headers].
      Raises [Invalid_argument] if a name in [headers] is not in [datamap], or if the columns have different lengths. *)
  val datamap_to_csv : string iarray -> datamap -> string

  (** [csvs_to_graph vertex_of_string vertex_path edge_path] Convert CSV files to a graph *)
  val csvs_to_graph :
    (string -> Mgraph.Vertex.t) ->
    string ->
    string ->
    (DAG.graph, string) result
end
