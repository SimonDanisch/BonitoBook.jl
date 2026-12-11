# Plugin templates

A BonitoBook plugin can ship a `bbook/` template with style files and assets. Copying that template gives a notebook its own editable files.

## Start with a packaged plugin

```julia
using BonitoBook

list_plugins()
info = get_plugin_info("Slideshow")
info.template_path

folder = create_book_from_plugin("slides.md", "Slideshow")
BonitoBook.book("slides.md")
```

`create_book_from_plugin` prepares the notebook's configuration folder, writes its plugin wrapper if needed, and copies template files. Edit the new notebook after opening it.

If a notebook already has a `book.jl` wrapper for a packaged plugin, use `initialize_plugin_template("slides.md")` to populate its template files. Keep a copy of local style edits before updating a template.

## Package a template

Place the plugin module in `book.jl`. Use the name of the plugin's directory with `get_plugin_info` and `create_book_from_plugin`.

```text
plugins/
└── MyLayout/
    ├── book.jl
    ├── README.md
    ├── bbook/
    │   └── style.jl
    └── data/
        └── sample.csv
```

Make the module available under `BonitoBook` when you add a built-in plugin. See the [plugin guide](howto/bonitobook-plugin.md) for the module and rendering API, or the [Slideshow implementation](../plugins/Slideshow) for a working example.

### Copy data or substitute variables

Template copying defaults to `copy_template = true`. Set `copy_data = true` to copy a plugin's `data/` folder. Use `template_vars` to replace placeholders in copied text files. For example, a template containing `{{BOOK_TITLE}}` can use

```julia
create_book_from_plugin("talk.md", "MyLayout";
    copy_data=true,
    template_vars=Dict("BOOK_TITLE" => "Lab meeting"),
)
```

`discover_plugins()` returns the discovered plugin metadata keyed by plugin name. `get_plugin_info(name)` returns one entry or `nothing` if the name is unknown.
