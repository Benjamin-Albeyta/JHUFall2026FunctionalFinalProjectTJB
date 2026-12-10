(* Basic Module Signature *)
module type BASIC = sig
  type 'a m
  val bind : 'a m -> ('a -> 'b m) -> 'b m
  val return : 'a -> 'a m
end

(* Monad with bind and return for the Result type*)
module ResultM : BASIC with type 'a m = ('a, string) result = struct 
  type 'a m = ('a, string) result
  let bind m f = 
    match m with
    | Error m -> Error m
    | Ok x -> f x 
  let return (x : 'a): ('a, string) result = Ok x
end
let ( let* ) = ResultM.bind

module Cell = struct
  (* Created a type for a cell, 4 different kinds in this type, each with option. 
  This way, either iarray or list can this in as a type even with different kinds.l*)
  type t = 
    | IntCell of int option
    | FloatCell of float option
    | BoolCell of bool option
    | StringCell of string option
  (* If value is missing in a cell, return true *)
  let is_missing s =
    match String.lowercase_ascii (String.trim s) with
    | "" | "na" | "n/a" | "null" -> true
    | _ -> false
  (* For mapping of bool list, check if Cell is None or not, None means False *)
  let is_present = function
    | IntCell None | FloatCell None | BoolCell None | StringCell None -> false
    | _ -> true
  

  (* Passes in two functions: wrap function to wrap with cell type kind and 
  another to convert from string to type opt to immutable array *)
  let parse wrap f col =
    Iarray.of_list (List.map (fun s -> wrap (if is_missing s then None else f s)) col)


  type kind = Int | Float | Bool | String

  let kind_to_string = function
  | Int -> "int" | Float -> "float" | Bool -> "bool" | String -> "string"
  
  (* "20" -> Int, "3.5" -> Float, "true" -> Bool, anything else -> String *)
  let kind_of_value s = 
    if Option.is_some (int_of_string_opt s) then Int
    else if Option.is_some (float_of_string_opt s) then Float
    else if Option.is_some (bool_of_string_opt s) then Bool
    else String

  (* Infer a column's kind from its first non-missing value *)
  let infer_kind name col =
    match List.find_opt (fun s -> not (is_missing s)) col with
    | None -> Error (Printf.sprintf "column %S: all values are missing" name)
    | Some s -> Ok (kind_of_value s)


      
  (* Parse a column as a specific type *)
  let parse_as kind name col = 
    (* Check if any value in the column cannot be parsed as the specified kind *)
    let check_and_parse wrap f = 
      match List.find_opt (fun s -> not (is_missing s) && Option.is_none (f s)) col with
      | Some s -> Error (Printf.sprintf "column %S: value %S cannot be parsed as %s" name s (kind_to_string kind))
      | None -> Ok (parse wrap f col)
    in
    (* Parse the column as the specified kind *)
    match kind with
    | Int -> check_and_parse (fun v -> IntCell v) int_of_string_opt
    | Float -> check_and_parse (fun v -> FloatCell v) float_of_string_opt
    | Bool -> check_and_parse (fun v -> BoolCell v) bool_of_string_opt
    | String -> check_and_parse (fun v -> StringCell v) (fun s -> Some s)

  (* in Cell to _string*)
  let to_string = function
    | IntCell (Some n) -> string_of_int n
    | FloatCell (Some f) -> string_of_float f
    | BoolCell (Some b) -> string_of_bool b
    | StringCell (Some s) -> s
    | IntCell None | FloatCell None | BoolCell None | StringCell None -> ""
end

module Csv = struct
    (* Split the line of csv file with 'c' *)
  let split line = List.map String.trim (String.split_on_char ',' line)
  (* Collect columns called from read_columns. 
  Raises error when the items sepratated by comma in a row 
  doesn't match with the number of columns*)
  let rec collect_columns ic ncols lineno cols =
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
  (* Raises when the CSV is empty, read columns by calling collect_columns, first element is headers, second element is for columns *)
  let read_columns path =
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
    columns : Cell.t iarray iarray;
    rows : Cell.t iarray iarray;
    kinds : Cell.kind iarray;
  }

  (* Map keyed by (row index, column index) *)
  module PosMap = Map.Make (struct
    type t = int * int
    let compare = compare
  end)

  let table_to_pos_map (t : t) =
    Seq.fold_left
      (fun acc (i, row) ->
        Seq.fold_left
          (fun acc (j, cell) -> PosMap.add (i, j) cell acc)
          acc (Iarray.to_seqi row)) 
    PosMap.empty (Iarray.to_seqi t.rows)

  let missing_cells m = 
    PosMap.filter (fun _ cell -> not (Cell.is_present cell)) m 
    |> PosMap.bindings
    |> List.map fst
  
  (* Apply a numbered step to each column, stopping at the first error *)
  let get_columns f cols=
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
  
  (* Transpose columns in iarray *)
  let rows_of_columns cols =
    let nrows = 
      if Iarray.length cols = 0 
        then 0
      else Iarray.length (Iarray.get cols 0) 
    in
    Iarray.init nrows 
      (fun i -> Iarray.map 
        (fun col -> Iarray.get col i) cols)

  (* Load table of typed headers, columns, and rows *)
  let load path = 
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
                    columns; rows = rows_of_columns columns}

  (* Convert table to CSV string *)
  let table_to_csv (t : t) = 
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
        t.rows)
    in
    String.concat "\n" (header_line :: row_lines)
  
  let map_to_csv (headers : string iarray) (m : Cell.t PosMap.t) = 
    let ncols = Iarray.length headers in
    let nrows = if ncols = 0 then 0 else PosMap.cardinal m / ncols in
    let header_line = String.concat "," (Iarray.to_list headers) in
    let row_line r = 
      String.concat ","
        (List.init ncols (fun c -> Cell.to_string (PosMap.find (r, c) m)))
    in
    let row_lines = List.init nrows row_line in
    String.concat "\n" (header_line :: row_lines)



  (* Save table to a CSV file *)
  let save (path : string) (t : t) =
    let csv_string = table_to_csv t ^ "\n" in
    try
      Out_channel.with_open_text path (fun oc ->
        Out_channel.output_string oc csv_string;
        Ok ())
    with Sys_error msg -> Error msg

  let save_csv_string (path : string) (csv_string : string) =
    try
      Out_channel.with_open_text path (fun oc ->
        Out_channel.output_string oc csv_string;
        Ok ())
    with Sys_error msg -> Error msg

  (* Convert table to a string representation *)
  let table_to_string (t : t) = 
     ( t.headers,
      Iarray.map (Iarray.map Cell.to_string) t.columns,
      Iarray.map (Iarray.map Cell.to_string) t.rows )
  
  (* Extract table from result *)
  let extract_table result_table =
    match result_table with
    | Ok t -> t
    | Error e -> failwith e

  (* Get the types of the columns in the table *)
  let column_types (t : t) = Iarray.map Cell.kind_to_string t.kinds

  let complete_rows_table table =  
    let rows = 
      table.rows
      |> Iarray.to_list
      |> List.filter (Iarray.for_all Cell.is_present) 
      |> Iarray.of_list
    in
    {table with rows; columns = rows_of_columns rows}
 

end

module Grouping = struct
  (* Create a map from bool iarrays *)
  module BoolArrayMap = Map.Make (struct
      type t = bool iarray
      let compare = compare
  end)

  (* Return a mask of the same shape as the input, where each element is true if the corresponding cell is present, 
  and false otherwise. *)
  let present_mask rows = Iarray.map (Iarray.map Cell.is_present) rows  

  (* Group rows by a key *)
  let group_by_key keys = 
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

  (* let of_table (t : Table.t) = group_by_key (present_mask t.rows) *)
  (* let mapping_of_table (t : Table.t) = BoolArrayMap.bindings (group_by_key (present_mask t.rows)) *)
  (* Group rows by a key *)
  let mapping_of_table (t : Table.t) = group_by_key (present_mask t.rows)
  (* Create a mapping from a file path *)
  let mapping_of_path path = 
    let* table = Table.load path in
    ResultM.return (mapping_of_table table)
end