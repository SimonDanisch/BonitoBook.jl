```markdown (editor=false, logging=false, output=true, id=1)
# Draggable cells

This notebook shows its cells as cards on a canvas instead of in a column. Drag a card by the handle above it to arrange the plots and the drawing widget.

The layout is a plugin in a single file, `book.jl` in the notebook's folder. Copy that file into the folder of another notebook to use the layout there.
```
```julia (editor=true, logging=false, output=true, id=2)
# A line plot. Drag the card by the handle above it.
using WGLMakie
x = 1:10
y = x.^2
fig = Figure(size=(400, 300))
ax = Axis(fig[1, 1], xlabel="x", ylabel="y", title="Quadratic Function")
lines!(ax, x, y, linewidth=3, color=:blue)
scatter!(ax, x, y, color=:red, markersize=8)
fig
```
```julia (editor=true, logging=false, output=true, id=3)
# A histogram on a card of its own
using WGLMakie, Statistics
data = randn(100)
fig = Figure(size=(400, 300))
ax = Axis(fig[1, 1], xlabel="Value", ylabel="Frequency", title="Random Data Distribution")
hist!(ax, data, bins=20, color=(:blue, 0.7), strokewidth=1, strokecolor=:black)
fig
```
```julia (editor=true, logging=false, output=true, id=4)
# A widget from `include.jl`: the buttons add shapes to move and resize
DrawingWidget(200, 200)
```
