const Monaco = ES6Module(joinpath(@__DIR__, "javascript", "Monaco.js"))
const CodeTokenizer = ES6Module(joinpath(@__DIR__, "javascript", "CodeTokenizer.js"))



"""
    ToggleButton(icon_name, obs_to_toggle)

Toggle button with icon and observable.

- `icon_name::String`: Icon name
- `obs_to_toggle::Observable{Bool}`: Boolean to toggle
"""
function ToggleButton(icon_name::String, obs_to_toggle::Observable{Bool}; attributes...)
    button_icon = icon(icon_name)
    # Set initial class based on observable value
    initial_class = obs_to_toggle[] ? "small-button toggle-button active" : "small-button toggle-button"

    return DOM.button(
        button_icon;
        attributes...,
        class = initial_class,
        onclick = js"""((event)=> {
            const button = event.target.closest('button');
            const newValue = !$(obs_to_toggle).value;
            $(obs_to_toggle).notify(newValue);
            // Toggle the active class based on new value
            if (newValue) {
                button.classList.add('active');
            } else {
                button.classList.remove('active');
            }
        })"""
    )
end

"""
    MonacoEditor

Monaco code editor wrapper with customizable options.

- `options::Dict{Symbol, Any}`: Editor configuration
- `js_init_func`: JavaScript initialization function
- `editor_classes::Vector{String}`: CSS classes
- `theme::String`: Editor theme
- `hiding_direction::String`: Show/hide direction
- `init_visible::Bool`: Initially visible
"""
struct MonacoEditor
    options::Dict{Symbol, Any}
    js_init_func::Base.RefValue{Bonito.JSCode}
    editor_classes::Vector{String}
    theme::Observable{String}
    hiding_direction::String
    init_visible::Bool
end

function MonacoEditor(
        source;
        js_init_func = nothing, theme = Observable("default"), hiding_direction = "horizontal",
        show_editor = true, editor_classes = String[], options...
    )
    defaults = Dict{Symbol, Any}(
        :value => source,
        :language => "julia",
        :minimap => Dict(:enabled => false),
        :scrollBeyondLastLine => false,
        :scrollbar => Dict(:vertical => "hidden", :horizontal => "hidden", :verticalHasArrows => false),
        :overviewRulerBorder => false,
        :overviewRulerLanes => 0,
        :automaticLayout => true,
        :renderLineHighlight => "none",
        :lineDecorationsWidth => 0,
        :disableLayerHinting => true,
        :scrollBeyondLastColumn => 0,
        :hideCursorInOverviewRuler => true,
        :mouseWheelScrollSensitivity => 0,
        :fastScrollSensitivity => 0,
        :wordWrap => "on",
        # Auto-indentation and formatting options
        :autoIndent => "full",
        :formatOnType => true,
        :autoClosingQuotes => "always",
        :autoSurround => "languageDefined",
        :bracketPairColorization => Dict(:enabled => true),
    )
    if js_init_func === nothing
        js_init_func = js"() => {}"
    end
    opts = merge!(defaults, Dict{Symbol, Any}(options))
    return MonacoEditor(
        opts, Base.RefValue(js_init_func), editor_classes, theme, hiding_direction, show_editor
    )
end

function Bonito.jsrender(session::Session, editor::MonacoEditor)
    visible = editor.init_visible
    classes = copy(editor.editor_classes)
    direction = editor.hiding_direction
    lang = get(editor.options, :language, "julia")
    push!(classes, "language-$(lang)")
    if !visible
        push!(classes, "hide-$(direction)")
    end
    eclasses = join(classes, " ")
    editor_div = DOM.div(class = "monaco-editor-div $(eclasses)")
    # Use the editor's theme observable instead of global
    theme = editor.theme
    book = current_book(session)
    font_size = isnothing(book) ? nothing : book.editor_font_size
    return Bonito.jsrender(
        session, DOM.div(
            editor_div,
            js"""
            $(Monaco).then(mod => {
                const init_func = $(editor.js_init_func[]);
                const editor = new mod.MonacoEditor($(editor_div), $(editor.options), init_func, $(direction), $(visible), $(theme), $(font_size));
                // The editor lives as long as the session that rendered it.
                Bonito.Sessions.on_free($(session.id), () => editor.dispose());
                if ($(visible)) {
                    // return promise tho wait for the editor to be ready
                    return editor.editor;
                }
                // if invisible, editor doesn't get initialized, so we dont wait on it
            })
            """
        )
    )
end

"""
    EvalEditor

Interactive code editor with execution capabilities and bidirectional JavaScript communication.

# Fields
- `editor::MonacoEditor`: Monaco code editor instance
- `js_init_func::Base.RefValue{Bonito.JSCode}`: JavaScript initialization function
- `container_classes::Vector{String}`: CSS classes for the container
- `runner::Any`: Code execution runner
- `js_to_julia::Observable{Dict{String, Any}}`: Messages from JavaScript to Julia
- `julia_to_js::Observable{Dict{String, Any}}`: Messages from Julia to JavaScript
- `source::Observable{String}`: Current source code
- `output::Observable{Any}`: Execution output
- `logging::Observable{String}`: Execution logs
- `terminal_output::TerminalOutput`: Terminal output widget for formatted logs
- `show_logging::Observable{Bool}`: Whether to show logs
- `show_output::Observable{Bool}`: Whether to show output
- `show_editor::Observable{Bool}`: Whether to show editor
- `loading::Observable{Bool}`: Whether execution is in progress
"""
struct EvalEditor
    editor::MonacoEditor
    js_init_func::Base.RefValue{Bonito.JSCode}
    container_classes::Vector{String}
    runner::Any

    js_to_julia::Observable{Dict{String, Any}}
    julia_to_js::Observable{Dict{String, Any}}

    source::Observable{String}

    output::Observable{Any}
    logging::Observable{String}
    terminal_output::TerminalOutput

    show_logging::Observable{Bool}
    show_output::Observable{Bool}
    show_editor::Observable{Bool}

    loading::Observable{Bool}
    capture_response::Observable{Any}
    language::String
    resize_to_lines::Bool
    markdown_focus_edit::Observable{Bool}  # Controls click-to-edit for markdown cells
    # CellEditor copies its `uuid` here so the runner can stamp
    # attributed entries into `book.console_log` without a full
    # CellEditor back-reference. `Ref` (not Observable) because we
    # don't need to react to changes — we just need a mutable slot
    # that `ensure_cell_id!` can update if the cell got assigned an id
    # after EvalEditor construction. Standalone EvalEditors (FileEditor)
    # leave this at 0 → entries are recorded under "no cell".
    cell_id::Base.RefValue{Int}
end

function process_message(editor::EvalEditor, message::Dict)
    if message["type"] == "new-source"
        if editor.source[] != message["data"]
            editor.source[] = message["data"]
        end
    elseif message["type"] == "run"
        run!(editor)
    elseif message["type"] == "get-source"
        # Send current source to JavaScript editor
        send(editor; type = "set-source", data = editor.source[])
    elseif message["type"] == "toggle-editor"
        editor.show_editor[] = message["data"]
    elseif message["type"] == "toggle-logging"
        editor.show_logging[] = message["data"]
    elseif message["type"] == "toggle-output"
        editor.show_output[] = message["data"]
    elseif message["type"] == "captured-output"
        editor.capture_response[] = message
    elseif message["type"] === "multi"
        foreach(msg -> process_message(editor, msg), message["data"])
    else
        error("Unknown message type: $(message["type"])")
    end
    return
end

function send(editor::EvalEditor; msg...)
    editor.julia_to_js[] = Dict{String, Any}((string(k) => v for (k, v) in pairs(msg)))
    return
end

function capture_output!(editor::EvalEditor; format::String = "png", timeout::Real = 5.0)
    request_id = string(uuid4())
    editor.capture_response[] = nothing
    send(editor; type = "capture-output", format = format, request_id = request_id)
    # `Bonito.wait_for` returns a Symbol (`:success` / `:timed_out` /
    # whatever the predicate yielded if it was a Symbol), not a Bool —
    # so `success || return` would error on the Symbol.
    # Match on `AbstractDict`, not `Dict{String, Any}`: the Bonito
    # JS→Julia bridge can produce `Dict{Any, Any}` depending on the
    # deserialiser path, and the stricter type test silently rejects
    # valid responses, leaving capture stuck until the wait times out.
    status = Bonito.wait_for(timeout = timeout) do
        msg = editor.capture_response[]
        return msg isa AbstractDict && get(msg, "request_id", "") == request_id
    end
    status === :success || return nothing
    return editor.capture_response[]
end

function run_from_newest!(editor::EvalEditor)
    editor.loading[] = true
    send(editor; type = "run-from-newest")
    return
end

function set_source!(editor::EvalEditor, source::String)
    send(editor; type = "set-source", data = source)
    return
end

function toggle!(ee::EvalEditor; editor = nothing, output = nothing, logging = nothing)
    values = (:editor => editor, :output => output, :logging => logging)
    messages = []
    for (key, v) in values
        if !isnothing(v)
            field = Symbol("show_$(key)")
            ref = getfield(ee, field)
            if ref[] != v
                ref[] = v
                push!(messages, Dict{String, Any}("type" => "toggle-$key", "data" => ref[]))
            end
        end
    end
    send(ee; type = "multi", data = messages)
    return
end

function EvalEditor(
        source, runner = nothing;
        language = "julia",
        js_init_func = nothing,
        show_output = true,
        show_editor = true,
        show_logging = false,
        editor_classes = String[],
        container_classes = String[],
        resize_to_lines = true,
        markdown_focus_edit = nothing,  # Auto-detect if nothing provided
        theme = Observable("default"),
        options...
    )
    js_init_func = isnothing(js_init_func) ? js"() => {}" : js_init_func

    editor = MonacoEditor(source; language = language, show_editor = show_editor, editor_classes = editor_classes, theme = theme, options...)
    loading = Observable(false)
    js_to_julia = Observable(Dict{String, Any}())
    julia_to_js = Observable(Dict{String, Any}())
    show_output = Observable(show_output)
    show_editor_obs = Observable(show_editor)

    result = Observable{Any}(nothing)
    src = Observable(source)
    logging = Observable("")
    terminal_out = TerminalOutput()
    on(logging) do str
        if !isempty(str)
            append_html!(terminal_out, str)
        end
    end
    # Initialize markdown_focus_edit based on parameter or auto-detect
    markdown_focus_edit_obs = if isnothing(markdown_focus_edit)
        Observable(language == "markdown")
    else
        Observable(markdown_focus_edit)
    end

    editor = EvalEditor(
        editor,
        Base.RefValue(js_init_func),
        container_classes,
        runner,
        js_to_julia,
        julia_to_js,

        src,
        result,
        logging,
        terminal_out,

        Observable(show_logging),
        show_output,
        show_editor_obs,
        loading,
        Observable{Any}(nothing),
        language,
        resize_to_lines,
        markdown_focus_edit_obs,
        Ref(0),
    )
    on(js_to_julia) do message
        process_message(editor, message)
    end
    # A new output ends the loading state. The listener stays for the life of the cell:
    # one that removes itself while the output is notified makes Observables skip the
    # next listener, which is the one that updates the page if the cell was queued before it.
    on(result) do _
        loading[] = false
    end

    return editor
end

function render_editor(editor::EvalEditor)
    direction = editor.editor.hiding_direction
    hiding = "hide-$direction"
    output_class = map(editor.show_output) do show
        show ? "" : hiding
    end
    logging_class = map(editor.show_logging) do show
        "cell-logging " * (show ? "" : hiding)
    end
    output_div = DOM.div(editor.output, class = map(c -> "cell-output cell-output-$(editor.language) $(c)", output_class))
    logging_div = DOM.div(editor.terminal_output, class = logging_class)
    # Set the init func, which we can only do here where we have all divs
    editor.editor.js_init_func[] = js"""((editor) => {
        const output_div = $(output_div);
        const logging_div = $(logging_div);
        return $(Monaco).then(mod => {
            const ee = new mod.EvalEditor(
                editor, output_div, logging_div, $(direction),
                $(editor.js_to_julia), $(editor.julia_to_js), $(editor.source),
                $(editor.show_output), $(editor.show_logging), $(editor.resize_to_lines)
            );
            const callback = ($(editor.js_init_func[]));
            return callback(ee);
        })
    })
    """
    return (editor.editor, logging_div, output_div)
end

function Bonito.jsrender(session::Session, editor::EvalEditor)
    elems = render_editor(editor)
    return Bonito.jsrender(session, DOM.div(elems))
end

"""
    Base.close(editor::EvalEditor)

Clean up all observables and resources associated with an EvalEditor.
"""
function Base.close(editor::EvalEditor)
    Observables.clear(editor.js_to_julia)
    Observables.clear(editor.julia_to_js)
    Observables.clear(editor.source)
    Observables.clear(editor.output)
    Observables.clear(editor.logging)
    Observables.clear(editor.terminal_output.content)
    Observables.clear(editor.show_logging)
    Observables.clear(editor.show_output)
    Observables.clear(editor.show_editor)
    Observables.clear(editor.loading)
    Observables.clear(editor.capture_response)
    Observables.clear(editor.markdown_focus_edit)
    # The book shares its theme with all cell editors. Bonito removes this
    # editor's theme subscription when its render session closes.
    return nothing
end

"""
    CellEditor

Interactive cell for code editing and execution.

# Fields
- `language::String`: Programming language ("julia", "markdown", "python", etc.)
- `editor::EvalEditor`: Main code editor
- `uuid::Int`: Unique counter-based identifier for the cell
- `delete_self::Observable{Bool}`: Signal for cell deletion
- `focused::Observable{Bool}`: Whether the cell is currently focused
- `metadata::Dict{Symbol, Any}`: Plugin-specific metadata (e.g., from=:user)
- `class::String`: CSS class for the cell container
"""
mutable struct CellEditor
    language::String
    editor::EvalEditor
    uuid::Int
    delete_self::Observable{Bool}
    focused::Observable{Bool}
    metadata::Dict{Symbol, Any}
    class::String
    book::Any # Reference to the parent book, cant use type here to avoid circular dependency
end


"""
    CellEditor(content, language, runner; show_editor=true, show_logging=false, show_output=true, metadata=Dict{Symbol,Any}(), class="")

Create an interactive cell editor with code execution capabilities.

# Arguments
- `content`: Initial source code or content
- `language`: Programming language ("julia", "markdown", "python", etc.)
- `runner`: Code execution runner
- `show_editor`: Whether to show the code editor initially
- `show_logging`: Whether to show execution logs initially
- `show_output`: Whether to show execution output initially
- `metadata`: Plugin-specific metadata dictionary
- `class`: CSS class for the cell container

# Returns
Configured `CellEditor` instance ready for interactive use.
"""
function CellEditor(content, language, runner; show_editor = true, show_logging = false, show_output = true, theme = Observable("default"), metadata = Dict{Symbol, Any}(), id::Int = 0, class::String = "", folder = "")
    runner = language == "markdown" ? MarkdownRunner(folder) : runner
    # Use provided id or 0 as placeholder (will be replaced by assign_cell_ids!)
    uuid = id
    jleditor = EvalEditor(
        content, runner;
        show_editor = show_editor, show_logging = show_logging, language = language,
        show_output = show_output, theme = theme,
        tabCompletion = "on",
        # a cell is a few lines: a slim gutter, nothing to fold
        folding = false, glyphMargin = false, lineNumbersMinChars = 3, lineDecorationsWidth = 8,
    )
    # Propagate the cell's uuid into the EvalEditor's cell_id ref so
    # the runner can stamp attributed entries into `book.console_log`
    # without a CellEditor back-reference. `ensure_cell_id!` keeps this
    # in sync for cells that get an id assigned post-construction.
    jleditor.cell_id[] = uuid

    if language == "markdown"
        # run immediately, since we only show output
        run!(jleditor)
    end
    for (key, obs) in (:editor => jleditor.show_editor, :logging => jleditor.show_logging, :output => jleditor.show_output)
        on(obs) do show
            toggle!(jleditor; (key => show,)...)
        end
    end
    focused = Observable(false)

    # Derive class from metadata[:from] if not explicitly provided
    if isempty(class)
        from = get(metadata, :from, nothing)
        if from === nothing
            class = ""  # No special class for regular cells
        else
            class = "cell-from-$from"
        end
    end

    return CellEditor(
        language, jleditor,
        uuid, Observable(false), focused, metadata, class,
        nothing
    )
end

"""
    Base.close(editor::CellEditor)

Clean up all observables and resources associated with a CellEditor.
"""
function Base.close(editor::CellEditor)
    # Clean up the underlying EvalEditor
    close(editor.editor)

    # Clean up CellEditor-specific observables
    Observables.clear(editor.delete_self)
    Observables.clear(editor.focused)

    return nothing
end

function Bonito.jsrender(session::Session, editor::CellEditor)
    jleditor = editor.editor

    show_output = Observable(jleditor.show_output[])
    on(x -> toggle!(jleditor; output = !jleditor.show_output[]), show_output)
    out = ToggleButton("graph", show_output; title = "Show or hide the output")
    show_editor_obs = Observable(jleditor.show_editor[])
    on(x -> toggle!(jleditor; editor = !jleditor.show_editor[]), show_editor_obs)
    show_editor = ToggleButton("code", show_editor_obs; title = "Show or hide the code")
    show_logging_obs = Observable(jleditor.show_logging[])
    on(x -> toggle!(jleditor; logging = !jleditor.show_logging[]), show_logging_obs)
    show_logging = ToggleButton("terminal", show_logging_obs; title = "Show or hide what the cell printed")
    delete_icon = icon("close", style = Styles("color" => "red"))
    click = Observable(false)
    delete_editor = DOM.button(delete_icon; class = "small-button", title = "Delete cell", onclick = js"event=> $(click).notify(true)")
    on(session, click) do x
        editor.delete_self[] = true
    end
    # Shift+Enter needs a keyboard that has it: the button runs the cell as well.
    run_cell, run_click = SmallButton("play"; class = "run-cell", title = "Run cell (Shift+Enter)")
    on(session, run_click) do _
        run_from_newest!(jleditor)
    end

    hover_id = "$(editor.uuid)-hover"
    container_id = "$(editor.uuid)-container"
    card_content_id = "$(editor.uuid)-card-content"
    any_loading = jleditor.loading
    hide_on_focus_obs = editor.editor.markdown_focus_edit
    any_visible = map(|, jleditor.show_editor, jleditor.show_logging)

    editor.editor.js_init_func[] = js"""
    (editor) => {
        return $(Monaco).then(Monaco => {
            // A cell that was deleted before Monaco was ready has no elements to set up,
            // and registering it would keep its editor in the page for good
            if (document.getElementById($container_id) === null) return;
            Monaco.register_cell_editor(editor, $(editor.uuid))
            Monaco.setup_cell_editor(
                editor,
                $hover_id, $container_id, $card_content_id,
                $any_loading, $any_visible,
                $(hide_on_focus_obs),
                $(editor.focused)
            );
        })
    }
    """
    drag_handle = DOM.div(icon("gripper", size = "14px"); class = "drag-handle small-button", draggable = "true", title = "Drag to move the cell")
    hover_buttons = DOM.div(drag_handle, run_cell, show_editor, show_logging, out, delete_editor; class = "hover-buttons", id = hover_id)

    # Create small always-visible language indicator positioned in bottom right
    names = Dict(lang_name => lang.icon for (lang_name, lang) in ALL_LANGUAGES)
    name = get(names, editor.language, "file-code")
    small_language_indicator = icon(name, size = "10px", class = "small-language-icon")

    jleditor_div, logging_div, output_div = render_editor(jleditor)
    class = any_visible[] ? "" : "hide-vertical"
    card_content = DOM.div(
        jleditor_div, logging_div, small_language_indicator;
        class = "cell-editor $class", id = card_content_id, style = "position: relative;"
    )
    cell = DOM.div(hover_buttons, card_content, DOM.div(output_div, tabindex = 0), style = Styles("position" => "relative"))
    # Create a separate proximity area
    proximity_area = DOM.div(class = "cell-menu-proximity-area")
    container = DOM.div(cell, proximity_area; class = "bb-cell", style = Styles("position" => "relative"), id = container_id, tabindex = 0)

    # Add collapsed class to container based on editor visibility
    container_class = map(any_visible) do visible
        base = "cell-editor-container"
        collapsed = visible ? "" : " editor-collapsed"
        custom = isempty(editor.class) ? "" : " $(editor.class)"
        return base * collapsed * custom
    end
    cell_div = DOM.div(container, class = container_class, id = editor.uuid)

    # Add new_cell_menu if book is attached
    if !isnothing(editor.book)
        add_cell_div = new_cell_menu(editor.book, editor.uuid, editor.book.runner, editor.language)
        full_cell = DOM.div(cell_div, add_cell_div)
        setup_editor_callbacks!(session, editor.book, editor)
        return Bonito.jsrender(session, full_cell)
    else
        return Bonito.jsrender(session, cell_div)
    end
end

struct FileEditor
    editor::EvalEditor
    current_file::Observable{String}

    function FileEditor(filepath::String="", runner = nothing; language = "julia", show_editor = true, options...)
        source = isempty(filepath) ? "" : read(filepath, String)
        opts = (
            minimap = Dict(:enabled => true, :autohide => true),
            scrollbar = Dict(),
            overviewRulerBorder = true,
            overviewRulerLanes = 2,
            lineDecorationsWidth = 10,
        )

        editor = EvalEditor(
            source, runner;
            editor_classes = ["file-editor"],
            hiding_direction = "horizontal",
            language = language,
            show_editor = show_editor,
            show_logging = false,
            resize_to_lines = false,
            opts..., options...
        )
        current_file = Observable(filepath)

        return new(editor, current_file)
    end
end

"""
    DiffEditor

Monaco diff editor for comparing original and modified text.

# Fields
- `original::Observable{String}`: Original text content
- `modified::Observable{String}`: Modified text content
- `language::String`: Programming language for syntax highlighting
- `options::Dict{Symbol, Any}`: Editor configuration options
- `theme::Observable{String}`: Editor theme
- `max_height::Observable{Int}`: Upper bound on the auto-sized editor
  height (the JS dynamically sizes to content; this caps it). Drive this
  from the host to swap between a compact preview and a fully expanded
  view without re-mounting Monaco — the JS reacts to changes via
  `setMaxHeight` and calls `editor.layout()` so the resize is animated by
  Monaco itself instead of fighting with an outer CSS clip.
- `min_height::Int`: Lower bound on the auto-sized height (so the editor
  stays usable for trivial diffs); static after construction.
"""
struct DiffEditor
    original::Observable{String}
    modified::Observable{String}
    language::String
    options::Dict{Symbol, Any}
    theme::Observable{String}
    max_height::Observable{Int}
    min_height::Int
end

function DiffEditor(original::String, modified::String;
                    language = "julia",
                    theme = Observable("default"),
                    max_height::Union{Int,Observable{Int}} = 600,
                    min_height::Int = 100,
                    options...)
    defaults = Dict{Symbol, Any}(
        :readOnly => true,
        :renderSideBySide => true,
        :minimap => Dict(:enabled => false),
        :scrollBeyondLastLine => false,
        :automaticLayout => true,
        :renderOverviewRuler => false,
        :scrollbar => Dict(:vertical => "auto", :horizontal => "auto"),
    )
    opts = merge!(defaults, Dict{Symbol, Any}(options))
    max_h = max_height isa Observable ? max_height : Observable(Int(max_height))

    return DiffEditor(
        Observable(original),
        Observable(modified),
        language,
        opts,
        theme,
        max_h,
        Int(min_height),
    )
end

function Bonito.jsrender(session::Session, diff_editor::DiffEditor)
    editor_div = DOM.div(class="monaco-diff-editor-div")

    return Bonito.jsrender(
        session, DOM.div(
            editor_div,
            js"""
            $(Monaco).then(mod => {
                const diffEditor = new mod.MonacoDiffEditor(
                    $(editor_div),
                    $(diff_editor.original),
                    $(diff_editor.modified),
                    $(diff_editor.language),
                    $(diff_editor.options),
                    $(diff_editor.theme),
                    $(diff_editor.max_height),
                    $(diff_editor.min_height)
                );
                // The editor lives as long as the session that rendered it.
                Bonito.Sessions.on_free($(session.id), () => diffEditor.dispose());
                return diffEditor.editor;
            })
            """
        )
    )
end

function open_file!(editor::FileEditor, filepath::String; line::Union{Int, Nothing} = nothing)
    if isfile(filepath)
        # Switch to new file
        @info "Opening file in editor: $filepath" * (isnothing(line) ? "" : " at line $line")
        editor.current_file[] = filepath
        set_source!(editor.editor, read(filepath, String))

        # Jump to line if specified
        if !isnothing(line) && line > 0
            send(editor.editor; type = "goto-line", line = line)
        end

        toggle!(editor.editor; editor = true)
    else
        @warn "Could not find file: $filepath"
    end
end


# Forward toggle! calls to the underlying EvalEditor for compatibility
function toggle!(editor::FileEditor; kwargs...)
    toggle!(editor.editor; kwargs...)
end

function Bonito.jsrender(session::Session, editor::FileEditor)
    # Editor container that fills remaining height
    meditor, _, _ = render_editor(editor.editor)
    return Bonito.jsrender(session, meditor)
end
