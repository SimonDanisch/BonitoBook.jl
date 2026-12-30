
"""
    AbstractBook

What a notebook is shown as: the `Book` itself, or what a plugin returns for
it. A plugin defines a subtype that holds the `Book` in a field named `book`,
and a `Bonito.jsrender` method for it.
"""
abstract type AbstractBook end

"""
Valid values for `Book.logging_mode`. Each value controls only the
*visibility* of cell stdout/stderr; the runner always records every
chunk into `book.console_log` regardless of mode, so switching modes
never loses data.

  - `:respect_cell` — per-cell `editor.show_logging` decides whether
    the inline logging div is visible. Default.
  - `:hide_all` — never show inline logging anywhere. Per-cell toggles
    are ignored at the visibility layer.
  - `:show_all` — show every cell's logging inline regardless of its
    per-cell setting.
  - `:console` — hide all inline logging; the attributed console log
    in the bottom panel becomes the canonical place to read output.
"""
const LOGGING_MODES = (:respect_cell, :hide_all, :show_all, :console)

# `LogEntry` and `ConsoleLog` are defined in logging.jl (which loads
# before book.jl) because `ConsoleLogWidget` there needs them too.

"Interactive book with code cells and execution runner."
mutable struct Book <: AbstractBook
    file::String
    folder::String
    cells::Vector{CellEditor}
    runner::Any
    progress::Observable{Tuple{Bool,Float64}}
    session::Union{Session,Nothing}
    widgets::Dict{String,Any}
    global_logging_widget::Any
    style_eval::EvalFileOnChange
    spinner::BookSpinner
    current_cell::Observable{Union{CellEditor,Nothing}}
    theme_preference::Observable{String}
    monaco_theme::Observable{String}
    editor_font_size::Observable{Float64}
    completions::Bool
    cell_id_counter::Ref{Int}  # Counter for assigning unique cell IDs
    last_save_hash::Ref{UInt64}  # Hash of file after last save (prevents self-triggering)
    # Held while the notebook writes its file and while it reads it back. Without it the
    # watcher can see the new hash with the old file and take a save for an edit from outside.
    file_lock::ReentrantLock
    file_watcher::Union{Nothing, EvalFileOnChange}  # Watches markdown file for external changes
    all_blocks_as_cell::Bool
    syncing_file::Bool
    logging_mode::Observable{Symbol}  # One of LOGGING_MODES; persisted in meta.toml
    # Attributed history of every stdout/stderr chunk a cell run produced
    # since the book was opened, capped in size. The console widget
    # renders this; per-cell inline `terminal_output` still gets the
    # same chunks in parallel, so the only thing `logging_mode`
    # actually changes is visibility.
    console_log::ConsoleLog
    # What a plugin returned for this book, `nothing` for the plain notebook.
    # `generate_style` uses it to include the plugin's style.
    plugin_book::Union{Nothing, AbstractBook}
end

"""
    notebook(shown::AbstractBook)

The `Book` that `shown` shows: the `Book` itself, or the field `book` of what a
plugin returned.
"""
notebook(book::Book) = book
notebook(shown::AbstractBook) = notebook(shown.book)

"""
    close(book)

Stop what the notebook runs in the background: its cells, the separate Julia
process if it has one, and the watchers of its files. A page closes its
notebook. Code that opens a `Book` without a page, such as a build script,
calls it when it is done.
"""
function Base.close(book::Book)
    close(book.runner)
    book.style_eval.close[] = true
    isnothing(book.file_watcher) || (book.file_watcher.close[] = true)
    return nothing
end

Base.close(shown::AbstractBook) = close(notebook(shown))

"""
    shown_notebooks(session)

The notebooks that the page of `session` shows. `export_site` checks their cells.
"""
shown_notebooks(session::Session) = get!(() -> Book[], Bonito.root_session(session).metadata, :notebooks)::Vector{Book}

function register_notebook!(session::Session, book::Book)
    notebooks = shown_notebooks(session)
    book in notebooks || push!(notebooks, book)
    return book
end

# ── meta.toml helpers ────────────────────────────────────────────────────────
# Per-book settings (mode toggles, etc.) live in `<folder>/meta.toml`
# alongside the schema-version marker. We keep the file flat so a user
# can hand-edit it without breaking anything.

"Path to the per-book meta.toml. Doesn't create the file."
book_meta_path(folder::AbstractString) = joinpath(folder, "meta.toml")

"""
    read_book_meta(folder) -> Dict{String,Any}

Read `meta.toml` if it exists. Returns an empty dict if the file is
missing or unreadable so callers can `get(meta, key, default)` safely.
"""
function read_book_meta(folder::AbstractString)
    path = book_meta_path(folder)
    isfile(path) || return Dict{String,Any}()
    try
        return TOML.parsefile(path)
    catch e
        @warn "Failed to parse $(path); using defaults" exception=e
        return Dict{String,Any}()
    end
end

"""
    write_book_meta!(folder, updates::AbstractDict)

Merge `updates` into `meta.toml` (existing keys overwritten, missing
keys preserved). Creates the file if needed.
"""
function write_book_meta!(folder::AbstractString, updates::AbstractDict)
    path = book_meta_path(folder)
    base = read_book_meta(folder)
    merge!(base, updates)
    mkpath(folder)
    open(path, "w") do io
        TOML.print(io, base)
    end
    return path
end

"""
    load_logging_mode(folder) -> Symbol

Read the persisted logging mode from meta.toml, falling back to
`:respect_cell` if the file is missing or contains an unknown value.
"""
function load_logging_mode(folder::AbstractString)
    meta = read_book_meta(folder)
    raw = get(meta, "logging_mode", "respect_cell")
    sym = Symbol(raw)
    return sym in LOGGING_MODES ? sym : :respect_cell
end


# cp without preserving e.g. file permissions
function _cp(src, dest)
    bytes = read(src)
    write(dest, bytes)
end

# Include book structure management functions
include("book_structure.jl")

function import_bookfile(book_file, folder)
    name, ext = splitext(book_file)
    ext in (".md", ".ipynb", ".zip") || error("File $book_file is not a markdown, zip or ipynb file: $(ext)")
    if ext == ".zip"
        isfile(book_file) || error("There is no ZIP file $book_file")
        @info "Detected ZIP file, importing..."
        # Import the ZIP file and get the extracted book file path
        return import_zip(book_file)
    end
    if ext == ".ipynb"
        isfile(book_file) || error("There is no Jupyter notebook $book_file")
        # The Jupyter notebook is imported into a Markdown notebook next to it, see `Book`
        markdown_file = name * ".md"
        if isfile(markdown_file)
            @info "Opening $(markdown_file), the Markdown notebook next to $(basename(book_file))"
            book_file = markdown_file
        end
    elseif !isfile(book_file)
        write(
            book_file,"""
            # New Book
            ```julia (editor=true, logging=false, output=true)
            ```
            """
        )
    end
    if isnothing(folder)
        folder = create_book_structure(book_file)
    elseif !isdir(folder)
        error("Provided folder $folder does not exist")
    end
    return book_file, folder
end

"""
    Book(file; folder=nothing, all_blocks_as_cell=false,
         completions=true, execution=:inprocess, run_mode=:manual)

Open a Markdown notebook or import a Jupyter notebook or BonitoBook ZIP.

- `folder`: Notebook configuration and data folder. Defaults to a folder beside the Markdown file.
- `all_blocks_as_cell::Bool`: Treat all code blocks as cells
- `completions::Bool`: Enable Julia-backed code suggestions. Backslash symbol completion is always available.
- `execution`: Run cells in the current Julia process (`:inprocess`) or in a dedicated process (`:subprocess`). `BonitoBook.book` uses `:subprocess` unless told otherwise.
- `run_mode`: Controls cell order. Extensions can add run modes.
"""
function Book(user_file::String; folder=nothing, all_blocks_as_cell=false, completions::Bool=true,
              execution=:inprocess, run_mode=:manual)
    source_file, folder = import_bookfile(user_file, folder)
    # Load the book content
    cells = load_book(source_file; all_blocks_as_cell=all_blocks_as_cell)
    # The notebook is saved as Markdown. A Jupyter notebook stays as it is, its
    # Markdown notebook is written next to it.
    markdown_file = splitext(source_file)[1] * ".md"
    global_logging_widget = LoggingWidget()
    # Attributed console history (cell_id, html, time per chunk).
    # Owned by the book, mirrored into the runner so the worker can
    # push directly without a back-reference to the Book.
    console_log = ConsoleLog()
    logging_mode = Observable{Symbol}(load_logging_mode(folder))

    # The runner will cd into folder for code execution
    runner = AsyncRunner(folder;
        global_logger = global_logging_widget.logging,
        logging_mode = logging_mode,
        console_log = console_log,
        execution = execution,
        run_mode = run_mode,
    )
    monaco_theme = Observable{String}("default")
    editors = cells2editors(cells, runner, monaco_theme, folder)
    progress = Observable((false, 0.0))

    # Assign IDs to all cells and get the next counter value
    cell_id_counter = assign_cell_ids!(editors)

    setup_workspace!(runner.mod, markdown_file, folder)
    # Set up style evaluation - use get_file_path to check custom then template
    style_path, is_custom = get_file_path(folder, "style.jl")
    # `style.jl` has a module of its own, so its variables and those of the cells do not collide
    style_module = file_module(:BookStyle)
    Core.eval(style_module, :(using BonitoBook, BonitoBook.Bonito, BonitoBook.Markdown))
    style_eval = EvalFileOnChange(style_path; module_context=style_module)
    # Load main styling implementation
    spinner = BookSpinner()
    current_cell = Observable{Union{CellEditor,Nothing}}(nothing)
    theme_preference = Observable{String}("auto")
    # Persist mode changes back to meta.toml so re-opening the book
    # restores the user's last-picked mode. We use `on` without a
    # session here because the observable is owned by the Book (it
    # lives across sessions).
    on(logging_mode) do new_mode
        new_mode in LOGGING_MODES || return
        try
            write_book_meta!(folder, Dict("logging_mode" => string(new_mode)))
        catch e
            @warn "Failed to persist logging_mode" exception = e
        end
    end
    book = Book(
        markdown_file, folder, editors, runner, progress, nothing, Dict{String,Any}(),
        global_logging_widget, style_eval, spinner, current_cell, theme_preference, monaco_theme,
        Observable(14.0), completions,
        cell_id_counter, Ref(UInt64(0)), ReentrantLock(), nothing, all_blocks_as_cell, false, logging_mode, console_log,
        nothing,
    )
    for cell in book.cells
        cell.book = book  # Set back-reference to the parent book
    end
    Core.eval(runner.mod, :(current_book() = $(book)))
    Core.eval(style_module, :(current_book() = $(book)))
    notify(style_eval.file_watcher)
    if !(style_eval.last_valid_output[] isa Styles)
        # The notebook's `style.jl` failed or does not end with a `Styles`
        @warn "$(style_path) did not evaluate to a `Styles`. The notebook uses the default style until it does."
        style_eval.last_valid_output[] = Base.include(style_module, first(get_file_path(nothing, "style.jl")))
    end
    export_md(markdown_file, book)
    return book
end

function setup_workspace!(mod, file, folder)
    Core.eval(mod, :(using BonitoBook, BonitoBook.Bonito, BonitoBook.Markdown))
    Core.eval(mod, :(include(path) = BonitoBook.book_include($mod, $file, $folder, path)))
    Core.eval(mod, :(macro data_str(path)
        joinpath($folder, "data", path)
    end))
    include_file = joinpath(folder, "include.jl")
    isfile(include_file) && Base._include(identity, mod, include_file)
    return nothing
end

"""
    plugin_style(shown::AbstractBook, book::Book; kwargs...)

The stylesheet of `book` when a plugin shows it as `shown`. `kwargs` are the
options of `generate_style` that the notebook's `style.jl` sets. A plugin adds
a method for its type to bring its own defaults and CSS:

    function BonitoBook.plugin_style(::MyBook, book::BonitoBook.Book; kwargs...)
        return Styles(BonitoBook.notebook_style(book; editor_width = "80vw", kwargs...), my_css)
    end
"""
plugin_style(::AbstractBook, book::Book; kwargs...) = notebook_style(book; kwargs...)

"""
    generate_style(book::Book; editor_font_size=14, ...)

Generate the stylesheet of the notebook. `style.jl` calls it with
`current_book()`. When a plugin shows the notebook, the result includes the
plugin's style. Set `editor_font_size` to change the font size of the code
editor in pixels. **Edit the style** in the notebook's menu creates a `style.jl`
that lists all options.
"""
generate_style(book::Book; kwargs...) = plugin_style(something(book.plugin_book, book), book; kwargs...)

"""
    evaluate_plugin(file)

Evaluate a notebook folder's `book.jl` and return the plugin it evaluates to.
The file gets a module of its own, with `BonitoBook` and `Bonito` loaded, so
what it defines stays out of the module the notebook's cells run in.
"""
function evaluate_plugin(file::AbstractString)
    mod = file_module(:BookPlugin)
    Core.eval(mod, :(using BonitoBook, BonitoBook.Bonito))
    return Base.include(mod, file)
end

"""
    file_module(name)

A module for a file of the notebook's folder, such as `book.jl` and `style.jl`.
It has the `include` and `eval` that a `module` block defines, so the file can
include others, for example a plugin that several notebooks share.
"""
function file_module(name::Symbol)
    mod = Module(name)
    Core.eval(mod, :(include(path::AbstractString) = Base.include($mod, path)))
    Core.eval(mod, :(eval(expression) = Core.eval($mod, expression)))
    return mod
end

"""
    FolderPlugin(folder)

The plugin of a notebook folder: what its `book.jl` evaluates to, or `identity`
without that file. `current_plugin!` evaluates the file again only after it
changed, so a page reload does not define the plugin's types a second time.
"""
mutable struct FolderPlugin
    file::String
    mtime::Float64
    plugin::Any
end

FolderPlugin(folder::AbstractString) = FolderPlugin(joinpath(folder, "book.jl"), -1.0, identity)

function current_plugin!(folder_plugin::FolderPlugin)
    # `mtime` is 0 for a file that does not exist
    modified = mtime(folder_plugin.file)
    if modified != folder_plugin.mtime
        folder_plugin.plugin = modified == 0 ? identity : evaluate_plugin(folder_plugin.file)
        folder_plugin.mtime = modified
    end
    return folder_plugin.plugin
end

book_plugin(::Book, plugin) = plugin
book_plugin(book::Book, ::Nothing) = current_plugin!(FolderPlugin(book.folder))

const PLUGIN_FORM = """
A plugin is a function that takes the `Book` and returns what to show, for example

    plugin = SlideshowBook
    plugin = book -> SlideshowBook(book; branding_text = "Lab meeting")

`book.jl` in the notebook's folder evaluates to such a function, so it is the
last expression of the file:

    book -> SlideshowBook(book; branding_text = "Lab meeting")

See https://bonitobook.org/website/howto/bonitobook-plugin/."""

shown_book(shown::AbstractBook) = shown
shown_book(shown) = error("A plugin has to return an `AbstractBook`, got a `$(typeof(shown))`.\n" * PLUGIN_FORM)

"""
    apply_plugin(plugin, book::Book)

Call `plugin` with `book` and return what the notebook is shown as.
"""
function apply_plugin(plugin, book::Book)
    # the plugin may come from a `book.jl` that was evaluated just now
    Base.invokelatest(applicable, plugin, book) || error(
        "Got `$(repr(plugin))` as plugin, which cannot be called with the `Book`.\n" * PLUGIN_FORM
    )
    shown = shown_book(Base.invokelatest(plugin, book))
    if shown !== book
        book.plugin_book = shown
        # `style.jl` was evaluated for the plain notebook, evaluate it with the plugin's style
        notify(book.style_eval.file_watcher)
    end
    return shown
end

"""
    create_book(file; folder=nothing, all_blocks_as_cell=false, plugin=nothing,
                completions=true, execution=:inprocess, run_mode=:manual)

Open a Markdown notebook or import a Jupyter notebook or BonitoBook ZIP, and
return what it is shown as: the `Book`, or what a plugin makes of it.

A plugin is a function that takes the `Book` and returns an `AbstractBook`,
such as `SlideshowBook`. Which one applies is decided in this order:

1. `plugin`, for this call only. Nothing is written to the notebook's folder.
2. `book.jl` in the notebook's folder, a file that evaluates to a plugin. It
   makes a notebook always open the same way.
3. No plugin: the plain notebook.

`plugin = identity` opens the plain notebook even if the folder has a `book.jl`.

- `file::String`: Path to a Markdown notebook, Jupyter notebook, or BonitoBook ZIP
- `folder::Union{Nothing, String}`: Folder for .book-name-bbook structure (default: auto-create next to .md file)
- `all_blocks_as_cell::Bool`: Treat all code blocks as cells (default: false)
- `plugin`: Function of the `Book`, see above
- `completions::Bool`: Enable Julia-backed code suggestions (default: true).
- `execution`, `run_mode`: Pass through to `Book`.
"""
function create_book(user_file::String; folder=nothing, all_blocks_as_cell=false, plugin=nothing,
                     completions::Bool=true, execution=:inprocess, run_mode=:manual)
    book = Book(user_file; folder, all_blocks_as_cell, completions, execution, run_mode)
    return apply_plugin(book_plugin(book, plugin), book)
end

"Get the tabbed file editor widget."
function get_file_editor(book::Book)::TabbedFileEditor
    return book.widgets["file_editor"]
end
# New book-specific version
function monaco_theme!(book::Book, name::String)
    return book.monaco_theme[] = name
end

"Book cell with source code and display options."
struct Cell
    language::String
    source::String
    output::Any

    show_editor::Bool
    show_logging::Bool
    show_output::Bool

    id::Int
    metadata::Dict{Symbol, Any}
end


download_url(session, assets, file) = Bonito.url(session, Asset(file))
portable_export_project(assets) = false

@static if isdefined(Bonito, :WasmAssetServer)
    portable_export_project(::Bonito.WasmAssetServer) = true

    function download_url(session, assets::Bonito.WasmAssetServer, file)
        # A download can replace an earlier file at the same path. Publish fresh
        # bytes and let the browser release the temporary URL after the click.
        return Bonito.publish_asset(assets.host, read(file), Bonito.file_mimetype(file))
    end
end

function download_file_js(session, file)
    url = download_url(session, session.asset_server, file)
    return js"""
    (async () => {
        let url = $(url);
        if (!url.startsWith('blob:')) {
            const response = await fetch(url, { cache: 'no-store' });
            if (!response.ok) throw new Error('Download failed: ' + response.status);
            url = URL.createObjectURL(await response.blob());
        }
        // The link stays out of the page: there its click would count as a click
        // outside of every open menu, which closes on that.
        const a = document.createElement('a');
        a.href = url;
        a.download = $(basename(file));
        a.click();
        setTimeout(() => URL.revokeObjectURL(url), 60000);
    })();
    """
end

function trigger_js_download(session, file)
    return evaljs(
        session, download_file_js(session, file)
    )
end

"""
    toolbar_button(icon_name, tooltip; class = "") -> (button, click)

A button of the book's toolbar, and the observable it notifies when it is clicked.
"""
function toolbar_button(icon_name::String, tooltip::String; class::String = "")
    button, click = SmallButton(icon_name; class, ariaLabel=tooltip)
    return Tooltip(button, tooltip; position = "bottom"), click
end

"""
    menu_item(label, icon_name; class = "") -> (item, click)

An entry of the toolbar's menu, and the observable it notifies when it is picked.
"""
function menu_item(label::String, icon_name::String; class::String = "")
    click = Observable(false)
    item = DOM.button(
        icon(icon_name), DOM.span(label);
        type = "button", class = "bw-menu-item book-menu-item $class",
        onclick = js"() => $(click).notify(true)"
    )
    return item, click
end

"""
    export_menu_items(session, book) -> Vector

The menu entries that export the book: each writes a file and has the browser download
it, with the toolbar's progress bar running meanwhile.
"""
function export_menu_items(session::Session, book::Book)
    name = splitext(basename(book.file))[1]
    portable_project = portable_export_project(session.asset_server)
    formats = [
        ("HTML", "html-file", "export-html", () -> export_html(joinpath(book.folder, "book.html"), book)),
        ("Markdown", "markdown", "export-markdown", () -> export_md(book.file, book)),
        ("Quarto", "quarto.png", "export-quarto", () -> export_quarto(joinpath(book.folder, "book.qmd"), book)),
        ("Jupyter notebook", "notebook", "export-ipynb", () -> export_ipynb(joinpath(book.folder, "book.ipynb"), book)),
        ("ZIP archive, with the project", "archive", "export-zip", () -> export_zip(book, joinpath(book.folder, "$(name).zip"); portable_project)),
    ]
    items = Any[DOM.div("Export"; class = "bw-menu-title")]
    for (label, icon_name, class, write_file) in formats
        item, click = menu_item(label, icon_name; class = class)
        on(session, click) do _
            function download()
                sync_editor_sources!(session, book)
                return trigger_js_download(session, write_file())
            end
            # the HTML export renders the book, which belongs on the first thread
            task = class == "export-html" ? spawnat(download, 1) : Threads.@async download()
            show_spinner!(book.spinner, task)
            Base.errormonitor(task)
        end
        push!(items, item)
    end
    print_item = DOM.button(
        icon("file-pdf"), DOM.span("Print, or save as PDF");
        class = "bw-menu-item book-menu-item export-pdf", onclick = js"() => window.print()"
    )
    push!(items, print_item)
    return items
end

"The toolbar's buttons that run all cells and stop them."
function play_menu(session, book)
    run_all, run_all_click = toolbar_button("play", "Run all cells"; class = "run-all")
    stop_all, stop_all_click = toolbar_button("debug-stop", "Stop the running cells"; class = "stop-all")
    interrupt, interrupt_click = toolbar_button("debug-pause", "Interrupt the current cell"; class = "interrupt-cell")
    process = book.runner.process
    on(session, interrupt_click) do _
        request_interrupt!(book)
    end
    on(session, stop_all_click) do _
        if process.mode[] === :subprocess
            @async stop_book_process!(book)
        else
            request_interrupt!(book)
        end
    end
    on(session, run_all_click) do _
        task = @async begin
            run_book_from_newest!(session, book)
            Bonito.wait_for(timeout=Inf) do
                Bonito.isclosed(session) || (isempty(book.runner.task_queue) && book.runner.active_cell[] === nothing)
            end
        end
        show_spinner!(book.spinner, task)
    end
    interrupt_visibility = map(mode -> mode === :subprocess ? "" : "display: none", process.mode)
    return DOM.div(run_all, DOM.span(interrupt; style=interrupt_visibility), stop_all; class = "book-toolbar-group")
end

function sync_editor_sources!(session, book)
    ids = [cell.uuid for cell in book.cells]
    sources = evaljs_value(session, js"""
        $(Monaco).then(async Monaco => Object.fromEntries(await Promise.all(
            $(ids).map(async id => {
                const editor = Monaco.BOOK.editors[id]?.editor;
                return [id, editor?.initializing ? (await editor.editor).getValue() : null];
            })
        )))
    """)
    for cell in book.cells
        source = get(sources, string(cell.uuid), nothing)
        if source !== nothing && cell.editor.source[] != source
            cell.editor.source[] = source
        end
    end
    return nothing
end

function run_book_from_newest!(session, book)
    sync_editor_sources!(session, book)
    queue_all!(book)
    return nothing
end

"Queue all cells of `book` to run in the order of its run mode."
function queue_all!(book::Book)
    if book.runner.run_mode[] === :manual
        foreach(cell -> run!(cell.editor), book.cells)
    else
        run_planned!(book, [cell.editor for cell in book.cells])
    end
    return nothing
end

function request_interrupt!(book)
    runner = book.runner
    @async try
        if fetch(interrupt!(runner)) && runner.process.mode[] === :subprocess
            runner.process.status[] = "Interrupt sent"
        end
    catch err
        runner.process.kernel === nothing || @warn "Could not interrupt the notebook" exception=(err, catch_backtrace())
    end
    return nothing
end

function stop_book_process!(book)
    runner = book.runner
    kernel = detach_kernel!(runner)
    try
        for cell in book.cells
            editor = cell.editor
            if editor.output[] isa Bonito.RemoteAppRef
                editor.output[] = nothing
            end
            editor.loading[] = false
        end
    finally
        kernel === nothing || close(kernel)
    end
    return nothing
end

using Dates

function setup_editor_callbacks!(session::Session, book, editor)
    on(session, editor.editor.source) do new_source
        book.syncing_file || save(book)
    end

    # Use the editor's focused observable to track current cell
    on(session, editor.focused) do focused
        if focused
            # When this editor gains focus, set it as current cell
            book.current_cell[] = editor
        end
    end

    on(session, editor.delete_self) do delete
        if delete
            Base.delete!(book, editor)
        end
    end
    return
end

"""
    delete!(book::Book, editor::CellEditor)

Delete a cell editor from the book and clean up all associated resources.

- `book::Book`: Book instance
- `editor::CellEditor`: Cell editor to delete
"""
function Base.delete!(book::Book, editor::CellEditor)
    # Clear current cell if it's being deleted
    if book.current_cell[] === editor
        book.current_cell[] = nothing
    end

    # Clean up all observables using the editor's close method
    close(editor)

    # Remove from book cells list
    filter!(x -> x.uuid != editor.uuid, book.cells)

    remove_editor_dom!(book.session, editor.uuid)

    # Save the notebook after cell deletion
    save(book)

    return nothing
end

remove_editor_dom!(session::Session, id) = evaljs(session, js"""
    $(Monaco).then(Monaco => Monaco.BOOK.remove_editor($id))
""")

"Save book with versioned backup."
function save(book::Book)
    if !isdir(joinpath(book.folder, ".versions"))
        mkpath(joinpath(book.folder, ".versions"))
    end
    version = Dates.format(Dates.now(), "yyyy-mm-dd_HHMMSS")
    # Create backup with original filename
    backup_name = "$(splitext(basename(book.file))[1])-$version.md"
    cp(book.file, joinpath(book.folder, ".versions", backup_name); force=true)
    return export_md(book.file, book)
end

"""
    apply_file_changes!(book::Book)

Detect external changes to the markdown file and update the notebook.
Uses cell IDs to match old cells to new cells, preserving execution state
for unchanged cells.
"""
apply_file_changes!(book::Book) = lock(() -> read_file_changes!(book), book.file_lock)

function read_file_changes!(book::Book)
    # Skip if this is our own save
    file_hash = hash(read(book.file))
    file_hash == book.last_save_hash[] && return

    new_cells = load_book(book.file; all_blocks_as_cell=book.all_blocks_as_cell)

    # Build ID -> editor lookup for current cells
    old_by_id = Dict(c.uuid => c for c in book.cells)

    # Match new cells to old ones by ID
    new_editors = CellEditor[]
    added = CellEditor[]
    session = book.session
    if session !== nothing && Bonito.isclosed(session)
        session = nothing
    end
    book.syncing_file = true
    try
        for cell in new_cells
            previous = get(old_by_id, cell.id, nothing)
            if previous !== nothing && previous.language == cell.language
                delete!(old_by_id, cell.id)
                editor = previous.editor
                if editor.source[] != cell.source
                    editor.source[] = cell.source
                    isnothing(session) || set_source!(editor, cell.source)
                    cell.language == "markdown" && run_sync!(editor)
                end
                previous.metadata = cell.metadata
                if (editor.show_editor[], editor.show_logging[], editor.show_output[]) != (cell.show_editor, cell.show_logging, cell.show_output)
                    toggle!(editor; editor=cell.show_editor, logging=cell.show_logging, output=cell.show_output)
                end
                push!(new_editors, previous)
            else
                editor = cell2editor(cell, book.runner, book.monaco_theme, book.folder)
                editor.book = book
                push!(new_editors, editor)
                push!(added, editor)
            end
        end
        removed = values(old_by_id)
        for editor in removed
            book.current_cell[] === editor && (book.current_cell[] = nothing)
            close(editor)
            isnothing(session) || remove_editor_dom!(session, editor.uuid)
        end
        changed_order = !isempty(added) || !isempty(removed) || map(e -> e.uuid, book.cells) != map(e -> e.uuid, new_editors)
        book.cells = new_editors
        book.cell_id_counter[] = max(book.cell_id_counter[], maximum(e -> e.uuid, new_editors; init=0) + 1)
        if changed_order && !isnothing(session)
            for editor in added
                mount_editor!(session, editor, length(new_editors))
            end
            ids = [e.uuid for e in new_editors]
            evaljs(session, js"""$(Monaco).then(Monaco => Monaco.BOOK.reorder_cells($ids))""")
        end
        book.last_save_hash[] = file_hash
    finally
        book.syncing_file = false
    end
    return
end

"""
    start_file_watcher!(book::Book)

Start watching the book's markdown file for external changes.
Reuses the same FileWatching pattern as EvalFileOnChange.
"""
function start_file_watcher!(book::Book)
    !isnothing(book.file_watcher) && return
    watcher = Observable(mtime(book.file))
    current_output = Observable{Any}(nothing)
    last_valid_output = Observable{Any}(nothing)
    file_watcher_task = Ref{Task}()
    close_flag = Threads.Atomic{Bool}(false)
    efo = EvalFileOnChange(
        book.file, current_output, last_valid_output,
        watcher, file_watcher_task, close_flag
    )
    # Override the default eval behavior - instead of evaluating the file,
    # detect changes and diff
    Observables.clear(watcher)
    on(watcher) do _time
        try
            apply_file_changes!(book)
        catch e
            @warn "Error applying file changes" exception=(e, catch_backtrace())
        end
    end
    start_watch_loop!(efo)
    book.file_watcher = efo
    return
end

"""
    ensure_cell_id!(book, editor)

Assign the next available cell id when `editor.uuid == 0`. CellEditors
created at runtime (via the +-menu, plugins, or tests) default to
uuid=0, which collides with every other freshly-inserted cell — and
`delete!(book, editor)` uses uuid equality to identify the row to
remove, so a single delete on uuid=0 would purge every freshly-inserted
cell at once. Assigning a unique id at insert time prevents that.
"""
function ensure_cell_id!(book::Book, editor::CellEditor)
    if editor.uuid == 0
        editor.uuid = book.cell_id_counter[]
        book.cell_id_counter[] += 1
    end
    # Keep the EvalEditor's cell_id mirror in sync so the runner stamps
    # console-log entries with the assigned id, not the placeholder 0.
    editor.editor.cell_id[] = editor.uuid
    return editor.uuid
end

"""
    insert_editor!(book, editor, index::Int)

Insert editor at a specific 1-based index position.

- `book::Book`: Book instance
- `editor::CellEditor`: Cell editor to insert
- `index::Int`: 1-based index (1 = beginning, length(cells)+1 = end)
"""
function insert_editor!(book, editor, index::Int)
    # Set book reference
    editor.book = book
    ensure_cell_id!(book, editor)

    # Update book.cells array
    if index == 1
        pushfirst!(book.cells, editor)
    elseif index > length(book.cells)
        push!(book.cells, editor)
    else
        insert!(book.cells, index, editor)
    end
    # Save
    save(book)
    return mount_editor!(book.session, editor, index)
end

function mount_editor!(session::Session, editor::CellEditor, index::Int)
    return Bonito.dom_in_js(
        session, editor, js"""(elem) => {
            $(Monaco).then(Monaco => {
                Monaco.insert_editor_at_index(elem, $(editor.uuid), $(index));
            })
        }"""
    )
end

"""
    move_cell!(book::Book, from_uuid::Int, to_index::Int)

Move a cell from its current position to a new 1-based index.
Updates both the Julia cells array and saves the markdown.
"""
function move_cell!(book::Book, from_uuid::Int, to_index::Int)
    from_idx = findfirst(x -> x.uuid == from_uuid, book.cells)
    isnothing(from_idx) && return
    to_index = clamp(to_index, 1, length(book.cells) + 1)
    from_idx == to_index && return

    editor = book.cells[from_idx]
    deleteat!(book.cells, from_idx)
    # Adjust target index after removal
    adjusted = from_idx < to_index ? to_index - 1 : to_index
    insert!(book.cells, adjusted, editor)
    save(book)
    return
end

function insert_editor_below!(book, editor, editor_above_uuid)
    if editor_above_uuid == "beginning"
        return insert_editor!(book, editor, 1)
    end
    idx = findfirst(x -> x.uuid == editor_above_uuid, book.cells)
    if isnothing(idx)
        # Append at end
        return insert_editor!(book, editor, length(book.cells) + 1)
    else
        return insert_editor!(book, editor, idx + 1)
    end
end


"""
    insert_cell_at!(book, editor, pos)

Insert and mount a cell editor at `:begin`, `:end`, or a one-based index.
"""
function insert_cell_at!(book::Book, editor::CellEditor, pos)
    if pos == :begin
        if isempty(book.cells)
            # If no cells exist, add directly and handle manually
            editor.book = book
            ensure_cell_id!(book, editor)
            push!(book.cells, editor)
            return mount_editor!(book.session, editor, 1)
        else
            # Insert at beginning by using insert_editor_below! with a special "beginning" UUID
            return insert_editor_below!(book, editor, "beginning")
        end
    elseif pos == :end
        if isempty(book.cells)
            # If no cells exist, treat as beginning
            return insert_cell_at!(book, editor, :begin)
        else
            # Insert at end by using the last cell as reference
            last_editor_uuid = book.cells[end].uuid
            return insert_editor_below!(book, editor, last_editor_uuid)
        end
    elseif pos isa Integer
        if pos < 1 || pos > length(book.cells) + 1
            error("Position $pos is out of bounds. Must be between 1 and $(length(book.cells) + 1)")
        end
        if pos == 1
            # Insert at beginning
            return insert_cell_at!(book, editor, :begin)
        elseif pos == length(book.cells) + 1
            # Insert at end
            return insert_cell_at!(book, editor, :end)
        else
            # Insert at specific position by using the editor above as reference
            editor_above_uuid = book.cells[pos-1].uuid
            return insert_editor_below!(book, editor, editor_above_uuid)
        end
    else
        error("Invalid position $pos. Must be :begin, :end, or an integer")
    end
end

function new_cell_menu(book, editor_above_uuid, runner, above_cell_language="julia")
    buttons = []

    for (lang_name, lang) in ALL_LANGUAGES
        # Check if language has evaluator (always true for always_available languages)
        is_available = lang.always_available || (isa(runner, AsyncRunner) && haskey(runner.language_evaluators, lang_name))

        # Create button
        label = "Add a $(uppercasefirst(lang_name)) cell"
        button, click = SmallButton(lang.icon; inactive=!is_available,
            ariaLabel=label, ariaDisabled=string(!is_available))

        # Add tooltip for inactive buttons with activation instructions
        if !is_available && !isempty(lang.activation_help)
            button_tooltip = Tooltip(button, lang.activation_help; position="top")
        else
            button_tooltip = Tooltip(button, label; position="top")
        end

        push!(buttons, button_tooltip)

        # Always attach handler - inactive buttons won't trigger them
        on(click) do _
            if lang_name == "markdown"
                new_cell = CellEditor("", lang_name, runner; show_editor=true, show_output=false, theme=book.monaco_theme)
            else
                new_cell = CellEditor("", lang_name, runner; theme=book.monaco_theme)
            end
            insert_editor_below!(book, new_cell, editor_above_uuid)
        end
    end

    plus_value = Observable(false)
    plus_label = "Add a $(uppercasefirst(above_cell_language)) cell (same as above)"
    plus_button = DOM.button(
        "+"; type="button", class="new-cell-plus", ariaLabel=plus_label,
        onclick=js"event => $(plus_value).notify(true)"
    )
    plus_icon = Tooltip(plus_button, plus_label; position="top")

    # Add click handler to plus icon
    on(plus_value) do _
        if above_cell_language == "markdown"
            new_cell = CellEditor("", above_cell_language, runner; show_editor=true, show_output=false, theme=book.monaco_theme)
        else
            new_cell = CellEditor("", above_cell_language, runner; theme=book.monaco_theme)
        end
        insert_editor_below!(book, new_cell, editor_above_uuid)
    end

    # Create the language buttons container
    buttons_container = DOM.div(buttons; class="new-cell-buttons")

    return DOM.div(
        plus_icon,
        buttons_container;
        class="new-cell-menu"
    )
end

"""
    logging_mode_option(session, book, mode, label, desc) -> DOM element

One clickable row in the logging-mode picker. Factored out so the
inner closures don't capture loop-bound variables from a `map do`
block (Hyperscript's `kw...` splat tripped over the closure-capture
mechanism in mysterious ways).
"""
function logging_mode_option(session::Session, book::Book, mode::Symbol,
                              label::AbstractString, desc::AbstractString)
    pressed = map(current -> string(current === mode), session, book.logging_mode)
    click = Observable(false)
    on(session, click) do _
        book.logging_mode[] = mode
    end
    return DOM.button(
        DOM.span(label; class = "logmode-option-label"),
        DOM.span(desc; class = "logmode-option-desc");
        type = "button", class = "logmode-option", ariaPressed = pressed,
        onclick = js"() => $(click).notify(true)",
    )
end

"""
    logging_mode_picker(session, book) -> DOM element

Build a 4-row radio-style picker for `book.logging_mode`. Each row
sets `book.logging_mode[]` when clicked; the corresponding
`meta.toml` write is wired in the Book constructor. The selected
button exposes its state through `aria-pressed`.
"""
function logging_mode_picker(session::Session, book::Book)
    options = [
        (:respect_cell, "Per-cell setting",
         "Follow each cell's own log toggle (default)."),
        (:show_all,     "Show all inline",
         "Always display every cell's log under it."),
        (:hide_all,     "Hide all",
         "Hide every cell's log. Output is still captured."),
        (:console,      "Send to console",
         "Hide inline; show attributed log in the bottom panel."),
    ]
    rows = [logging_mode_option(session, book, opt...) for opt in options]
    return DOM.div(
        DOM.div("Logging mode"; class = "logmode-picker-title"),
        rows...;
        class = "logmode-picker",
    )
end

function execution_settings(session, book)
    process = book.runner.process
    if !(Bonito.root_session(session).asset_server isa Bonito.ChildAssetServer)
        return nothing
    end
    modes = [:inprocess, :subprocess]
    choice = Bonito.Dropdown(modes; index=findfirst(==(process.mode[]), modes),
        option_to_string=mode -> mode === :inprocess ? "Current Julia process" : "Separate Julia process",
        ariaLabel="Execution process", class="execution-process")
    on(session, choice.value) do mode
        mode === process.mode[] && return
        previous = process.mode[]
        if previous === :inprocess
            interrupt!(book.runner)
            process.generation += 1
        end
        process.mode[] = mode
        previous === :subprocess && (@async stop_book_process!(book))
    end
    return DOM.div(DOM.div("Execution process"; class="logmode-picker-title"), choice,
                   DOM.div(process.status; class="execution-status", ariaLive="polite");
                   class="logmode-picker")
end

"""
    book_outline() -> (button, panel)

The outline of the book: a toolbar button and the panel it opens, which lists the
headings of the text cells. The page reads them when the panel opens, and a click on
one scrolls to it.
"""
function book_outline()
    list = DOM.div(; class = "book-outline-list")
    sheet = DOM.div(DOM.div("Outline"; class = "book-outline-title"), list; class = "book-outline-sheet")
    panel = DOM.div(sheet; class = "book-outline")
    button, _ = SmallButton("list-tree"; class = "book-outline-button", ariaLabel="Outline")
    setup = js"$(Monaco).then(Monaco => Monaco.setup_outline($(button), $(panel), $(list)))"
    return Tooltip(button, "Outline"; position = "bottom"), DOM.div(panel, setup)
end

"Show the run mode selector when a loaded extension provides another run mode."
function run_mode_settings(session, book)
    length(RUN_MODES) > 1 || return nothing
    run_mode = book.runner.run_mode
    modes = sort!(collect(keys(RUN_MODES)); by=mode -> (mode != :manual, RUN_MODES[mode]))
    choice = Bonito.Dropdown(modes; index=findfirst(==(run_mode[]), modes),
        option_to_string=mode -> RUN_MODES[mode], ariaLabel="Run mode")
    on(mode -> run_mode[] = mode, session, choice.value)
    return DOM.div(DOM.div("Run mode"; class="logmode-picker-title"), choice; class="logmode-picker")
end

"""
    book_toolbar(session, book, file_editor) -> DOM

Render the outline, notebook title, execution controls, and menu. On narrow
screens, the style and file buttons move into the menu.
"""
function book_toolbar(session::Session, book::Book, file_editor::TabbedFileEditor)
    outline_button, outline_panel = book_outline()
    title = DOM.div(splitext(basename(book.file))[1]; class = "book-title")

    # the style of the book is a Julia file: it opens in the file editor, and saving it restyles the page
    function edit_style(_)
        style_path = initialize_file_for_editing(book.folder, "style.jl")
        update_filepath!(book.style_eval, style_path)
        open_file!(file_editor, style_path)
    end
    style_button, style_click = toolbar_button("paintcan", "Edit the style of the book"; class = "edit-style wide-only")
    style_item, style_item_click = menu_item("Edit the style", "paintcan"; class = "edit-style narrow-only")
    on(edit_style, session, style_click)
    on(edit_style, session, style_item_click)

    file_dialog = OpenFileDialog()
    on(session, file_dialog.file_selected) do path
        open_file!(file_editor, isabspath(path) ? path : joinpath(file_dialog.base_folder[], path))
    end
    # with files open the button shows and hides them; without, it asks for one
    function toggle_files(_)
        if isempty(file_editor.editors)
            show_dialog!(file_dialog)
        else
            file_editor.visible[] = !file_editor.visible[]
        end
    end
    files_button, files_click = toolbar_button("files", "Files"; class = "toggle-files wide-only")
    files_item, files_item_click = menu_item("Files", "files"; class = "toggle-files narrow-only")
    open_item, open_click = menu_item("Open a file…", "folder-opened"; class = "open-file")
    on(toggle_files, session, files_click)
    on(toggle_files, session, files_item_click)
    on(_ -> show_dialog!(file_dialog), session, open_click)

    settings_popup = PopUp(DOM.div(execution_settings(session, book), run_mode_settings(session, book),
                                   logging_mode_picker(session, book)); show = false)
    settings_item, settings_click = menu_item("Settings…", "settings"; class = "open-settings")
    on(session, settings_click) do _
        settings_popup.show[] = true
    end

    more = BonitoWidgets.Menu(
        [
            style_item, files_item, open_item, DOM.div(; class = "bw-menu-sep narrow-only"),
            export_menu_items(session, book)...,
            DOM.div(; class = "bw-menu-sep"), settings_item,
        ];
        label = icon("ellipsis"), title = "Export, files and settings", class = "book-more-menu",
        trigger_class = "small-button",
    )
    left = DOM.div(outline_button, title; class = "book-toolbar-left")
    right = DOM.div(play_menu(session, book), style_button, files_button, more; class = "book-toolbar-right")
    return DOM.div(left, right, outline_panel, file_dialog, settings_popup; class = "book-main-menu")
end

function completion_channel(session, runner)
    inbox = Observable{Any}([])
    outbox = Observable{Any}([])
    on(session, outbox) do (id, data)
        @async try
            text = data["text"]
            completions = notebook_completions(runner, text)
            inbox[] = [id, completions]
        catch e
            @error "Error getting completions: $e"
            inbox[] = [id, []]
        end
        return
    end
    return inbox, outbox
end

function setup_completions(session, book::Book)
    inbox, outbox = book.completions ? completion_channel(session, book.runner) : (nothing, nothing)
    symbols_url = Bonito.url(session, COMPLETION_SYMBOLS)
    return js"""
        $(Monaco).then(async Monaco => {
            const provider = await Monaco.register_completions($symbols_url, $inbox, $outbox);
            Bonito.Sessions.on_free($(session.id), () => provider.dispose());
        })
    """
end

"""
    open_page!(book::Book, session::Session)

The page of `session` shows `book` from now on. Cells that were queued for the
notebook's separate process before it had a page run now.
"""
function open_page!(book::Book, session::Session)
    book.session = session
    session.metadata[:current_book] = book
    register_notebook!(session, book)
    notify(book.runner.process.page)
    return book
end

"""
    standard_setup!(session::Session, book::Book)

Connect `book` to the page of `session` and return what every way of showing a
notebook needs: the notebook's style, code completion, and the scripts that
follow the theme of the browser and the order of the cells. A plugin puts the
result into what its `Bonito.jsrender` returns, next to `book.cells`.
"""
function standard_setup!(session::Session, book::Book)
    open_page!(book, session)

    # Observable for receiving cell move messages from JS drag & drop
    move_cell_obs = Observable(Dict{String,Any}())
    on(session, move_cell_obs) do msg
        haskey(msg, "uuid") || return
        haskey(msg, "to_index") || return
        from_uuid = Int(msg["uuid"])
        to_index = Int(msg["to_index"])
        move_cell!(book, from_uuid, to_index)
    end

    register_book = js"""
        $(Monaco).then(Monaco => {
            Monaco.BOOK.update_order($(map(c-> c.uuid, book.cells)));
            Monaco.BOOK.setup_drag_drop($(move_cell_obs));
        })
    """

    completions = setup_completions(session, book)

    # Set up theme preference tracking
    theme_tracking = js"""
        // Function to get current theme preference
        function get_current_theme() {
            if (window.matchMedia('(prefers-color-scheme: dark)').matches) {
                return 'dark';
            } else if (window.matchMedia('(prefers-color-scheme: light)').matches) {
                return 'light';
            } else {
                return 'auto';
            }
        }
        // Set initial theme
        $(book.theme_preference).notify(get_current_theme());
        // Listen for theme changes
        window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (e) => {
            $(book.theme_preference).notify(get_current_theme());
        });
        window.matchMedia('(prefers-color-scheme: light)').addEventListener('change', (e) => {
            $(book.theme_preference).notify(get_current_theme());
        });
    """

    # Reactively project `book.logging_mode` onto a `logmode-<mode>`
    # class on `<body>`. CSS rules in style.jl key off this class to
    # show/hide inline logging divs and the bottom-panel console.
    # We keep one and only one `logmode-*` class on body at a time so
    # the rules don't have to disambiguate which mode is active.
    logmode_tracking = js"""
        const ALL_MODES = ['respect_cell', 'hide_all', 'show_all', 'console'];
        function apply_logmode(mode) {
            for (const m of ALL_MODES) {
                document.body.classList.remove('logmode-' + m);
            }
            // Default to respect_cell if the mode isn't one we know about.
            const safe = ALL_MODES.indexOf(mode) >= 0 ? mode : 'respect_cell';
            document.body.classList.add('logmode-' + safe);
        }
        apply_logmode($(book.logging_mode).value);
        $(book.logging_mode).on(apply_logmode);
    """
    on(session.on_close) do closed
        closed && close(book)
        return
    end
    # Start watching the markdown file for external changes
    start_file_watcher!(book)
    style = book.style_eval.last_valid_output
    codicon = Styles(
        CSS(
            "@font-face",
            "font-family" => "codicon",
            "src" => assets("codicon.ttf"),
            "font-weight" => "normal",
            "font-style" => "normal"
        )
    )
    # `book.style_eval` shows the error of a `style.jl` that fails
    return [codicon, style, book.style_eval, completions, register_book, theme_tracking, logmode_tracking]
end

function Bonito.jsrender(session::Session, book::Book)
    open_page!(book, session)

    file_editor = TabbedFileEditor()
    book.widgets["file_editor"] = file_editor
    toolbar = book_toolbar(session, book, file_editor)

    # The cells scroll in an area of their own, below the toolbar. They render
    # themselves with menu and callbacks (`CellEditor`).
    cells_area = DOM.div(DOM.div(book.cells; class="book-cells"); class="book-cells-area")
    # the files open next to the cells on a wide screen, and over them on a narrow one
    content = DOM.div(cells_area, file_editor; class="book-content")

    # The bottom panel is the user's view into `book.console_log` —
    # the attributed history of every chunk of cell stdout/stderr,
    # populated by the runner regardless of mode. CSS in style.jl
    # hides this whole panel unless `body.logmode-console` is on
    # (i.e. the user picked the console mode in the settings popup).
    console_widget = ConsoleLogWidget(book.console_log)
    global_logging_sidebar = Sidebar([
            ("console", console_widget, "Console", "terminal")
        ]; width="100vw", orientation="horizontal")

    # the progress bar runs along the lower edge of the toolbar
    menu_and_spinner = DOM.div(toolbar, book.spinner; class="book-menu-container")

    # Create main content area (everything except the bottom global logging)
    main_content = DOM.div(menu_and_spinner, content; class="book-main-content")

    # Create document structure with main content and bottom global logging
    document = DOM.div(
        main_content,
        DOM.div(global_logging_sidebar; class="book-bottom-panel");
        class="book-document"
    )
    elements = standard_setup!(session, book)
    return Bonito.jsrender(session, DOM.div(elements, document; class="book-wrapper"))
end

"""
    current_cell(book::Book)

Get currently selected cell editor.

- `book::Book`: Book instance
"""
function current_cell(book::Book)::Union{CellEditor,Nothing}
    return book.current_cell[]
end

"""
    theme_preference(book::Book)

Get browser theme preference (light/dark/auto).

- `book::Book`: Book instance
"""
function theme_preference(book::Book)::String
    return book.theme_preference[]
end

const BOOK_SERVERS = Dict{Int,Bonito.Server}()

function get_server(url, port, proxy_url)
    server = get!(BOOK_SERVERS, port) do
        return Bonito.Server(url, port; proxy_url=proxy_url)
    end
    server.proxy_url = proxy_url
    # `close(server)` stops a notebook, opening one again starts the server again
    Bonito.HTTPServer.isrunning(server) || Bonito.HTTPServer.start(server)
    return server
end


"""
    book(path; all_blocks_as_cell=false, url="127.0.0.1", port=8773, proxy_url="",
         openbrowser=true, folder=nothing, plugin=nothing, completions=true,
         execution=:subprocess, run_mode=:manual)

Serve an interactive notebook and return the Bonito server.

- `path::AbstractString`: Path to a Markdown notebook, a Jupyter notebook, or a BonitoBook ZIP archive.
- `folder::Union{Nothing, AbstractString}`: Folder for .book-name-bbook structure (default: auto-create next to .md file)
- `plugin`: Function that takes the `Book` and returns what to show, for example
  `plugin = SlideshowBook`. It applies to this call only. Without it, the
  notebook opens with the plugin its folder's `book.jl` evaluates to, or as a
  plain notebook. `plugin = identity` forces the plain notebook.
- `all_blocks_as_cell::Bool`: Treat all code blocks as cells (and not just ```julia (editor=true, logging=false, output=true)`)
- `url::String`: Server URL
- `port::Int`: Server port
- `proxy_url::String`: Proxy URL
- `openbrowser::Bool`: Open browser automatically
- `completions::Bool`: Enable Julia-backed code suggestions (default: true).
- `execution`: `:subprocess` runs the cells in a Julia process of their own,
  started in the same project. **Stop** ends that process, and the next run
  starts a fresh one, for example after installing packages. `:inprocess` runs
  the cells in the current Julia process.
- `run_mode`: Pass through to `Book`.
"""
function book(path::AbstractString;
    all_blocks_as_cell=false,
    url="127.0.0.1",
    folder=nothing,
    plugin=nothing,
    port=8773,
    proxy_url="",
    openbrowser=true,
    completions::Bool=true,
    execution=:subprocess,
    run_mode=:manual,
)
    name = splitext(basename(path))[1]
    # Import once, and keep the plugin of the folder's `book.jl` across page loads
    notebook, folder = import_bookfile(String(path), folder)
    folder_plugin = FolderPlugin(folder)
    app = App(title=name) do
        chosen = isnothing(plugin) ? current_plugin!(folder_plugin) : plugin
        return create_book(notebook; all_blocks_as_cell, folder, plugin=chosen, completions, execution, run_mode)
    end
    server = get_server(url, port, proxy_url)
    route!(server, "/$(name)" => app)
    if openbrowser
        Bonito.HTTPServer.openurl(Bonito.online_url(server, "/$(name)"))
    else
        println("Book server running at: $(Bonito.online_url(server, "/$(name)"))")
    end
    return server
end
