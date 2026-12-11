function index()
    hero = DOM.section(
        DOM.h2("Interactive notebooks for Julia", class="hero-title"),
        DOM.p("Write Markdown notebooks, run Julia and Python cells, and explore interactive Makie plots from your browser.",
            class="hero-subtitle"),
        DOM.div(
            DOM.a("Get started"; href="#getting-started", class="hero-button"),
            DOM.a("Browse examples"; href=Bonito.Link("/examples"), class="hero-button hero-button-secondary"),
            class="hero-buttons"
        ),
        class="hero-section"
    )

    getting_started = notebook(joinpath(@__DIR__, "..", "examples", "intro.md"); replace_style=true)
    content = DOM.div(
        hero,
        DOM.section(getting_started; id="getting-started", class="getting-started-inline")
    )
    return Page(content, "BonitoBook")
end
