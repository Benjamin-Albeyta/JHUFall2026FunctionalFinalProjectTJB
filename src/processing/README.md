# processing

Reads a CSV file into a typed table and tells you which cells are missing. In the m-DAG model, the values are X and the missing pattern is R.

## 1. CSV format

Every header is `name:type`. The type is `int`, `float`, `bool` or `string`.

```csv
name:string,age:int,score:int
Alice,20,85
Bob,NA,92
Charlie,21,78
```

A missing value is an empty field, `NA`, `N/A` or `null`, in any letter case.

## 2. Add it to a dune file

```
(library
  (name model)
  (modules model)
  (libraries sig dag cpmf processing))
```

Then write `Processing.` before each name, or put `open Processing` at the top of the file. Every library in `src/mdag_model/dune` already lists `processing`.

## 3. Load a file

```ocaml
match Processing.Table.load "data.csv" with
| Error msg -> prerr_endline msg
| Ok t -> (* use t *) ()
```

`Table.load` returns `Error msg` instead of raising, for example when a header has no type or a value doesn't match its type.

The outputs below are exact `utop` output on the `data.csv` above, started from the `Project` folder. With `#use`, leave out the `Processing.` prefix.

```ocaml
# #use "src/processing/processing.ml";;
# let t = Table.load "data.csv" |> Table.extract_table;;
(* utop prints all of t here; its fields are shown one at a time below *)

# t.headers;;
- : string iarray = [|"name"; "age"; "score"|]

# Table.column_types t;;
- : string iarray = [|"string"; "int"; "int"|]

# t.rows;;
- : Cell.t iarray iarray =
[|[|Cell.StringCell (Some "Alice"); Cell.IntCell (Some 20);
    Cell.IntCell (Some 85)|];
  [|Cell.StringCell (Some "Bob"); Cell.IntCell None; Cell.IntCell (Some 92)|];
  [|Cell.StringCell (Some "Charlie"); Cell.IntCell (Some 21);
    Cell.IntCell (Some 78)|]|]
```

`t.columns` holds the same cells, one array per column instead of per row. `t.kinds` holds the declared types.

## 4. Read a cell (X)

Pick the row first, then the column. Both start at 0, and the header line is not a row.

```ocaml
# let cell r c = Iarray.get (Iarray.get t.rows r) c;;
val cell : int -> int -> Cell.t = <fun>

# cell 0 1;;
- : Cell.t = Cell.IntCell (Some 20)
# cell 1 1;;
- : Cell.t = Cell.IntCell None
# cell 2 0;;
- : Cell.t = Cell.StringCell (Some "Charlie")
```

To use a column name instead of a number:

```ocaml
# let col_index name = Iarray.find_index (fun h -> h = name) t.headers;;
val col_index : string -> int option = <fun>

# col_index "score";;
- : int option = Some 2
```

A cell holds a value of its column's type, or `None` if the value is missing:

```ocaml
type Cell.t =
  | IntCell of int option
  | FloatCell of float option
  | BoolCell of bool option
  | StringCell of string option
```

To get the value out, match on the cell:

```ocaml
# let int_of_cell = function Cell.IntCell v -> v | _ -> None;;
val int_of_cell : Cell.t -> int option = <fun>

# int_of_cell (cell 0 1);;
- : int option = Some 20
# int_of_cell (cell 1 1);;
- : int option = None
```

## 5. Missing pattern (R)

`Grouping.present_mask` gives one `bool` per cell: `true` if the value is there, `false` if it is missing.

```ocaml
# Grouping.present_mask t.rows;;
- : bool iarray iarray =
[|[|true; true; true|]; [|true; false; true|]; [|true; true; true|]|]
```

`Grouping.mapping_of_table` groups the row numbers by mask. It is a `Map`, so `bindings`, `find_opt`, `iter` and `fold` all work on it:

```ocaml
# Grouping.BoolArrayMap.bindings (Grouping.mapping_of_table t);;
- : (Grouping.BoolArrayMap.key * int list) list =
[([|true; false; true|], [1]); ([|true; true; true|], [0; 2])]
```

## 6. Everything you will need

| Function | What it does |
| --- | --- |
| `Table.load path` | read and type a CSV: `Ok t` or `Error msg` |
| `Table.extract_table r` | get `t` out of `Ok t`, raise on `Error` (for utop) |
| `Table.column_types t` | the declared type of each column, as text |
| `Table.save path t` | write `t` back to a CSV, typed header included |
| `Cell.is_present c` | `false` if the cell is `None` |
| `Cell.to_string c` | the value as text, `""` if missing |
| `Grouping.present_mask t.rows` | the R mask for every row |
| `Grouping.mapping_of_table t` | row numbers for each mask |
