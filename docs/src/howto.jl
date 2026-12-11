const GUIDES = [
    ("customize-styling", "Customize notebook styling", "Change theme colors, typography, and layout in style.jl."),
    ("slideshow-presentation", "Create a slideshow", "Split a Markdown notebook into slides and present it in the browser."),
    ("bonitobook-plugin", "Write a notebook plugin", "Build a custom layout around an existing BonitoBook notebook."),
    ("language-evaluator", "Add a language evaluator", "Connect a language runtime to notebook cells.")
]

function howto()
    content = DOM.div(
        DOM.section(
            DOM.h1("How-to guides", class="section-title"),
            DOM.p("Customize your notebooks and extend BonitoBook.", class="section-content")
        ),
        DOM.div([ExampleCard(title, description, "/howto/$slug") for (slug, title, description) in GUIDES];
            class="examples-grid"),
        class="example-content"
    )
    return Page(content, "BonitoBook How-to Guides")
end

function add_howto_routes!(routes)
    for (slug, title, _) in GUIDES
        file = joinpath(@__DIR__, "..", "howto", "$slug.md")
        routes["/howto/$slug"] = App(title=title) do
            Page(DOM.div(notebook(file); class="example-notebook"), title)
        end
    end
    return routes
end
