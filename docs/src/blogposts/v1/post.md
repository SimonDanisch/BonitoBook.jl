# BonitoBook 1.0

BonitoBook is now a registered package, and it is MIT licensed. Install it with Julia 1.11 or later and open a notebook:

```julia
using Pkg
Pkg.add("BonitoBook")

using BonitoBook
BonitoBook.book("my-notebook.md")
```

## Plugins are functions

A plugin shows a notebook in a different way, for example as slides. It is a function that takes the `Book`:

```julia
BonitoBook.book("notes.md"; plugin = SlideshowBook)
```

This applies to one call. To always open `notes.md` as slides, put a file `book.jl` with this line into its folder `.notes-bbook/`:

```julia
book -> SlideshowBook(book; branding_text = "Lab meeting")
```

`plugin = identity` then opens the plain notebook.

The [book layout](https://bonitobook.org/website/examples/book-example/) and [draggable cells](https://bonitobook.org/website/examples/draggable_example/) examples are each a single `book.jl` that you can copy into your notebook's folder. The notebook's `style.jl` applies with every plugin. The [plugin guide](https://bonitobook.org/website/howto/bonitobook-plugin/) has the details.

## Cells run in a separate Julia process

`BonitoBook.book` runs the cells in a Julia process of their own, started in the same project. **Interrupt** interrupts a cell that yields and keeps the workspace. **Stop** ends the process, also when a cell hangs. The next run starts a fresh process, which picks up packages you installed in the meantime. Pass `execution = :inprocess` to run the cells in the current process, where they see what you loaded in the REPL.

## A site from several notebooks

`BonitoBook.notebook_site` makes one page per notebook, with a list of the pages and links to the previous and next one:

```julia
using BonitoBook, BonitoBook.Bonito

routes = BonitoBook.notebook_site(["intro.md", "methods.md", "results.md"]; title = "My book")

# look at it
server = Bonito.Server("127.0.0.1", 8080)
route!(server, routes)

# or write static files
BonitoBook.export_site("build", routes)
```

The static export fails if a cell throws, so a broken notebook does not end up on the site. See the [guide](https://bonitobook.org/website/howto/notebook-site/).

## Also new

- **Dependency order.** Load `PlutoDependencyExplorer` before you open a notebook and pass `run_mode = :dependency_order`, or select the run mode in the settings. Running a Julia cell then also runs the cells it depends on and the cells that depend on it.
- **Jupyter import.** Open a Jupyter `.ipynb` with `BonitoBook.book`. It is imported into a `.md` next to it, and the `.ipynb` is not changed.
- **External edits.** Save the `.md` in a text editor and the open notebook shows the change.
- **Phones.** The page scrolls by touch, and the buttons of the selected cell are a bar at the bottom of the screen.
- **Reports.** `BonitoBook.export_md_with_results` writes Markdown that includes the cells' outputs. The [README](https://github.com/SimonDanisch/BonitoBook.jl#export-markdown-with-rendered-outputs) explains how to call it.
- **Editor.** LaTeX and emoji names complete in the browser, and `editor_font_size` in `style.jl` sets the size of the code.

## Upgrading

If you used the unregistered version:

- `plugin = SomeModule` and keyword arguments for the plugin no longer work. Pass a function: `plugin = book -> SlideshowBook(book; branding_text = "Lab meeting")`.
- A `book.jl` that is a module with a `create_book` function no longer works, including the wrapper the old version wrote into a notebook's folder. The file has to end with the plugin. For slides, that is the one line shown above. A module with your own layout can stay if you add the plugin as the last line after it, as in the [book layout example](https://github.com/SimonDanisch/BonitoBook.jl/blob/main/docs/examples/.book-example-bbook/book.jl). See the [plugin guide](https://bonitobook.org/website/howto/bonitobook-plugin/).
- The plugin template functions, such as `create_book_from_plugin` and `list_plugins`, are gone. To reuse a layout, copy an example's `book.jl`.
- Cells run in a separate Julia process by default. `current_book()` in a cell, `@bedit` and `export_md_with_results` need the notebook opened with `execution = :inprocess`.
- `replace_style` is gone. Delete the notebook's `style.jl` to get the default style back.
