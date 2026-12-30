# Show a notebook with a plugin

A plugin shows the same Markdown notebook in a different way: as slides, as a book with a table of contents, or in a layout you write yourself. The notebook file stays the same.

A plugin is a function that takes the notebook's `Book` and returns what to show. BonitoBook comes with one, `SlideshowBook`.

## Use a plugin

```julia
using BonitoBook

BonitoBook.book("notes.md"; plugin = SlideshowBook)
```

The plugin applies to this call. Nothing is written to the notebook's folder, and `BonitoBook.book("notes.md")` opens the plain notebook again.

To pass arguments, wrap the plugin in a function:

```julia
BonitoBook.book("notes.md"; plugin = book -> SlideshowBook(book; branding_text = "Lab meeting"))
```

## Always open a notebook with a plugin

Every notebook has a configuration folder next to it, `.notes-bbook/` for `notes.md`. BonitoBook creates it when you open the notebook for the first time. Put a file named `book.jl` into that folder. It evaluates to the plugin:

```julia
book -> SlideshowBook(book; branding_text = "Lab meeting")
```

From now on `BonitoBook.book("notes.md")` opens the slides. To get the plain notebook, for example to edit it, use `BonitoBook.book("notes.md"; plugin = identity)`.

`book.jl` is ordinary Julia code with `BonitoBook` and `Bonito` loaded, and its last expression is the plugin. BonitoBook evaluates it when the notebook opens, and again after you change the file. A folder named `.bbook/` holds the configuration for all notebooks next to it, and its `book.jl` works the same way.

## Reuse the layout of an example

The [book layout](https://bonitobook.org/website/examples/book-example/) and the [draggable cells](https://bonitobook.org/website/examples/draggable_example/) examples are each a plugin in a single file. To use one for your own notebook `notes.md`:

1. Open the notebook once, so that `.notes-bbook/` exists: `BonitoBook.book("notes.md")`.
2. Copy the example's `book.jl` into that folder. The examples come with the package:

   ```julia
   using BonitoBook

   # the book layout: a table of contents next to the evaluated notebook
   example = joinpath(pkgdir(BonitoBook), "docs", "examples", ".book-example-bbook", "book.jl")
   # the draggable cells: use ".draggable_example-bbook" instead
   # (`cp` would keep the file read-only, as the files of a package are)
   write(joinpath(".notes-bbook", "book.jl"), read(example))
   ```
3. Open the notebook again.

The last line of the copied file is the plugin. Change it to set arguments, for example `book -> RealBooks.RealBook(book; author = "Me")`.

## Write a plugin

A plugin returns a subtype of `BonitoBook.AbstractBook`, and `Bonito.jsrender` decides how it looks. Put this into `.notes-bbook/book.jl`:

```julia
struct NotesBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
    title::String
end

function Bonito.jsrender(session::Session, notes::NotesBook)
    # the style of the notebook and code completion
    setup = BonitoBook.standard_setup!(session, notes.book)
    content = DOM.main(DOM.h1(notes.title), notes.book.cells...; class = "lab-notes")
    return Bonito.jsrender(session, DOM.div(setup, content))
end

# the plugin
book -> NotesBook(book, "Lab notes")
```

`notes.book.cells` are the cells of the notebook, ready to render. Cells, data, and code still belong to the `Book`.

`book.jl` has a module of its own, so the notebook's cells do not see what it defines. If you wrap your code in a `module` there, load the packages with `using BonitoBook, BonitoBook.Bonito`, which works without Bonito in your project. Code that the cells should use goes into `include.jl` in the same folder. BonitoBook loads that file into the notebook before its cells run.

A notebook opens without running its cells. A plugin that shows their results, like the book layout, runs them when it is created:

```julia
book -> NotesBook(BonitoBook.run_all!(book), "Lab notes")
```

`run_all!` works however the notebook runs its cells. A separate Julia process, the default of `BonitoBook.book`, starts when the page opens, so the cells are queued and run then.

## Use a plugin for many notebooks

A plugin is a function, so there is nothing to register or install. There are three ways to have one at hand:

- **For a folder of notebooks.** A folder named `.bbook/` next to the notebooks holds the configuration for all of them, and its `book.jl` is their plugin.
- **In a file.** Keep the plugin in one file, for example a copy of an example's `book.jl`, and include it from the `book.jl` of each notebook:

  ```julia
  include(joinpath(homedir(), "bonitobook", "realbook.jl"))
  book -> RealBooks.RealBook(book; author = "Me")
  ```

  After a change to the shared file, save `book.jl` again or restart Julia, so that BonitoBook evaluates it again.
- **In a package.** Put the plugin into a package of your own. It does not have to be registered, `Pkg.develop(path = "MyPlugins")` adds it to a project. Then `book.jl` is `using MyPlugins` and the plugin, or you pass it when you open a notebook: `BonitoBook.book("notes.md"; plugin = MyPlugins.RealBook)`.

## Style a plugin

The notebook's `style.jl` applies with every plugin, see the [styling guide](https://bonitobook.org/website/howto/customize-styling/). A plugin brings its own CSS and defaults with one method. In `book.jl`, put it above the last line:

```julia
function BonitoBook.plugin_style(::NotesBook, book::BonitoBook.Book; kwargs...)
    css = Styles(CSS(".lab-notes", "max-width" => "60rem", "margin" => "0 auto"))
    return Styles(BonitoBook.notebook_style(book; editor_width = "100%", kwargs...), css)
end
```

`kwargs` are the options that the notebook's `style.jl` passes to `generate_style`. Pass them after your own defaults, so that the notebook's settings win.

[Slideshow](https://bonitobook.org/website/examples/slideshow_example/) · [Draggable cells](https://bonitobook.org/website/examples/draggable_example/) · [Book layout](https://bonitobook.org/website/examples/book-example/)
