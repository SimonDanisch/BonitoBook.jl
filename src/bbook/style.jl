# BonitoBook Style Template
#
# This template demonstrates how to customize your BonitoBook's appearance.
# Customize style.jl in your notebook's configuration folder.
#
# See https://bonitobook.org/website/howto/customize-styling/.

# Generate the base style with your customizations
style = BonitoBook.generate_style(current_book(),
    # Theme control (nothing = auto-detect, true = force light, false = force dark)
    # light_theme = nothing,

    # # Layout Variables
    # editor_width = "90ch",
    # editor_min_width = "25rem",
    # editor_max_width = "95vw",
    # max_height_large = "80vh",
    # max_height_medium = "60vh",
    # border_radius_small = "0.375rem",
    # border_radius_large = "0.625rem",
    # transition_fast = "0.1s ease-out",
    # transition_slow = "0.2s ease-in",
    # text_font = "system-ui, -apple-system, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif",
    # mono_font = "ui-monospace, SFMono-Regular, 'SF Mono', Menlo, Consolas, 'Liberation Mono', monospace",
    # page_padding = "1rem",
    # toolbar_height = "3rem",

    # # Spacing
    # spacing_xxs = "0.125rem",
    # spacing_xs = "0.25rem",
    # spacing_sm = "0.5rem",
    # spacing_md = "0.75rem",
    # spacing_lg = "1rem",
    # spacing_xl = "1.25rem",

    # # Shadow-specific blur sizes
    # shadow_blur_sm = "3px",
    # shadow_blur_md = "10px",

    # # Font sizes
    # editor_font_size = 14, # Code editor size in pixels
    # font_size_xs = "0.75rem",
    # font_size_sm = "0.8125rem",
    # font_size_base = "0.875rem",
    # font_size_lg = "1rem",

    # # Common widths
    # width_xs = "1rem",
    # width_sm = "1.25rem",
    # width_md = "2.25rem",
    # width_lg = "3rem",

    # # Z-index layers
    # z_behind = "-1",
    # z_base = "1",
    # z_dropdown = "10",
    # z_overlay = "50",
    # z_sidebar = "100",
    # z_modal = "1000",
    # z_menu = "1001",
    # z_popup = "2000",
    # z_popup_close = "2001",

    # # Light Theme Colors
    # bg_primary_light = "#ffffff",
    # bg_secondary_light = "#f6f8fa",
    # text_primary_light = "#1f2328",
    # text_secondary_light = "#59636e",
    # border_primary_light = "rgba(0, 0, 0, 0.12)",
    # border_secondary_light = "rgba(0, 0, 0, 0.22)",
    # shadow_color_soft_light = "rgba(0, 0, 0, 0.14)",
    # shadow_color_button_light = "rgba(0, 0, 0, 0.2)",
    # shadow_color_inset_light = "rgba(0, 0, 0, 0.2)",
    # glow_color_light = "rgba(0, 150, 51, 0.8)",
    # hover_bg_light = "rgba(0, 0, 0, 0.07)",
    # menu_hover_bg_light = "rgba(0, 0, 0, 0.05)",
    # accent_blue_light = "#0366d6",
    # icon_color_light = "#666666",
    # icon_hover_color_light = "#333333",
    # icon_filter_light = "none",
    # icon_hover_filter_light = "brightness(0.7)",
    # scrollbar_track_light = "#f1f1f1",
    # scrollbar_thumb_light = "#c1c1c1",
    # scrollbar_thumb_hover_light = "#a8a8a8",

    # # Dark Theme Colors
    # bg_primary_dark = "#1e1e1e",
    # bg_secondary_dark = "#27272a",
    # text_primary_dark = "rgb(220, 220, 224)",
    # text_secondary_dark = "rgb(155, 158, 168)",
    # border_primary_dark = "rgba(255, 255, 255, 0.12)",
    # border_secondary_dark = "rgba(255, 255, 255, 0.22)",
    # shadow_color_soft_dark = "rgba(0, 0, 0, 0.55)",
    # shadow_color_button_dark = "rgba(255, 255, 255, 0.2)",
    # shadow_color_inset_dark = "rgba(0, 0, 0, 0.5)",
    # glow_color_dark = "rgba(10, 155, 55, 0.5)",
    # hover_bg_dark = "rgba(255, 255, 255, 0.1)",
    # menu_hover_bg_dark = "rgba(255, 255, 255, 0.05)",
    # accent_blue_dark = "#4daafc",
    # icon_color_dark = "#cccccc",
    # icon_hover_color_dark = "#ffffff",
    # icon_filter_dark = "invert(1)",
    # icon_hover_filter_dark = "invert(1) brightness(1.2)",
    # scrollbar_track_dark = "#2d2d2d",
    # scrollbar_thumb_dark = "#555555",
    # scrollbar_thumb_hover_dark = "#777777",

    # # Style section overrides - set to custom Styles() to replace entire sections
    # layout_variables = Styles(),
    # base_styles = Styles(),
    # theme_styles = Styles(),
    # print_export_styles = Styles(),
    # mobile_styles = Styles(),
    # monaco_styles = Styles(),
    # editor_styles = Styles(),
    # icon_styles = Styles(),
    # markdown_styles = Styles(),
    # data_styles = Styles(),
    # ui_styles = Styles(),
)

# Custom styles for plugins or additional components
# Add CSS rules here using Styles(CSS(...), CSS(...))
custom_styles = Styles()

# Final combined style - this is what BonitoBook will use
Styles(style, custom_styles)
