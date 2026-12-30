const GUIDES = [
    ("customize-styling", "Customize notebook styling", "Change theme colors, typography, and layout in style.jl."),
    ("slideshow-presentation", "Create a slideshow", "Split a Markdown notebook into slides and present it in the browser."),
    ("bonitobook-plugin", "Show a notebook with a plugin", "Use a plugin, reuse the layout of an example, or write your own."),
    ("notebook-site", "Build a site from several notebooks", "Turn a list of notebooks into linked pages, served or as static files."),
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
    return Page(content, "/howto")
end

function add_howto_routes!(routes)
    for (slug, title, _) in GUIDES
        file = joinpath(@__DIR__, "..", "howto", "$slug.md")
        routes["/howto/$slug"] = App(title=title) do
            Page(DOM.div(notebook(file); class="example-notebook"), "/howto")
        end
    end
    return routes
end
