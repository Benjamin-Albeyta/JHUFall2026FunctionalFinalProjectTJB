# JHUFall2026FunctionalFinalProjectTJB

# Trung Phung, Jung Yoon, Benjamin Albeyta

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
  - How do we represent N/A or mixed types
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

- AI Use
  - Used AI (Different versions of Sonnet, Opus, Fable) 
  - Used Copilot for code suggestions in some cases (mostly in mli files for comments for signatures)
  - Generated README.md in processing folder to provide the basice manual for the library
  - AI has been used for troubleshooting purpose mostly as well as initial search and usage for the necessary library functions and examples just like Google would be used for in the old days.
  - AI has been used to assist in code validation, correctness, and quality checking
