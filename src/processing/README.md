# processing

This folder holds two libraries:

- `data` defines the cell types: `datum` is one value, `datumopt = datum option` is a value that may be missing, and `data` / `dataopt` are arrays of them. It also has `Datum` (compare, equal, to_string) and a few array helpers in `Make_Data`. Every other library uses it.
- `processing` reads a CSV file into a typed table (`Table.t`), lets you select, change and add rows and columns, tells you which cells are missing, and writes tables back to CSV. In the m-DAG model, the values are X and the missing pattern is R.
  Its submodule `Processing.Bridge` builds the model's graph from two CSV files (`Bridge.csvs_to_graph`) and defines the graph module `Bridge.DAG` that the model is built on.

`processing` lists `data` and `mgraph` in its dune file. The `model` library lists `data`, `processing` and `mgraph` among its libraries, because the model works on `Table.t` directly.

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
- Every line must have as many fields as the header line.
- Blank lines are skipped.
- Only lowercase `true` and `false` are bools. A column starting with `True` is read as `string`.
- A float column must start with a value that has a decimal point. A column starting `4` and later holding `3.25` is an error, because `4` makes it an `int` column.

## 2. Add it to a dune file

```
(library
  (name my_library)
  (modules my_library)
  (libraries processing data))
```

Then write `Processing.` before each name, or put `open Processing` at the top of the file. The cell constructors (`IntCell`, `StringCell`, `BoolCell`, `FloatCell`) are in `Data`, so write `Data.IntCell`, or `open Data` as well.

Loading a graph needs no other library: `Bridge` is part of `processing` (see section 9).

## 3. Load a file

```ocaml
match Processing.Table.load "data.csv" with
| Error msg -> prerr_endline msg
| Ok t -> (* use t *) ()
```

`Table.load` returns `Error msg` instead of raising when the file cannot be used. Some of the other functions raise an exception when a call cannot work, such as selecting a column that is not in the table. The sections below say which ones do.

A table is a record. The cells are stored once, one array per column:

```ocaml
type 'a Table.t = {
  values : 'a iarray iarray;   (* one array per column *)
  col_ids : string iarray;     (* column names, from the header line *)
  row_ids : string iarray;     (* row names: "1", "2", ... in file order *)
  kinds : Cell.kind iarray;    (* inferred type of each column *)
}
```

`Table.load` gives a `Cell.t Table.t`. A cell (`Cell.t`, the same type as `Data.datumopt`) is `Some` value, or `None` if the value is missing. The functions that do not look inside the cells work on a table of any type, which is why the model can use a `Data.datum Table.t` for data with nothing missing (section 6).

The outputs in sections 3 to 9 are toplevel output on the `data.csv` above, which is the file `src-test/data.csv`. To follow along, run `dune utop src/processing` from the `Project` folder and start with `open Processing;;`. The type of a cell prints as `Data.datumopt`.

```ocaml
# open Processing;;
# let t = Table.load "src-test/data.csv" |> Table.extract_table;;
(* utop prints all of t here; its fields are shown one at a time below *)

# t.col_ids;;
- : string iarray = [|"name"; "age"; "score"|]

# t.row_ids;;
- : string iarray = [|"1"; "2"; "3"|]

# Table.column_types t;;
- : string iarray = [|"string"; "int"; "int"|]

# Table.nrows t;;
- : int = 3

# Table.ncols t;;
- : int = 3

# Table.rows t;;
- : Data.datumopt iarray iarray =
[|[|Some (Data.StringCell "Alice"); Some (Data.IntCell 20);
    Some (Data.IntCell 85)|];
  [|Some (Data.StringCell "Bob"); None; Some (Data.IntCell 92)|];
  [|Some (Data.StringCell "Charlie"); Some (Data.IntCell 21);
    Some (Data.IntCell 78)|]|]
```

`Table.rows t` builds the same cells as one array per row (it is a copy made on each call). `t.values` is the stored form, one array per column. `t.kinds` holds the inferred types and `Table.column_types t` gives them as text.

Files that cannot be loaded, each with its message:

```ocaml
# Table.load "no_such_file.csv";;
- : (Data.datumopt Table.t, string) result =
Error "no_such_file.csv: No such file or directory"

# Table.load "src-test/empty.csv";;
- : (Data.datumopt Table.t, string) result = Error "Empty CSV, No Header"

# Table.load "src-test/data_bad_shapes.csv";;
- : (Data.datumopt Table.t, string) result =
Error "line 5: expected 5 fields"

# Table.load "src-test/all_missing.csv";;
- : (Data.datumopt Table.t, string) result =
Error "column \"age\": all values are missing"

# Table.load "src-test/data_types_bad.csv";;
- : (Data.datumopt Table.t, string) result =
Error "column \"score\": value \"7.8\" cannot be parsed as int"
```

Float and bool columns, from `src-test/data_types.csv`:

```ocaml
# let t2 = Table.load "src-test/data_types.csv" |> Table.extract_table;;

# Table.column_types t2;;
- : string iarray = [|"string"; "int"; "int"; "bool"; "float"|]

# Table.get_row t2 "3";;
- : Data.datumopt iarray =
[|Some (Data.StringCell "Charlie"); Some (Data.IntCell 21);
  Some (Data.IntCell 78); Some (Data.BoolCell false);
  Some (Data.FloatCell 3.2)|]

# Table.get_row t2 "2";;
- : Data.datumopt iarray =
[|Some (Data.StringCell "Bob"); None; None; None; None|]
```

The blank line is skipped, so Bob is row `"2"`. A missing cell is `None` in every column; the column's type is in `t2.kinds`, not in the cell.

## 4. Read cells (X)

`Table.find t r c` reads one cell. `r` is the position of the row, starting at 0, and `c` is the column name. `Table.get_col` gives a whole column by name, and `Table.get_row` a whole row by its row name.

```ocaml
# Table.find t 0 "age";;
- : Data.datumopt = Some (Data.IntCell 20)
# Table.find t 1 "age";;
- : Data.datumopt = None
# Table.find t 2 "name";;
- : Data.datumopt = Some (Data.StringCell "Charlie")

# Table.get_col t "age";;
- : Data.datumopt iarray =
[|Some (Data.IntCell 20); None; Some (Data.IntCell 21)|]

# Table.get_row t "2";;
- : Data.datumopt iarray =
[|Some (Data.StringCell "Bob"); None; Some (Data.IntCell 92)|]
```

Two ways of naming a row are in use, so take care:

- `Table.find` takes a position, an `int` starting at 0. The header line is not a row.
- `Table.get_row` and `Table.slice_row` take a row name, a `string` from `t.row_ids`. A loaded table has the names `"1"`, `"2"`, and so on.

A name that is not in the table does not always raise:

- `Table.get_col` and `Table.get_row` return an empty array.
- `Table.find` raises `Not_found` for an unknown column, and `Invalid_argument` for a position past the last row.

```ocaml
# Table.get_col t "height";;
- : Data.datumopt iarray = [||]
# Table.get_row t "0";;
- : Data.datumopt iarray = [||]
# Table.find t 0 "height";;
Exception: Not_found.
# Table.find t 5 "age";;
Exception: Invalid_argument "index out of bounds".
```

So if a name may be wrong, check the length of what `get_col` or `get_row` returns, or test the name first with `Iarray.mem name t.col_ids`.

`Table.index_of_col t name` and `Table.index_of_row t name` give the position of a name, starting at 0. They raise `Not_found` for a name that is not in the table:

```ocaml
# Table.index_of_col t "score";;
- : int = 2
# Table.index_of_row t "2";;
- : int = 1
# Table.index_of_col t "height";;
Exception: Not_found.
```

A cell is `Some` value of its column's type, or `None` if the value is missing:

```ocaml
type Data.datum =
  | IntCell of int
  | StringCell of string
  | BoolCell of bool
  | FloatCell of float

type Cell.t = Data.datum option
```

To get the value out, match on the cell:

```ocaml
# let int_of_cell = function Some (Data.IntCell v) -> Some v | _ -> None;;
val int_of_cell : Data.datum option -> int option = <fun>

# int_of_cell (Table.find t 0 "age");;
- : int option = Some 20
# int_of_cell (Table.find t 1 "age");;
- : int option = None
```

### By position, with a map

`Table.table_to_pos_map` puts every cell in a `Map` keyed by `(row, column)`. Both are positions starting at 0:

```ocaml
# let m = Table.table_to_pos_map t;;
val m : Data.datumopt Table.PosMap.t = <abstr>

# Table.PosMap.find (0, 1) m;;
- : Data.datumopt = Some (Data.IntCell 20)
# Table.PosMap.find (1, 1) m;;
- : Data.datumopt = None
# Table.PosMap.find_opt (1, 1) m;;
- : Data.datumopt option = Some None
# Table.PosMap.find_opt (5, 0) m;;
- : Data.datumopt option = None
# Table.PosMap.cardinal m;;
- : int = 9
```

Missing cells are in the map too, as `None`, so `cardinal` is always rows × columns. With `find_opt`, a missing cell is `Some None`, and `None` alone means the position is outside the table.

`Table.missing_cells` lists the `(row, column)` of every missing cell, in order. Here `(1, 1)` is Bob's age:

```ocaml
# Table.missing_cells m;;
- : Table.PosMap.key list = [(1, 1)]
```

To fill a cell, `PosMap.add` the same position with a new cell. It returns a new map and leaves `m` unchanged. `Table.map_to_csv` then turns the map back into CSV text. The map has no column names, so pass them in with `t.col_ids`:

```ocaml
# let m2 = Table.PosMap.add (1, 1) (Some (Data.IntCell 22)) m;;
val m2 : Data.datumopt Table.PosMap.t = <abstr>

# Table.missing_cells m2;;
- : Table.PosMap.key list = []

# print_endline (Table.map_to_csv t.col_ids m2);;
name,age,score
Alice,20,85
Bob,22,92
Charlie,21,78
- : unit = ()
```

Use a cell of the column's type (`t.kinds`), here `IntCell` for `age`. Cells still missing are written as empty fields, as in `Bob,,92`. `map_to_csv` expects every `(row, column)` to be in the map, as it is for a map from `table_to_pos_map`. It raises `Invalid_argument` if the number of cells is not a multiple of the number of headers, and `Not_found` if the count fits but a `(row, column)` is missing.

## 5. Missing pattern (R)

`Grouping.present_mask` gives one `bool` per cell: `true` if the value is there, `false` if it is missing.

```ocaml
# Grouping.present_mask (Table.rows t);;
- : bool iarray iarray =
[|[|true; true; true|]; [|true; false; true|]; [|true; true; true|]|]
```

`Grouping.mapping_of_table` groups the row positions (starting at 0) by mask. It is a `Map`, so `bindings`, `find_opt`, `iter` and `fold` all work on it:

```ocaml
# Grouping.BoolArrayMap.bindings (Grouping.mapping_of_table t);;
- : (Grouping.BoolArrayMap.key * int list) list =
[([|true; false; true|], [1]); ([|true; true; true|], [0; 2])]
```

`Grouping.mapping_of_path` does the load and the grouping in one step, and returns `Error msg` if the file cannot be loaded:

```ocaml
# Grouping.mapping_of_path "src-test/data.csv" |> Result.map Grouping.BoolArrayMap.bindings;;
- : ((Grouping.BoolArrayMap.key * int list) list, string) result =
Ok [([|true; false; true|], [1]); ([|true; true; true|], [0; 2])]
```

## 6. Complete rows

`Table.complete_rows_table` returns a new table that keeps only the rows with no missing cell. The kept rows keep their names, so `row_ids` shows which rows of the file they are. This is the data for the model's `fit_complete_case` (section 9).

```ocaml
# let c = Table.complete_rows_table t;;

# Table.nrows c;;
- : int = 2

# c.row_ids;;
- : string iarray = [|"1"; "3"|]

# print_endline (Table.table_to_csv c);;
name,age,score
Alice,20,85
Charlie,21,78
- : unit = ()
```

Bob's row is dropped because his age is missing. If no row is complete, `complete_rows_table` raises `Invalid_argument`, because there would be nothing to fit a model on.

The cells of `c` are still `Some` values. `Table.unwrap_missing` removes the `Some`, giving the `Data.datum Table.t` that `fit_complete_case` takes:

```ocaml
# let d = Table.unwrap_missing c;;

# Table.get_col d "age";;
- : Data.datum iarray = [|Data.IntCell 20; Data.IntCell 21|]
```

`unwrap_missing` raises `Invalid_argument` if any cell is missing:

```ocaml
# Table.unwrap_missing t;;
Exception:
Invalid_argument "unwrap_missing: fail! input table has missing value(s)".
```

## 7. Select, change and add columns

Every function here returns a new table and leaves the one it was given unchanged.

### Select and reorder

`Table.slice_col` keeps the named columns, in the order given. `Table.slice_row` does the same for row names:

```ocaml
# print_endline (Table.table_to_csv (Table.slice_col t ["score"; "name"]));;
score,name
85,Alice
92,Bob
78,Charlie
- : unit = ()

# let s2 = Table.slice_row t ["3"; "1"];;

# print_endline (Table.table_to_csv s2);;
name,age,score
Charlie,21,78
Alice,20,85
- : unit = ()

# s2.row_ids;;
- : string iarray = [|"3"; "1"|]
```

Both raise `Invalid_argument` if a name in the list is not in the table:

```ocaml
# Table.slice_col t ["height"];;
Exception:
Invalid_argument "Table.slice_col: a slicing column is not in data table".
```

`Table.booslice_col` and `Table.booslice_row` keep the columns or rows where a `bool list` says `true`:

```ocaml
# print_endline (Table.table_to_csv (Table.booslice_col t [true; false; true]));;
name,score
Alice,85
Bob,92
Charlie,78
- : unit = ()

# (Table.booslice_row t [true; false; true]).row_ids;;
- : string iarray = [|"1"; "3"|]
```

The list needs one entry for each column or row. A shorter list raises `Failure "nth"`; entries past the end are ignored.

`Table.sort_col` puts the columns in order of their names, and `Table.sort_row` the rows in order of their names. Row names are compared as text, so `"10"` comes before `"2"`.

```ocaml
# print_endline (Table.table_to_csv (Table.sort_col t));;
age,name,score
20,Alice,85
,Bob,92
21,Charlie,78
- : unit = ()

# (Table.sort_row s2).row_ids;;
- : string iarray = [|"1"; "3"|]
```

### Apply a function

`Table.map` changes every cell. `Table.map_col` changes one whole column at a time, and `Table.map_row` one whole row at a time:

```ocaml
# (Table.map Cell.is_present t).values;;
- : bool iarray iarray =
[|[|true; true; true|]; [|true; false; true|]; [|true; true; true|]|]

# let fill_first col =
    let first = Option.join (Iarray.find_opt Cell.is_present col) in
    Iarray.map (fun c -> if Cell.is_present c then c else first) col;;
val fill_first : Data.datumopt iarray -> Data.datumopt iarray = <fun>

# print_endline (Table.table_to_csv (Table.map_col fill_first t));;
name,age,score
Alice,20,85
Bob,20,92
Charlie,21,78
- : unit = ()

# let blank_if_incomplete row =
    if Iarray.for_all Cell.is_present row then row
    else Iarray.map (fun _ -> None) row;;
val blank_if_incomplete : Data.datumopt iarray -> Data.datumopt iarray =
  <fun>

# print_endline (Table.table_to_csv (Table.map_row blank_if_incomplete t));;
name,age,score
Alice,20,85
,,
Charlie,21,78
- : unit = ()
```

All three copy `col_ids`, `row_ids` and `kinds` from the table they were given. So the function passed to `map_col` or `map_row` must return an array of the same length as it was given, and after a `map` that changes the type of the cells (to `bool` above), `kinds` still describes the old cells.

`Table.fold_left_col` folds along each row, from the left column to the right, and gives one result per row. `Table.fold_down_row` folds down each column and gives one result per column. The starting values are an array with one entry for each result. Counting the missing cells of `t2` (3 rows, 5 columns):

```ocaml
# let count acc c = if Cell.is_present c then acc else acc + 1;;
val count : int -> Data.datumopt -> int = <fun>

# Table.fold_left_col count (Iarray.of_list [0; 0; 0]) t2;;
- : int iarray = [|1; 4; 0|]

# Table.fold_down_row count (Iarray.of_list [0; 0; 0; 0; 0]) t2;;
- : int iarray = [|1; 1; 1; 1; 1|]
```

Row `"1"` has one missing cell and Bob's row has four. Each of the five columns has one.

`Table.transpose` swaps rows and columns: the row names become the column names, and the column names become the row names. A column of the result mixes the types of a row, so every entry of `kinds` is set to `Cell.String` as a placeholder.

```ocaml
# let tt = Table.transpose t;;

# tt.col_ids;;
- : string iarray = [|"1"; "2"; "3"|]
# tt.row_ids;;
- : string iarray = [|"name"; "age"; "score"|]
# tt.kinds;;
- : Cell.kind iarray = [|Cell.String; Cell.String; Cell.String|]

# Table.get_col tt "2";;
- : Data.datumopt iarray =
[|Some (Data.StringCell "Bob"); None; Some (Data.IntCell 92)|]
```

`Table.transpose_grid` does the same swap on bare arrays, with no names. Given one array per column it returns one array per row, so on `t.values` it gives the same cells as `Table.rows t`. It needs at least one column.

```ocaml
# Table.transpose_grid t.values = Table.rows t;;
- : bool = true
```

### Add or replace a column

`Table.add_a_col name cells t` adds a column. The new column goes first, and its type is taken from its first non-missing cell (`string` if every cell is missing). This is how `src/bin/impute.ml` adds the missing indicator of a column (`true` where the value is there):

```ocaml
# let r_age =
    Iarray.map (fun c -> Some (Data.BoolCell (Cell.is_present c)))
      (Table.get_col t "age");;

# let a = Table.add_a_col "R_age" r_age t;;

# print_endline (Table.table_to_csv a);;
R_age,name,age,score
true,Alice,20,85
false,Bob,,92
true,Charlie,21,78
- : unit = ()

# Table.column_types a;;
- : string iarray = [|"bool"; "string"; "int"; "int"|]
```

If the table already has a column of that name, `add_a_col` replaces its cells and keeps its place. `kinds` is not changed in that case, so give cells of the column's type.

The length of `cells` is not checked. Give one cell for each row; with any other length the columns of the result differ in length and `Table.is_normal` is `false`.

`Table.subtitute_a_col name mask cells t` (spelled as in the code) replaces only the cells of a column where `mask` is `true`. It is how missing values are filled in without touching the values that were there:

```ocaml
# let guesses =
    Iarray.of_list
      [Some (Data.IntCell 30); Some (Data.IntCell 31); Some (Data.IntCell 32)];;

# let filled =
    Table.subtitute_a_col "age" (Iarray.of_list [false; true; false]) guesses t;;

# print_endline (Table.table_to_csv filled);;
name,age,score
Alice,20,85
Bob,31,92
Charlie,21,78
- : unit = ()
```

Give `mask` and `cells` one entry for each row. Entries past the end are ignored. If either is shorter, only that many rows from the top are looked at, and the rest of the column is kept as it was. If the table has no column of that name, it is returned unchanged.

### Empty tables

`Table.is_empty t` is `true` when `t` has no columns, for example after `Table.slice_col t []`. `Table.empty` is a starting value with no rows and no names, but it holds one empty column, so `Table.ncols Table.empty` is 1 and `Table.is_empty Table.empty` is `false`.

## 8. Write a CSV

`Table.table_to_csv` gives the table as CSV text. Missing cells are written as empty fields:

```ocaml
# print_endline (Table.table_to_csv t);;
name,age,score
Alice,20,85
Bob,,92
Charlie,21,78
- : unit = ()
```

`Table.save` writes a table to a file, and `Table.save_csv_string` writes CSV text you already have (from `Table.map_to_csv`, for example). Both return `Error msg` instead of raising:

```ocaml
# Table.save "out.csv" t;;
- : (unit, string) result = Ok ()

# Table.save "no_such_folder/out.csv" t;;
- : (unit, string) result =
Error "no_such_folder/out.csv: No such file or directory"

# Table.save_csv_string "filled.csv" (Table.map_to_csv t.col_ids m2);;
- : (unit, string) result = Ok ()
```

`save` and `table_to_csv` take a `Cell.t Table.t`. A table with nothing missing (`Data.datum Table.t`, such as `d` from section 6 or a table from the model's `sample`) needs its cells wrapped in `Some` first:

```ocaml
# Table.save "complete.csv" (Table.map (fun x -> Some x) d);;
- : (unit, string) result = Ok ()
```

`save` ends the file with a newline. `save_csv_string` writes the text exactly as given, so add `^ "\n"` yourself if you want one. Row names are not written.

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

## 9. Bridge: the graph and the model

`Bridge` is a module inside `processing`. After `open Processing` it is written `Bridge`; without the `open`, write `Processing.Bridge`, or add `module Bridge = Processing.Bridge` at the top of the file as `src/bin/impute.ml` does.

### Load the graph

`Bridge.DAG` is the directed graph module the model is built on (`Mgraph.Make_DAG (Mgraph.Vertex)`). Its vertices are strings. `Bridge.UG` is the undirected one.

`Bridge.csvs_to_graph vertex_of_string vertex_path edge_path` builds a `Bridge.DAG.graph` from two CSV files:

- The first column of the vertex file lists the vertices, under a header line.
- Each line of the edge file is `source,destination`, also under a header line. It adds an edge from the first vertex to the second, and the source is a parent of the destination. So `X2,X1` means X2 is a parent of X1.

Empty cells (as in `Cell.is_missing`) are skipped. A vertex that appears only in the edge file is added too, so the vertex file is only needed for vertices with no edges. `vertex_of_string` turns each text cell into a vertex; the vertices are strings, so pass `(fun s -> s)`.

With `src-test/verticies_test.csv` (X1, X2, X3, R1, R2, R3, ISOLATED) and `src-test/edges_test.csv` (nine edges, the first is `X2,X1`):

```ocaml
# let g =
    match Bridge.csvs_to_graph (fun s -> s)
            "src-test/verticies_test.csv" "src-test/edges_test.csv" with
    | Ok g -> g
    | Error msg -> failwith msg;;
val g : Bridge.DAG.graph = <abstr>

# Bridge.DAG.G.nb_vertex g;;
- : int = 7
# Bridge.DAG.G.nb_edges g;;
- : int = 9

# Bridge.DAG.parent_of "X1" g;;
- : string list = ["R3"; "X3"; "X2"]
# Bridge.DAG.parent_of "ISOLATED" g;;
- : string list = []

# Bridge.DAG.G.mem_edge g "X2" "X1";;
- : bool = true
# Bridge.DAG.G.mem_edge g "X1" "X2";;
- : bool = false
```

It returns `Error msg` if a file cannot be read or is empty, or if the edge file has fewer than two columns. `src-test/bad_edges_test.csv`, an edge file with only one column, is an example of the last case:

```ocaml
# Bridge.csvs_to_graph (fun s -> s) "nope.csv" "src-test/edges_test.csv";;
- : (Bridge.DAG.graph, string) result =
Error "nope.csv: No such file or directory"

# Bridge.csvs_to_graph (fun s -> s)
    "src-test/verticies_test.csv" "src-test/bad_edges_test.csv";;
- : (Bridge.DAG.graph, string) result =
Error "Edge CSV must contain at least two columns"
```

It does not check that the graph has no cycle.

### Hand a table to the model

The model takes and returns tables, so no conversion function is needed. Add `model` to the dune file, next to `processing` and `data`:

```
(libraries processing data model)
```

`M.fit_dag` takes the loaded table as it is, missing cells included. `M.impute_dag` fills the missing cells and returns a `Cell.t Table.t`, so the result goes straight to `Table.save`:

```ocaml
open Processing
module M = Model.Make_DAG_Model (Bridge.DAG)

let run (t : Cell.t Table.t) (g : Bridge.DAG.graph) : (unit, string) result =
  let fitted = M.fit_dag t g in
  let imputed : Cell.t Table.t = M.impute_dag g fitted t in
  Table.save "imputed.csv" imputed
```

For each vertex, `fit_dag` uses the rows where that vertex and its parents are all present. `M.fit_complete_case` fits on the complete rows only, and takes the `Data.datum Table.t` from section 6:

```ocaml
let fitted =
  M.fit_complete_case (Table.complete_rows_table t |> Table.unwrap_missing) g
```

Three things to know:

- The graph and the table must agree. The model looks for a column named after each vertex. A vertex that has an edge but no column makes fitting raise `Invalid_argument` (from `Table.slice_col`).
- `src/bin/impute.ml` adds an indicator column and an indicator vertex `R_X` for each column `X` before it calls the model, with `Table.add_a_col` (section 7). New columns go first, so the file it writes starts with the `R_` columns.
- A cell can still be missing in the result. `impute_dag` leaves it as `None` when the values of that row's parents never occur together in the rows the model was fitted on.

### The map form of the data

`Processing.Vmap` is a `Map` keyed by vertex name. `Processing.datamap` (`Data.data Vmap.t`) and `Processing.dataopt_map` (`Data.dataopt Vmap.t`) map a name to a column. The model uses a `Data.data Vmap.t` for the list of values each variable can take.

`Bridge.table_to_dataopt_map` puts every column of a table in a map under its column name. `Processing.dataoptmap_to_datamap` removes the `Some`, and writes a missing cell as `StringCell "NA"` (the value `Data.missing_symb`). `Bridge.datamap_to_csv headers dm` gives the named columns as CSV text, in the order of `headers`:

```ocaml
# let dm = Bridge.table_to_dataopt_map t;;
val dm : dataopt_map = <abstr>

# Vmap.find "age" dm;;
- : Data.dataopt = [|Some (Data.IntCell 20); None; Some (Data.IntCell 21)|]

# let cm = dataoptmap_to_datamap dm;;
val cm : datamap = <abstr>

# Vmap.find "age" cm;;
- : Data.data = [|Data.IntCell 20; Data.StringCell "NA"; Data.IntCell 21|]

# print_endline (Bridge.datamap_to_csv t.col_ids cm);;
name,age,score
Alice,20,85
Bob,NA,92
Charlie,21,78
- : unit = ()
```

`datamap_to_csv` raises `Invalid_argument` if a name in `headers` is not in the map, or if those columns differ in length. Nothing in `src` calls `table_to_dataopt_map` or `datamap_to_csv` now that the model works on tables; they are kept for code that wants the map form.

## 10. Tests and coverage

The tests are in `src-test/processing_tests.ml`. They are run together with the model tests by `src-test/tests.ml`, and read CSV files in `src-test`: `data.csv`, `data_types.csv`, and four files that each make `Table.load` fail (`all_missing.csv`, `data_types_bad.csv`, `empty.csv`, `data_bad_shapes.csv`). The save tests write `data_types_saved.csv` there. The `Bridge` functions are tested in the same file: the table to map to CSV path on `data.csv`, and `Bridge.csvs_to_graph` on `verticies_test.csv`, `edges_test.csv` and `bad_edges_test.csv`. The graph tests in `src-test/test_model.ml` load their graphs with `Bridge.csvs_to_graph` from the same three files.

From the `Project` folder:

```sh
dune test --instrument-with bisect_ppx_ng
bisect-ppx-report summary --per-file
bisect-ppx-report html
open _coverage/index.html
```

The summary prints one line per source file; look for `src/processing/processing.ml`, which holds `Bridge` too. `data.ml` has no instrumentation line in the dune file, so it is not in the report. The HTML report shows the lines no test reached in red.

Two things to know:

- The name must be `bisect_ppx_ng`. With any other name the tests still pass, but no coverage data is written and the report says `no *.coverage files found`.
- Run the report right after the instrumented test run. A plain `dune test` in between removes the coverage data.

## 11. Everything you will need

Load and look:

| Function | What it does |
| --- | --- |
| `Table.load path` | read and type a CSV: `Ok t` or `Error msg` |
| `Table.extract_table r` | get `t` out of `Ok t`, raise `Invalid_argument` on `Error` (for utop and tests) |
| `Table.nrows t`, `Table.ncols t` | the number of rows and of columns |
| `Table.column_types t` | the inferred type of each column, as text |
| `Table.values t` | the cells as one array per column (the field `t.values`) |
| `Table.rows t` | the cells as one array per row, built from `t.values` |
| `Table.find t r c` | the cell at row position `r` (from 0) in column `c` (a name); `Not_found` if there is no such column |
| `Table.get_col t c` | the column named `c`; an empty array if there is none |
| `Table.get_row t r` | the row named `r` (a string from `t.row_ids`); an empty array if there is none |
| `Table.index_of_col t c`, `Table.index_of_row t r` | the position (from 0) of a column or row name; `Not_found` if there is none |
| `Table.is_normal t` | `true` if all columns have the same length and there is one name per column |
| `Table.is_empty t` | `true` if `t` has no columns |
| `Table.empty` | a starting table with no rows and no names (see section 7) |

Missing values:

| Function | What it does |
| --- | --- |
| `Cell.is_present c` | `false` if the cell is `None` |
| `Cell.is_missing s` | `true` if the text `s` counts as missing (empty, `NA`, `N/A`, `null`) |
| `Table.complete_rows_table t` | a new table with only the rows that have no missing cell; `Invalid_argument` if there are none |
| `Table.unwrap_missing t` | the same table with each `Some v` turned into `v`; `Invalid_argument` if a cell is missing |
| `Table.table_to_pos_map t` | every cell in a `Table.PosMap`, keyed by `(row, column)` positions |
| `Table.missing_cells m` | the `(row, column)` of every missing cell in a `PosMap` |
| `Grouping.present_mask (Table.rows t)` | the R mask for every row |
| `Grouping.mapping_of_table t` | row positions for each mask |
| `Grouping.mapping_of_path path` | load a file and group its rows by mask: `Ok map` or `Error msg` |

Select and change:

| Function | What it does |
| --- | --- |
| `Table.slice_col t names` | only the named columns, in that order; `Invalid_argument` for an unknown name |
| `Table.slice_row t names` | only the named rows, in that order; `Invalid_argument` for an unknown name |
| `Table.booslice_col t mask` | the columns where the `bool list` is `true` |
| `Table.booslice_row t mask` | the rows where the `bool list` is `true` |
| `Table.sort_col t`, `Table.sort_row t` | columns or rows in order of their names (compared as text) |
| `Table.map f t` | `f` applied to every cell |
| `Table.map_col f t` | `f` applied to each column; it must keep the length |
| `Table.map_row f t` | `f` applied to each row; it must keep the length |
| `Table.fold_left_col f init t` | fold along each row, left to right: one result per row |
| `Table.fold_down_row f init t` | fold down each column: one result per column |
| `Table.transpose t` | rows and columns swapped; `kinds` becomes all `Cell.String` |
| `Table.transpose_grid values` | the same swap on bare arrays: one array per column becomes one array per row |
| `Table.add_a_col name cells t` | a new first column, or new cells for an existing column |
| `Table.subtitute_a_col name mask cells t` | replace the cells of column `name` where `mask` is `true`; the table unchanged if there is no such column |

Write:

| Function | What it does |
| --- | --- |
| `Table.table_to_csv t` | the table as CSV text, missing cells as empty fields |
| `Table.save path t` | write `t` to a CSV file: `Ok ()` or `Error msg` |
| `Table.save_csv_string path s` | write CSV text `s` to a file: `Ok ()` or `Error msg` |
| `Table.map_to_csv t.col_ids m` | a `PosMap` back to CSV text, with the given header names; `Invalid_argument` if the cell count does not fit the headers |
| `Table.table_to_string t` | `(headers, columns, rows)` with every cell as a string |

Cells and raw text:

| Function | What it does |
| --- | --- |
| `Cell.to_string c` | the value as text, `""` if missing |
| `Cell.what_kind d` | the type of a value, for example `Cell.Int` |
| `Cell.what_kind_opt c` | the type of a cell; `Invalid_argument` if it is `None` |
| `Cell.kind_of_value s` | the type the text `s` would be read as |
| `Cell.kind_to_string k` | a type as text, for example `"int"` |
| `Cell.infer_kind name values` | the type of a column of text, from its first non-missing value: `Ok kind` or `Error msg` |
| `Cell.parse_as kind name values` | a column of text as typed cells: `Ok cells` or `Error msg` |
| `Csv.read_columns path` | the raw text of a CSV: `Ok (headers, columns)` or `Error msg`, no typing |
| `iarray_unique compare arr` | the different values of `arr`, sorted |

Graph and maps:

| Function | What it does |
| --- | --- |
| `Bridge.csvs_to_graph vertex_of_string vertex_path edge_path` | the model's graph from a vertex CSV and an edge CSV: `Ok g` or `Error msg` |
| `Bridge.DAG.parent_of v g` | the parents of `v`: the sources of the edges into it |
| `Bridge.table_to_dataopt_map t` | every column of a table in a `dataopt_map`, keyed by column name |
| `dataoptmap_to_datamap dm` | a `dataopt_map` as a `datamap`; a missing cell becomes `StringCell "NA"` |
| `Bridge.datamap_to_csv headers dm` | a `datamap` as CSV text, columns in the order of `headers`; `Invalid_argument` if a header is not in `dm` or the columns differ in length |
