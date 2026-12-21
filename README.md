# JHUFall2026FunctionalFinalProjectTJB

Trung Phung, Jung Yoon, Benjamin Albeyta

## Abstract

Missing data is a pervasive problem in data science. It happens when there are "?" or "NA" symbol in the data table, instead of the usual values. This project is the state-of-the-art imputation algorithm for data missing-not-at-random. This will be accomplished through the use of a variety of sampling techniques, such as a sample from an assumed uniform distribution, or gibbs sampling; in relation to user provided CSV data sets; and a graph giving the relations between the provided data.

## Background

- Random variables $X_1, \ldots, X_k$ denote data had missing not occured.
- However, missing occurs, and when this happens, some true value of some $X_i$ is not recorded, but instead $X_i$ takes the missing symbol "NA".
- To better represent this missingness phenomenon, let $R_1, \ldots. R_k$ be the binary random variables (called indicators) corresponding to $X_1, \ldots, X_k$, respectively. Whenever $R_i=1$, the the true value of $X_i$ is recorded, and whenever $R_i=0$ the $X_i = \mathrm{NA}$.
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
  - For each data point of $X_1$, sample $X_3$ using the conditional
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

1. A `.csv` file containing the dataset, where `NA` denotes missing value. See `demo/missing_data.csv` for an example.
2. A `.csv` file containing the name of the vertices (`demo/vertices.csv`) and another `.csv` file containing the edges of the graph (`demo/edges.csv`).

The test file `src-test/test_model.ml` describes how these files are used.

1. A graph is created using the vertex and edge files.
2. The dataset is read into a `Table.t` object called `missing_data` using module `Processing`.
3. The rows of `missing_data` without any missing value are extracted into `complete_data`.
4. The `complete_data` is used to fit a DGP `fitted_dgp`
5. The `fitted_dgp` is sampled and values are used to replace the missing symbol "NA" in the `missing_data`.
6. The final dataset `imputed_data` is written to an output `.csv` file.

## Data Structures

- `Processing` module
  - Cell value (of a dataset) is a variant option to represent N/A or mixed types.
    ```
    Cell.t =
      | IntCell of int option
      | FloatCell of float option
      | BoolCell of bool option
      | StringCell of string option
    ```
  - A `Table.t` is a record, with most important data is the `columns` field. This field is a `Cell.t iarray iarray`.
- `Model` module: has 3 main sub-modules corresponding to value (datum), graph, and distribution
  - Currently, model use option variant type for cell (the reversed of Processing.Cell.t), called `datum`.
  - A column or a row is a `data = datum list`
  - Vertex has type `vertex = V.t`, where `V` is a VERTEX module.
  - Graph has type `G.t`, where `G` is a DIGRAPH module over the vertex `V`.
  - `Vmap` is the Map.Make of vertex `V`.
  - A dataset is a map from vertex to column, type `datamap = data Vmap`. It's useful to use `Vmap.bindings dataset` to check if the dataset is working as intended.
  - A distribution type `dist` is a variant type of either `Pmf.t` or `CPMF.t`, which are probability mass function and conditional probability mass function, implemented as map/nested map from key to `float`.
  - A DGP is a map from vertex to `dist`, which is the type `Model.t`.

## What works

Entire pipeline is online, so can do the following

1. Given a graph, randomly choose a dgp, then sample true data from it.
2. From true data, make the data missing.
3. Read missing data from file, read graph from vertex and edge files.
4. Fit a dgp using complete case data extracted from missing data.
5. Impute missing data value.

Codes used for the pipeline are tested with coverage ~80%.

## How to run
From the project folder and in the command line, 
run these commands: 
  ./impute.exe impute example1-data.csv example1-vertices.csv example1-edges.csv -m em
  ./impute.exe impute_from_synthetic example2-vertices.csv example2-edges.csv 1000 

Web server: from the project folder, 
run this command: 
  python3 src/web/server.py
Then, open a browser and go to http://localhost:8080

For Test results:
bisect-ppx-report html &&  open _coverage/index.html 
dune test --instrument-with bisect_ppx_ng && bisect-ppx-report summary

## Further Work That Can be Done

1. Implement the model for EM method which wasn't completed.
2. Work on debugging the current test results for test_missing_data_1 in test_model.ml; where the difference is currently at .9 just so that the tests are successful; current results are roughly 0.6 but the results should ideally be around 0.2; working on finding what the mathematical issue is that's currently causing the disparity in terms of expected results.
3. Further refine and work on cleaning up the code (specifics to be added later)


## AI Usage

- AI models: different versions of Sonnet, Opus, Fable, chatgpt
- Used Copilot for code suggestions in some cases (mostly in mli files for comments for signatures)
- Generated README.md in processing folder to provide the basice manual for the library
- Rewrite doc string
- Use AI as a search engine
  - troubleshooting, understanding error, 
  - how to do X in the necessary library functions (`List Map Iarray ocamlgraph`) and examples, just like Google would be used for in the old days.
- AI has been used to assist in code validation, correctness, and quality checking
  - Example: see the `code_review_report.pdf`
  - We don't ask for code rewrite, we just want a report

### Detailed Trung's AI Usage

- wrote the `pmf.mli` with documentation, then ask chatgpt: "Rewrite the (**documentation string*) of `pmf.mli`"
- "can you create a graph A->B->C using the ocamlgraph library https://ocaml.org/p/ocamlgraph/2.0.0/doc/ocamlgraph?". Then use this suggestion as template to create the graph we are using in `test_model.ml`
- "suppose I define `module IntMap = Map.Make(Int)`. I want to load all the codes inside this IntMap module to a module A, how to do that?"
- 