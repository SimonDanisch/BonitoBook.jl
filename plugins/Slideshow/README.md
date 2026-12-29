# Slideshow Plugin

`SlideshowBook` shows a notebook as slides:
- a horizontal rule (`---`) in a Markdown cell starts a new slide
- progress bar and keyboard navigation
- slideshow-focused styling
- hidden new-cell controls in presentation mode

## Usage

```julia
using BonitoBook

BonitoBook.book("slides.md"; plugin = SlideshowBook)
```

To make a notebook always open as slides, put this into its `.slides-bbook/book.jl`:

```julia
book -> SlideshowBook(book; branding_text = "Lab meeting")
```

See [Create a slideshow](https://bonitobook.org/website/howto/slideshow-presentation/).
