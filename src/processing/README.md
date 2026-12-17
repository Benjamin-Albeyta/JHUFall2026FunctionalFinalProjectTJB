# processing

This folder holds three libraries:

- `cell_type` holds only the type of one cell (`datum`, and `t = datum option`). `processing` and `model` both use it, so neither depends on the other.
- `processing` reads a CSV file into a typed table, tells you which cells are missing, and writes tables back to CSV. In the m-DAG model, the values are X and the missing pattern is R. `Processing.Cell` re-exports the types from `cell_type`.
- `bridge` connects CSV files and the model. It builds the model's graph from CSV files (`Bridge.csvs_to_graph`), turns a loaded table into the model's input (`Bridge.table_to_dataopt_map`), and turns the model's data (`Model.M.datamap`) into CSV text (`Bridge.datamap_to_csv`). It is a separate library because it needs both `processing` and `model`, which do not depend on each other. `Model` does no file reading or writing itself.

## 1. CSV format

The first line holds the column names. Each column's type is inferred from its first non-missing value: `int` if it parses as an int, else `float`, else `bool` (`true`/`false`), else `string`. Every value in the column must then parse as that type, and every column needs at least one value.

```csv
name,age,score
Alice,20,85
Bob,NA,92
Charlie,21,78
```

A missing value is an empty field, `NA`, `N/A` or `null`, in any letter case.

All four types in one file (`src-test/data_types.csv`). It also has a blank line and every way of writing a missing value:

```csv
name,age,score,student,gpa
,20,85,true,3.1

Bob,NA,n/a,,null
Charlie,21,78,false,3.2
```

Limits of the reader:

- Lines are split on every comma. Quotes are not understood, so a value cannot contain a comma.
- Blank lines are skipped.
- Only lowercase `true` and `false` are bools. A column starting with `True` is read as `string`.
- A float column must start with a value that has a decimal point. A column starting `4` and later holding `3.25` is an error, because `4` makes it an `int` column.

## 2. Add it to a dune file

```
(library
  (name my_library)
  (modules my_library)
  (libraries processing))
```

Then write `Processing.` before each name, or put `open Processing` at the top of the file. The `model` library in `src/mdag_model/dune` does not list `processing`; it lists `cell_type` for the shared cell type.

To use the bridge as well, list `bridge` too (see section 8).

## 3. Load a file

```ocaml
match Processing.Table.load "data.csv" with
| Error msg -> prerr_endline msg
| Ok t -> (* use t *) ()
```

`Table.load` returns `Error msg` instead of raising, for example when the file does not exist, a column has no values at all, or a later value doesn't match the type inferred from the first one (a column starting `1` and later holding `2.5` is an error).

Problems with outside data (a missing or malformed file) come back as `Error msg`. A call that can never work, such as writing a map with the wrong number of cells, raises `Invalid_argument` instead. The functions that can do this say so below and in `processing.mli`.

The outputs in sections 3 to 7 are exact `utop` output on the `data.csv` above, started from the `Project` folder. With `#use`, leave out the `Processing.` prefix.

```ocaml
# #use "src/processing/processing.ml";;
# let t = Table.load "data.csv" |> Table.extract_table;;
(* utop prints all of t here; its fields are shown one at a time below *)

# t.headers;;
- : string iarray = [|"name"; "age"; "score"|]

# Table.column_types t;;
- : string iarray = [|"string"; "int"; "int"|]

# Table.rows t;;
- : grid =
[|[|Some (Cell.StringCell "Alice"); Some (Cell.IntCell 20);
    Some (Cell.IntCell 85)|];
  [|Some (Cell.StringCell "Bob"); None; Some (Cell.IntCell 92)|];
  [|Some (Cell.StringCell "Charlie"); Some (Cell.IntCell 21);
    Some (Cell.IntCell 78)|]|]
```

A cell is `Some` value, or `None` if the value is missing (Bob's age). A table stores its cells once, in `t.columns`, one array per column. `Table.rows t` builds the same cells as one array per row (it is a copy made on each call), `Table.cell t r c` reads one cell, and `Table.nrows t` is the number of rows. `t.kinds` holds the inferred types.

A file that does not exist:

```ocaml
# Table.load "no_such_file.csv";;
- : Table.t ResultM.m = Error "no_such_file.csv: No such file or directory"
```

Float and bool columns, from `src-test/data_types.csv`:

```ocaml
# let t2 = Table.load "src-test/data_types.csv" |> Table.extract_table;;

# Table.column_types t2;;
- : string iarray = [|"string"; "int"; "int"; "bool"; "float"|]

# Iarray.get (Table.rows t2) 2;;
- : Cell.t iarray =
[|Some (Cell.StringCell "Charlie"); Some (Cell.IntCell 21);
  Some (Cell.IntCell 78); Some (Cell.BoolCell false);
  Some (Cell.FloatCell 3.2)|]

# Iarray.get (Table.rows t2) 1;;
- : Cell.t iarray = [|Some (Cell.StringCell "Bob"); None; None; None; None|]
```

The blank line is skipped, so Bob is row 1. A missing cell is `None` in every column; the column's type is in `t2.kinds`, not in the cell.

## 4. Read a cell (X)

Pick the row first, then the column. Both start at 0, and the header line is not a row.

```ocaml
# let cell r c = Table.cell t r c;;
val cell : int -> int -> Cell.t = <fun>

# cell 0 1;;
- : Cell.t = Some (Cell.IntCell 20)
# cell 1 1;;
- : Cell.t = None
# cell 2 0;;
- : Cell.t = Some (Cell.StringCell "Charlie")
```

To look up many cells by position, `Table.table_to_pos_map` puts every cell in a `Map` keyed by `(row, column)`:

```ocaml
# let m = Table.table_to_pos_map t;;
val m : Cell.t Table.PosMap.t = <abstr>

# Table.PosMap.find (0, 1) m;;
- : Cell.t = Some (Cell.IntCell 20)
# Table.PosMap.find (1, 1) m;;
- : Cell.t = None
# Table.PosMap.find_opt (1, 1) m;;
- : Cell.t option = Some None
# Table.PosMap.find_opt (5, 0) m;;
- : Cell.t option = None
# Table.PosMap.cardinal m;;
- : int = 9
```

Missing cells are in the map too, as `None`, so `cardinal` is always rows × columns. With `find_opt`, a missing cell is `Some None`, and `None` alone means the position is outside the table.

`Table.missing_cells` lists the `(row, column)` of every missing cell, in order:

```ocaml
# Table.missing_cells m;;
- : Table.PosMap.key list = [(1, 1)]
```

Here `(1, 1)` is Bob's age.

To fill a cell, `PosMap.add` the same position with a new cell. It returns a new map and leaves `m` unchanged. `Table.map_to_csv` then turns the map back into CSV text. The map has no column names, so pass them in with `t.headers`:

```ocaml
# let m2 = Table.PosMap.add (1, 1) (Some (Cell.IntCell 22)) m;;
val m2 : Cell.t Table.PosMap.t = <abstr>

# Table.missing_cells m2;;
- : Table.PosMap.key list = []

# print_endline (Table.map_to_csv t.headers m2);;
name,age,score
Alice,20,85
Bob,22,92
Charlie,21,78
- : unit = ()
```

Use a cell of the column's type (`t.kinds`), here `IntCell` for `age`. Cells still missing are written as empty fields, as in `Bob,,92`. `map_to_csv` expects every `(row, column)` to be in the map, as it is for a map from `table_to_pos_map`. It raises `Invalid_argument` if the number of cells is not a multiple of the number of headers, and `Not_found` if the count fits but a `(row, column)` is missing.

To use a column name instead of a number:

```ocaml
# let col_index name = Iarray.find_index (fun h -> h = name) t.headers;;
val col_index : string -> int option = <fun>

# col_index "score";;
- : int option = Some 2
```

A cell is `Some` value of its column's type, or `None` if the value is missing:

```ocaml
type Cell.datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float

type Cell.t = Cell.datum option
```

Both types are defined in `cell_type`, and `Cell.datum` is the same type as `Model.datum`, so the model can use a cell as it is (see section 8).

To get the value out, match on the cell:

```ocaml
# let int_of_cell = function Some (Cell.IntCell v) -> Some v | _ -> None;;
val int_of_cell : Cell.datum option -> int option = <fun>

# int_of_cell (cell 0 1);;
- : int option = Some 20
# int_of_cell (cell 1 1);;
- : int option = None
```

## 5. Missing pattern (R)

`Grouping.present_mask` gives one `bool` per cell: `true` if the value is there, `false` if it is missing.

```ocaml
# Grouping.present_mask (Table.rows t);;
- : bool iarray iarray =
[|[|true; true; true|]; [|true; false; true|]; [|true; true; true|]|]
```

`Grouping.mapping_of_table` groups the row numbers by mask. It is a `Map`, so `bindings`, `find_opt`, `iter` and `fold` all work on it:

```ocaml
# Grouping.BoolArrayMap.bindings (Grouping.mapping_of_table t);;
- : (Grouping.BoolArrayMap.key * int list) list =
[([|true; false; true|], [1]); ([|true; true; true|], [0; 2])]
```

`Grouping.mapping_of_path` does the load and the grouping in one step, and returns `Error msg` if the file cannot be loaded:

```ocaml
# Grouping.mapping_of_path "data.csv" |> Result.map Grouping.BoolArrayMap.bindings;;
- : ((Grouping.BoolArrayMap.key * int list) list, string) result =
Ok [([|true; false; true|], [1]); ([|true; true; true|], [0; 2])]
```

## 6. Complete rows

`Table.complete_rows_table` returns a new table that keeps only the rows with no missing cell. Only `columns` changes (each column loses the dropped rows); `headers` and `kinds` stay the same. This is the data to fit a model on.

```ocaml
# let c = Table.complete_rows_table t;;

# Table.nrows c;;
- : int = 2

# print_endline (Table.table_to_csv c);;
name,age,score
Alice,20,85
Charlie,21,78
- : unit = ()
```

Bob's row is dropped because his age is missing. If no row is complete, `complete_rows_table` raises `Invalid_argument`, because there would be nothing to fit a model on.

## 7. Write a CSV

`Table.table_to_csv` gives the table as CSV text. Missing cells are written as empty fields:

```ocaml
# print_endline (Table.table_to_csv t);;
name,age,score
Alice,20,85
Bob,,92
Charlie,21,78
- : unit = ()
```

`Table.save` writes a table to a file, and `Table.save_csv_string` writes CSV text you already have (from `Table.map_to_csv` or `Bridge.datamap_to_csv`). Both return `Error msg` instead of raising:

```ocaml
# Table.save "out.csv" t;;
- : (unit, string) result = Ok ()

# Table.save "no_such_folder/out.csv" t;;
- : (unit, string) result =
Error "no_such_folder/out.csv: No such file or directory"

# Table.save_csv_string "filled.csv" (Table.map_to_csv t.headers m2);;
- : (unit, string) result = Ok ()
```

`save` ends the file with a newline. `save_csv_string` writes the text exactly as given, so add `^ "\n"` yourself if you want one.

A file written by `save` can be read back with `Table.load`, with one exception: in a one-column table, a missing cell is written as a blank line, and the reader skips blank lines, so that row is lost. A float that is a whole number is written with a trailing dot (`3.0` becomes `3.`), which still loads as a float.

`Table.table_to_string` gives the headers, columns and rows as plain strings, as a tuple:

```ocaml
# let (headers, columns, rows) = Table.table_to_string t;;
val headers : string iarray = [|"name"; "age"; "score"|]
val columns : string iarray iarray =
  [|[|"Alice"; "Bob"; "Charlie"|]; [|"20"; ""; "21"|]; [|"85"; "92"; "78"|]|]
val rows : string iarray iarray =
  [|[|"Alice"; "20"; "85"|]; [|"Bob"; ""; "92"|]; [|"Charlie"; "21"; "78"|]|]
```

## 8. Bridge: CSV and the model

### Load the graph

`Bridge.csvs_to_graph vertex_of_string vertex_path edge_path` builds the model's graph (`Model.M.G.t`) from two CSV files. The first column of the vertex file lists the vertices. Each row of the edge file is `child,parent`: the first column is a vertex and the second is one of its parents, so `X2,X1` means X1 is a parent of X2. The graph stores this as an edge from the child to the parent, which is the reverse of the usual parent-to-child arrow. The model reads the parents of `v` as `G.succ g v` and samples the parents first, so any graph built for the model must follow the same rule. Empty cells (as in `Cell.is_missing`) are skipped, and a vertex that only appears in the edge file is added too. `vertex_of_string` turns each text cell into a vertex; the model's vertices are strings, so pass `(fun s -> s)`:

```ocaml
let g =
  match Bridge.csvs_to_graph (fun s -> s) "verticies_test.csv" "edges_test.csv" with
  | Ok g -> g
  | Error msg -> failwith msg
```

It returns `Error msg` if a file cannot be read or is empty, or if the edge file has fewer than two columns. `src-test/bad_edges_test.csv`, an edge file with only one column, is an example of the last case. The columns of a CSV file always have the same length, and every file with a header has at least one column, so there are no errors for those.

### Save the data

`Bridge.datamap_to_csv headers dm` turns a `Model.M.datamap` (one `datum iarray` of values per vertex) into CSV text. `headers` are the vertex names to write, in column order.

Add `bridge` to the dune file, next to `model` and `processing`:

```
(libraries ounit2 model ocamlgraph processing bridge)
```

Then, as in `src-test/test_model.ml`:

```ocaml
let csv = Bridge.datamap_to_csv (Iarray.of_list ["X1"; "X2"; "X3"]) true_data in
Processing.Table.save_csv_string "example1-true_data.csv" csv
```

The first line of the text is the header names, followed by one line per sample. Every name in `headers` must be a vertex in the datamap, and all those columns must have the same length. Otherwise it raises `Invalid_argument`. The number of rows is the length of the columns.

The file can then be read back with `Table.load`, for example to get the complete rows with `Table.complete_rows_table`.

Going the other way, from a loaded table to the model, needs no conversion of the cells. `Model.datum` is `Processing.Cell.datum` (both are `Cell_type.datum`), and `Model.data` is a `datum iarray`, so each column of `t.columns` is already a `Model.dataopt` (a `datum option iarray`). `Bridge.table_to_dataopt_map t` puts every column in a `Model.M.dataopt_map` under its header name:

```ocaml
let t = Processing.Table.extract_table (Processing.Table.load "example1-missing_data.csv")

let missing_data : Model.M.dataopt_map = Bridge.table_to_dataopt_map t
```

For fitting, use the complete rows, and drop the `option` with `Model.M.dataoptmap_to_datamap`:

```ocaml
let complete_data : Model.M.datamap =
  Bridge.table_to_dataopt_map (Processing.Table.complete_rows_table t)
  |> Model.M.dataoptmap_to_datamap
```

The map has one column for each header of the file. `Model.M.fit_complete_case` looks up every vertex of the graph, so if the graph has the R vertices (the missing-data indicators) and the file does not, add those columns to the map first, as `src-test/test_model.ml` does.

## 9. Tests and coverage

The tests are in `src-test/processing_tests.ml`. They are run together with the model tests by `src-test/tests.ml`, and read CSV files in `src-test`: `data.csv`, `data_types.csv`, and four files that each make `Table.load` fail (`all_missing.csv`, `data_types_bad.csv`, `empty.csv`, `data_bad_shapes.csv`).

From the `Project` folder:

```sh
dune test --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file
bisect-ppx-report html
open _coverage/index.html
```

The summary prints one line per source file; look for `src/processing/processing.ml` and `src/processing/bridge.ml`. The HTML report shows the lines no test reached in red.

Two things to know:

- The name must be `bisect_ppx_ng`. With any other name the tests still pass, but no coverage data is written and the report says `no *.coverage files found`.
- Run the report right after the instrumented test run. A plain `dune test` in between removes the coverage data.

## 10. Everything you will need

| Function | What it does |
| --- | --- |
| `Table.load path` | read and type a CSV: `Ok t` or `Error msg` |
| `Table.extract_table r` | get `t` out of `Ok t`, raise `Invalid_argument` on `Error` (for utop and tests) |
| `Table.rows t` | the cells as one array per row, built from `t.columns` |
| `Table.cell t r c` | the cell in row `r` and column `c` (both start at 0) |
| `Table.nrows t` | the number of rows |
| `Table.column_types t` | the inferred type of each column, as text |
| `Table.complete_rows_table t` | a new table with only the rows that have no missing cell; `Invalid_argument` if there are none |
| `Table.table_to_csv t` | the table as CSV text, missing cells as empty fields |
| `Table.table_to_string t` | `(headers, columns, rows)` with every cell as a string |
| `Table.save path t` | write `t` to a CSV file: `Ok ()` or `Error msg` |
| `Table.save_csv_string path s` | write CSV text `s` to a file: `Ok ()` or `Error msg` |
| `Table.table_to_pos_map t` | every cell in a `Table.PosMap`, keyed by `(row, column)` |
| `Table.missing_cells m` | the `(row, column)` of every missing cell in a `PosMap` |
| `Table.map_to_csv t.headers m` | a `PosMap` back to CSV text, with the given header names; `Invalid_argument` if the cell count does not fit the headers |
| `Cell.is_present c` | `false` if the cell is `None` |
| `Cell.is_missing s` | `true` if the text `s` counts as missing (empty, `NA`, `N/A`, `null`) |
| `Cell.to_string c` | the value as text, `""` if missing |
| `Csv.read_columns path` | the raw text of a CSV: `Ok (headers, columns)` or `Error msg`, no typing |
| `Grouping.present_mask (Table.rows t)` | the R mask for every row |
| `Grouping.mapping_of_table t` | row numbers for each mask |
| `Grouping.mapping_of_path path` | load a file and group its rows by mask: `Ok map` or `Error msg` |
| `Bridge.csvs_to_graph vertex_of_string vertex_path edge_path` | the model's graph from a vertex CSV and an edge CSV: `Ok g` or `Error msg` |
| `Bridge.table_to_dataopt_map t` | every column of a table in a `Model.M.dataopt_map`, keyed by header name |
| `Bridge.datamap_to_csv headers dm` | a `Model.M.datamap` as CSV text, columns in the order of `headers`; `Invalid_argument` if a header is not in `dm` or the columns differ in length |
