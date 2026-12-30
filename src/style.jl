"""
    notebook_style(book::Book; editor_font_size=14, ...)

The stylesheet of the plain notebook, with the options `generate_style` lists.
A plugin builds its own style on it, see `plugin_style`.
"""
function notebook_style(book;
        light_theme = nothing,
        editor_font_size::Real = 14,
        # All layout/theme parameters with defaults...
        editor_width = "90ch",
        editor_min_width = "25rem",
        editor_max_width = "95vw",
        max_height_large = "80vh",
        max_height_medium = "60vh",
        border_radius_small = "0.375rem",
        border_radius_large = "0.625rem",
        transition_fast = "0.1s ease-out",
        transition_slow = "0.2s ease-in",
        text_font = "system-ui, -apple-system, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif",
        mono_font = "ui-monospace, SFMono-Regular, 'SF Mono', Menlo, Consolas, 'Liberation Mono', monospace",
        page_padding = "1rem",
        toolbar_height = "3rem",
        spacing_xxs = "0.125rem",
        spacing_xs = "0.25rem",
        spacing_sm = "0.5rem",
        spacing_md = "0.75rem",
        spacing_lg = "1rem",
        spacing_xl = "1.25rem",
        shadow_blur_sm = "3px",
        shadow_blur_md = "10px",
        font_size_xs = "0.75rem",
        font_size_sm = "0.8125rem",
        font_size_base = "0.875rem",
        font_size_lg = "1rem",
        width_xs = "1rem",
        width_sm = "1.25rem",
        width_md = "2.25rem",
        width_lg = "3rem",
        z_behind = "-1",
        z_base = "1",
        z_dropdown = "10",
        z_overlay = "50",
        z_sidebar = "100",
        z_modal = "1000",
        z_menu = "1001",
        z_popup = "2000",
        z_popup_close = "2001",
        bg_primary_light = "#ffffff",
        bg_secondary_light = "#f6f8fa",
        text_primary_light = "#1f2328",
        text_secondary_light = "#59636e",
        border_primary_light = "rgba(0, 0, 0, 0.12)",
        border_secondary_light = "rgba(0, 0, 0, 0.22)",
        shadow_color_soft_light = "rgba(0, 0, 0, 0.14)",
        shadow_color_button_light = "rgba(0, 0, 0, 0.2)",
        shadow_color_inset_light = "rgba(0, 0, 0, 0.2)",
        glow_color_light = "rgba(0, 150, 51, 0.8)",
        hover_bg_light = "rgba(0, 0, 0, 0.07)",
        menu_hover_bg_light = "rgba(0, 0, 0, 0.05)",
        accent_blue_light = "#0366d6",
        icon_color_light = "#666666",
        icon_hover_color_light = "#333333",
        icon_filter_light = "none",
        icon_hover_filter_light = "brightness(0.7)",
        scrollbar_track_light = "#f1f1f1",
        scrollbar_thumb_light = "#c1c1c1",
        scrollbar_thumb_hover_light = "#a8a8a8",
        bg_primary_dark = "#1e1e1e",
        bg_secondary_dark = "#27272a",
        text_primary_dark = "rgb(220, 220, 224)",
        text_secondary_dark = "rgb(155, 158, 168)",
        border_primary_dark = "rgba(255, 255, 255, 0.12)",
        border_secondary_dark = "rgba(255, 255, 255, 0.22)",
        shadow_color_soft_dark = "rgba(0, 0, 0, 0.55)",
        shadow_color_button_dark = "rgba(255, 255, 255, 0.2)",
        shadow_color_inset_dark = "rgba(0, 0, 0, 0.5)",
        glow_color_dark = "rgba(10, 155, 55, 0.5)",
        hover_bg_dark = "rgba(255, 255, 255, 0.1)",
        menu_hover_bg_dark = "rgba(255, 255, 255, 0.05)",
        accent_blue_dark = "#4daafc",
        icon_color_dark = "#cccccc",
        icon_hover_color_dark = "#ffffff",
        icon_filter_dark = "invert(1)",
        icon_hover_filter_dark = "invert(1) brightness(1.2)",
        scrollbar_track_dark = "#2d2d2d",
        scrollbar_thumb_dark = "#555555",
        scrollbar_thumb_hover_dark = "#777777",
        # Section overrides
        layout_variables = Styles(),
        base_styles = Styles(),
        theme_styles = Styles(),
        print_export_styles = Styles(),
        mobile_styles = Styles(),
        monaco_styles = Styles(),
        editor_styles = Styles(),
        icon_styles = Styles(),
        markdown_styles = Styles(),
        data_styles = Styles(),
        ui_styles = Styles()
    )

    if editor_font_size != book.editor_font_size[]
        book.editor_font_size[] = editor_font_size
    end

    # Define theme media queries based on light_theme setting
    light_media_query = if light_theme === nothing
        BonitoBook.monaco_theme!(book, "default")  # Auto-detect in JS
        "@media (prefers-color-scheme: light)"
    elseif light_theme === true
        BonitoBook.monaco_theme!(book, "vs")  # Force light Monaco theme
        "@media screen"  # Apply directly to root
    else
        BonitoBook.monaco_theme!(book, "vs-dark")  # Force dark Monaco theme
        "@media (max-width: 0px)"  # Never apply
    end

    dark_media_query = if light_theme === nothing
        "@media (prefers-color-scheme: dark)"
    elseif light_theme === false
        "@media screen" # Apply directly to root
    else
        "@media (max-width: 0px)"  # Never apply
    end

    on(book.theme_preference) do browser_preference
        Makie = MakieModule()
        Makie === nothing && return
        theme = light_theme === nothing ? browser_preference : (light_theme ? "light" : "dark")
        if theme == "light"
            Makie.set_theme!(size = (650, 450))
        else
            Makie.set_theme!(Makie.theme_dark(), textcolor = :gray75, size = (650, 450))
        end
    end

    # Build layout variables section
    _layout_variables = Styles(
        Styles(
            CSS(
                ":root",
                # Layout dimensions
                "--editor-width" => editor_width,
                "--editor-min-width" => editor_min_width,
                "--editor-max-width" => editor_max_width,
                "--max-height-large" => max_height_large,
                "--max-height-medium" => max_height_medium,
                "--border-radius-small" => border_radius_small,
                "--border-radius-large" => border_radius_large,
                "--transition-fast" => transition_fast,
                "--transition-slow" => transition_slow,
                "--text-font" => text_font,
                "--mono-font" => mono_font,
                "--page-padding" => page_padding,
                "--toolbar-height" => toolbar_height,
                # Common spacing
                "--spacing-xxs" => spacing_xxs,
                "--spacing-xs" => spacing_xs,
                "--spacing-sm" => spacing_sm,
                "--spacing-md" => spacing_md,
                "--spacing-lg" => spacing_lg,
                "--spacing-xl" => spacing_xl,
                # Shadow-specific blur sizes
                "--shadow-blur-sm" => shadow_blur_sm,
                "--shadow-blur-md" => shadow_blur_md,
                # Typography
                "--font-size-xs" => font_size_xs,
                "--font-size-sm" => font_size_sm,
                "--font-size-base" => font_size_base,
                "--font-size-lg" => font_size_lg,
                # Common dimensions
                "--width-xs" => width_xs,
                "--width-sm" => width_sm,
                "--width-md" => width_md,
                "--width-lg" => width_lg,
                # Z-index layers
                "--z-behind" => z_behind,
                "--z-base" => z_base,
                "--z-dropdown" => z_dropdown,
                "--z-overlay" => z_overlay,
                "--z-sidebar" => z_sidebar,
                "--z-modal" => z_modal,
                "--z-menu" => z_menu,
                "--z-popup" => z_popup,
                "--z-popup-close" => z_popup_close,
                # Reusable box-shadow patterns (use theme-specific color variables)
                "--shadow-soft" => "0 4px 16px 0 var(--shadow-color-soft)",
                "--shadow-button" => "0 1px var(--shadow-blur-sm) 0 var(--shadow-color-button)",
                "--shadow-inset" => "inset 1px 1px var(--shadow-blur-sm) 0 var(--shadow-color-inset)",
                "--shadow-focus" => "0 0 0 var(--spacing-xss) var(--shadow-color-soft)",
                "--shadow-glow" => "0 0 0 1px var(--accent-blue)",
                "--accent-soft" => "color-mix(in srgb, var(--accent-blue) 28%, transparent)",
                "--shadow-glow-animation" => "0 0 var(--shadow-blur-md) 0 var(--glow-color)",
            )
        ),
        layout_variables
    )

    # Base element styles
    _base_styles = Styles(
        Styles(
            # Global box-sizing and inheritance
            CSS(
                "*",
                "box-sizing" => "border-box",
                "-webkit-tap-highlight-color" => "transparent"
            ),
            CSS(
                "html",
                "background-color" => "var(--bg-primary)",
                "color" => "var(--text-primary)",
                "-webkit-text-size-adjust" => "100%",
                "text-size-adjust" => "100%"
            ),
            CSS(
                "body",
                "margin" => "0",
                "-webkit-font-smoothing" => "antialiased",
                "-moz-osx-font-smoothing" => "grayscale",
                "font-family" => "var(--text-font)",
                # the cells scroll, not the page: nothing to pull down or bounce
                "overscroll-behavior" => "none"
            ),
            # The widgets of BonitoWidgets (menus, the tabs of the file editor)
            # and of Bonito (tables, buttons, text fields) take the colors of the
            # book, whichever theme it has. Bonito's own colors follow the color
            # scheme of the browser only, hence the selector that outweighs them.
            CSS(
                ":root:root",
                "accent-color" => "var(--accent-blue)",
                "--bonito-widget-bg" => "var(--bg-primary)",
                "--bonito-widget-fg" => "var(--text-primary)",
                "--bonito-widget-border" => "var(--border-secondary)",
                "--bonito-widget-hover-bg" => "var(--hover-bg)",
                "--bonito-widget-muted-bg" => "var(--bg-secondary)",
                "--bonito-widget-accent" => "var(--accent-blue)",
                "--bw-bg" => "var(--bg-secondary)",
                "--bw-bg-panel" => "var(--bg-primary)",
                "--bw-bg-bar" => "var(--bg-secondary)",
                "--bw-bg-hover" => "var(--hover-bg)",
                "--bw-bg-subtle" => "var(--hover-bg)",
                "--bw-text" => "var(--text-primary)",
                "--bw-text-muted" => "var(--text-secondary)",
                "--bw-accent" => "var(--accent-blue)",
                "--bw-border" => "var(--border-primary)",
                "--bw-border-strong" => "var(--border-secondary)",
                "--bw-font" => "var(--text-font)",
            ),
            CSS("pre",
                "margin-block" => "var(--spacing-xs) 0px",
                "font-family" => "var(--mono-font)"
            ),
            # Fix for Markdown list
            CSS("li p", "display" => "inline"),
            CSS(
                "mjx-container[jax='CHTML'][display='true']",
                "display" => "inline"
            ),
        ),
        base_styles
    )

    # Bonito's colors for ANSI output (logs, error messages), which it sets by the
    # color scheme of the browser: repeated here, so they follow the theme too.
    ansi_light = (
        "--ansi-black" => "#000000",
        "--ansi-red" => "#cd3131",
        "--ansi-green" => "#00bc00",
        "--ansi-yellow" => "#949800",
        "--ansi-blue" => "#0451a5",
        "--ansi-magenta" => "#bc05bc",
        "--ansi-cyan" => "#0598bc",
        "--ansi-white" => "#555555",
        "--ansi-bright-black" => "#686868",
        "--ansi-bright-red" => "#ff5555",
        "--ansi-bright-green" => "#55ff55",
        "--ansi-bright-yellow" => "#ffff55",
        "--ansi-bright-blue" => "#5555ff",
        "--ansi-bright-magenta" => "#ff55ff",
        "--ansi-bright-cyan" => "#55ffff",
        "--ansi-bright-white" => "#ffffff",
    )
    ansi_dark = (
        "--ansi-black" => "#000000",
        "--ansi-red" => "#f44747",
        "--ansi-green" => "#4ec9b0",
        "--ansi-yellow" => "#dcdcaa",
        "--ansi-blue" => "#569cd6",
        "--ansi-magenta" => "#c678dd",
        "--ansi-cyan" => "#56b6c2",
        "--ansi-white" => "#d4d4d4",
        "--ansi-bright-black" => "#808080",
        "--ansi-bright-red" => "#ff6b6b",
        "--ansi-bright-green" => "#6bffb8",
        "--ansi-bright-yellow" => "#ffffa0",
        "--ansi-bright-blue" => "#7cc3ff",
        "--ansi-bright-magenta" => "#ff8cff",
        "--ansi-bright-cyan" => "#8cffff",
        "--ansi-bright-white" => "#ffffff",
    )

    # Automatic colors can be overridden by the page hosting the notebook.
    # `color-scheme` is what the browser draws its own controls and scrollbars in.
    light_colors = (
        "color-scheme" => "light",
        "--bg-primary" => bg_primary_light,
        "--bg-secondary" => bg_secondary_light,
        "--text-primary" => text_primary_light,
        "--text-secondary" => text_secondary_light,
        "--border-primary" => border_primary_light,
        "--border-secondary" => border_secondary_light,
        "--shadow-color-soft" => shadow_color_soft_light,
        "--shadow-color-button" => shadow_color_button_light,
        "--shadow-color-inset" => shadow_color_inset_light,
        "--glow-color" => glow_color_light,
        "--hover-bg" => hover_bg_light,
        "--menu-hover-bg" => menu_hover_bg_light,
        "--accent-blue" => accent_blue_light,
        "--icon-color" => icon_color_light,
        "--icon-hover-color" => icon_hover_color_light,
        "--icon-filter" => icon_filter_light,
        "--icon-hover-filter" => icon_hover_filter_light,
        "--scrollbar-track" => scrollbar_track_light,
        "--scrollbar-thumb" => scrollbar_thumb_light,
        "--scrollbar-thumb-hover" => scrollbar_thumb_hover_light,
        "--error-bg" => "#f8d7da",
        "--error-text" => "#721c24",
        "--error-frame-bg" => "rgba(0, 0, 0, 0.05)",
        "--error-frame-hover-bg" => "rgba(0, 0, 0, 0.08)",
        ansi_light...,
    )
    dark_colors = (
        "color-scheme" => "dark",
        "--bg-primary" => bg_primary_dark,
        "--bg-secondary" => bg_secondary_dark,
        "--text-primary" => text_primary_dark,
        "--text-secondary" => text_secondary_dark,
        "--border-primary" => border_primary_dark,
        "--border-secondary" => border_secondary_dark,
        "--shadow-color-soft" => shadow_color_soft_dark,
        "--shadow-color-button" => shadow_color_button_dark,
        "--shadow-color-inset" => shadow_color_inset_dark,
        "--glow-color" => glow_color_dark,
        "--hover-bg" => hover_bg_dark,
        "--menu-hover-bg" => menu_hover_bg_dark,
        "--accent-blue" => accent_blue_dark,
        "--icon-color" => icon_color_dark,
        "--icon-hover-color" => icon_hover_color_dark,
        "--icon-filter" => icon_filter_dark,
        "--icon-hover-filter" => icon_hover_filter_dark,
        "--scrollbar-track" => scrollbar_track_dark,
        "--scrollbar-thumb" => scrollbar_thumb_dark,
        "--scrollbar-thumb-hover" => scrollbar_thumb_hover_dark,
        "--error-bg" => "rgba(220, 53, 69, 0.1)",
        "--error-text" => "#ffccd5",
        "--error-frame-bg" => "rgba(255, 255, 255, 0.05)",
        "--error-frame-hover-bg" => "rgba(255, 255, 255, 0.08)",
        ansi_dark...,
    )
    page_theme = light_theme === nothing ? Styles(
        CSS(":root[data-bonitobook-theme='light']", light_colors...),
        CSS(":root[data-bonitobook-theme='dark']", dark_colors...),
    ) : Styles()
    _theme_styles = Styles(
        Styles(
            CSS(light_media_query, CSS(":root", light_colors...)),
            CSS(dark_media_query, CSS(":root", dark_colors...)),
        ),
        page_theme,
        theme_styles,
    )

    # Print and export mode styles
    _print_export_styles = Styles(
        Styles(
        CSS(
            "@media print",
            # Preserve all colors and styles
            CSS(
                "*",
                "-webkit-print-color-adjust" => "exact !important",
                "print-color-adjust" => "exact !important",
                "color-adjust" => "exact !important",
                "filter" => "none !important"
            ),
            CSS(
                "@page",
                "margin" => "0.5in",
                "size" => "A4"
            ),
            CSS(
                "@page :first",
                "margin-top" => "0.3in"
            ),

            # Hide non-essential elements, but keep the content path visible
            CSS(
                ".book-menu-container, .cell-logging, .sidebar-main-container, .sidebar-tabs, .sidebar-content-container, .book-file-panel, .book-bottom-panel, .new-cell-menu, .hover-buttons",
                "display" => "none !important"
            ),
            # Ensure main structure is visible and flows properly, eliminating empty space
            CSS(
                ".book-wrapper, .book-document, .book-main-content, .book-content",
                "display" => "block !important",
                "height" => "auto !important",
                "max-height" => "none !important",
                "overflow" => "visible !important",
                "position" => "static !important",
                "flex" => "none !important",
                "margin" => "0 !important",
                "padding" => "0 !important"
            ),
        ),

        # Export mode styles - hide interactive elements when BONITO_EXPORT_MODE is true
        CSS(
            "body.bonito-export-mode .hover-buttons, body.bonito-export-mode .cell-menu-proximity-area, body.bonito-export-mode .new-cell-menu",
            "display" => "none !important"
        ),
        ),
        print_export_styles
    )

    # Narrow screens and touch screens
    _mobile_styles = Styles(
        Styles(
            CSS(
                "@media (max-width: 640px)",
                CSS(":root", "--page-padding" => "0.75rem"),
                CSS(
                    ".markdown-body",
                    "overflow-wrap" => "break-word",
                    "word-break" => "break-word"
                ),
                # what the toolbar's menu holds instead
                CSS(".wide-only", "display" => "none !important"),
                # the files cover the cells instead of standing next to them
                CSS(
                    ".book-file-panel.open",
                    "position" => "fixed",
                    "inset" => "calc(var(--toolbar-height) + 1px) 0 0 0",
                    "height" => "auto",
                    "width" => "100vw",
                    "max-width" => "none",
                    "border-left" => "none",
                    "z-index" => "var(--z-modal)"
                ),
                CSS(".book-file-panel-resize", "display" => "none"),
                # the outline slides in as a drawer over a dimmed page
                CSS(".book-outline.open", "background-color" => "rgba(0, 0, 0, 0.4)"),
                CSS(
                    ".book-outline-sheet",
                    "top" => "0",
                    "left" => "0",
                    "bottom" => "0",
                    "max-height" => "none",
                    "width" => "min(20rem, 85vw)",
                    "border-radius" => "0",
                    "border-width" => "0 1px 0 0"
                ),
            ),
            CSS("@media (min-width: 641px)", CSS(".narrow-only", "display" => "none !important")),

            # A finger needs larger targets than a mouse pointer.
            CSS(
                "@media (pointer: coarse)",
                CSS(".small-button", "min-width" => "2.5rem", "min-height" => "2.5rem"),
                CSS(".hover-buttons .small-button", "min-width" => "2.25rem", "min-height" => "2.25rem"),
                CSS(".new-cell-menu", "height" => "2rem"),
                CSS(".book-outline-item", "padding-top" => "0.6rem", "padding-bottom" => "0.6rem"),
                # A finger dragged up or down over a plot scrolls the page, also over
                # a plot that handles touches itself (it sets `touch-action: none`
                # inline). Tapped, such a plot takes every touch (`activate_plot`).
                CSS(".cell-output canvas", "touch-action" => "pan-y !important"),
                CSS(
                    ".cell-output canvas.bb-active",
                    "touch-action" => "none !important",
                    "outline" => "2px solid var(--accent-blue)",
                    "outline-offset" => "-2px"
                ),
            ),
            # Nothing hovers on a touch screen: what a mouse reveals by hovering is
            # shown for the selected cell, or always.
            CSS(
                "@media (hover: none) and (pointer: coarse)",
                # The buttons of the selected cell are a bar at the bottom of the
                # screen, where a thumb reaches and no cell is covered. It stays
                # above the keyboard (`--keyboard-inset`, kept by Monaco.js).
                CSS(
                    ".hover-buttons",
                    "position" => "fixed",
                    "top" => "auto",
                    "right" => "auto",
                    "left" => "50%",
                    "bottom" => "calc(var(--keyboard-inset, 0px) + max(0.75rem, env(safe-area-inset-bottom)))",
                    "transform" => "translateX(-50%)",
                    "gap" => "0.25rem",
                    "padding" => "0.25rem",
                    "border-radius" => "0.9rem",
                    "box-shadow" => "var(--shadow-soft)",
                    "z-index" => "var(--z-menu)"
                ),
                CSS(".bb-cell.bb-selected .hover-buttons", "opacity" => "1", "pointer-events" => "auto"),
                CSS(".new-cell-plus", "opacity" => "0.6"),
                # cells are moved by dragging with a mouse
                CSS(".drag-handle", "display" => "none"),
                CSS(".tooltip-text", "display" => "none"),
            ),
        ),
        mobile_styles
    )

    # Monaco editor and widgets
    _monaco_styles = Styles(
        Styles(
        # Monaco Widgets (find/command palette)
        CSS(
            ".quick-input-widget, .find-widget",
            "position" => "fixed !important",
            "top" => "10px !important"
        ),
        CSS(
            ".monaco-list",
            "max-height" => "var(--max-height-medium)",
            "overflow-y" => "auto !important",
            "-webkit-overflow-scrolling" => "touch"
        ),
        CSS(
            ".monaco-editor-div",
            "padding" => "0",
            "margin" => "0",
            "width" => "100%",
        ),
        # The code of a cell shows on the cell's own background.
        CSS(
            ".cell-editor .monaco-editor",
            "--vscode-editor-background" => "transparent",
            "--vscode-editorGutter-background" => "transparent",
            "outline" => "none"
        ),
        # On a touch screen the editor of a cell takes touches only while the cell
        # is edited (`setup_cell_editor` in Monaco.js): a finger dragged over the
        # code scrolls the page.
        CSS(".monaco-editor-div.bb-locked .monaco-editor", "pointer-events" => "none"),
        CSS(
            ".sidebar-widget-content .monaco-editor-div.hide-horizontal",
            "display" => "block !important"
        ),
        ),
        monaco_styles
    )

    # Cell editor styles
    _editor_styles = Styles(
        Styles(
        # Editor containers
        CSS(
            ".cell-editor-container",
            "position" => "relative",
        ),
        CSS(
            ".cell-menu-proximity-area",
            "position" => "absolute",
            "top" => "-20px",
            "left" => "0",
            "height" => "20px",
            "width" => "100%",
            "background-color" => "transparent",
            "pointer-events" => "auto",
            "z-index" => "var(--z-behind)"
        ),
        # Special styling for collapsed editors - use container-level class
        CSS(
            ".cell-editor-container.editor-collapsed .cell-menu-proximity-area",
            "position" => "absolute",
            "top" => "0",
            "left" => "0",
            "height" => "6px",
            "width" => "100%",
            "background-color" => "transparent",
            "border" => "none",
            "border-radius" => "2px",
            "pointer-events" => "auto",
            "z-index" => "var(--z-base)",
            "transition" => "all var(--transition-slow)",
            "opacity" => "0"
        ),
        # Add visual feedback on hover for collapsed state
        CSS(
            ".cell-editor-container.editor-collapsed .cell-menu-proximity-area:hover",
            "background-color" => "var(--hover-bg)",
            "border-style" => "solid",
            "opacity" => "1",
            "transform" => "scaleY(1.2)"
        ),
        CSS(".bb-cell", "outline" => "none"),
        CSS(
            ".cell-editor",
            "width" => "100%",
            "position" => "relative",
            "padding" => "var(--spacing-sm) 0px var(--spacing-sm) 0px",
            "border-radius" => "var(--border-radius-large)",
            "background-color" => "var(--bg-secondary)",
            "border" => "1px solid transparent",
            "transition" => "border-color var(--transition-fast), box-shadow var(--transition-fast)"
        ),
        # Cell editor focus highlight - target elements that have both classes
        CSS(
            ".cell-editor.focused",
            "border-color" => "var(--accent-blue)",
            "box-shadow" => "var(--shadow-glow)",
        ),

        # Logging output
        CSS(
            ".cell-logging",
            "max-height" => "500px",
            "max-width" => "100%",
            "overflow-y" => "auto",
            "margin" => "0",
            "padding" => "0",
        ),

        CSS(
            ".logging-widget",
            "height" => "100%",
            "width" => "100%",
            "overflow-y" => "auto",
            "margin" => "0",
            "padding" => "var(--spacing-sm)",
            "font-family" => "var(--mono-font)",
            "font-size" => "var(--font-size-xs)",
            "line-height" => "1.4",
            "white-space" => "pre-wrap",
            "word-wrap" => "break-word"
        ),
        CSS(
            ".logging-widget pre",
            "margin" => "0",
            "padding" => "0",
            "font" => "inherit",
            "white-space" => "pre-wrap",
            "word-wrap" => "break-word"
        ),

        # The buttons of a cell: a small bar on its upper right edge, shown while
        # the mouse is over the cell or the cell is edited. Hidden, it takes no
        # clicks: a tap near the corner of a cell must not delete it.
        CSS(
            ".hover-buttons",
            "position" => "absolute",
            "right" => "var(--spacing-sm)",
            "top" => "-1.1rem",
            "z-index" => "var(--z-overlay)",
            "display" => "flex",
            "gap" => "1px",
            "padding" => "2px",
            "background-color" => "var(--bg-primary)",
            "border" => "1px solid var(--border-primary)",
            "border-radius" => "var(--border-radius-small)",
            "box-shadow" => "0 1px 4px 0 var(--shadow-color-soft)",
            "opacity" => "0",
            "pointer-events" => "none",
            "transition" => "opacity var(--transition-fast)"
        ),
        CSS(
            ".bb-cell.bb-hover .hover-buttons, .bb-cell:focus-within .hover-buttons",
            "opacity" => "1",
            "pointer-events" => "auto"
        ),
        CSS(
            ".hover-buttons .small-button",
            "min-width" => "1.6rem",
            "min-height" => "1.6rem",
            "padding" => "0.2rem"
        ),

        # Drag handle
        CSS(
            ".drag-handle",
            "cursor" => "grab",
            "opacity" => "0.7",
            "transition" => "all var(--transition-fast)",
        ),
        CSS(
            ".drag-handle:hover",
            "opacity" => "1",
            "background-color" => "var(--hover-bg)",
            "transform" => "scale(1.1)",
        ),
        CSS(
            ".drag-handle:active",
            "cursor" => "grabbing",
        ),
        # Dragging state
        CSS(
            ".dragging",
            "opacity" => "0.2 !important",
            "transform" => "scale(0.98)",
            "transition" => "transform var(--transition-fast)",
        ),
        # Drop indicator line
        CSS(
            ".drop-indicator",
            "height" => "4px",
            "background" => "var(--accent-blue)",
            "border-radius" => "2px",
            "margin" => "4px 0",
            "box-shadow" => "0 0 8px var(--accent-blue)",
            "z-index" => "var(--z-overlay)",
            "position" => "relative",
            "transition" => "all 0.1s ease",
        ),
        # Highlights for target cells
        CSS(
            ".drop-target-before",
            "border-top" => "2px solid var(--accent-blue) !important",
            "transition" => "border-top 0.1s ease",
        ),
        CSS(
            ".drop-target-after",
            "border-bottom" => "2px solid var(--accent-blue) !important",
            "transition" => "border-bottom 0.1s ease",
        ),

        # Cell output
        # An output is as high as what it shows, so only the cells scroll up and
        # down. What is wider than the cell scrolls sideways within it.
        CSS(
            ".cell-output",
            "margin" => "var(--spacing-sm) 0 0 0",
            "padding" => "0 2px",
            "width" => "100%",
            "overflow-x" => "auto",
            "font-family" => "var(--mono-font)",
            "font-size" => "var(--font-size-base)"
        ),
        CSS(".cell-output:empty", "margin" => "0"),
        # A plot is drawn at its own size and scaled down to the cell, keeping its
        # proportions (its size is an inline style, hence the `!important`).
        CSS(".cell-output canvas", "max-width" => "100%", "height" => "auto !important"),
        CSS(
            ".cell-output-markdown.cell-output",
            "margin" => "0",
            "overflow-x" => "visible",
            "font-family" => "var(--text-font)"
        ),
        # Visibility controls
        CSS(".hide-vertical", "display" => "none"),
        CSS(".show-vertical", "display" => "block"),

        # `book.logging_mode` is mirrored onto the body element as one
        # of these classes by a JS bridge in `standard_setup!`. The CSS
        # rules below force inline cell-logging visibility regardless
        # of the per-cell `editor.show_logging` setting — the runner
        # always captures the data; mode only affects whether you see
        # it inline.
        #   :respect_cell — no override; default behaviour wins.
        #   :hide_all     — force-hide every inline logging div.
        #   :show_all     — force-show every inline logging div.
        #   :console      — hide inline; the bottom-panel console
        #                   widget renders the attributed history.
        CSS("body.logmode-hide_all .cell-logging",
            "display" => "none !important"),
        CSS("body.logmode-show_all .cell-logging",
            "display" => "block !important",
            "height" => "auto !important",
            "overflow" => "visible !important"),
        CSS("body.logmode-console .cell-logging",
            "display" => "none !important"),
        # The bottom-panel "global logging" widget is only useful when
        # the user is actually pointing the console there. In every
        # other mode the attributed history is either hidden (`hide_all`)
        # or displayed inline alongside its cell (`show_all`,
        # `respect_cell`), so showing the panel as well would just
        # eat screen real estate.
        CSS("body:not(.logmode-console) .book-bottom-panel",
            "display" => "none"),

        # ── Logging-mode picker (inside the settings popup) ──────────
        CSS(".logmode-picker",
            "display" => "flex",
            "flex-direction" => "column",
            "gap" => "var(--spacing-xs)",
            "min-width" => "min(320px, 70vw)",
            "padding" => "var(--spacing-sm)"),
        CSS(".logmode-picker-title",
            "font-weight" => "600",
            "font-size" => "var(--font-size-base)",
            "margin-bottom" => "var(--spacing-xs)"),
        CSS(".logmode-option",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--border-radius-small)",
            "background" => "transparent",
            "color" => "inherit",
            "font" => "inherit",
            "text-align" => "left",
            "padding" => "var(--spacing-sm) var(--spacing-md)",
            "cursor" => "pointer",
            "transition" => "background-color var(--transition-fast)"),
        CSS(".logmode-option:hover",
            "background-color" => "var(--hover-bg)"),
        CSS(".logmode-option[aria-pressed=true]",
            "border-color" => "var(--accent-blue)",
            "background-color" => "var(--menu-hover-bg)"),
        CSS(".logmode-option-label",
            "display" => "block",
            "font-weight" => "500",
            "font-size" => "var(--font-size-sm)"),
        CSS(".logmode-option-desc",
            "display" => "block",
            "color" => "var(--text-secondary)",
            "font-size" => "var(--font-size-xs)",
            "margin-top" => "2px"),

        # ── Attributed console-log widget (bottom panel) ─────────────
        CSS(".console-log-widget",
            "display" => "flex",
            "flex-direction" => "column",
            "height" => "100%"),
        CSS(".console-entries",
            "flex" => "1",
            "overflow-y" => "auto",
            "padding" => "var(--spacing-xs) var(--spacing-sm)",
            "font-family" => "var(--mono-font)",
            "font-size" => "var(--font-size-sm)"),
        CSS(".console-entry",
            "display" => "flex",
            "gap" => "var(--spacing-sm)",
            "padding" => "2px 0",
            "align-items" => "baseline"),
        # The cell-id badge is the only attribution surface; keep it
        # narrow + monospaced so prose output to the right doesn't
        # ragged-edge across rows.
        CSS(".console-cell-id",
            "color" => "var(--text-secondary)",
            "font-size" => "var(--font-size-xs)",
            "min-width" => "4.5rem",
            "text-align" => "right",
            "user-select" => "none"),
        CSS(
            ".hide-horizontal",
            "height" => "6px",
            "overflow" => "hidden",
            "position" => "relative"
        ),
        CSS(".cell-output.hide-horizontal", "visibility" => "hidden"),
        CSS(".cell-logging.hide-horizontal", "visibility" => "hidden"),
        CSS(
            ".show-horizontal",
            "display" => "block",
        ),

        # A running cell: its border pulses in the accent color
        CSS(
            ".loading-cell",
            "border-color" => "var(--accent-blue)",
            "animation" => "shadow-pulse 1.4s ease-in-out infinite",
        ),
        CSS(
            "@keyframes shadow-pulse",
            CSS("0%", "box-shadow" => "0 0 0 0 var(--accent-soft)"),
            CSS("50%", "box-shadow" => "0 0 0 4px var(--accent-soft)"),
            CSS("100%", "box-shadow" => "0 0 0 0 var(--accent-soft)")
        ),

        # Language icon - fixed size to prevent unexpected sizing issues
        CSS(
            ".small-language-icon",
            "position" => "absolute",
            "bottom" => "4px",
            "right" => "8px",
            "opacity" => "0.8",
            "pointer-events" => "none",
            "color" => "var(--icon-color)",
            "filter" => "var(--icon-filter)",
            "width" => "10px !important",
            "height" => "10px !important",
            "max-width" => "10px !important",
            "max-height" => "10px !important"
        ),
        # Ensure language icon images don't grow
        CSS(
            ".small-language-icon img",
            "width" => "10px !important",
            "height" => "10px !important",
            "max-width" => "10px !important",
            "max-height" => "10px !important",
            "object-fit" => "contain"
        ),
        ),
        editor_styles
    )

    # Icon system styles
    _icon_styles = Styles(
        Styles(
        # Codicon system
        CSS(
            ".codicon",
            "display" => "inline-block",
            "text-decoration" => "none",
            "text-rendering" => "auto",
            "text-align" => "center",
            "text-transform" => "none",
            "-webkit-font-smoothing" => "antialiased",
            "-moz-osx-font-smoothing" => "grayscale",
            "user-select" => "none",
            "-webkit-user-select" => "none",
            "-moz-user-select" => "none",
            "-ms-user-select" => "none",
            "flex-shrink" => "0",
            "color" => "var(--icon-color)",
            "filter" => "var(--icon-filter)"
        ),
        CSS(
            ".codicon svg",
            "display" => "block",
            "fill" => "currentColor"
        ),
        CSS(
            ".codicon:hover",
            "color" => "var(--icon-hover-color)",
            "filter" => "var(--icon-hover-filter)"
        ),

        # Only apply filters to specific icon contexts, not general content
        CSS(
            ".small-button img:not([src*='python-logo']):not([src*='julia-logo']), .small-button svg",
            "filter" => "var(--icon-filter)"
        ),
        CSS(
            ".small-button:hover img:not([src*='python-logo']):not([src*='julia-logo']), .small-button:hover svg",
            "filter" => "var(--icon-hover-filter)"
        ),
        # Only apply filter to small icons in codicon system, not content SVGs
        CSS(
            ".codicon svg, .small-language-icon svg, .codicon img",
            "filter" => "var(--icon-filter)"
        ),

        # Colored icons - handle separately for dark theme
        CSS(
            dark_media_query,
            CSS(
                "img[src*='python-logo'], img[src*='julia-logo']",
                "filter" => "brightness(1.3) contrast(1.1)"
            )
        ),
        ),
        icon_styles
    )

    # Markdown and content styling
    _markdown_styles = Styles(
        Styles(
        # Text cells: sized and spaced for reading
        CSS(
            ".markdown-body",
            "-ms-text-size-adjust" => "100%",
            "-webkit-text-size-adjust" => "100%",
            "text-size-adjust" => "100%",
            "color" => "var(--text-primary)",
            "line-height" => "1.65",
            "font-family" => "var(--text-font)",
            "font-size" => "1rem",
            "word-wrap" => "break-word"
        ),
        CSS(
            ".markdown-body .octicon",
            "display" => "inline-block",
            "fill" => "currentColor",
            "vertical-align" => "text-bottom"
        ),
        CSS(
            ".markdown-body .anchor",
            "float" => "left",
            "line-height" => "1",
            "margin-left" => "-20px",
            "padding-right" => "4px"
        ),
        CSS(".markdown-body .anchor:focus", "outline" => "none"),
        CSS(
            ".markdown-body h1, .markdown-body h2, .markdown-body h3, .markdown-body h4, .markdown-body h5, .markdown-body h6",
            "margin" => "1.1em 0 0.4em 0",
            "font-weight" => "650",
            "line-height" => "1.25",
            "letter-spacing" => "-0.011em",
            # where the outline scrolls a heading to: a little below the toolbar
            "scroll-margin-top" => "var(--spacing-lg)"
        ),
        CSS(".markdown-body h1", "font-size" => "2rem", "margin-top" => "0.6em"),
        CSS(".markdown-body h2", "font-size" => "1.5rem"),
        CSS(".markdown-body h3", "font-size" => "1.2rem"),
        CSS(".markdown-body h4", "font-size" => "1rem"),
        CSS(".markdown-body h5", "font-size" => "0.875rem"),
        CSS(".markdown-body h6", "font-size" => "0.8125rem", "color" => "var(--text-secondary)"),
        CSS(".markdown-body p", "margin" => "0.6em 0"),
        CSS(".markdown-body ul, .markdown-body ol", "margin" => "0.6em 0", "padding-left" => "1.5em"),
        CSS(".markdown-body li", "margin" => "0.2em 0"),
        CSS(".markdown-body a", "color" => "var(--accent-blue)", "text-decoration" => "none"),
        CSS(".markdown-body a:hover", "text-decoration" => "underline"),
        CSS(".markdown-body strong", "font-weight" => "650"),
        CSS(
            ".markdown-body hr",
            "background" => "transparent",
            "border" => "0",
            "border-bottom" => "1px solid var(--border-primary)",
            "height" => "0",
            "margin" => "var(--spacing-xl) 0",
            "overflow" => "hidden"
        ),
        # a table wider than the cell scrolls sideways on its own
        CSS(
            ".markdown-body table",
            "display" => "block",
            "width" => "max-content",
            "max-width" => "100%",
            "overflow-x" => "auto",
            "border-collapse" => "collapse",
            "border-spacing" => "0",
            "margin" => "0.8em 0"
        ),
        CSS(
            ".markdown-body td, .markdown-body th",
            "padding" => "0.35em 0.8em",
            "border" => "1px solid var(--border-primary)"
        ),
        CSS(".markdown-body th", "background-color" => "var(--bg-secondary)", "font-weight" => "600"),
        CSS(
            ".markdown-body blockquote",
            "border-left" => ".25em solid var(--border-secondary)",
            "color" => "var(--text-secondary)",
            "margin" => "0.8em 0",
            "padding" => "0 1em"
        ),
        CSS(
            ".markdown-body code, .markdown-body pre",
            "font-family" => "var(--mono-font)",
            "font-size" => "0.875em"
        ),
        CSS(
            ".markdown-body :not(pre) > code",
            "background-color" => "var(--bg-secondary)",
            "border-radius" => "0.3em",
            "padding" => "0.15em 0.35em"
        ),
        CSS(
            ".markdown-body pre",
            "background-color" => "var(--bg-secondary)",
            "border-radius" => "var(--border-radius-large)",
            "margin" => "0.8em 0",
            "padding" => "var(--spacing-md) var(--spacing-lg)",
            "overflow-x" => "auto"
        ),
        CSS(".markdown-body img", "border-style" => "none", "max-width" => "100%"),
        CSS(".markdown-body input", "font" => "inherit", "overflow" => "visible"),
        ),
        markdown_styles
    )

    # Data visualization and output styles
    _data_styles = Styles(
        Styles(
        # DataFrame styling
        CSS(
            ".data-frame",
            "margin" => "1rem 0"
        ),
        CSS(
            ".data-frame table",
            "border-collapse" => "collapse",
            "font-size" => "13px",
            "font-family" => "var(--mono-font)"
        ),
        CSS(
            ".data-frame th",
            "padding" => "8px 12px",
            "background-color" => "var(--hover-bg)",
            "font-weight" => "500",
            "border-bottom" => "1px solid var(--border-primary)",
            "font-family" => "var(--mono-font)"
        ),
        CSS(
            ".data-frame td",
            "padding" => "6px 12px",
            "border-bottom" => "1px solid var(--border-primary)",
            "font-family" => "var(--mono-font)"
        ),
        CSS(
            ".data-frame .rowLabel",
            "background-color" => "var(--hover-bg)",
            "font-family" => "var(--mono-font)",
            "text-align" => "right"
        ),
        ),
        data_styles
    )

    # UI component styles (scrollbars, buttons, menus, etc.)
    _ui_styles = Styles(
        Styles(
        # Utility classes
        CSS(".flex-row", "display" => "flex", "flex-direction" => "row"),
        CSS(".flex-column", "display" => "flex", "flex-direction" => "column"),
        CSS(".center-content", "justify-content" => "center", "align-items" => "center"),
        CSS(".inline-block", "display" => "inline-block"),
        CSS(".fit-content", "width" => "fit-content"),
        CSS(".max-width-90ch", "max-width" => "90ch"),
        CSS(".gap-10", "gap" => "10px"),
        CSS(".full-width", "width" => "100%"),

        # Scrollbar styling: slim, and only the thumb is drawn
        CSS(
            "::-webkit-scrollbar",
            "width" => "10px",
            "height" => "10px"
        ),
        CSS(
            "::-webkit-scrollbar-track",
            "background" => "transparent"
        ),
        CSS(
            "::-webkit-scrollbar-thumb",
            "background-color" => "var(--scrollbar-thumb)",
            "border-radius" => "5px",
            "border" => "2px solid transparent",
            "background-clip" => "content-box"
        ),
        CSS(
            "::-webkit-scrollbar-thumb:hover",
            "background-color" => "var(--scrollbar-thumb-hover)"
        ),
        # Firefox scrollbar
        CSS(
            "*",
            "scrollbar-width" => "thin",
            "scrollbar-color" => "var(--scrollbar-thumb) transparent"
        ),

        # Buttons: an icon on the background, with a surface only under the mouse
        CSS(
            ".small-menu-bar, .book-toolbar-group",
            "display" => "flex",
            "gap" => "2px",
            "align-items" => "center"
        ),
        CSS(
            ".small-button.toggled",
            "color" => "var(--text-primary)",
            "filter" => "grayscale(100%)",
            "opacity" => "0.5",
        ),
        CSS(
            ".small-button",
            "background-color" => "transparent",
            "border" => "none",
            "border-radius" => "var(--border-radius-small)",
            "color" => "var(--text-secondary)",
            "cursor" => "pointer",
            "transition" => "background-color var(--transition-fast)",
            "padding" => "0.35rem",
            "min-width" => "2rem",
            "min-height" => "2rem",
            "display" => "inline-flex",
            "align-items" => "center",
            "justify-content" => "center"
        ),
        CSS(
            ".small-button > img.codicon",
            "width" => "1.2em",
            "height" => "1.2em",
            "object-fit" => "contain"
        ),
        CSS(
            ".toggle-button.active",
            "background-color" => "var(--hover-bg)",
            "color" => "var(--text-primary)",
        ),
        CSS(
            ".small-button:hover",
            "background-color" => "var(--hover-bg)",
        ),
        CSS(
            ".small-button.inactive",
            "opacity" => "0.4",
            "cursor" => "not-allowed",
        ),
        CSS(
            ".small-button.inactive:hover",
            "background-color" => "inherit"
        ),

        # The files: a panel next to the cells with a tab per file
        # (`TabbedFileEditor`); it covers the cells on a narrow screen.
        CSS(".book-file-panel-container", "display" => "contents"),
        CSS(
            ".book-file-panel",
            "display" => "none",
            "position" => "relative",
            "flex" => "0 0 auto",
            "flex-direction" => "column",
            "width" => "var(--file-panel-width, 45vw)",
            "min-width" => "20rem",
            "max-width" => "80vw",
            "height" => "100%",
            "background-color" => "var(--bg-primary)",
            "border-left" => "1px solid var(--border-primary)"
        ),
        CSS(".book-file-panel.open", "display" => "flex"),
        CSS(
            ".book-file-panel-resize",
            "position" => "absolute",
            "left" => "-3px",
            "top" => "0",
            "bottom" => "0",
            "width" => "6px",
            "cursor" => "ew-resize",
            "z-index" => "var(--z-dropdown)",
            "touch-action" => "none"
        ),
        CSS(".book-file-panel-resize:hover", "background-color" => "var(--accent-soft)"),
        CSS(".book-file-panel-body", "flex" => "1 1 0", "min-height" => "0"),
        CSS(".file-panel", "display" => "flex", "flex-direction" => "column", "height" => "100%"),
        CSS(
            ".file-panel-bar",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "space-between",
            "gap" => "var(--spacing-sm)",
            "flex" => "0 0 auto",
            "padding" => "2px var(--spacing-sm) 2px var(--spacing-lg)",
            "border-bottom" => "1px solid var(--border-primary)"
        ),
        CSS(".file-panel-buttons", "display" => "flex", "flex" => "0 0 auto", "gap" => "2px"),
        # a long path keeps its end, the file name
        CSS(
            ".file-panel-path",
            "font-family" => "var(--mono-font)",
            "font-size" => "var(--font-size-xs)",
            "color" => "var(--text-secondary)",
            "overflow" => "hidden",
            "text-overflow" => "ellipsis",
            "white-space" => "nowrap",
            "direction" => "rtl",
            "min-width" => "0"
        ),
        CSS(".file-panel-editor", "flex" => "1 1 0", "min-height" => "0"),
        CSS(".file-panel-editor > div", "height" => "100%"),
        CSS(
            ".file-editor",
            "padding" => "0",
            "margin" => "0",
            "width" => "100%",
            "min-width" => "0",
            "height" => "100%"
        ),

        # Between two cells: a line with a + that adds a cell like the one above,
        # and next to it a button per language. A mouse reveals them by hovering.
        CSS(
            ".new-cell-menu",
            "position" => "relative",
            "width" => "100%",
            "height" => "1.25rem",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center",
        ),
        CSS(
            ".new-cell-menu::before",
            "content" => "''",
            "position" => "absolute",
            "left" => "0",
            "right" => "0",
            "top" => "50%",
            "height" => "1px",
            "background-color" => "var(--border-primary)",
            "opacity" => "0",
            "transition" => "opacity var(--transition-fast)"
        ),
        CSS(".new-cell-menu:hover::before", "opacity" => "1"),
        CSS(
            ".new-cell-plus",
            "position" => "relative",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center",
            "width" => "1.4rem",
            "height" => "1.4rem",
            "border-radius" => "50%",
            "background-color" => "var(--bg-primary)",
            "border" => "1px solid var(--border-secondary)",
            "color" => "var(--text-secondary)",
            "opacity" => "0",
            "transition" => "opacity var(--transition-fast)",
            "cursor" => "pointer",
            "font-size" => "1rem",
            "line-height" => "1",
            "z-index" => "var(--z-base)"
        ),
        CSS(
            ".new-cell-menu:hover .new-cell-plus, .new-cell-menu:focus-within .new-cell-plus",
            "opacity" => "1",
        ),
        CSS(
            ".new-cell-buttons",
            "position" => "absolute",
            "left" => "calc(50% + 1.1rem)",
            "top" => "50%",
            "transform" => "translate(0, -50%)",
            "display" => "flex",
            "gap" => "1px",
            "opacity" => "0",
            "visibility" => "hidden",
            "transition" => "opacity var(--transition-fast), visibility var(--transition-fast)",
            "z-index" => "var(--z-dropdown)",
            "padding" => "2px",
            "background-color" => "var(--bg-primary)",
            "border" => "1px solid var(--border-primary)",
            "border-radius" => "var(--border-radius-small)",
            "box-shadow" => "0 1px 4px 0 var(--shadow-color-soft)"
        ),
        CSS(
            ".new-cell-menu:hover .new-cell-buttons, .new-cell-menu:focus-within .new-cell-buttons",
            "opacity" => "1",
            "visibility" => "visible",
        ),

        # Popup styling for file dialogs
        CSS(
            ".popup-overlay",
            "position" => "fixed",
            "top" => "0",
            "left" => "0",
            "width" => "100vw",
            "height" => "100dvh",
            "background-color" => "rgba(0, 0, 0, 0.5)",
            "z-index" => "var(--z-popup)",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center",
        ),
        CSS(
            ".popup-content",
            "position" => "relative",
            "background-color" => "var(--bg-primary)",
            "border-radius" => "var(--border-radius-large)",
            "box-shadow" => "var(--shadow-soft)",
            "border" => "1px solid var(--border-primary)",
            "max-width" => "90vw",
            "max-height" => "90vh",
            "overflow" => "auto",
            "color" => "var(--text-primary)",
            "padding" => "16px",
            "margin" => "20px",
            "width" => "fit-content",
            "height" => "fit-content",
        ),
        CSS(
            ".popup-close-button",
            "position" => "absolute",
            "top" => "4px",
            "right" => "4px",
            "background" => "none",
            "border" => "none",
            "font-size" => "18px",
            "color" => "var(--text-secondary)",
            "cursor" => "pointer",
            "padding" => "2px",
            "border-radius" => "50%",
            "width" => "var(--width-sm)",
            "height" => "var(--width-sm)",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center",
            "transition" => "all var(--transition-slow)",
            "z-index" => "var(--z-popup-close)",
            "line-height" => "1",
        ),
        CSS(
            ".popup-close-button:hover",
            "background-color" => "var(--hover-bg)",
            "color" => "var(--text-primary)",
        ),

        # The toolbar: outline and title on the left, actions on the right
        CSS(
            ".book-main-menu",
            "position" => "relative",
            "display" => "flex",
            "flex-direction" => "row",
            "align-items" => "center",
            "gap" => "var(--spacing-sm)",
            "width" => "100%",
            "height" => "var(--toolbar-height)",
            "padding" => "0 var(--spacing-sm)"
        ),
        CSS(
            ".book-toolbar-left, .book-toolbar-right",
            "display" => "flex",
            "align-items" => "center",
            "gap" => "2px",
            "min-width" => "0"
        ),
        # the actions keep their size at the right edge; the title gives way
        CSS(".book-toolbar-left", "flex" => "1 1 0"),
        CSS(".book-toolbar-right", "flex" => "0 0 auto", "margin-left" => "auto"),
        CSS(
            ".book-title",
            "font-weight" => "600",
            "font-size" => "var(--font-size-lg)",
            "margin-left" => "var(--spacing-xs)",
            "overflow" => "hidden",
            "text-overflow" => "ellipsis",
            "white-space" => "nowrap"
        ),
        # the menu's button is one of the toolbar's, not a framed one
        CSS(
            ".book-more-menu .bw-menu-trigger",
            "border" => "none",
            "background-color" => "transparent",
            "box-shadow" => "none",
            "padding" => "0.35rem"
        ),
        CSS(".book-more-menu .bw-menu-trigger:hover", "background-color" => "var(--hover-bg)"),
        CSS(".book-more-menu .bw-menu-list", "z-index" => "var(--z-menu)", "max-height" => "80dvh", "overflow-y" => "auto"),
        CSS(
            ".book-menu-item.bw-menu-item",
            "display" => "flex",
            "align-items" => "center",
            "gap" => "0.6rem",
            "padding" => "0.45rem 0.7rem"
        ),
        CSS(
            ".book-menu-item > img.codicon",
            "width" => "1.2em",
            "height" => "1.2em",
            "object-fit" => "contain"
        ),
        CSS(
            ".book-menu-container",
            "position" => "relative",
            "flex" => "0 0 auto",
            "width" => "100%",
            "background-color" => "var(--bg-primary)",
            "border-bottom" => "1px solid var(--border-primary)",
            "z-index" => "var(--z-menu)",
        ),

        # The outline: a list of the headings, under its button
        CSS(
            ".book-outline",
            "display" => "none",
            "position" => "fixed",
            "inset" => "0",
            "z-index" => "var(--z-popup)"
        ),
        CSS(".book-outline.open", "display" => "block"),
        CSS(
            ".book-outline-sheet",
            "position" => "absolute",
            "top" => "calc(var(--toolbar-height) - 2px)",
            "left" => "var(--spacing-sm)",
            "width" => "20rem",
            "max-width" => "calc(100vw - 2 * var(--spacing-sm))",
            "max-height" => "calc(100dvh - var(--toolbar-height) - var(--spacing-lg))",
            "display" => "flex",
            "flex-direction" => "column",
            "background-color" => "var(--bg-primary)",
            "border" => "1px solid var(--border-primary)",
            "border-radius" => "var(--border-radius-large)",
            "box-shadow" => "var(--shadow-soft)",
            "overflow" => "hidden"
        ),
        CSS(
            ".book-outline-title",
            "flex" => "0 0 auto",
            "padding" => "var(--spacing-md) var(--spacing-lg) var(--spacing-xs)",
            "font-size" => "var(--font-size-xs)",
            "font-weight" => "600",
            "letter-spacing" => "0.06em",
            "text-transform" => "uppercase",
            "color" => "var(--text-secondary)"
        ),
        CSS(
            ".book-outline-list",
            "flex" => "1 1 auto",
            "overflow-y" => "auto",
            "overscroll-behavior" => "contain",
            "padding" => "0 var(--spacing-xs) var(--spacing-sm)"
        ),
        CSS(
            ".book-outline-item",
            "display" => "block",
            "width" => "100%",
            "appearance" => "none",
            "border" => "none",
            "background-color" => "transparent",
            "color" => "var(--text-primary)",
            "font" => "inherit",
            "font-size" => "var(--font-size-base)",
            "text-align" => "left",
            "padding" => "0.35rem var(--spacing-md)",
            "border-radius" => "var(--border-radius-small)",
            "cursor" => "pointer",
            "overflow" => "hidden",
            "text-overflow" => "ellipsis",
            "white-space" => "nowrap"
        ),
        CSS(".book-outline-item:hover", "background-color" => "var(--hover-bg)"),
        CSS(".book-outline-item.level-1", "font-weight" => "600"),
        CSS(".book-outline-item.level-2", "padding-left" => "1.6rem"),
        CSS(".book-outline-item.level-3", "padding-left" => "2.6rem", "color" => "var(--text-secondary)"),
        CSS(
            ".book-outline-empty",
            "padding" => "var(--spacing-sm) var(--spacing-md)",
            "color" => "var(--text-secondary)",
            "font-size" => "var(--font-size-sm)"
        ),

        # The cells: one column, as wide as `--editor-width` allows, that scrolls
        # below the toolbar
        CSS(
            ".book-cells",
            "width" => "100%",
            "max-width" => "calc(var(--editor-width) + 2 * var(--page-padding))",
            "padding" => "var(--spacing-lg) var(--page-padding) 40vh var(--page-padding)",
        ),
        CSS(
            ".book-cells-area",
            "flex" => "1 1 0",
            "min-width" => "0",
            "overflow-y" => "auto",
            "overflow-x" => "hidden",
            "display" => "flex",
            "flex-direction" => "column",
            "align-items" => "center",
            "overscroll-behavior-y" => "contain",
            "-webkit-overflow-scrolling" => "touch"
        ),
        CSS(
            ".book-main-content",
            "overflow" => "hidden",
            "flex" => "1",
            "display" => "flex",
            "flex-direction" => "column",
            "height" => "100%",
        ),
        CSS(
            ".book-document",
            "display" => "flex",
            "flex-direction" => "column",
            "height" => "100dvh",
            "width" => "100vw",
            "overflow" => "hidden"
        ),
        CSS(
            ".book-wrapper",
            "overflow" => "hidden",
            "height" => "100dvh",
            "width" => "100vw",
            "display" => "flex",
            "flex-direction" => "column"
        ),
        CSS(
            ".book-bottom-panel",
            "position" => "fixed",
            "bottom" => "0",
            "left" => "0",
            "right" => "0",
            "z-index" => "var(--z-modal)"
        ),


        # The console at the bottom of the page (`Sidebar`, laid out horizontally)
        CSS(
            ".sidebar-main-container",
            "position" => "fixed",  # Use fixed positioning
            "right" => "0",
            "display" => "flex",
            "z-index" => "var(--z-sidebar)",
            "pointer-events" => "none",
        ),
        # Horizontal sidebar - fill width at bottom
        CSS(
            ".sidebar-main-container.horizontal",
            "bottom" => "0",
            "left" => "0",
            "right" => "0",
            "width" => "100%",
            "align-items" => "flex-end",
        ),
        CSS(
            ".sidebar-content-container",
            "transition" => "width 0.3s ease, opacity 0.3s ease",
            "overflow" => "hidden",
            "pointer-events" => "auto"
        ),
        CSS(
            ".sidebar-content-container.collapsed",
            "width" => "0",
            "opacity" => "0",
            "visibility" => "hidden",
        ),
        CSS(
            ".sidebar-content-container.expanded",
            "opacity" => "1",
            "visibility" => "visible",
        ),
        # Horizontal sidebar styles
        CSS(
            ".sidebar-content-container.horizontal.expanded",
            "opacity" => "1",
            "visibility" => "visible",
            "height" => "var(--sidebar-height, 300px)",
        ),
        CSS(
            ".sidebar-content-container.horizontal",
            "border-top" => "1px solid var(--border-primary)",
            "transition" => "height 0.3s ease, opacity 0.3s ease",
            "overflow" => "hidden",
            "width" => "100%",
            "opacity" => "1",
            "visibility" => "visible"
        ),
        CSS(
            ".sidebar-content-container.horizontal.collapsed",
            "height" => "0",
            "opacity" => "0",
            "visibility" => "hidden",
        ),
        CSS(
            ".sidebar-main-container.horizontal",
            "position" => "relative",
            "width" => "100%",
            "display" => "flex",
            "flex-direction" => "column-reverse",
            "height" => "auto",
        ),
        CSS(
            ".sidebar-tabs.horizontal",
            "display" => "flex",
            "flex-direction" => "row",
            "justify-content" => "center",
            "background-color" => "var(--bg-primary)",
            "border-top" => "1px solid var(--border-primary)",
            "padding" => "var(--spacing-xs)",
            "width" => "100%",
            "height" => "auto",
        ),
        CSS(
            ".sidebar-tabs",
            "width" => "48px",
            "border-left" => "1px solid var(--border-primary)",
            "border-radius" => "0 8px 8px 0",
            "display" => "flex",
            "flex-direction" => "column",
            "align-items" => "center",
            "padding-top" => "var(--spacing-sm)",
            "gap" => "var(--spacing-xs)",
            "flex-shrink" => "0",
            "pointer-events" => "auto",
            "height" => "fit-content"
        ),
        CSS(
            ".sidebar-tab",
            "position" => "relative",
        ),
        CSS(
            ".sidebar-tab.active::before",
            "content" => "''",
            "position" => "absolute",
            "left" => "0",
            "top" => "50%",
            "transform" => "translateY(-50%)",
            "width" => "3px",
            "height" => "18px",
            "background-color" => "var(--accent-blue)",
            "border-radius" => "0 3px 3px 0",
        ),
        CSS(
            ".sidebar-toggle-button",
            "width" => "var(--width-md)",
            "height" => "var(--width-md)",
            "border" => "none",
            "background-color" => "transparent",
            "color" => "var(--icon-color)",
            "cursor" => "pointer",
            "border-radius" => "var(--spacing-xs)",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center",
            "transition" => "all var(--transition-slow)",
            "margin-top" => "auto",
            "margin-bottom" => "var(--spacing-sm)",
        ),
        CSS(
            ".sidebar-toggle-button:hover",
            "background-color" => "var(--hover-bg)",
            "color" => "var(--icon-hover-color)",
        ),
        CSS(
            ".sidebar-toggle-button.hidden",
            "display" => "none",
        ),
        CSS(
            ".sidebar-content",
            "overflow-y" => "auto",
            "overflow-x" => "hidden",
            "padding" => "0",
            "width" => "100%",
            "position" => "relative",
            "height" => "100%",
            "-webkit-overflow-scrolling" => "touch"
        ),
        CSS(
            ".sidebar-widget-content",
            "width" => "100%",
            "height" => "fit-content",
        ),
        CSS(
            ".sidebar-widget-content.hide",
            "display" => "none",
        ),
        CSS(
            ".sidebar-widget-content.show",
            "display" => "block",
        ),

        # Resize handle - base styles
        CSS(
            ".sidebar-resize-handle",
            "position" => "absolute",
            "background-color" => "transparent",
            "z-index" => "var(--z-dropdown)",
            "transition" => "background-color 0.2s ease",
        ),
        CSS(
            ".sidebar-resize-handle:hover",
            "background-color" => "var(--accent-blue)",
            "opacity" => "0.5",
        ),
        # Horizontal sidebar resize handle (drag up/down)
        CSS(
            ".sidebar-resize-handle.horizontal",
            "top" => "0",
            "left" => "0",
            "right" => "0",
            "height" => "4px",
            "cursor" => "ns-resize",
        ),

        # The cells and, next to them, the files
        CSS(
            ".book-content",
            "display" => "flex",
            "flex-direction" => "row",
            "width" => "100%",
            "height" => "100%",
            "flex" => "1",
            "overflow" => "hidden",
            "position" => "relative",
        ),

        # BonitoBook Components Styling
        CSS(
            ".bonitobook-button",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--spacing-xs)",
            "padding" => "var(--spacing-sm) var(--spacing-lg)",
            "font-size" => "var(--font-size-base)",
            "font-weight" => "500",
            "cursor" => "pointer",
            "transition" => "all var(--transition-slow)",
            "box-shadow" => "var(--shadow-button)",
            "min-width" => "80px",
            "display" => "inline-flex",
            "align-items" => "center",
            "justify-content" => "center",
            "background-color" => "var(--bg-primary)",
            "color" => "var(--text-primary)"
        ),
        CSS(
            ".bonitobook-button:hover",
            "background-color" => "var(--hover-bg)",
            "border-color" => "var(--accent-blue)",
        ),
        CSS(
            ".bonitobook-button:focus",
            "outline" => "none",
            "border-color" => "var(--accent-blue)",
            "box-shadow" => "var(--shadow-focus)"
        ),
        CSS(
            ".bonitobook-button:active",
            "transform" => "translateY(1px)",
            "box-shadow" => "0 var(--spacing-xs) var(--spacing-sm) 0 var(--shadow-color-button)"
        ),

        # Input field styling
        CSS(
            ".bonitobook-input",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--spacing-xs)",
            "padding" => "var(--spacing-sm) var(--spacing-md)",
            "font-size" => "var(--font-size-base)",
            "transition" => "all var(--transition-slow)",
            "outline" => "none",
            "width" => "100%",
            "background-color" => "var(--bg-primary)",
            "color" => "var(--text-primary)"
        ),
        CSS(
            ".bonitobook-input:hover",
            "border-color" => "var(--accent-blue)"
        ),
        CSS(
            ".bonitobook-input:focus",
            "border-color" => "var(--accent-blue)",
            "box-shadow" => "var(--shadow-focus)"
        ),
        CSS(
            ".bonitobook-input:disabled",
            "background-color" => "var(--hover-bg)",
            "color" => "var(--text-secondary)",
            "cursor" => "not-allowed"
        ),

        # Checkbox styling
        CSS(
            ".bonitobook-checkbox",
            "width" => "var(--width-xs)",
            "height" => "var(--width-xs)",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--spacing-xxs)",
            "cursor" => "pointer",
            "transition" => "all var(--transition-slow)",
            "appearance" => "none",
            "-webkit-appearance" => "none",
            "-moz-appearance" => "none",
            "position" => "relative",
            "margin" => "0 var(--spacing-sm) 0 0",
            "flex-shrink" => "0"
        ),
        CSS(
            ".bonitobook-checkbox:hover",
            "border-color" => "var(--accent-blue)"
        ),
        CSS(
            ".bonitobook-checkbox:focus",
            "outline" => "none",
            "border-color" => "var(--accent-blue)",
            "box-shadow" => "var(--shadow-focus)"
        ),
        CSS(
            ".bonitobook-checkbox:checked",
            "background-color" => "var(--accent-blue)",
            "border-color" => "var(--accent-blue)"
        ),
        CSS(
            ".bonitobook-checkbox:checked::after",
            "content" => "\"✓\"",
            "position" => "absolute",
            "top" => "50%",
            "left" => "50%",
            "transform" => "translate(-50%, -50%)",
            "color" => "white",
            "font-size" => "var(--font-size-xs)",
            "line-height" => "1"
        ),

        # Dropdown styling
        CSS(
            ".bonitobook-dropdown",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--spacing-xs)",
            "padding" => "var(--spacing-sm) var(--spacing-md)",
            "font-size" => "var(--font-size-base)",
            "cursor" => "pointer",
            "transition" => "all var(--transition-slow)",
            "outline" => "none",
            "width" => "100%",
            "appearance" => "none",
            "-webkit-appearance" => "none",
            "-moz-appearance" => "none",
            "background-repeat" => "no-repeat",
            "background-position" => "right var(--spacing-md) center",
            "background-size" => "var(--spacing-md)",
            "padding-right" => "36px",
            "background-color" => "var(--bg-primary)",
            "color" => "var(--text-primary)"
        ),
        CSS(
            ".bonitobook-dropdown:hover",
            "border-color" => "var(--accent-blue)"
        ),
        CSS(
            ".bonitobook-dropdown:focus",
            "border-color" => "var(--accent-blue)",
            "box-shadow" => "var(--shadow-focus)"
        ),

        # Light theme dropdown arrow
        CSS(
            light_media_query,
            CSS(
                ".bonitobook-dropdown",
                "background-image" => "url('data:image/svg+xml;charset=US-ASCII,<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 4 5\"><path fill=\"%23666\" d=\"M2 0L0 2h4zm0 5L0 3h4z\"/></svg>')"
            )
        ),

        # Dark theme dropdown arrow
        CSS(
            dark_media_query,
            CSS(
                ".bonitobook-dropdown",
                "background-image" => "url('data:image/svg+xml;charset=US-ASCII,<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 4 5\"><path fill=\"%23ccc\" d=\"M2 0L0 2h4zm0 5L0 3h4z\"/></svg>')"
            )
        ),
        CSS(
            ".bonitobook-card",
            "background-color" => "var(--bg-primary)",
            "color" => "var(--text-primary)",
            "padding" => "var(--spacing-sm)",
            "margin" => "var(--spacing-sm)",
            "border" => "1px solid var(--border-secondary)",
            "border-radius" => "var(--spacing-sm)",
            "box-shadow" => "var(--shadow-soft)",
            "overflow" => "hidden"
        ),
        # Slider styling
        CSS(
            ".bonitobook-slider",
            "width" => "100%",
            "height" => "6px",
            "border-radius" => "var(--spacing-xxs)",
            "background" => "var(--border-secondary)",
            "outline" => "none",
            "appearance" => "none",
            "-webkit-appearance" => "none",
            "-moz-appearance" => "none",
            "cursor" => "pointer",
            "transition" => "all 0.2s ease"
        ),
        CSS(
            ".bonitobook-slider::-webkit-slider-thumb",
            "appearance" => "none",
            "-webkit-appearance" => "none",
            "-moz-appearance" => "none",
            "width" => "var(--width-sm)",
            "height" => "var(--width-sm)",
            "border-radius" => "50%",
            "background" => "var(--accent-blue)",
            "cursor" => "pointer",
            "border" => "1px solid var(--bg-primary)",
            "box-shadow" => "0 var(--spacing-xxs) var(--spacing-xxs) 0 var(--shadow-color-button)",
            "transition" => "all 0.2s ease"
        ),
        CSS(
            ".bonitobook-slider::-webkit-slider-thumb:hover",
            "transform" => "scale(1.1)",
            "box-shadow" => "0 var(--spacing-xxs) var(--spacing-xs) 0 var(--shadow-color-button)"
        ),
        CSS(
            ".bonitobook-slider::-moz-range-thumb",
            "width" => "var(--width-sm)",
            "height" => "var(--width-sm)",
            "border-radius" => "50%",
            "background" => "var(--accent-blue)",
            "cursor" => "pointer",
            "border" => "2px solid var(--bg-primary)",
            "box-shadow" => "0 var(--spacing-xxs) 6px 0 var(--shadow-color-button)",
            "transition" => "all 0.2s ease"
        ),
        CSS(
            ".bonitobook-slider::-moz-range-track",
            "width" => "100%",
            "height" => "6px",
            "border-radius" => "var(--spacing-xxs)",
            "background" => "var(--border-secondary)",
            "border" => "none"
        ),
        CSS(
            ".bonitobook-slider:focus",
            "outline" => "none"
        ),
        CSS(
            ".bonitobook-slider:focus::-webkit-slider-thumb",
            "box-shadow" => "var(--shadow-focus), 0 var(--spacing-xxs) 6px 0 var(--shadow-color-button)"
        ),

        # Manipulate widget styling
        CSS(
            ".manipulate-container",
            "border" => "1px solid var(--border-primary)",
            "border-radius" => "var(--spacing-sm)",
            "padding" => "var(--spacing-lg)",
            "margin" => "var(--spacing-lg) 0",
            "display" => "flex",
            "flex-direction" => "column",
            "gap" => "var(--spacing-lg)"
        ),
        CSS(
            ".manipulate-controls",
            "padding" => "var(--spacing-md)",
            "display" => "flex",
            "flex-direction" => "column",
            "gap" => "var(--spacing-md)"
        ),
        CSS(
            ".manipulate-control-row",
            "display" => "flex",
            "align-items" => "center",
            "gap" => "var(--spacing-md)"
        ),
        CSS(
            ".manipulate-label",
            "font-size" => "var(--font-size-sm)",
            "font-weight" => "500",
            "color" => "var(--text-secondary)",
            "min-width" => "120px",
            "text-align" => "left",
            "flex-shrink" => "0"
        ),
        CSS(
            ".manipulate-widget",
            "flex" => "1",
            "min-width" => "0"
        ),
        CSS(
            ".manipulate-output",
            "border-radius" => "var(--spacing-xs)",
            "padding" => "var(--spacing-md)",
            "min-height" => "100px",
            "display" => "flex",
            "align-items" => "center",
            "justify-content" => "center"
        ),

        # Progress of a running task: a line along the lower edge of the toolbar
        CSS(
            ".book-spinner",
            "position" => "absolute",
            "left" => "0",
            "right" => "0",
            "bottom" => "-2px",
            "height" => "3px",
            "overflow" => "hidden",
            "pointer-events" => "none",
            "background" => "repeating-linear-gradient(90deg, var(--accent-blue) 0px, var(--accent-blue) 20px, var(--accent-soft) 20px, var(--accent-soft) 40px)",
            "background-size" => "40px 100%",
            "animation" => "spinner-stripes 0.8s linear infinite",
            "transition" => "opacity var(--transition-slow)"
        ),
        CSS(
            "@keyframes spinner-stripes",
            CSS("0%", "background-position" => "0 0"),
            CSS("100%", "background-position" => "40px 0")
        ),
        CSS(
            ".book-spinner.hidden",
            "opacity" => "0"
        ),

        # Cell editor focus highlight - target elements that have both classes
        CSS(
            ".cell-editor.focused",
            "box-shadow" => "var(--shadow-glow)",
        ),

        # Interactive Error Display Styling
        CSS(
            ".interactive-error-widget",
            "border" => "1px solid #dc3545",
            "border-radius" => "var(--spacing-sm)",
            "padding" => "var(--spacing-lg)",
            "margin" => "var(--spacing-sm) 0",
            "box-shadow" => "0 var(--spacing-xxs) var(--spacing-sm) 0 var(--shadow-color-soft)"
        ),

        # Error message styling
        CSS(
            ".interactive-error-widget h4",
            "color" => "#dc3545",
            "margin" => "0 0 var(--spacing-sm) 0",
            "font-size" => "1.1em",
            "font-weight" => "600"
        ),

        # The message of an error. `.cell-error` is the error of a cell that ran
        # in a separate Julia process, which arrives as text.
        CSS(
            ".interactive-error-widget pre, .cell-error",
            "font-family" => "SFMono-Regular, Consolas, Liberation Mono, Menlo, Courier, monospace",
            "font-size" => "var(--font-size-sm)",
            "line-height" => "1.4",
            "white-space" => "pre-wrap",
            "word-wrap" => "break-word",
            "margin" => "var(--spacing-sm) 0",
            "padding" => "var(--spacing-md)",
            "border-radius" => "var(--spacing-xs)",
            "border" => "1px solid rgba(220, 53, 69, 0.2)",
            "background-color" => "var(--error-bg)",
            "color" => "var(--error-text)"
        ),

        # Stacktrace frame styling
        CSS(
            ".interactive-error-widget .collapsible-content > div > div",
            "margin" => "2px 0",
            "padding" => "4px 8px",
            "border-left" => "3px solid var(--border-primary)",
            "font-family" => "SFMono-Regular, Consolas, Liberation Mono, Menlo, Courier, monospace",
            "font-size" => "var(--font-size-xs)",
            "line-height" => "1.4",
            "border-radius" => "0 4px 4px 0",
            "background-color" => "var(--error-frame-bg)",
            "transition" => "background-color 0.2s ease"
        ),

        CSS(
            ".interactive-error-widget .collapsible-content > div > div:hover",
            "background-color" => "var(--error-frame-hover-bg)"
        ),

        # Clickable file link styling
        CSS(
            ".error-file-link",
            "color" => "var(--accent-blue)",
            "text-decoration" => "none",
            "cursor" => "pointer",
            "font-family" => "SFMono-Regular, Consolas, Liberation Mono, Menlo, Courier, monospace",
            "transition" => "all var(--transition-slow)",
            "border-radius" => "3px",
            "padding" => "1px 3px"
        ),

        CSS(
            ".error-file-link:hover",
            "text-decoration" => "underline",
            "background-color" => "rgba(3, 102, 214, 0.1)"
        ),

        # Function name styling in stacktrace
        CSS(
            ".interactive-error-widget span[style*='font-weight: bold']",
            "color" => "var(--text-primary)",
            "font-weight" => "600"
        ),

        ),
        ui_styles
    )

    # Combine all modular styles
    return Styles(
        _layout_variables, _base_styles, _theme_styles,
        _print_export_styles, _monaco_styles, _editor_styles,
        _icon_styles, _markdown_styles, _data_styles,
        _ui_styles, _mobile_styles
    )
end
