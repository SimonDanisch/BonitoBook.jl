````markdown (editor=false, logging=false, output=true, id=1)
# Create a slideshow

BonitoBook's Slideshow plugin presents a Markdown notebook as a sequence of slides. Put a horizontal rule (`---`) on its own line between slides.

## Open a presentation

```julia
using BonitoBook

BonitoBook.book("slides.md"; plugin=BonitoBook.SlideshowBooks)
```

The plugin writes a `book.jl` wrapper into the notebook's configuration folder when needed. Open the saved file again with `BonitoBook.book("slides.md")` to reuse it.

Use the left and right arrow keys outside the cell editor to move between slides. Click the progress bar to jump to a slide or scroll through the presentation.

## Customize and share

Use the [plugin template](https://github.com/SimonDanisch/BonitoBook.jl/blob/main/docs/plugin_template_system.md) to start with a local copy of the Slideshow styles. The wrapper also accepts `branding_text`, `branding_logo`, and `footer_text`.

Run your cells before presenting or exporting. A static export contains their evaluated output. Keep the notebook open in a Julia session when you need to re-run code or use Julia callbacks during the talk.

[View the Makie slideshow example](https://bonitobook.org/website/examples/slideshow_example/)

````
