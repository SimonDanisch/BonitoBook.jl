# BonitoBook Quickstart

This quickstart guide will walk you through the basics of using BonitoBook.

## Creating Cells

You can create Julia cells:

```julia
println("Hello from BonitoBook!")
```

And Markdown cells to document your work:

```markdown
# My Analysis

This is a **markdown** cell with *formatting*.
```

## Interactive Widgets

BonitoBook supports interactive widgets:

```julia
using BonitoBook.Bonito

slider = Slider(1:100; value=50)
DOM.div(slider, DOM.p("Value: ", slider.value))
```

## Plotting

Install WGLMakie in your Julia project to display Makie plots in the notebook.

```julia
using WGLMakie

x = range(0, 2π; length=100)
y = sin.(x)

lines(x, y, axis=(title="Sine Wave",))
```

See the [examples](https://bonitobook.org/website/examples/) for more notebook layouts and plots.
