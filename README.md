# BonitoBook

[![Build status](https://github.com/SimonDanisch/BonitoBook.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/SimonDanisch/BonitoBook.jl/actions/workflows/CI.yml?query=branch%3Amain)

BonitoBook is an interactive notebook for Julia. Write notebooks in Markdown, edit and run cells in your browser, and use [Makie](https://docs.makie.org/stable/) plots and [Bonito](https://simondanisch.github.io/Bonito.jl/stable/) widgets alongside your code.

[Getting started](https://bonitobook.org/website/) · [Example notebooks](https://bonitobook.org/website/examples/) · [How-to guides](https://bonitobook.org/website/howto/)

## Install and open a notebook

Use **Julia 1.11 or later**. In the Julia REPL, run

```julia
using Pkg
Pkg.add("BonitoBook")

using BonitoBook
BonitoBook.book("my-notebook.md")
```

This creates the Markdown file if needed, starts a local Julia server, and opens the notebook in your browser. You can also pass an existing `.md`, a Jupyter `.ipynb` to import into a `.md` next to it, or a ZIP exported from BonitoBook. Use `openbrowser = false` to print the local URL and open it yourself.

## Work with a notebook

- **Write and explore.** Run Julia cells alongside Markdown and LaTeX. Load `WGLMakie` for interactive plots. Load both `PythonCall` and `CondaPkg` in your Julia project to enable Python cells.
- **Keep notebooks in version control.** The notebook is a Markdown file. Its configuration and data live beside it in a folder such as `.my-notebook-bbook/`. Multiple notebooks can share a Julia project.
- **Share your work.** The notebook menu exports HTML, Markdown, Quarto, Jupyter, and ZIP. Use **Print, or save as PDF** for a PDF from the browser. The ZIP includes the notebook's project files and data. Static HTML can preserve browser-side interactions. Re-running code requires a Julia session.
- **Customize the layout.** Use a [style file](docs/howto/customize-styling.md), build a [plugin](docs/howto/bonitobook-plugin.md), or turn a notebook into a [slideshow](docs/howto/slideshow-presentation.md).

## Choose how cells run

`BonitoBook.book` runs the cells in a Julia process of their own. It is started
in the same project and serves live plots and widgets through Bonito.
**Interrupt** interrupts a yielding cell and preserves the workspace. **Stop**
ends the process and clears its outputs. The next run starts a fresh Julia
process, which also picks up packages you installed in the meantime.

To run the cells in the current Julia process, where they see what you loaded
in the REPL, select **Execution process** in Settings or open the notebook with
`BonitoBook.book("my-notebook.md"; execution=:inprocess)`. A `Book` you embed
in an app of your own, such as a Whisk app, runs in the current process.

Load `PlutoDependencyExplorer` before opening the notebook to add **Dependency
order** to the run-mode settings. You can also pass `run_mode=:dependency_order`
when constructing or opening a Book. Running a Julia cell also runs its
prerequisites and dependents in dependency order. Julia variables remain in
the current workspace between runs.

## Try an example locally

```julia
using BonitoBook

name = "intro"  # or "slideshow_example", "draggable_example", "book-example", "sunny"
examples = joinpath(pkgdir(BonitoBook), "docs", "examples")
# Copy the notebook and the files of its configuration folder, unless they exist
for (dir, _, files) in walkdir(examples), file in files
    path = relpath(joinpath(dir, file), examples)
    if path == "$name.md" || startswith(path, ".$name-bbook")
        mkpath(dirname(path))
        isfile(path) || write(path, read(joinpath(dir, file)))
    end
end
BonitoBook.book("$name.md")
```

This copies the notebook and its configuration folder, here `.intro-bbook/`, into the current directory. Files that already exist are kept. The folder is part of an example: for the [Makie slideshow](docs/examples/slideshow_example.md) it holds the `book.jl` that makes the notebook open as slides. The other examples are a [draggable layout](docs/examples/draggable_example.md), a [book layout](docs/examples/book-example.md), and a [Sunny.jl notebook](docs/examples/sunny.md).

To run every cell, install the packages the example loads in the same project: `WGLMakie` for all of them, `PythonCall` and `CondaPkg` for the intro, `Distributions` for the slideshow, and `Sunny` for the Sunny.jl notebook. Load `PythonCall` and `CondaPkg` before you open the intro.

## Build a site from several notebooks

`BonitoBook.notebook_site` makes one page per notebook, with a list of the pages and links to the previous and next one. Serve the pages with Bonito, or write them as static files:

```julia
using BonitoBook, BonitoBook.Bonito

routes = BonitoBook.notebook_site(["intro.md", "methods.md", "results.md"]; title = "My book")

# serve the pages
server = Bonito.Server("127.0.0.1", 8080)
route!(server, routes)

# or write static files
BonitoBook.export_site("build", routes)
```

`export_site` fails if a cell throws. The [guide](https://bonitobook.org/website/howto/notebook-site/) covers folders, titles, plugins and your own layout.

## Export Markdown with rendered outputs

The Markdown menu item saves editable notebook source. To make a report with
outputs, open the notebook with `execution=:inprocess`, evaluate the cells you
want to include, then run this in a Julia cell in the same notebook. The export
needs the values of the cells, which a separate Julia process keeps to itself.

```julia
BonitoBook.export_md_with_results("report.md", current_book())
```

The report is written to Julia's working directory. Keep the browser open to
capture WGLMakie figures as PNG images. When sharing the report, include the
linked files from the book's `data/output` folder.

## License

BonitoBook is available under the [MIT License](LICENSE).
