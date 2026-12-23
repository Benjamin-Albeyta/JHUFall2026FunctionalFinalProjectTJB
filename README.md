# JHUFall2026FunctionalFinalProjectTJB

Trung Phung, Jung Yoon, Benjamin Albeyta

## Abstract

Missing data is a pervasive problem in data science. It happens when there are "?" or "NA" symbol in the data table, instead of the usual values. This project is the state-of-the-art imputation algorithm for data missing-not-at-random. This will be accomplished through the use of a variety of sampling techniques, such as a sample from an assumed uniform distribution, or gibbs sampling; in relation to user provided CSV data sets; and a graph giving the relations between the provided data.

## Background

- Random variables $X_1, \ldots, X_k$ denote data had missing not occurred.
- However, missing occurs, and when this happens, some true value of some $X_i$ is not recorded, but instead $X_i$ takes the missing symbol "NA".
- To better represent this missingness phenomenon, let $R_1, \ldots, R_k$ be the binary random variables (called indicators) corresponding to $X_1, \ldots, X_k$, respectively. Whenever $R_i=1$, the true value of $X_i$ is recorded, and whenever $R_i=0$ the $X_i = \mathrm{NA}$.
- A dataset looks like this
  | X1  | X2      | X3  |
  | --- | ------- | --- |
  | 0   | "hi"    | 0.4 |
  | NA  | "hello" | NA  |
  | 2   | NA      | 1.9 |
  | NA  | "hola"  | 0.3 |
  | 1   | "hi"    | NA  |
  
  And the same dataset with the binary indicators is

  | X1  | X2      | X3  | R1  | R2  | R3  |
  | --- | ------- | --- | --- | --- | --- |
  | 0   | "hi"    | 0.4 | 1   | 1   | 1   |
  | NA  | "hello" | NA  | 0   | 1   | 0   |
  | 2   | NA      | 1.9 | 1   | 0   | 1   |
  | NA  | "hola"  | 0.3 | 0   | 1   | 1   |
  | 1   | "hi"    | NA  | 1   | 1   | 0   |
- Given a dataset, the goal is to replace the "NA", called imputation.
- A data generating process (DGP) is the joint distribution $p(X_1, \ldots, X_k, R_1, \ldots, R_k)$, and it describes how the data are generated. A set of DGP is called a model. There is a true DGP which generates the data we obtained.
- A directed acyclic graph (DAG) can be used to describe a large class of DGPs. For example, the following DAG describes a model ![pic](./nsc.png)
  - Sample $X_1$ from the distribution $p_0(X_1)$.
  - For each data point of $X_1$, sample $X_2$ using the conditional
    distribution $p_0(X_2 | X_1)$.
  - For each data point of $(X_1, X_2)$, sample $X_3$ using $p_0(X_3 | X_1, X_2)$.
  - Sample $R_1$ using $p_0(R_1 | X_2, X_3)$.
  - Sample $R_2$ using $p_0(R_2 | R_1, X_3)$.
  - Sample $R_3$ using $p_0(R_3 | R_2, X_1)$.
- To impute missing value "NA"
  - First, we need a DGP $p$. Preferably this DGP is fitted to data somehow, so that $p$
    is close to $p_0$, and then the imputed values are similar (statistically) to the
    true value.
  - Using the fitted DGP, sequentially sample values to replace the missing values somehow. 

## Data Imputation Pipeline

The user must provide the following inputs

1. A `.csv` file containing the dataset, where `NA` denotes missing value (an empty field, `N/A` and `null` are read as missing too). See `example1-data.csv` for an example.
2. A `.csv` file containing the name of the vertices (`example1-vertices.csv`) and another `.csv` file containing the edges of the graph (`example1-edges.csv`), one `source,destination` pair per line. The indicator of a column `X` is the vertex `R_X`.

The program `src/bin/impute.ml` uses these files as follows. The test file `src-test/test_model.ml` tests the same steps on synthetic data.

1. A graph is created using the vertex and edge files (`Processing.Bridge.csvs_to_graph`).
2. The dataset is read into a `Table.t` object called `missing_data` using module `Processing` (`Table.load`).
3. For each column `X`, an indicator column `R_X` is added to the table (`true` where the value of `X` is recorded, `false` where it is missing), and the vertex `R_X` is added to the graph.
4. A DGP `fitted_dgp` is fitted to the table (`M.fit_dag`). The distribution of each vertex given its parents is fitted on the rows where that vertex and its parents are all recorded.
5. The missing values are imputed (`M.impute_dag`). The vertices are visited in topological order, and each missing value is replaced by a value sampled from the fitted distribution of its vertex, given the values of the parents on that row. Recorded values are kept.
6. The final dataset `imputed_data` is written to an output `.csv` file.

## Data Structures

- `Data` module (`src/processing/data.ml`): the value types shared by all libraries
  ```ocaml
  type datum =
    | IntCell of int
    | StringCell of string
    | BoolCell of bool
    | FloatCell of float

  type datumopt = datum option   (* None is a missing value *)
  type data = datum iarray       (* a column or a row *)
  type dataopt = datumopt iarray
  ```
- `Processing` module (see `src/processing/README.md` for the manual)
  - Cell value (of a dataset) is `Cell.t = Data.datumopt`: `Some` value of one of the four types, or `None` for N/A.
  - A `Table.t` is a record, with most important data is the `values` field. This field is an `'a iarray iarray`, one array per column. The fields `col_ids`, `row_ids` and `kinds` hold the column names, the row names and the type of each column.
  - A dataset with missing values is a `Cell.t Table.t`, and a dataset with nothing missing is a `Data.datum Table.t`.
  - `Vmap` is the Map.Make of vertex. A statemap, the map from each vertex to the values it can take, has type `datamap = data Vmap.t`. It's useful to use `Vmap.bindings` to check if it is working as intended.
  - `Bridge` creates the graph from the vertex and edge files, and holds the graph module `Bridge.DAG`.
- `Mgraph` module: the graphs, built on the OCamlGraph library
  - Vertex has type `Mgraph.Vertex.t`, which is `string`.
  - `Make_DAG` makes a directed graph module over a vertex module, and `Make_UG` an undirected one. A graph has type `G.graph`.
- `Model` module: has sub-modules for the distributions and for the models
  - `P` is `Pmf.Make(Datum)` and `CP` is `Cpmf.Make(Data)(Datum)`: probability mass function and conditional probability mass function, implemented as map/nested map from key to `float`. `Joint` is `Pmf.Make(Data)`, a PMF over whole rows.
  - A distribution type `dist` is a variant type of either `Prob of P.t` or `CondProb of CP.t`.
  - A DGP is a map from vertex to `dist` (`dist Vmap.t`), which is the type `t` of the model made by `Make_DAG_Model`.

## What works

### Implementation

Entire pipeline is online, so can do the following

1. Given a directed acyclic graph, randomly choose a dgp, then sample true data from it. The supported variables include fully observed variable (C), potentially missing variables (Xi) and their indicator variables (Ri).
2. From true data, make the data missing.
3. Save both true data and missing data to files.
4. Read missing data from file, read graph from vertex and edge files.
5. Fit a model using the missing data. For DAG model, each vertex $v$ corresponds to the distribution $p(v | pa(v))$, where $pa(v)$ is the set of parents of $v$ according to the graph.
6. Impute missing data value in the missing data using the fitted distribution.

### Testing

1. Codes used for the pipeline are tested with coverage about 95% (`cpmf.ml`, `pmf.ml`, `model.ml` and `processing.ml`, as reported by `bisect-ppx-report summary`).
2. The entire pipeline is tested 10 times on 2 different graphs (`g3` and `g_bMAR`)

## How to run

All commands are run from the project folder.

Install the libraries the project needs (once), then build. The build puts `impute.exe` in the project folder:

```sh
opam install . --deps-only --with-test
dune build
```

Impute a data file, or generate synthetic data and impute it:

```sh
./impute.exe impute example1-data.csv example1-vertices.csv example1-edges.csv -m em
./impute.exe impute_from_synthetic example2-vertices.csv example2-edges.csv 1000
```

- The first command writes the imputed data to `example1-impute_data.csv`.
- The second command samples 1000 rows from a random DGP over the graph and writes `example2-synthetic_true_data.csv`, makes some values missing and writes `example2-synthetic_missing_data.csv`, then writes the imputed data to `example2-synthetic_impute_data.csv`.
- The imputed files start with the indicator columns `R_X`, followed by the data columns.
- `-m` takes `em`, `mice` or `pm`. The option is read but not used yet: every method runs the DAG imputation of the pipeline above.

Web server (needs `impute.exe`, so build first):

```sh
python3 src/web/server.py
```

Then, open a browser and go to http://localhost:8080

Tests and coverage report:

```sh
dune test
dune test --force --instrument-with bisect_ppx_ng && bisect-ppx-report summary
bisect-ppx-report html && open _coverage/index.html
```

## Further Work That Can be Done

1. Current EM method is maximum likelihood for $p(v | pa(v), R=1)$ where $v$ are the potentially missing variable, meaning maximum likelihood conditioned on complete data. Next step is to implement a general EM which is applied on the entire joint. This will allow the method to be applied on a larger class of graphs.
2. Work on debugging the current test results for `test_impute_g3` and `test_impute_bMAR` in `test_model.ml`; where the difference is currently at .6 just so that the tests are successful; the results should ideally be around 0.2; working on finding what the mathematical issue is that's currently causing the disparity in terms of expected results.
3. Implement the MICE method for Undirected Graph.
3. Implement a test suit which run a method on randomly created graph for N times.
This needs time out handling.
4. Extend the method to continuous variable, i.e., linear regression, generalized linear model, etc
5. Further refine the modules

## AI Usage

- AI models: different versions of Sonnet, Opus, Fable, chatgpt
- Used Copilot for code suggestions in some cases (mostly in mli files for comments for signatures)
- Generated README.md in processing folder to provide the basice manual for the library
- Updated READEM.md in the top level folder
- Rewrite doc string
- Use AI as a search engine
  - troubleshooting, understanding error, 
  - how to do X in the necessary library functions (`List Map Iarray ocamlgraph`) and examples, just like Google would be used for in the old days.
- AI has been used to assist in code validation, testing, correctness, and quality checking
  - Example: see the `code_review_report.pdf`
  - We don't ask for code rewrite, we just want a report
  - Fix bugs that AI pointed out.

### Detailed Trung's AI Usage

- wrote the `pmf.mli` with documentation, then ask chatgpt: "Rewrite the (**documentation string*) of `pmf.mli`"
- "can you create a graph A->B->C using the ocamlgraph library https://ocaml.org/p/ocamlgraph/2.0.0/doc/ocamlgraph?". Then use this suggestion as template to create the graph we are using in `test_model.ml`
- "suppose I define `module IntMap = Map.Make(Int)`. I want to load all the codes inside this IntMap module to a module A, how to do that?"