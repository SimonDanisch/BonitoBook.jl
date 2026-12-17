# Write a notebook plugin

A plugin wraps a regular notebook and defines how to render it. Cells, data, and code still belong to the underlying `BonitoBook.Book`.

## Add a layout to a notebook

For `notes.md`, put the following in `.notes-bbook/book.jl`. The loader also looks for `.bbook/book.jl` when you share a configuration folder across notebooks.

```julia
module NotesLayout

using Bonito, BonitoBook

struct NotesBook <: BonitoBook.AbstractBook
    book::BonitoBook.Book
    title::String
end

function create_book(book::BonitoBook.Book; title="Lab notes", kwargs...)
    return NotesBook(book, title)
end

function Bonito.jsrender(session::Session, layout::NotesBook)
    setup = BonitoBook.standard_setup!(session, layout.book)
    content = DOM.main(DOM.h1(layout.title), layout.book.cells...; class="lab-notes")
    return Bonito.jsrender(session, DOM.div(setup, content))
end

end
```

Open the file with `BonitoBook.book("notes.md"; title="Experiment 1")`. BonitoBook creates the underlying book, then passes it and the plugin's keyword arguments to the layout module's `create_book` function.

To select an existing plugin explicitly, pass its module as `plugin`.

```julia
using BonitoBook

BonitoBook.book("slides.md"; plugin=BonitoBook.SlideshowBooks, branding_text="Lab meeting")
```

## Style or reuse the layout

Keep the theme in `style.jl` and scope layout rules to the wrapper class, such as `.lab-notes`. Start with [the styling guide](https://bonitobook.org/website/howto/customize-styling/). To copy a packaged plugin's styles and assets into a notebook, use [plugin templates](https://github.com/SimonDanisch/BonitoBook.jl/blob/main/docs/plugin_template_system.md).

[Slideshow](https://bonitobook.org/website/examples/slideshow_example/) · [Draggable cells](https://bonitobook.org/website/examples/draggable_example/) · [Book layout](https://bonitobook.org/website/examples/book-example/)
