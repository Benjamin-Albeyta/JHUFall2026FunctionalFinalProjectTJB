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

## Problems to fix

Method's problem

1. Imputation correctness requires statistical tests relatively to the true data. So some simple tests should be written. Currently, main_pipeline test does not have `assert`.
   1. Ideally, fit a dgp using the true data, and fit another dgp using the imputed data. These dgps should be very close.
2. Complete data is just a part of missing data, so it's possible that some data realization in missing data does not appear in complete data. This problem is called "positivity violation" in literature. When this happens the fitted dgp will not cover the cases appeared in the missing data and "Not found" error will be raised. Need to handle this case.

Implementation's problem

1. Types used in processing and model differ (variant option vs option variant), should be an easy fix.
2. Generally, processing's types and model's types need to be incorporate tighter. Use iarray instead of list in model.

## Further implementations

1. Further abstraction of method module, i.e., use maximum likelihood as the main fit function. Different method should implement the likelihood function differently. Functors should be used to map methods to this model abstract. See `model.mli` for a high level of our current approach.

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

---

**The following notes is for our internal uses.**

## Design

- Library:
  - csv is a bit outdated, 2019
  - Raven features:
    Supports loading CSV datasets and transforming data.
    - For python like functionality handling dataset
  - Graph:
    Choose to just use or implement our own
    - Either fork
    - Or create our own graph function based on our needs
- Data Structure
  - Immuatable array
    - Keys: Headers
    - Values: Columns
- Questions/Suggestions
  - How do we 
  - Use option to handle N/A
  - Use functors for different data types


- Abstract:
  Missing data is a pervasive problem in data science. It happens when there are "?" or "NA" symbol in
  the data table, instead of the usual values (numbers). This project is the state-of-the-art imputation
  algorithm for data missing-not-at-random. Description:
    1. The user is required to provide a data file (e.g., .csv file) to the program.
    2. The program fires up an UI for user to draw a graph which represents the data generation
        process (nodes, edges between nodes).
    3. The user choose an algorithm in the list.
      1. complete-case analysis : simply delete all rows with missing data
      2. expectation maximization
      3. a research code that recursively fit and sample distributions.
    4. The program takes both the data and the graph and impute missing values (denoted by "NA" in
        the data file), write the imputed data to an output file.
      1. This process involves fitting models using the given data, and sampling from the fitted
          distribution.
    5. Also, it could be cool if our program had a way to randomly remove some data entries. That would
        let us compare the original data with the imputed results and see how well different imputation
        methods perform. Since we'd know the true values ahead of time, we could get a better sense of
        the accuracy of each algorithm and give users an idea of the range of error they can expect.


Structure:
Data
  InitalData.cvs graph.cvs method.txt
src
  Library
    graph etc etc
  Sampling
    Each file contains code for each sampling method
  Processing
    File for taking in data into code, file for putting out data into code, functordefinition.ml, module type, d-seperation file
  bin
    main.ml, test.ml

Each subdirectory could have a dune, or there could be one overall

functordefinion.ml: Takes all the different types and uses those; ensuring viability of the program no matter the type of data input used

module type: would need all the information needed for the functor to then define

(Pick a variant type that better represents the states; rather than true and false and rather than 1,0)

Has Dict with 4 entries (T,T), (T,F), (F,T), (F,F):
  (T,T) - represents both values known
  (T,F) - first value known second unknown
  (F,T) - first value unknown second known
  (F,F) - both values unknown (as such no inital dict needed)

DictTT: contains a list of paired values that are known
DictTF: contains a list of single values known (unknown values not needed)
DictFT: contains a list of single values known (unknown values not needed)

sampling functions should take the DictTT and use that along with graph file and for example DictTF, to get a DictTF approximation via whatever method is given.

User Input:
- User provides a cvs file for the provided data, a cvs file for the graph representation and a file for specifying method (currently a .txt file)
- User recieves a cvs file for the data fully completed

Goal for later: 
- We need to call the graph first to output a list of the panda's variable, in order to sample ? for each of the columns, as it will need to be called repeatedly.

Need to implement d-seperations. 

Specify what folder you are looking for, for the files (results will be in a seperate one)

Here is what's in the directory structure. 

what would the exe --help work in terms of results. 

Show that you can run a program that uses OCaml graph, show u can run a program with ocaml graph. Take an examples directory just to show u run it. 

.mli as a high level skeleton for the code and functions

Use dune to make build files and placeholder .ml files.
Just the titles and then exceptions for bodies

Creating a table of dependancies.

OCaml graph for the independence check on the graph functions
Give me a graph I give you a vertex

Fit will call model 

then once you have fit you can do sample

To be done: a README.md;

Need a function that does this: 

module Dag = Graph.Imperative.Digraph.Concrete(Vertex)

let g = Dag.create ()

let () =
  Dag.add_vertex g "X1";
  Dag.add_vertex g "X2";
  Dag.add_vertex g "X3";
  Dag.add_vertex g "R1";
  Dag.add_vertex g "R2";
  Dag.add_vertex g "R3";
  Dag.add_edge g "X2" "X1";
  Dag.add_edge g "X3" "X2";
  Dag.add_edge g "X3" "X1";
  Dag.add_edge g "R1" "X2";
  Dag.add_edge g "R1" "X3";
  Dag.add_edge g "R2" "R1";
  Dag.add_edge g "R2" "X3";
  Dag.add_edge g "R3" "X1";
  Dag.add_edge g "R3" "R2"


from model.ml (needs to get the graph input module)

For tests: 

Test data inputing, sample data processed into a new file and then make the test with that checking it output against a known result.

I (Ben) need to implement the Graph implementation area.

