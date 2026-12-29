# BonitoBook-style components for the documentation website

using BonitoBook
using BonitoBook: Styles, CSS, DOM

const REPOSITORY = "https://github.com/SimonDanisch/BonitoBook.jl"
const SITE_STYLES = Asset(asset_path("site.css"))
const SITE_FONT = Styles(CSS("@font-face",
    "font-family" => "'Source Sans 3'",
    "src" => Asset(asset_path("fonts", "source-sans-3.woff2")),
    "font-style" => "normal",
    "font-weight" => "400 700",
    "font-display" => "swap"))

function ThemeToggle()
    button = DOM.button("Dark mode"; type="button", class="site-theme-toggle", ariaPressed="false")
    setup = js"""
        const button = $button;
        const root = document.documentElement;
        const system = window.matchMedia("(prefers-color-scheme: dark)");
        const key = "bonitobook-theme";
        const saved = localStorage.getItem(key);
        if (saved === "dark" || saved === "light") {
            root.dataset.bonitobookTheme = saved;
            window.dispatchEvent(new Event("bonitobook-theme-change"));
        }

        function update_button() {
            const theme = root.dataset.bonitobookTheme ?? (system.matches ? "dark" : "light");
            button.setAttribute("aria-pressed", theme === "dark");
        }
        update_button();
        system.addEventListener("change", update_button);
        button.addEventListener("click", () => {
            const theme = button.getAttribute("aria-pressed") === "true" ? "light" : "dark";
            root.dataset.bonitobookTheme = theme;
            update_button();
            window.dispatchEvent(new Event("bonitobook-theme-change"));
            localStorage.setItem(key, theme);
        });
    """
    return DOM.div(button, setup)
end

# Header component with BonitoBook styling
function Header(title::String, navbar)
    return DOM.header(
        DOM.div(
            DOM.a(
                DOM.img(src=LOGO, alt="", width=32, height=32, class="brand-mark"),
                DOM.span(title);
                href=Bonito.Link("/"), class="header-title"
            ),
            DOM.div(navbar, ThemeToggle(); class="header-actions"),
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
        DOM.a("GitHub"; href=REPOSITORY, class="nav-item"),
        ariaLabel="Documentation",
        class="bonitobook-navbar"
    )
end

# Footer with the license and the link to the source
function Footer()
    return DOM.footer(
        DOM.div(
            DOM.span("BonitoBook is open source under the ", DOM.a("MIT license"; href="$REPOSITORY/blob/main/LICENSE"), "."),
            DOM.a("Source on GitHub"; href=REPOSITORY),
            class="footer-content"
        ),
        class="bonitobook-footer"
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
        Footer(),
        class="bonitobook-page"
    )
end
