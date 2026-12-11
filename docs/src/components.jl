# BonitoBook-style components for the documentation website

using BonitoBook
using BonitoBook: Styles, CSS, DOM

# Header component with BonitoBook styling
function Header(title::String, navbar)
    return DOM.header(
        DOM.div(
            DOM.a(
                DOM.img(src=LOGO, alt="", class="brand-mark"),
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
function NavBar(items::Vector{Pair{String,String}})
    nav_items = map(items) do (label, href)
        DOM.a(
            label,
            href=Bonito.Link(href),
            class="nav-item"
        )
    end

    return DOM.nav(
        nav_items...,
        aria_label="Documentation",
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
function Page(content, title::String="BonitoBook")
    navbar = NavBar([
        "Home" => "/",
        "Examples" => "/examples",
        "Guides" => "/howto",
        "Blog" => "/blog"
    ])

    return DOM.div(
        PageStyles,
        Header("BonitoBook", navbar),
        DOM.main(
            content,
            class="main-content"
        ),
        class="bonitobook-page"
    )
end

# Define page styles using BonitoBook's approach - directly matching style.jl
const PageStyles = Styles(
    # Website-specific variables
    CSS(
        ":root",
        "--header-height" => "72px",
        "--content-padding" => "clamp(1.25rem, 4vw, 2.5rem)",
        "--card-gap" => "20px",
        "--max-content-width" => "1320px",
    ),

    # Light theme
    CSS(
        "@media (prefers-color-scheme: light)",
        CSS(
            ":root",
            "--site-bg-primary" => "#f8f7ff",
            "--site-surface" => "#ffffff",
            "--site-text-primary" => "#221b40",
            "--site-text-secondary" => "#514a69",
            "--site-border-primary" => "#e0dcef",
            "--site-border-secondary" => "#ccc",
            "--site-shadow-soft" => "0 8px 26px rgba(43, 26, 93, 0.09)",
            "--site-shadow-button" => "0 2px 4px rgba(0, 0, 0, 0.2)",
            "--site-shadow-inset" => "inset 2px 2px 5px rgba(0, 0, 0, 0.5)",
            "--site-hover-bg" => "#eeebfc",
            "--site-menu-hover-bg" => "rgba(0, 0, 0, 0.05)",
            "--site-accent" => "#5734b2",
            "--site-accent-text" => "#fff",
            "--site-animation-glow" => "0 8px 24px rgba(87, 52, 178, 0.14)",
            "--site-hero-start" => "#ede7ff",
            "--site-hero-end" => "#ffeae2",
            "--site-feature-colors" => "linear-gradient(90deg, #c68222, #c24778, #6744c4, #207bba)",
            "--site-icon-color" => "#666666",
            "--site-icon-hover-color" => "#333333",
            "--site-icon-filter" => "none",
            "--site-icon-hover-filter" => "brightness(0.7)",
            "--site-scrollbar-track" => "#f1f1f1",
            "--site-scrollbar-thumb" => "#c1c1c1",
            "--site-scrollbar-thumb-hover" => "#a8a8a8",
        )
    ),

    # Dark theme
    CSS(
        "@media (prefers-color-scheme: dark)",
        CSS(
            ":root",
            "--site-bg-primary" => "#151228",
            "--site-surface" => "#201a36",
            "--site-text-primary" => "#f6f1ff",
            "--site-text-secondary" => "#c9bfdc",
            "--site-border-primary" => "#3c3255",
            "--site-border-secondary" => "rgba(255, 255, 255, 0.1)",
            "--site-shadow-soft" => "0 8px 26px rgba(9, 6, 24, 0.32)",
            "--site-shadow-button" => "0 2px 6px rgba(9, 6, 24, 0.24)",
            "--site-shadow-inset" => "inset 2px 2px 3px rgba(0, 0, 0, 0.5)",
            "--site-hover-bg" => "rgba(255, 255, 255, 0.1)",
            "--site-menu-hover-bg" => "rgba(255, 255, 255, 0.05)",
            "--site-accent" => "#c8acff",
            "--site-accent-text" => "#21103e",
            "--site-animation-glow" => "0 8px 24px rgba(155, 109, 255, 0.20)",
            "--site-hero-start" => "#302151",
            "--site-hero-end" => "#50283d",
            "--site-feature-colors" => "linear-gradient(90deg, #ffca76, #f088a7, #b491ff, #65bdec)",
            "--site-icon-color" => "#cccccc",
            "--site-icon-hover-color" => "#ffffff",
            "--site-icon-filter" => "invert(1)",
            "--site-icon-hover-filter" => "invert(1) brightness(1.2)",
            "--site-scrollbar-track" => "#2d2d2d",
            "--site-scrollbar-thumb" => "#555555",
            "--site-scrollbar-thumb-hover" => "#777777",
        )
    ),
    # Global reset and base styles
    CSS(
        "*",
        "box-sizing" => "border-box"
    ),
    CSS(
        "html",
        "background-color" => "var(--site-bg-primary)",
        "color" => "var(--site-text-primary)"
    ),
    CSS(
        "body",
        "margin" => "0",
        "padding" => "0",
        "font-family" => "'Inter', 'Roboto', 'Arial', sans-serif",
        "background-color" => "var(--site-bg-primary)",
        "color" => "var(--site-text-primary)",
        "line-height" => "1.6"
    ),
    CSS(
        "*",
        "color" => "inherit"
    ),
    CSS(
        "a",
        "text-decoration" => "none",
        "color" => "inherit"
    ),

    # BonitoBook scrollbar styling
    CSS(
        "::-webkit-scrollbar",
        "width" => "12px"
    ),
    CSS(
        "::-webkit-scrollbar-track",
        "background" => "var(--site-scrollbar-track)"
    ),
    CSS(
        "::-webkit-scrollbar-thumb",
        "background-color" => "var(--site-scrollbar-thumb)",
        "border-radius" => "6px",
        "border" => "2px solid var(--site-scrollbar-track)"
    ),
    CSS(
        "::-webkit-scrollbar-thumb:hover",
        "background-color" => "var(--site-scrollbar-thumb-hover)"
    ),
    # Firefox scrollbar
    CSS(
        "*",
        "scrollbar-width" => "thin",
        "scrollbar-color" => "var(--site-scrollbar-thumb) var(--site-scrollbar-track)"
    ),

    CSS(
        ".bonitobook-header",
        "background" => "var(--site-surface)",
        "border-bottom" => "1px solid var(--site-border-primary)",
        "position" => "sticky",
        "top" => "0",
        "z-index" => "100"
    ),
    CSS(
        ".header-content",
        "display" => "flex",
        "align-items" => "center",
        "justify-content" => "space-between",
        "flex-wrap" => "wrap",
        "min-height" => "var(--header-height)",
        "max-width" => "var(--max-content-width)",
        "padding" => "0.6rem var(--content-padding)",
        "margin" => "0 auto"
    ),
    CSS(
        ".header-title",
        "display" => "inline-flex",
        "align-items" => "center",
        "gap" => "0.65rem",
        "font-size" => "1.5rem",
        "font-weight" => "700",
        "color" => "var(--site-text-primary)"
    ),
    CSS(".brand-mark", "width" => "2.3rem", "height" => "2.3rem", "object-fit" => "contain"),

    # Navigation styles
    CSS(
        ".bonitobook-navbar",
        "display" => "flex",
        "align-items" => "center",
        "justify-content" => "center",
        "flex-wrap" => "wrap",
    ),
    CSS(
        ".nav-item",
        "text-decoration" => "none",
        "color" => "var(--site-text-primary)",
        "font-weight" => "500",
        "padding" => "10px 16px",
        "border-radius" => "6px",
        "transition" => "all 0.2s ease",
        "white-space" => "nowrap"
    ),
    CSS(
        ".nav-item:hover",
        "background-color" => "var(--site-hover-bg)",
        "color" => "var(--site-accent)"
    ),

    # Main content styles
    CSS(
        ".bonitobook-page",
        "min-height" => "100vh",
        "width" => "100%",
        "background-color" => "var(--site-bg-primary)",
        "color" => "var(--site-text-primary)"
    ),
    CSS(
        ".main-content",
        "margin" => "0 auto",
    ),
    CSS(
        ".example-notebook",
        "max-width" => "var(--max-content-width)",
        "margin" => "0 auto",
        "padding" => "var(--content-padding)"
    ),
    CSS(
        ".example-notebook .markdown-body [id]",
        "scroll-margin-top" => "calc(var(--header-height) + 1rem)"
    ),
    CSS(
        ".example-notebook .draggable-canvas",
        "width" => "100%",
        "overflow" => "auto"
    ),

    # Hero section styles
    CSS(
        ".hero-section",
        "box-sizing" => "border-box",
        "display" => "grid",
        "grid-template-columns" => "minmax(0, 5fr) minmax(0, 4fr)",
        "gap" => "clamp(1.5rem, 5vw, 4rem)",
        "align-items" => "center",
        "width" => "calc(100% - 2 * var(--content-padding))",
        "max-width" => "var(--max-content-width)",
        "margin" => "clamp(1rem, 3vw, 2rem) auto 0",
        "padding" => "clamp(1.5rem, 4vw, 3rem)",
        "background" => "linear-gradient(122deg, var(--site-hero-start), var(--site-hero-end))",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "18px"
    ),
    CSS(
        ".hero-title",
        "font-size" => "clamp(2.4rem, 4.7vw, 4.4rem)",
        "font-weight" => "750",
        "line-height" => "1.06",
        "letter-spacing" => "-0.045em",
        "margin" => "0 0 1.15rem",
        "color" => "var(--site-text-primary)"
    ),
    CSS(
        ".hero-subtitle",
        "font-size" => "clamp(1rem, 1.6vw, 1.2rem)",
        "color" => "var(--site-text-secondary)",
        "max-width" => "36rem",
        "margin" => "0 0 1.65rem",
        "line-height" => "1.6"
    ),
    CSS(
        ".hero-buttons",
        "display" => "flex",
        "gap" => "0.75rem",
        "flex-wrap" => "wrap"
    ),
    # BonitoBook-style buttons
    CSS(
        ".hero-button",
        "display" => "inline-flex",
        "align-items" => "center",
        "justify-content" => "center",
        "background-color" => "var(--site-accent)",
        "color" => "var(--site-accent-text)",
        "padding" => "12px 24px",
        "border-radius" => "8px",
        "text-decoration" => "none",
        "font-weight" => "500",
        "transition" => "all 0.2s ease",
        "border" => "none",
        "cursor" => "pointer",
        "box-shadow" => "var(--site-shadow-button)",
        "font-size" => "16px",
        "font-family" => "inherit",
        "min-width" => "120px"
    ),
    CSS(
        ".hero-button:hover",
        "background-color" => "var(--site-hover-bg)",
        "color" => "var(--site-accent)",
        "transform" => "translateY(-1px)",
        "box-shadow" => "0 4px 12px rgba(3, 102, 214, 0.3)"
    ),
    CSS(
        ".hero-button:active",
        "transform" => "translateY(0px)",
        "box-shadow" => "var(--site-shadow-inset)"
    ),
    CSS(
        ".hero-button-secondary",
        "background-color" => "var(--site-surface)",
        "color" => "var(--site-text-primary)",
        "border" => "1px solid var(--site-border-secondary)",
        "box-shadow" => "var(--site-shadow-button)"
    ),
    CSS(
        ".hero-button-secondary:hover",
        "background-color" => "var(--site-hover-bg)",
        "border-color" => "var(--site-accent)",
        "color" => "var(--site-accent)",
        "transform" => "translateY(-1px)"
    ),
    CSS(
        ".hero-demo",
        "display" => "block",
        "width" => "min(100%, 470px)",
        "justify-self" => "center",
        "aspect-ratio" => "1850 / 1450",
        "object-fit" => "contain",
        "background-color" => "#1c182a",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "12px",
        "box-shadow" => "var(--site-shadow-soft)"
    ),
    CSS(
        ".feature-overview",
        "max-width" => "var(--max-content-width)",
        "margin" => "0 auto",
        "padding" => "1.5rem var(--content-padding) 2rem"
    ),
    CSS(
        ".feature-grid",
        "display" => "grid",
        "grid-template-columns" => "repeat(auto-fit, minmax(min(100%, 12rem), 1fr))",
        "gap" => "0.85rem",
        "padding-top" => "0.35rem"
    ),
    CSS(
        ".feature-card",
        "background" => "var(--site-surface)",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "10px",
        "padding" => "1rem",
        "box-shadow" => "var(--site-shadow-soft)"
    ),
    CSS(
        ".feature-card::before",
        "content" => "''",
        "display" => "block",
        "width" => "2.5rem",
        "height" => "0.22rem",
        "margin-bottom" => "0.8rem",
        "border-radius" => "1rem",
        "background" => "var(--site-feature-colors)"
    ),
    CSS(".feature-card h3", "font-size" => "1.05rem", "line-height" => "1.35", "margin" => "0 0 0.35rem"),
    CSS(".feature-card p", "color" => "var(--site-text-secondary)", "line-height" => "1.5", "margin" => "0"),

    # Example card styles
    CSS(
        ".examples-grid",
        "display" => "grid",
        "grid-template-columns" => "repeat(auto-fill, minmax(300px, 1fr))",
        "gap" => "var(--card-gap)",
        "margin-top" => "40px"
    ),
    CSS(".example-content",
        "max-width" => "1200px",
        "margin" => "0 auto",
        "padding" => "var(--content-padding)"
    ),
    CSS(
        ".example-card",
        "background-color" => "var(--site-surface)",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "10px",
        "padding" => "24px",
        "transition" => "all 0.2s ease-out",
        "box-shadow" => "var(--site-shadow-soft)",
        "position" => "relative",
        "overflow" => "hidden",
        "width" => "fit-content",
        "max-width" => "400px",
    ),
    CSS(
        ".example-card:hover",
        "transform" => "translateY(-2px)",
        "box-shadow" => "var(--site-animation-glow)",
        "border-color" => "var(--site-accent)"
    ),
    CSS(
        ".example-card::before",
        "content" => "''",
        "position" => "absolute",
        "top" => "0",
        "left" => "-100%",
        "width" => "100%",
        "height" => "2px",
        "background" => "linear-gradient(90deg, transparent, var(--site-accent), transparent)",
        "transition" => "left 0.5s ease"
    ),
    CSS(
        ".example-card:hover::before",
        "left" => "100%"
    ),
    CSS(
        ".example-title",
        "margin" => "0 0 12px 0",
        "font-size" => "1.25rem",
        "font-weight" => "600",
        "color" => "var(--site-text-primary)"
    ),
    CSS(
        ".example-description",
        "margin" => "0 0 20px 0",
        "color" => "var(--site-text-secondary)",
        "line-height" => "1.6"
    ),
    CSS(
        ".example-link",
        "display" => "inline-flex",
        "align-items" => "center",
        "justify-content" => "center",
        "background-color" => "var(--site-surface)",
        "color" => "var(--site-accent)",
        "text-decoration" => "none",
        "font-weight" => "500",
        "padding" => "8px 16px",
        "border" => "1px solid var(--site-accent)",
        "border-radius" => "8px",
        "transition" => "all 0.2s ease",
        "box-shadow" => "var(--site-shadow-button)",
        "font-size" => "14px",
        "min-width" => "100px"
    ),
    CSS(
        ".example-link:hover",
        "background-color" => "var(--site-accent)",
        "color" => "var(--site-accent-text)",
        "transform" => "translateY(-1px)",
        "box-shadow" => "0 4px 12px rgba(3, 102, 214, 0.3)"
    ),
    CSS(
        ".example-link:active",
        "transform" => "translateY(0px)",
        "box-shadow" => "var(--site-shadow-inset)"
    ),

    # Blog styles
    CSS(
        ".blog-content",
        "max-width" => "800px",
        "margin" => "0 auto",
        "padding" => "var(--content-padding)",
        "display" => "flex",
        "flex-direction" => "column",
        "align-items" => "center"
    ),
    CSS(
        ".blog-list",
        "width" => "100%",
        "display" => "flex",
        "flex-direction" => "column",
        "gap" => "24px",
        "margin-top" => "40px"
    ),
    CSS(
        ".blog-card",
        "width" => "100%",
        "background-color" => "var(--site-bg-primary)",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "10px",
        "padding" => "24px",
        "transition" => "all 0.2s ease",
        "box-shadow" => "var(--site-shadow-soft)"
    ),
    CSS(
        ".blog-card:hover",
        "box-shadow" => "var(--site-animation-glow)",
        "border-color" => "var(--site-accent)"
    ),

    # Section styles
    CSS(
        ".section",
        "margin" => "60px 0"
    ),
    CSS(
        ".section-title",
        "font-size" => "2rem",
        "font-weight" => "700",
        "margin-bottom" => "20px",
        "color" => "var(--site-text-primary)"
    ),
    CSS(
        ".section-content",
        "color" => "var(--site-text-secondary)",
        "line-height" => "1.8",
        "font-size" => "1.1rem"
    ), CSS(
        "code",
        "font-family" => "'Monaco', 'Menlo', 'Ubuntu Mono', 'Consolas', monospace",
        "font-size" => "0.9em",
        "background-color" => "var(--site-menu-hover-bg)",
        "padding" => "2px 6px",
        "border-radius" => "4px",
        "border" => "1px solid var(--site-border-primary)"
    ),
    CSS(
        "pre code",
        "background-color" => "transparent",
        "padding" => "0",
        "border" => "none"
    ),
    # Dark theme code adjustments
    CSS(
        "@media (prefers-color-scheme: dark)",
        CSS(
            "code",
            "background-color" => "var(--site-menu-hover-bg)",
            "color" => "var(--site-text-primary)"
        )
    ),

    # Getting Started InlineBook styling
    CSS(
        ".getting-started-inline",
        "background-color" => "var(--site-bg-primary)",
        "border" => "1px solid var(--site-border-primary)",
        "border-radius" => "10px",
        "max-width" => "62rem",
        "padding" => "var(--content-padding)",
        "margin" => "1.25rem auto 2rem",
        "scroll-margin-top" => "calc(var(--header-height) + 1rem)",
        "box-shadow" => "var(--site-shadow-soft)"
    ),
    CSS(
        ".getting-started-inline .cell-editor-container",
        "margin-bottom" => "20px",
        "width" => "100% !important",
        "max-width" => "100% !important",
        "min-width" => "0 !important"
    ),
    CSS(
        ".getting-started-inline .cell-editor",
        "width" => "100% !important",
        "max-width" => "100% !important"
    ),
    CSS(
        ".getting-started-inline .book-cells-area .fit-content",
        "width" => "100% !important",
        "max-width" => "100% !important"
    ),
    CSS(
        ".getting-started-inline .cell-output",
        "background-color" => "var(--site-menu-hover-bg)",
        "border-radius" => "6px",
        "border" => "1px solid var(--site-border-primary)"
    ),
    CSS(
        ".getting-started-inline .markdown-body",
        "padding" => "clamp(0.75rem, 2vw, 1.5rem)"
    ),
    CSS(
        ".cell-output canvas[data-jp-suppress-context-menu]",
        "max-width" => "100%",
        "height" => "auto"
    ),
    CSS(
        ".getting-started-inline .hover-buttons",
        "display" => "none !important"
    ),
    CSS(
        ".getting-started-inline .new-cell-menu",
        "display" => "none !important"
    ),

    # Responsive design
    CSS(
        "@media (max-width: 768px)",
        CSS(".hero-section", "grid-template-columns" => "1fr"),
        CSS(".example-notebook .real-book-container", "flex-direction" => "column"),
        CSS(".example-notebook .book-toc-sidebar", "width" => "100% !important", "max-height" => "15rem"),
        CSS(".examples-grid", "grid-template-columns" => "1fr !important"),
        CSS(":root", "--content-padding" => "20px"),
        CSS(".getting-started-inline", "padding" => "20px"),
        # Force embedded books to use container width, not viewport width
        CSS(
            ".getting-started-inline .markdown-body",
            "max-width" => "100% !important",
            "overflow-wrap" => "break-word !important"
        ),
        CSS(
            ".getting-started-inline .markdown-body *",
            "max-width" => "100% !important"
        )
    ),
    CSS(
        "@media (max-width: 480px)",
        CSS(".bonitobook-header", "position" => "relative"),
        CSS(".header-content", "gap" => "0.3rem"),
        CSS(".getting-started-inline", "scroll-margin-top" => "0"),
        CSS(".nav-item", "padding" => "0.5rem", "font-size" => "0.9rem"),
        CSS(
            ".getting-started-inline .cell-editor",
            "padding" => "5px !important"
        ),
        CSS(
            ".getting-started-inline .book-cells-area",
            "padding" => "10px !important"
        )
    )
)
