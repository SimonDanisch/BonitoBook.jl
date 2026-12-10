# BonitoBook

[![Build Status](https://github.com/SimonDanisch/BonitoBook.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/SimonDanisch/BonitoBook.jl/actions/workflows/CI.yml?query=branch%3Amain)

[website](https://bonitobook.org/website/)

```julia
using Pkg
Pkg.add(url = "https://github.com/SimonDanisch/BonitoBook.jl/")
using BonitoBook
# Usage:
BonitoBook.book("new-notebook.md") # non existing files create a new notebook
# Example notebooks:
path = normpath(joinpath(dirname(pathof(BonitoBook)), "..", "docs", "examples"))
BonitoBook.book(joinpath(path, "intro.md"))
BonitoBook.book(joinpath(path, "sunny.md"))
BonitoBook.book(joinpath(path, "book-example.md"))
BonitoBook.book(joinpath(path, "slideshow_example.md"))
```


## License

BonitoBook.jl is available under the [MIT License](LICENSE).
