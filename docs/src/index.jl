function index()
    hero = DOM.section(
        DOM.div(
            DOM.h1("Interactive notebooks for Julia", class="hero-title"),
            DOM.p("Write Markdown notebooks, run Julia and Python cells, and explore interactive Makie plots in your browser.",
                class="hero-subtitle"),
            DOM.div(
                DOM.a("Get started"; href="#getting-started", class="hero-button"),
                DOM.a("Browse examples"; href=Bonito.Link("/examples"), class="hero-button hero-button-secondary"),
                class="hero-buttons"
            ),
            class="hero-copy"
        ),
        DOM.video(
            src=Asset(asset_path("book-demo.mp4")),
            poster=Asset(asset_path("book-demo-poster.webp")),
            aria_label="BonitoBook demo",
            controls=true, muted=true, playsinline=true, preload="metadata",
            class="hero-demo"
        ),
        class="hero-section"
    )

    features = [
        ("Live code editing", "Edit Julia, Python, and Markdown cells with syntax highlighting and rich output."),
        ("Interactive plotting", "Explore Makie figures and connect plots to Bonito widgets."),
        ("Customizable", "Style notebooks with CSS and arrange cells to fit your workflow."),
        ("Export and share", "Share a notebook as HTML, Markdown, Jupyter, Quarto, or PDF."),
        ("Extensible", "Build custom widgets, dashboards, and notebook layouts.")
    ]
    overview = DOM.section(
        DOM.h2("Why BonitoBook?", class="section-title"),
        DOM.div(map(features) do (title, description)
            DOM.div(DOM.h3(title), DOM.p(description); class="feature-card")
        end; class="feature-grid"),
        class="feature-overview"
    )

    getting_started = notebook(joinpath(@__DIR__, "..", "examples", "intro.md"); replace_style=true)
    content = DOM.div(
        hero,
        overview,
        DOM.section(getting_started; id="getting-started", class="getting-started-inline")
    )
    return Page(content, "BonitoBook")
end
