const EXAMPLES = [
    ("intro", "Getting started", "Open a Markdown notebook, plot with Makie, and pass data from Python to Julia."),
    ("sunny", "Spin-wave simulations", "Explore a Sunny.jl notebook imported from Jupyter and plotted with WGLMakie."),
    ("book-example", "Book layout", "See a document layout with chapters, a table of contents, and print styling."),
    ("draggable_example", "Draggable cells", "Arrange notebook cells on a canvas with a custom layout."),
    ("slideshow_example", "Makie slideshow", "Navigate a presentation with 2D and 3D plots.")
]

function examples()
    content = DOM.div(
        DOM.section(
            DOM.h1("Examples", class="section-title"),
            DOM.p("Browse rendered notebooks and use the Markdown sources to run them locally.", class="section-content")
        ),
        DOM.div([ExampleCard(title, description, "/examples/$slug") for (slug, title, description) in EXAMPLES];
            class="examples-grid"),
        class="example-content"
    )
    return Page(content, "BonitoBook Examples")
end

function add_example_routes!(routes)
    for (slug, title, _) in EXAMPLES
        file = joinpath(@__DIR__, "..", "examples", "$slug.md")
        routes["/examples/$slug"] = App(title=title) do
            Page(DOM.div(notebook(file); class="example-notebook"), title)
        end
    end
    return routes
end
