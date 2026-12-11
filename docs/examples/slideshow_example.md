```markdown (editor=false, logging=false, output=true, id=1)
# Plotting with Makie

This BonitoBook slideshow uses WGLMakie to display figures in the browser. Use the arrow keys or the progress bar to move between slides. To edit or re-run the examples, open this notebook locally with WGLMakie and Distributions installed.

---
```
```julia (editor=true, logging=false, output=false, id=2)
using WGLMakie, Distributions, Random
rng = Xoshiro(42)
```
```markdown (editor=false, logging=false, output=true, id=3)
## Arrange plots in a figure

Use Makie's layout to place a scatter plot and a line plot side by side.
```
```julia (editor=true, logging=false, output=true, id=4)
x = 1:20
y = x .+ 2 .* randn(rng, 20)

fig = Figure(size=(680, 320))
scatter(fig[1, 1], x, y; axis=(title="Observations",), color=:steelblue)
lines(fig[1, 2], x, 2 .* x; axis=(title="Linear trend",), color=:darkorange)
fig
```
```markdown (editor=false, logging=false, output=true, id=5)
---

## Compare distributions

A histogram summarizes samples from a normal distribution. A density plot shows samples from a gamma distribution.
```
```julia (editor=true, logging=false, output=true, id=6)
fig = Figure(size=(680, 320))
hist(fig[1, 1], randn(rng, 1000); bins=30,
    axis=(title="Normal samples",), color=(:steelblue, 0.8))
density(fig[1, 2], rand(rng, Gamma(2, 1), 1000);
    axis=(title="Gamma samples",), color=(:darkorange, 0.6))
fig
```
```markdown (editor=false, logging=false, output=true, id=7)
---

## Explore a 3D surface

Drag to rotate and scroll to zoom.
```
```julia (editor=true, logging=false, output=true, id=8)
x = range(-3, 3; length=51)
y = range(-3, 3; length=51)
z = [sinc(hypot(a, b) / π) for a in x, b in y]
surface(x, y, z; colormap=:plasma, figure=(size=(650, 400),))
```
```markdown (editor=false, logging=false, output=true, id=9)
---

## Customize a plot

Makie can apply a theme to a single figure. Use `with_theme` to keep the theme local to this cell.
```
```julia (editor=true, logging=false, output=true, id=10)
with_theme(theme_dark()) do
    x = range(0, 4π; length=350)
    fig, ax, _ = lines(x, sin.(x); label="sin(x)", color=:cyan, linewidth=3,
        figure=(size=(650, 320),), axis=(xlabel="x", ylabel="Amplitude"))
    lines!(ax, x, cos.(x); label="cos(x)", color=:magenta, linewidth=3, linestyle=:dash)
    axislegend(ax)
    fig
end
```
```markdown (editor=false, logging=false, output=true, id=11)
---

Continue with the [Makie documentation](https://docs.makie.org/stable/) for more plot types and layout examples.
```
