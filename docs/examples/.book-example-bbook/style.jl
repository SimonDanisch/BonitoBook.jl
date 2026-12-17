realbook_styles = Styles(
    CSS(
        ".real-book-container",
        "display" => "flex",
        "position" => "relative",
        "max-width" => "1400px",
        "margin" => "0 auto",
        "background-color" => "var(--bg-primary)",
        "border-radius" => "4px",
        "border" => "1px solid var(--rule, var(--border-primary))"
    ),
    CSS(
        ".book-toc-sidebar",
        "width" => "clamp(13rem, 24%, 17.5rem)",
        "position" => "sticky",
        "top" => "1rem",
        "align-self" => "flex-start",
        "flex-shrink" => "0",
        "max-height" => "calc(100dvh - 2rem)",
        "overflow-y" => "auto",
        "background" => "var(--surface, var(--bg-secondary))",
        "border-inline-end" => "1px solid var(--rule, var(--border-primary))",
        "padding" => "1rem",
        "font-family" => "var(--reading, var(--text-font))"
    ),
    CSS(
        ".toc-header",
        "color" => "var(--ink, var(--text-primary))",
        "font-size" => "1.05rem",
        "font-weight" => "700",
        "padding" => ".45rem .25rem",
        "cursor" => "pointer"
    ),
    CSS(".book-toc[open] > .toc-header", "margin-bottom" => ".5rem"),
    CSS(
        ".toc-link",
        "text-decoration" => "none",
        "color" => "var(--muted, var(--text-secondary))",
        "display" => "block",
        "padding" => ".35rem .5rem",
        "border-radius" => "4px",
        "font-size" => ".95rem",
        "line-height" => "1.35",
        "overflow-wrap" => "anywhere"
    ),
    CSS(
        ".toc-link.level-1, .toc-link.level-2",
        "color" => "var(--ink, var(--text-primary))",
        "font-weight" => "600"
    ),
    CSS(
        ".toc-link:hover, .toc-link:focus-visible",
        "color" => "var(--accent, var(--accent-blue))",
        "text-decoration" => "underline"
    ),
    CSS(".toc-no-headings", "color" => "var(--text-secondary)"),
    CSS(
        ".academic-content",
        "width" => "100%",
        "display" => "flex",
        "flex-direction" => "column",
        "align-items" => "center",
        "background-color" => "var(--bg-primary)"
    ),
    CSS(
        ".book-main-area",
        "flex" => "1",
        "padding" => "clamp(1rem, 4vw, 3rem)",
        "display" => "flex",
        "flex-direction" => "column",
        "align-items" => "center",
        "min-width" => "0",
        "background-color" => "var(--bg-primary)"
    ),
    CSS(
        ".book-footer",
        "margin-top" => "3rem",
        "padding" => "1.25rem 0",
        "border-top" => "1px solid var(--rule, var(--border-primary))",
        "color" => "var(--text-secondary)",
        "font-size" => ".85em",
        "text-align" => "center"
    ),
    CSS(
        "@media (max-width: 840px)",
        CSS(".real-book-container", "flex-direction" => "column"),
        CSS(
            ".book-toc-sidebar",
            "position" => "static",
            "width" => "100%",
            "max-height" => "none",
            "overflow" => "visible",
            "border-inline-end" => "0",
            "border-bottom" => "1px solid var(--rule, var(--border-primary))",
            "padding" => ".55rem .85rem"
        )
    ),
    CSS(
        "@media print",
        CSS(".book-toc-sidebar", "position" => "static", "max-height" => "none", "overflow" => "visible")
    )
)
Styles(BonitoBook.generate_style(current_book()), realbook_styles)
