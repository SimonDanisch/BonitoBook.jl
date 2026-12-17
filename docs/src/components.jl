# BonitoBook-style components for the documentation website

using BonitoBook
using BonitoBook: Styles, CSS, DOM

const SITE_STYLES = Asset(asset_path("site.css"))
const SITE_FONT = Styles(CSS("@font-face",
    "font-family" => "'Source Sans 3'",
    "src" => Asset(asset_path("fonts", "source-sans-3.woff2")),
    "font-style" => "normal",
    "font-weight" => "400 700",
    "font-display" => "swap"))

# Header component with BonitoBook styling
function Header(title::String, navbar)
    return DOM.header(
        DOM.div(
            DOM.a(
                DOM.img(src=LOGO, alt="", width=32, height=32, class="brand-mark"),
                DOM.span(title);
                href=Bonito.Link("/"), class="header-title"
            ),
            navbar,
            class="header-content"
        ),
        class="bonitobook-header"
    )
end

# Navigation bar component
function NavBar(items::Vector{Pair{String,String}}, current)
    nav_items = map(items) do (label, href)
        DOM.a(
            label,
            href=Bonito.Link(href),
            ariaCurrent=current == href ? "page" : "false",
            class="nav-item"
        )
    end

    return DOM.nav(
        nav_items...,
        ariaLabel="Documentation",
        class="bonitobook-navbar"
    )
end

# Card component for examples
function ExampleCard(title::AbstractString, description::AbstractString, route::AbstractString)
    return DOM.div(
        DOM.h2(title, class="example-title"),
        DOM.p(description, class="example-description"),
        DOM.a(
            "Open $title",
            href=Bonito.Link(route),
            class="example-link"
        ),
        class="example-card"
    )
end

# Page wrapper with consistent layout
function Page(content, current)
    navbar = NavBar([
        "Home" => "/",
        "Examples" => "/examples",
        "Guides" => "/howto",
        "Blog" => "/blog"
    ], current)

    return DOM.div(
        SITE_STYLES,
        SITE_FONT,
        Header("BonitoBook", navbar),
        DOM.main(
            content,
            class="main-content"
        ),
        class="bonitobook-page"
    )
end
