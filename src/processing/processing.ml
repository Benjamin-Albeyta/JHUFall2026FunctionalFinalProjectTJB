open Data

(** Basic Module Signature *)
module type BASIC = sig
  type 'a m
  val bind : 'a m -> ('a -> 'b m) -> 'b m
  val return : 'a -> 'a m
end

(** Monad with bind and return for the Result type*)
module ResultM : BASIC with type 'a m = ('a, string) result = struct 
  type 'a m = ('a, string) result
  let bind (m : 'a m) (f : 'a -> 'b m) : 'b m = 
    match m with
    | Error m -> Error m
    | Ok x -> f x 
  let return (x : 'a): ('a, string) result = Ok x
end
let ( let* ) = ResultM.bind



module Cell = struct
  (* A cell can contain a value of any of the four types, or be missing. Same type as in Model*)
  (* include Data *)

  type t = datumopt
  
  type kind = Int | Float | Bool | String

  (** If value is missing in a cell, return true *)
  let is_missing (s : string) : bool =
    match String.lowercase_ascii (String.trim s) with
    | "" | "na" | "n/a" | "null" -> true
    | _ -> false

  (** For mapping of bool list, check if Cell is None or not, None means False *)
  let is_present (c : t) : bool =
    match c with
    | None -> false
    | _ -> true

  let kind_to_string (k : kind) : string = 
    match k with
    | Int -> "int"
    | Float -> "float"
    | Bool -> "bool"
    | String -> "string"  

  
  (** "20" -> Int, "3.5" -> Float, "true" -> Bool, anything else -> String *)
  let kind_of_value (s : string) : kind = 
    if Option.is_some (int_of_string_opt s) then Int
    else if Option.is_some (float_of_string_opt s) then Float
    else if Option.is_some (bool_of_string_opt s) then Bool
    else String

  (** Infer a column's kind from its first non-missing value *)
  let infer_kind (name : string) (col : string list) : (kind, string) result =
    match List.find_opt (fun s -> not (is_missing s)) col with
    | None -> Error (Printf.sprintf "column %S: all values are missing" name)
    | Some s -> Ok (kind_of_value s)
  
  (** Passes in two functions: wrap function to wrap with cell type kind and 
  another to convert from string to type opt to immutable array *)
  let parse (wrap : 'a -> datum option) (f : string -> 'a option) (col : string list) : t iarray =
    Iarray.of_list (List.map (fun s -> if is_missing s then None else Option.bind (f s) wrap) col)

  (** Parse a column as a specific type *)
  let parse_as (kind : kind) (name : string) (col : string list) : (t iarray, string) result = 
    (* Check if any value in the column cannot be parsed as the specified kind *)
    let check_and_parse wrap f : (t iarray, string) result = 
      match List.find_opt (fun s -> not (is_missing s) && Option.is_none (f s)) col with
      | Some s -> Error (Printf.sprintf "column %S: value %S cannot be parsed as %s" name s (kind_to_string kind))
      | None -> Ok (parse wrap f col)
    in
    (* Parse the column as the specified kind *)
    match kind with
    | Int -> check_and_parse (fun i -> Some (IntCell i)) int_of_string_opt
    | Float -> check_and_parse (fun f -> Some (FloatCell f)) float_of_string_opt
    | Bool -> check_and_parse (fun b -> Some (BoolCell b)) bool_of_string_opt
    | String -> check_and_parse (fun s -> Some (StringCell s)) (fun s -> Some s)

  (** Convert a datum option to a string *)
  let to_string (dopt : datum option) : string = 
    match dopt with
    | Some IntCell n -> string_of_int n
    | Some FloatCell f -> string_of_float f
    | Some BoolCell b -> string_of_bool b
    | Some StringCell s -> s
    | None -> ""
end

type grid = Cell.t iarray iarray

module Csv = struct

  (** Split a CSV line on commas and trim each field *)
  let split (line : string) : string list = List.map String.trim (String.split_on_char ',' line)
  
  (** Collect columns called from read_columns. Returns Error when a row's field count differs from the number of columns*)
  let rec collect_columns (ic : In_channel.t) (ncols : int) (lineno : int) (cols : string list list) : (string list list, string) result =
    match In_channel.input_line ic with
    | None -> Ok (List.map List.rev cols)
    | Some "" -> collect_columns ic ncols (lineno + 1) cols
    | Some line ->
      let fields = split line in
      if List.length fields <> ncols then
        Error (Printf.sprintf "line %d: expected %d fields" lineno ncols)
      else
        collect_columns ic ncols (lineno + 1)
          (List.map2 (fun col field -> field :: col) cols fields)

  (** Returns Ok (headers, columns), or Error when the file is empty or cannot be opened *)
  let read_columns (path : string) : (string list * string list list, string) result =
    try
      In_channel.with_open_text path (fun ic ->
        match In_channel.input_line ic with
        | None -> Error "Empty CSV, No Header"
        | Some header ->
          let headers = split header in
          let ncols = List.length headers in
          (* Here, this checks any error from collect_columns *)
          let* cols = 
            (collect_columns ic ncols 2 (List.init ncols (fun _ -> []))) 
            in
            ResultM.return (headers, cols)  
      )
    with 
      Sys_error msg -> Error msg
end

module Table = struct
  type t = {
    headers : string iarray;
    columns : grid;
    kinds : Cell.kind iarray;
  }

  (** Number of rows: the length of any column  *)
  let nrows (t : t) : int = 
    if Iarray.length t.columns = 0 then 0 else Iarray.length (Iarray.get t.columns 0)

  (** Get a cell from the table in row [row] and column [col] *)
  let cell (t : t) (row : int) (col : int) : Cell.t =
    Iarray.get (Iarray.get t.columns col) row

  (** Convert columns to rows in iarray *)
  let rows (t : t) : grid = 
    let nrows = nrows t in
    Iarray.init nrows (fun i -> Iarray.map (fun col -> Iarray.get col i) t.columns)

  (** Map keyed by (row index, column index) *)
  module PosMap = Map.Make (struct
    type t = int * int
    let compare = compare
  end)

  (** Convert a table to a position map *)
  let table_to_pos_map (t : t) : Cell.t PosMap.t =
    Seq.fold_left
      (fun acc (j, col) ->
        Seq.fold_left
          (fun acc (i, cell) -> PosMap.add (i, j) cell acc)
          acc (Iarray.to_seqi col)) 
    PosMap.empty (Iarray.to_seqi t.columns)

  (** Find all positions in the map that have missing cells *)
  let missing_cells (m : Cell.t PosMap.t) : PosMap.key list = 
    PosMap.filter (fun _ cell -> not (Cell.is_present cell)) m 
    |> PosMap.bindings
    |> List.map fst
  
  (** Apply a numbered step to each column, stopping at the first error *)
  let get_columns (f : int -> 'a -> 'b ResultM.m) (cols : 'a list) : 'b list ResultM.m =
    ResultM.bind  
      ((List.fold_left 
        (fun acc col -> 
          let* ys, i = acc in 
          let* y = f i col in 
          ResultM.return (y :: ys, i + 1)
        )
      )
      (ResultM.return ([], 0)) cols)
      (fun (ys, _) -> ResultM.return (List.rev ys))
  
  (** Transpose columns or rows in iarray *)
  let transpose_grid (cols : grid) : grid =
    let nrows = 
      if Iarray.length cols = 0 
        then 0
      else Iarray.length (Iarray.get cols 0) 
    in
    Iarray.init nrows 
      (fun i -> Iarray.map 
        (fun col -> Iarray.get col i) cols)

  (** Load table of typed headers, columns, and rows *)
  let load (path : string) : t ResultM.m =
    (* Check if read_columns return Ok or Error *)
    let* (names, cols) = Csv.read_columns path in
    (* Infer each column's type from its first non-missing value *)
    let* kinds = get_columns (fun i col -> Cell.infer_kind (List.nth names i) col) cols in
    (* Parse each column as the inferred type *)
    let* typed_cols = 
      get_columns (fun _ (kind, (name, col)) -> Cell.parse_as kind name col)
      (List.combine kinds (List.combine names cols)) in
    (* Convert typed columns to immutable array and rows *)
    let columns = Iarray.of_list typed_cols in
    ResultM.return {headers = Iarray.of_list names; kinds = Iarray.of_list kinds; 
                    columns}

  (** Convert table to CSV string *)
  let table_to_csv (t : t) : string = 
    let header_line =
      String.concat ","
        (Iarray.to_list t.headers) 
        in
    (* Create a list of row lines *)
    let row_lines = 
      Iarray.to_list 
        (Iarray.map (fun row -> String.concat "," 
          (Iarray.to_list 
            (Iarray.map Cell.to_string row))) 
        (rows t))
    in
    String.concat "\n" (header_line :: row_lines)
  
  (** Convert a position map to a CSV string *)
  let map_to_csv (headers : string iarray) (m : Cell.t PosMap.t) : string = 
    let ncols = Iarray.length headers in
    if ncols > 0 && PosMap.cardinal m mod ncols <> 0 
      then invalid_arg "Position map does not have a complete set of rows";
    let nrows = if ncols = 0 then 0 else PosMap.cardinal m / ncols in
    let header_line = String.concat "," (Iarray.to_list headers) in
    let row_line r : string = 
      String.concat ","
        (List.init ncols (fun c -> Cell.to_string (PosMap.find (r, c) m)))
    in
    let row_lines = List.init nrows row_line in
    String.concat "\n" (header_line :: row_lines)

  (** Save a CSV string to a file *)
  let save_csv_string (path : string) (csv_string : string) : unit ResultM.m =
    try
      Out_channel.with_open_text path (fun oc ->
        Out_channel.output_string oc csv_string;
        Ok ())
    with Sys_error msg -> Error msg
  
  let save (path : string) (t : t) : unit ResultM.m =
    save_csv_string path (table_to_csv t ^ "\n")


  (** Convert table to a string representation *)
  let table_to_string (t : t) : (string iarray * string iarray iarray * string iarray iarray) = 
     ( t.headers,
      Iarray.map (Iarray.map Cell.to_string) t.columns,
      Iarray.map (Iarray.map Cell.to_string) (rows t))
  
  (** Extract table from result *)
  let extract_table (result_table : t ResultM.m) : t =
    match result_table with
    | Ok t -> t
    | Error e -> invalid_arg ("Table.extract_table: " ^ e)

  (** Get the types of the columns in the table *)
  let column_types (t : t) : string iarray = Iarray.map Cell.kind_to_string t.kinds

  (** Return a table with only the complete rows *)
  let complete_rows_table (table : t) : t =  
    let rows = 
      rows table
      |> Iarray.to_list
      |> List.filter (Iarray.for_all Cell.is_present) 
      |> Iarray.of_list
    in
    if Iarray.length rows = 0 then
      invalid_arg "complete_rows_table: no complete rows in the table";
    {table with columns = transpose_grid rows}
 
end

module Grouping = struct
  (* Create a map from bool iarrays *)
  module BoolArrayMap = Map.Make (struct
      type t = bool iarray
      let compare = compare
  end)

  (* Return a mask of the same shape as the input, where each element is true if the corresponding cell is present, 
  and false otherwise. *)
  let present_mask (rows : grid) : bool iarray iarray = Iarray.map (Iarray.map Cell.is_present) rows  

  (** Group rows by a key *)
  let group_by_key (keys : bool iarray iarray) : int list BoolArrayMap.t = 
    let _, groups = 
      Iarray.fold_left 
        (fun (i, m) key -> 
          match BoolArrayMap.find_opt key m with
          | None -> (i + 1, BoolArrayMap.add key [i] m)
          | Some indices -> (i + 1, BoolArrayMap.add key (i :: indices) m)
        )
      (0, BoolArrayMap.empty)
      keys
    in
    BoolArrayMap.map List.rev groups

  (** Group the rows of a table by their missing pattern *)
  let mapping_of_table (t : Table.t): int list BoolArrayMap.t = group_by_key (present_mask (Table.rows t))
  
  (** Create a mapping from a file path *)
  let mapping_of_path (path : string): int list BoolArrayMap.t ResultM.m = 
    let* table = Table.load path in
    ResultM.return (mapping_of_table table)
end


module Vmap = Map.Make(Mgraph.Vertex)
type datamap = data Vmap.t
type dataopt_map = dataopt Vmap.t