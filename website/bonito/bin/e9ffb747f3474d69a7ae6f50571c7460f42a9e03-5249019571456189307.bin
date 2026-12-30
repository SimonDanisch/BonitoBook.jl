````markdown (editor=false, logging=false, output=true, id=1)
# Getting started

BonitoBook gives Julia notebooks a browser interface. The notebook is a Markdown file you can edit in BonitoBook or in a text editor.

## Install and open a notebook

Use Julia 1.11 or later. Run this in the Julia REPL.

```julia
using Pkg
Pkg.add("BonitoBook")

using BonitoBook
BonitoBook.book("my-notebook.md")
```

If the file is new, BonitoBook creates it. The Julia process serves the notebook and evaluates its cells. Pass `openbrowser = false` to print the URL and open it yourself.

For a fixed local port, use `BonitoBook.book("my-notebook.md"; port=8774, openbrowser=false)`. The default address is `127.0.0.1` and the default port is `8773`.

The Julia editor completes LaTeX names such as `\alpha` and emoji names such as `\:smile:` in the browser. Type a name and press Tab or Enter to accept a suggestion. Use `BonitoBook.book("my-notebook.md"; completions=false)` to disable suggestions that query Julia, for example when running Julia on one thread with Whisk. If you embed the notebook as an app, pass `completions=false` to `Book`.

Open an existing Markdown file the same way. Passing a Jupyter `.ipynb` imports it into a Markdown notebook next to it and leaves the `.ipynb` as it is. Passing a ZIP exported from BonitoBook imports the notebook and accompanying files.

In the Markdown file, a cell is a code block whose first line names the language and the cell's settings, such as `julia (editor=true, logging=false, output=true)`. A plain `julia` code block is shown as code and does not run. To turn every code block of a file you wrote by hand into a cell, open it with `BonitoBook.book("my-notebook.md"; all_blocks_as_cell=true)`.

## Plotting with Makie

Install `WGLMakie` in your Julia project to run the example below. The published page shows the evaluated plot, including browser-side pan and zoom. Open the notebook locally to edit or re-run the cell.

Each WGLMakie figure uses a WebGL context. Browsers limit how many contexts can stay active on one page. For a notebook with many plots, put multiple axes in one `Figure` to share a context.
````
```julia (editor=true, logging=false, output=true, id=2)
using WGLMakie

x = range(0, 2π; length=300)
fig, ax, _ = lines(x, sin.(x); label="sin(x)", linewidth=3,
    axis=(xlabel="x", ylabel="Amplitude", title="Two waves"))
lines!(ax, x, cos.(x); label="cos(x)", linewidth=3)
axislegend(ax)
fig
```
````markdown (editor=false, logging=false, output=true, id=3)
## Notebook files and data

BonitoBook keeps optional styling and data beside each Markdown file. A project can contain several notebooks.

```text
MyProject/
├── Project.toml
├── Manifest.toml
├── my-notebook.md
└── .my-notebook-bbook/
    ├── style.jl
    └── data/
        └── measurements.csv
```

A notebook can share configuration with other notebooks in the same directory through `.bbook/`. Inside a cell, `data"measurements.csv"` resolves a path in that notebook's data directory, regardless of the Julia process's working directory.

## Julia and Python in the same notebook

Install `PythonCall` and `CondaPkg` in your project and load both before opening the notebook. Use CondaPkg to manage any Python dependencies, for example `CondaPkg.add("numpy")`. Python cells can pass variables to later Julia cells. The Julia cell below copies the readings from a Python list into a Julia vector for plotting.
````
```python (editor=true, logging=false, output=false, id=4)
samples = [2.4, 3.1, 2.8, 3.6, 3.4]
```
```julia (editor=true, logging=false, output=true, id=5)
readings = Float64[reading for reading in samples]
scatter(eachindex(readings), readings;
    axis=(xlabel="Sample", ylabel="Reading", title="Measurements from Python"))
```
````markdown (editor=false, logging=false, output=true, id=6)
## Widgets and layouts

Bonito widgets and custom components can render in cells. Use them to build dashboards, or wrap the same notebook in a plugin for a different layout. An interactive Julia callback needs a running Julia session.

Run this in a Julia cell to make a plot controlled by a slider.

```julia
using WGLMakie
using BonitoBook: @manipulate

@manipulate for amplitude in 1:5
    x = range(0, 2π; length=300)
    lines(x, amplitude .* sin.(x))
end
```

Markdown cells also render LaTeX. Put an equation inside a fenced `latex` block.

```latex
\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}
```

## Editing and sharing

- The files panel opens Markdown, Julia, and configuration files in tabs. The console collects execution logs.
- Start a Julia cell with `]add` for package commands or `?` for help. For example, `]add WGLMakie` installs the plotting backend into your active project. If Pkg asks for a restart afterwards, press **Stop**: the cells run in a Julia process of their own, and the next run starts a fresh one.
- For a custom theme, edit `style.jl` in the notebook's configuration folder. The style file returns a Bonito `Styles` value.
- Open the toolbar menu to export a rendered HTML copy, editable Markdown, a Jupyter notebook, a Quarto document, or a ZIP with the project files and data. Choose **Print, or save as PDF** to open the browser's print dialog.
- To include evaluated outputs in Markdown, open the notebook with `BonitoBook.book(file; execution = :inprocess)`, run the cells you want to share, then run `BonitoBook.export_md_with_results("report.md", current_book())` in a Julia cell in the same notebook. Keep the browser open for WGLMakie image capture and share the linked assets alongside the report.
````
