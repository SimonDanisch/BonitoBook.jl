# Create a slideshow

BonitoBook's `SlideshowBook` plugin presents a Markdown notebook as a sequence of slides. Put a horizontal rule (`---`) on its own line between slides.

## Open a presentation

```julia
using BonitoBook

BonitoBook.book("slides.md"; plugin = SlideshowBook)
```

This shows any notebook as slides, for this call. Nothing is written to the notebook's folder, and `BonitoBook.book("slides.md")` opens the plain notebook again.

Use the left and right arrow keys outside the cell editor to move between slides. Click the progress bar to jump to a slide or scroll through the presentation.

## Always open a notebook as slides

`slides.md` has a configuration folder next to it, `.slides-bbook/`. Put a file `book.jl` into it:

```julia
book -> SlideshowBook(book; branding_text = "Lab meeting", footer_text = "December 2026")
```

Now `BonitoBook.book("slides.md")` opens the slides. `branding_text` and the image file `branding_logo` appear on every slide, `footer_text` at the bottom. Name a logo that lies next to `book.jl` with `branding_logo = joinpath(@__DIR__, "logo.svg")`. To edit the notebook, open it plain with `BonitoBook.book("slides.md"; plugin = identity)`.

## Customize and share

The slides use the notebook's colors, in the light and in the dark theme. The notebook's `style.jl` applies to the slides as well: colors, fonts, and your own CSS rules. See the [styling guide](https://bonitobook.org/website/howto/customize-styling/).

Run your cells before presenting or exporting. A static export contains their evaluated output. Keep the notebook open in a Julia session when you need to re-run code or use Julia callbacks during the talk.

[View the Makie slideshow example](https://bonitobook.org/website/examples/slideshow_example/)
