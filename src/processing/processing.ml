exception Invalid_input

open Data

module Data = Make_Data(Datum)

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

  let what_kind (a : datum) : kind =
      match a with
      | IntCell x -> Int
      | FloatCell x -> Float
      | BoolCell x -> Bool
      | StringCell x -> String

  let what_kind_opt (a : t) : kind =
    match a with
    | None -> invalid_arg ("Cell.what_kind_opt")
    | Some b -> what_kind b
  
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

let iarray_unique (compare : 'a -> 'a -> int) (arr : 'a iarray) : 'a iarray =
  Data.unique compare arr

module Table = struct

  type col = string [@@deriving eq, ord]

  type 'a t = {
    values : 'a iarray iarray ;
    col_ids : string iarray ;
    row_ids : string iarray ;
    kinds : Cell.kind iarray ;
  }

  let empty : 'a t =
    let iarray_empty = Iarray.of_list []
    in
      { values = Iarray.of_list [iarray_empty]
      ; col_ids = iarray_empty
      ; row_ids = iarray_empty
      ; kinds = iarray_empty }

  let is_empty (df : 'a t) : bool =
    if Iarray.length df.values == 0 then true else false

  let values (df : 'a t) : 'a iarray iarray = df.values

  let is_normal (df : 'a t) : bool =
    let lengths = Iarray.map (fun c -> Iarray.length c) df.values in
    let check_header = (Iarray.length df.col_ids) == (Iarray.length df.values)
    and check_col_length =
      if (Iarray.fold_left (+) 0 lengths) == 0 then
        true (* either no column, or columns all have zero length *)
      else
        let reference = Iarray.get lengths 0 in 
        Iarray.for_all (fun len -> len == reference) lengths
    in check_header && check_col_length

  (* Transpose columns or rows in iarray *)
  let transpose_grid (cols : 'a iarray iarray) : 'a iarray iarray =
    let nrows = Iarray.get cols 0 |> Iarray.length
    in
    Iarray.init nrows (fun i -> Iarray.map (fun col -> Iarray.get col i) cols)

  let ncols (df : 'a t) : int = Iarray.length df.values

  let nrows (df : 'a t) : int = 
    if (Iarray.length df.values) == 0 then 0 else Iarray.get df.values 0 |> Iarray.length
  
  let index_of_col (df : 'a t) (c : col) : int =
    let int_opt = Iarray.find_index (fun name -> String.equal name c) df.col_ids in
    match int_opt with
    | None -> raise Not_found
    | Some i -> i

  let index_of_row (df : 'a t) (r : string) : int =
    let int_opt = Iarray.find_index (fun name -> String.equal name r) df.row_ids in
    match int_opt with
    | None -> raise Not_found
    | Some i -> i

  let get_col (df : 'a t) (c : col) : 'a iarray =
    try Iarray.get df.values (index_of_col df c) with Not_found -> Iarray.of_list []

  let get_row (df : 'a t) (r : string) : 'a iarray =
    try Iarray.get (transpose_grid df.values) (index_of_row df r)
    with Not_found -> Iarray.of_list []

  let find (df : 'a t) (r : int) (c : col) : 'a =
    Iarray.get (Iarray.get df.values (index_of_col df c)) r

  (* Convert columns to rows in iarray *)
  let rows (t : 'a t) : 'a iarray iarray = 
    let nrows = nrows t in
    Iarray.init nrows (fun i -> Iarray.map (fun col -> Iarray.get col i) t.values)

  (** Map keyed by (row index, column index) *)
  module PosMap = Map.Make (struct
    type t = int * int
    let compare = compare
  end)

  (* Convert a table to a position map *)
  let table_to_pos_map (t : 'a t) : 'a PosMap.t =
    Seq.fold_left
      (fun acc (j, col) ->
        Seq.fold_left
          (fun acc (i, cell) -> PosMap.add (i, j) cell acc)
          acc (Iarray.to_seqi col)) 
    PosMap.empty (Iarray.to_seqi t.values)

  (* Find all positions in the map that have missing cells *)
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
  
  (** Load table of typed headers, columns, and rows *)
  let load (path : string) : (Cell.t) t ResultM.m =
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
    let row_ids = Iarray.get columns 0 |> Iarray.length |> Data.arange |> Iarray.of_list
                  |> Iarray.map (fun id -> string_of_int id)
    in ResultM.return {
      values = columns ;
      col_ids = Iarray.of_list names;
      row_ids = row_ids;
      kinds = Iarray.of_list kinds
    }

  (** Convert table to CSV string *)
  let table_to_csv (t : Cell.t t) : string = 
    let header_line =
      String.concat ","
        (Iarray.to_list t.col_ids) 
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
  let map_to_csv (headers : string iarray) (m : 'a PosMap.t) : string = 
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
  
  let save (path : string) (t : Cell.t t) : unit ResultM.m =
    save_csv_string path (table_to_csv t ^ "\n")


  (** Convert table to a string representation *)
  let table_to_string (t : Cell.t t) : (string iarray * string iarray iarray * string iarray iarray) = 
     ( t.col_ids,
      Iarray.map (Iarray.map Cell.to_string) t.values,
      Iarray.map (Iarray.map Cell.to_string) (rows t))
  
  (** Extract table from result *)
  let extract_table (result_table : 'a t ResultM.m) : 'a t =
    match result_table with
    | Ok t -> t
    | Error e -> invalid_arg ("Table.extract_table: " ^ e)

  (** Get the types of the columns in the table *)
  let column_types (t : Cell.t t) : string iarray = Iarray.map Cell.kind_to_string t.kinds

  (** [transpose df] tranposes the table
    |    | X1  | X2  |  A  |  B  |         |    |  1  |  2  |  3  |  4  |
    |----|-----|-----|-----|-----|         |----|-----|-----|-----|-----|
    | 1  | "a" | "e" | "i" | "m" |         | X1 | "a" | "b" | "c" | "d" |
    | 2  | "b" | "f" | "j" | "n" |   ==>   | X2 | "e" | "f" | "g" | "h" |
    | 3  | "c" | "g" | "k" | "o" |         | A  | "i" | "j" | "k" | "l" |
    | 4  | "d" | "h" | "l" | "p" |         | B  | "m" | "n" | "o" | "p" |
  *)
  let transpose (df : 'a t) : 'a t =
    let nrows = Iarray.length df.row_ids in
    { values = transpose_grid df.values
    ; col_ids = df.row_ids
    ; row_ids = df.col_ids
    ; kinds = Iarray.init nrows (fun _ -> Cell.String) (* Placeholder for kinds, as they may not be meaningful after transposition *)
    }
    (* ; kinds = df.kinds } *)

  let map (f : 'a -> 'b) (df : 'a t) : 'b t =
    let f_values = Iarray.map (fun cvec -> Iarray.map (fun x -> f x) cvec) df.values
    in {df with values = f_values}

  let map_col (f : 'a iarray -> 'b iarray) (df : 'a t) : 'b t =
    let f_values = Iarray.map (fun cvec -> f cvec ) df.values
    in {df with values = f_values}

  let map_row (f : 'a iarray -> 'b iarray) (df : 'a t) : 'b t =
    { (df |> transpose |> map_col f |> transpose) with kinds = df.kinds }

  let fold_left_col
    (f : 'acc -> 'a -> 'acc) (accrr : 'acc iarray) (df : 'a t) : 'acc iarray =
    df.values |> Iarray.fold_left (fun acc col -> Iarray.map2 f acc col) accrr

  let fold_down_row
    (f : 'acc -> 'a -> 'acc) (accrr : 'acc iarray) (df : 'a t) : 'acc iarray =
    df.values |> transpose_grid
    |> Iarray.fold_left (fun acc col -> Iarray.map2 f acc col) accrr

  let booslice_col (df : 'a t) (mask : bool list) : 'a t =
    { df with values  = Data.booslice df.values mask ;
              col_ids = Data.booslice df.col_ids mask ;
              kinds   = Data.booslice df.kinds mask }

  let booslice_row (df : 'a t) (mask : bool list) : 'a t =  
    let new_values =
      (df.values |> transpose_grid |> Data.booslice) mask |> transpose_grid
    and new_row_ids = Data.booslice df.row_ids mask
    in
    { df with values = new_values ; row_ids = new_row_ids}

  let slice_col (df : 'a t) (col_ls : col list) : 'a t =
    if List.exists (fun c -> not @@ Iarray.mem c df.col_ids) col_ls then
      invalid_arg ("Table.slice_col: a slicing column is not in data table")
    else
      let selected_cols =
        List.fold_left (
          fun acc col -> 
            let next_col = Iarray.of_list [get_col df col]
            in Iarray.append acc next_col
          ) 
        (Iarray.of_list []) col_ls
      and selected_kinds =
        List.map (fun col -> Iarray.get df.kinds (index_of_col df col)) col_ls
        |> Iarray.of_list
      in
      { df with values  = selected_cols ; col_ids = Iarray.of_list col_ls
      ; kinds = selected_kinds }

  let slice_row (df : 'a t) (row_ls : string list) : 'a t =
    if List.exists (fun r -> not @@ Iarray.mem r df.row_ids) row_ls then
      invalid_arg ("Table.slice_row: a slicing row is not in data table")
    else
      let selected_rows =
        List.fold_left (
          fun acc row -> 
            let next_row = Iarray.of_list [get_row df row]
            in Iarray.append acc next_row
          ) 
        (Iarray.of_list []) row_ls
      in
      { df with values  = transpose_grid selected_rows ; row_ids = Iarray.of_list row_ls }
 
  let sort_col (df : 'a t) : 'a t =
    let sorted_col_ids = Iarray.sort compare_col df.col_ids in
    slice_col df (Iarray.to_list sorted_col_ids)

  let sort_row (df : 'a t) : 'a t =
    let sorted_row_ids = Iarray.sort String.compare df.row_ids in
    slice_row df (Iarray.to_list sorted_row_ids)
  
  let unwrap_missing (df : Cell.t t) : datum t =
    let forall_no_missing =
      map Cell.is_present df |> values |> Iarray.to_list |> Iarray.concat
      |> Iarray.for_all (fun x -> x)
    in
    if forall_no_missing then
      map (fun x -> datumopt_to_datum x) df
    else
      invalid_arg "unwrap_missing: fail! input table has missing value(s)"

  (** Return a table with only the complete rows *)
  let complete_rows_table (table : Cell.t t) : Cell.t t =  
    let mask = 
      rows table
      |> Iarray.map (Iarray.for_all Cell.is_present)
      |> Iarray.to_list
    in
    if not (List.mem true mask) then
      invalid_arg "Table.complete_rows_table: no complete rows in the table";
    { table with 
      values = Iarray.map (fun col -> Data.booslice col mask) table.values;
      row_ids = Data.booslice table.row_ids mask;}

  let add_a_col (c : col) (arr : Cell.t iarray) (df : Cell.t t) : Cell.t t =
    if Iarray.mem c df.col_ids then    (* substitute an existing column *)
      let col_id = index_of_col df c in
      let updated_values =
        Iarray.mapi (fun id vec -> if id == col_id then arr else vec) df.values
      in
      { df with values = updated_values}
    else    (* add a new column *)
      let c_kind =
        let first_non_None_cell = 
          Iarray.find_index (fun x -> match x with None -> false | _ -> true) arr in
        match first_non_None_cell with
        | None -> Cell.String
        | Some x -> Cell.what_kind_opt (Iarray.get arr x)
      in
      let new_values = Iarray.append (Iarray.of_list [arr]) df.values
      and new_col_ids = Iarray.append (Iarray.of_list [c]) df.col_ids
      and new_kinds = Iarray.append (Iarray.of_list [c_kind]) df.kinds
      in
      { df with values = new_values ; col_ids = new_col_ids ; kinds = new_kinds}

  let subtitute_a_col (c : col) (mask : bool iarray) (arr : Cell.t iarray) (df : Cell.t t)
      : Cell.t t =
      if not @@ Iarray.mem c df.col_ids then df else
      let col_c = get_col df c in
      let n = min (Iarray.length mask) (Iarray.length arr) |> min (Iarray.length col_c) in
      let tail_col_c = Iarray.sub ~pos:n ~len:((Iarray.length col_c) - n) col_c
      and col_c = Iarray.sub ~pos:0 ~len:n col_c   (* Trim col_c, in case it is longer than n *)
      and arr = Iarray.sub ~pos:0 ~len:n arr    (* Trim arr, in case it is longer than n *)
      and mask = Iarray.sub ~pos:0 ~len:n mask   (* Trim mask, in case it is longer than n *)
      in
      let pairs = Iarray.combine col_c arr
      in
      let new_col_c =
        Iarray.map2
          (fun mask_i (col_c_i, arr_i) -> if mask_i then arr_i else col_c_i)
          mask pairs
      in
      add_a_col c (Iarray.append new_col_c tail_col_c) df

  let append (df_1 : 'a t) (df_2 : 'a t) : 'a t =
    let df_1 = slice_col df_1 Iarray.(sort compare_col df_1.col_ids |> to_list)
    and df_2 = slice_col df_2 Iarray.(sort compare_col df_2.col_ids |> to_list)
    in
    if not @@ Iarray.equal equal_col df_1.col_ids df_2.col_ids then
      invalid_arg ("Table.append: two input tables have different set of columns")
    else
      let new_values = Iarray.append (rows df_1) (rows df_2) |> transpose_grid
      in
      {df_1 with values = new_values}

end

module Grouping = struct
  (* Create a map from bool iarrays *)
  module BoolArrayMap = Map.Make (struct
      type t = bool iarray
      let compare = compare
  end)

  (* Return a mask of the same shape as the input, where each element is true if the corresponding cell is present, 
  and false otherwise. *)
  let present_mask (rows : Cell.t iarray iarray) : bool iarray iarray =
    Iarray.map (Iarray.map Cell.is_present) rows  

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
  let mapping_of_table (t : Cell.t Table.t): int list BoolArrayMap.t =
    group_by_key (present_mask (Table.rows t))
  
  (** Create a mapping from a file path *)
  let mapping_of_path (path : string): int list BoolArrayMap.t ResultM.m = 
    let* table = Table.load path in
    ResultM.return (mapping_of_table table)
end


module Vmap = Map.Make(Mgraph.Vertex)
type datamap = data Vmap.t
type dataopt_map = dataopt Vmap.t

let dataoptmap_to_datamap (df : dataopt_map) : datamap =
  Vmap.map (fun ls -> Iarray.map datumopt_to_datum ls) df

module Bridge = struct
  module DAG = Mgraph.Make_DAG(Mgraph.Vertex)
  module UG = Mgraph.Make_UG(Mgraph.Vertex)

let table_to_dataopt_map (t : Cell.t Table.t) : dataopt_map =
  Seq.fold_left 
    (fun acc (i, header) -> Vmap.add header (Iarray.get t.values i) acc) 
    Vmap.empty (Iarray.to_seqi t.col_ids)


  let datamap_to_csv (headers : string iarray) (dm : datamap) : string =
    let cols = Iarray.map 
                (fun header -> 
                  match Vmap.find_opt header dm with
                  | Some col -> col
                  | None -> invalid_arg ("Bridge.datamap_to_csv: no column for " ^ header)) 
                headers 
    in
    let nrows = if Iarray.length cols = 0 then 0 else Iarray.length (Iarray.get cols 0) in
    if Iarray.exists (fun col -> Iarray.length col <> nrows) cols then
      invalid_arg "Bridge.datamap_to_csv: columns have different lengths";
    let header_line = String.concat "," (Iarray.to_list headers) in
    let row_line r : string = 
      String.concat ","
        (Iarray.to_list (Iarray.map (fun col -> Datum.to_string (Iarray.get col r)) cols))
    in
    String.concat "\n" (header_line :: List.init nrows row_line)

  let csvs_to_graph
    (vertex_of_string : string -> Mgraph.vertex) (vertex_path : string) (edge_path : string)
    : (DAG.graph, string) result =
    
    (* Read the first column of the vertex CSV. *)
    let read_vertices (path : string) : (Mgraph.vertex list, string) result =
      match Csv.read_columns path with
      | Error msg -> Error msg
      | Ok (_, vertices :: _) ->
          Ok (
            List.filter_map (fun v ->
              if Cell.is_missing v then
                None
              else
                Some (vertex_of_string v)
            ) vertices
          )
      | Ok _ -> Error "Vertex CSV must contain at least one column"
    in

    (* Read the first two columns of the edge CSV. *)
    let read_edges (path : string) : ((Mgraph.vertex * Mgraph.vertex) list, string) result =
      match Csv.read_columns path with
      | Error msg -> Error msg
      | Ok (_, src :: dst :: _) ->
          Ok (
            List.filter_map (fun (a, b) ->
              if Cell.is_missing a ||
                  Cell.is_missing b then
                None
              else
                Some (vertex_of_string a, vertex_of_string b)
            ) (List.combine src dst)
          )
      | Ok _ -> Error "Edge CSV must contain at least two columns"
    in

    (* Read both files and construct the graph. *)
    match read_vertices vertex_path with
    | Error msg -> Error msg
    | Ok vertices ->
        match read_edges edge_path with
        | Error msg -> Error msg
        | Ok edges ->
            let g = DAG.G.create () in
            (* Add all explicitly listed vertices. *)
            List.iter (DAG.G.add_vertex g) vertices;
            (* Add the directed edges. *)
            List.iter (fun (src, dst) ->
              (* Ensure both endpoints exist. *)
              if not (DAG.G.mem_vertex g src) then
                DAG.G.add_vertex g src;
              if not (DAG.G.mem_vertex g dst) then
                DAG.G.add_vertex g dst;
              DAG.G.add_edge g src dst
            ) edges;
            Ok g
  end
