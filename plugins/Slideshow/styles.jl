# The CSS of the slides. Colors are the notebook's theme variables, so the slides
# follow the light and the dark theme and what the notebook's `style.jl` sets.
slideshow_styles() = Styles(
    CSS(
        ".presentation-themed-slideshow",
        "font-family" => "var(--text-font)",
        "background-color" => "var(--bg-primary)",
        "color" => "var(--text-primary)",
        # A slide fills the window below a sticky header of the hosting page,
        # which says how high that is with `--header-height`.
        "--slide-height" => "calc(100svh - var(--header-height, 0px))",
        # Space above and below the content of a slide, and at its sides
        "--slide-top" => "clamp(1.5rem, 6vh, 4rem)",
        "--slide-bottom" => "4rem",
        "--slide-inset" => "clamp(1rem, 6vw, 7.5rem)",
        # How wide the content of a slide gets
        "--slide-width" => "1000px",
        # Distance of the branding and the footer from the edge of the slides
        "--rail-inset" => "clamp(0.75rem, 2vw, 1.5rem)"
    ),
    # `navigation_js` reads the height of a slide from `min-height`
    CSS(
        ".slideshow-container",
        "position" => "relative",
        "width" => "100%",
        "min-height" => "var(--slide-height)"
    ),
    # `--last-slide-space` is what the last slide leaves free of the window
    # (`navigation_js`). A page that goes on below the slides can set it to 0 here.
    CSS(
        ".slideshow-content",
        "padding" => "var(--slide-top) var(--slide-inset) calc(var(--slide-bottom) + var(--last-slide-space, 0px))",
        "line-height" => "1.6",
        "display" => "flex",
        "flex-direction" => "column",
        "align-items" => "center"
    ),

    # A rule ends a slide. It is not drawn: `navigation_js` gives it the height
    # that its slide leaves free of the window (`--slide-space`).
    CSS(
        ".slideshow-content hr",
        "height" => "var(--slide-space, 0px)",
        "margin" => "var(--slide-bottom) 0 var(--slide-top) 0",
        "border" => "0"
    ),
    # Where a slide is scrolled to
    CSS(
        ".slideshow-content .slide-start",
        "scroll-margin-top" => "calc(var(--header-height, 0px) + var(--slide-top))"
    ),

    # Branding, footer and progress bar stay in the window while the slides
    # scroll, and within the slides when a page shows more than the slideshow.
    CSS(
        ".slideshow-rail",
        "position" => "sticky",
        "height" => "0",
        "z-index" => "var(--z-overlay)"
    ),
    CSS(".slideshow-top", "top" => "var(--header-height, 0px)"),
    CSS(".slideshow-bottom, .slideshow-progress", "bottom" => "0"),
    CSS(
        ".slideshow-branding",
        "position" => "absolute",
        "top" => "0.75rem",
        "right" => "var(--rail-inset)",
        "display" => "flex",
        "align-items" => "center",
        "gap" => "0.5rem",
        "color" => "var(--text-secondary)",
        "font-size" => "1.05rem",
        "font-weight" => "600"
    ),
    CSS(".slideshow-branding img", "height" => "1.5rem", "width" => "auto"),
    CSS(
        ".slideshow-footer",
        "position" => "absolute",
        "bottom" => "1.25rem",
        "left" => "var(--rail-inset)",
        "padding" => "0.35rem 0.7rem",
        "color" => "var(--text-secondary)",
        "font-size" => "var(--font-size-sm)",
        "background-color" => "var(--bg-secondary)",
        "border" => "1px solid var(--border-primary)",
        "border-radius" => "var(--border-radius-small)"
    ),
    # The progress bar spans the lower edge of the slides
    CSS(
        ".slideshow-progress .tooltip-container",
        "position" => "absolute",
        "display" => "block",
        "left" => "0",
        "right" => "0",
        "bottom" => "0"
    ),
    # The padding makes the bar easier to hit
    CSS(
        ".progress-container",
        "height" => "1rem",
        "padding-top" => "0.5rem",
        "background-color" => "var(--border-primary)",
        "background-clip" => "content-box",
        "cursor" => "pointer"
    ),
    CSS(".progress-container:hover", "padding-top" => "0.25rem"),
    CSS(
        ".progress-bar",
        "height" => "100%",
        "width" => "0",
        "background-color" => "var(--accent-blue)",
        "transition" => "width 0.5s ease"
    ),

    # Text sized for a presentation
    CSS(
        ".slideshow-content :is(h1, h2, h3, h4, h5, h6)",
        "text-align" => "center",
        "width" => "100%"
    ),
    CSS(
        ".slideshow-content h1",
        "font-size" => "clamp(2rem, 7vw, 3.5rem)",
        "font-weight" => "700",
        "margin" => "1rem 0 2rem 0",
        "line-height" => "1.2"
    ),
    CSS(
        ".slideshow-content h2",
        "font-size" => "clamp(1.6rem, 5.5vw, 2.8rem)",
        "margin" => "1rem 0",
        "line-height" => "1.3"
    ),
    CSS(
        ".slideshow-content h3",
        "font-size" => "clamp(1.35rem, 4.5vw, 2.2rem)",
        "margin" => "0.8rem 0",
        "line-height" => "1.3"
    ),
    CSS(
        ".slideshow-content :is(h4, h5, h6)",
        "font-size" => "clamp(1.15rem, 3.5vw, 1.6rem)",
        "margin" => "0.8rem 0 1rem 0"
    ),
    CSS(
        ".slideshow-content :is(p, li)",
        "font-size" => "clamp(1.05rem, 2.6vw, 1.3rem)",
        "line-height" => "1.7"
    ),
    CSS(".slideshow-content p", "margin-bottom" => "1.5rem"),
    CSS(".slideshow-content li", "margin-bottom" => "0.5rem"),

    # Text, code and output of a slide share one centered column
    CSS(
        ".slideshow-content > div",
        "width" => "100%",
        "max-width" => "var(--slide-width)"
    ),
    CSS(
        ".slideshow-content .cell-output:not(.cell-output-markdown)",
        "width" => "fit-content",
        "max-width" => "100%",
        "margin-left" => "auto",
        "margin-right" => "auto"
    ),
    # Images and figures of the outputs, but not icons
    CSS(
        ".slideshow-content .cell-output :is(img, svg):not(.codicon)",
        "max-width" => "100%",
        "height" => "auto",
        "margin" => "1rem 0",
        "border-radius" => "8px"
    ),

    # Slides are shown, not edited: no buttons to add, move or delete cells
    CSS(
        ".presentation-themed-slideshow :is(.hover-buttons, .new-cell-menu, .new-cell-plus)",
        "display" => "none"
    ),

    # A narrow screen scrolls through the slides as through a document: rules
    # separate them, the branding stays at the start and the footer at the end.
    # The notebook's style has a block for this media query, which these rules
    # join, before the rules above: they name the slideshow to outweigh them.
    CSS(
        "@media (max-width: 640px)",
        CSS(".presentation-themed-slideshow .slideshow-container", "min-height" => "0"),
        CSS(".presentation-themed-slideshow :is(.slideshow-top, .slideshow-bottom)", "position" => "static"),
        CSS(
            ".presentation-themed-slideshow .slideshow-content hr",
            "margin" => "2.5rem 0",
            "border-bottom" => "1px solid var(--border-primary)"
        ),
    ),

    # Large screens
    CSS(
        "@media (min-width: 1600px)",
        CSS(".presentation-themed-slideshow", "--slide-width" => "1600px"),
        CSS(".slideshow-content h1", "font-size" => "4.5rem"),
        CSS(".slideshow-content h2", "font-size" => "3.5rem"),
        CSS(".slideshow-content h3", "font-size" => "2.8rem"),
        CSS(
            ".slideshow-content :is(p, li)",
            "font-size" => "1.6rem",
            "line-height" => "1.8"
        ),
        # Monaco sets its font size inline
        CSS(
            ".slideshow-content :is(.monaco-editor, .cell-editor, .view-lines)",
            "font-size" => "16px !important"
        ),
        CSS(
            ".slideshow-content .ndviewer-widgets",
            "padding" => "8px 16px",
            "gap" => "4px 20px"
        ),
        CSS(".slideshow-content .ndviewer-lbl", "font-size" => "16px"),
        CSS(".slideshow-content .ndviewer-val", "font-size" => "15px"),
        CSS(
            ".slideshow-content .ndviewer-play-btn",
            "width" => "32px",
            "height" => "32px",
            "font-size" => "14px"
        ),
        CSS(".slideshow-content .ndviewer-slider-wrap", "min-width" => "160px"),
    ),

    # Extra large screens (4K, projectors)
    CSS(
        "@media (min-width: 2400px)",
        CSS(".presentation-themed-slideshow", "--slide-width" => "2200px"),
        CSS(".slideshow-content h1", "font-size" => "5.5rem"),
        CSS(".slideshow-content h2", "font-size" => "4.2rem"),
        CSS(".slideshow-content h3", "font-size" => "3.2rem"),
        CSS(
            ".slideshow-content :is(p, li)",
            "font-size" => "2rem",
            "line-height" => "1.9"
        ),
        CSS(
            ".slideshow-content :is(.monaco-editor, .cell-editor, .view-lines)",
            "font-size" => "20px !important"
        ),
        CSS(
            ".slideshow-content .ndviewer-widgets",
            "padding" => "12px 24px",
            "gap" => "6px 28px"
        ),
        CSS(".slideshow-content .ndviewer-lbl", "font-size" => "20px"),
        CSS(".slideshow-content .ndviewer-val", "font-size" => "18px"),
        CSS(
            ".slideshow-content .ndviewer-play-btn",
            "width" => "40px",
            "height" => "40px",
            "font-size" => "18px"
        ),
        CSS(".slideshow-content .ndviewer-slider-wrap", "min-width" => "200px"),
    ),

    # On paper every slide starts a page, without the space that fills a window
    # (rules that outweigh the ones above, as for a narrow screen)
    CSS(
        "@media print",
        CSS(".presentation-themed-slideshow .slideshow-container", "min-height" => "0"),
        CSS(".presentation-themed-slideshow .slideshow-content", "padding-bottom" => "0"),
        CSS(
            ".presentation-themed-slideshow .slideshow-content hr",
            "height" => "0",
            "break-after" => "page"
        ),
        CSS(".presentation-themed-slideshow .slideshow-rail", "display" => "none"),
    ),
)

# The style of a slideshow: the notebook's style with wider cells, and the CSS of the slides.
function BonitoBook.plugin_style(::SlideshowBook, book::BonitoBook.Book; kwargs...)
    notebook = BonitoBook.notebook_style(book;
        editor_width="80vw",
        editor_max_width="1600px",
        kwargs...
    )
    return Styles(notebook, slideshow_styles())
end
