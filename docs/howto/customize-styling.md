# Customize notebook styling

Open the style editor from the notebook toolbar. BonitoBook loads `style.jl` from the notebook's configuration folder and applies a valid edit while the notebook is open. For `notes.md`, the file normally lives at `.notes-bbook/style.jl`. A shared `.bbook/style.jl` applies to notebooks in the same directory.

## Set colors and layout

Use the default theme as a starting point. The last expression in the file supplies the styles.

```julia
using BonitoBook

BonitoBook.generate_style(current_book();
    light_theme = nothing,
    editor_width = "84ch",
    editor_font_size = 16,
    page_padding = "1.25rem",
    text_font = "Georgia, serif",
    accent_blue_light = "#2458a6",
    accent_blue_dark = "#83b5ff",
)
```

Set `light_theme = true` to always use the light theme, or `false` for the dark theme. The default `nothing` follows the browser's preference.

Set `editor_font_size` in pixels to resize code in the editor. Use `text_font` for Markdown and interface text. `mono_font` sets the font for plain-text results and logs.

## Add CSS for your own components

Combine the base styles with CSS scoped to a class on your component.

```julia
using BonitoBook
using BonitoBook.Bonito: Styles, CSS

base = BonitoBook.generate_style(current_book())
extra = Styles(
    CSS(".analysis-summary",
        "padding" => "1rem",
        "background" => "var(--bg-secondary)",
        "color" => "var(--text-primary)",
        "border-radius" => "0.5rem",
    ),
)
Styles(base, extra)
```

Render your component with `class="analysis-summary"`. Scope rules this way so style changes apply only where you use that class.

## Style a notebook that a plugin shows

The same `style.jl` applies when a [plugin](https://bonitobook.org/website/howto/bonitobook-plugin/) shows the notebook, for example as slides. `generate_style(current_book(), ...)` then includes the plugin's own style. The options you set win over the plugin's defaults, and your own rules are added after the plugin's.

## Update an older style file

Copy the existing `style.jl` before editing. Start with `generate_style(current_book())` and reapply the overrides you still need. Keep notebook data and custom plugin files in the configuration folder.

If a change fails, check the console for the error. Make sure the file ends with a `Styles` value and the notebook is using the configuration folder you edited.
