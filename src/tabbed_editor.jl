using BonitoWidgets: Workspace, Panel, add_panel!, activate_panel!

"""
    TabbedFileEditor

The files that are open for editing next to the notebook: one tab per file, each with
an editor of its own. The tabs are a `BonitoWidgets.Workspace`, so they can be closed,
reordered and split.

# Fields
- `editors`: the editor of each open file, by its path
- `workspace`: the tabs. It is made with the first file, since a workspace cannot be empty
- `visible`: whether the panel is shown. Opening a file shows it, closing the last one hides it
"""
struct TabbedFileEditor
    editors::Dict{String, FileEditor}
    workspace::Observable{Union{Nothing, Workspace}}
    visible::Observable{Bool}
end

TabbedFileEditor() = TabbedFileEditor(Dict{String, FileEditor}(), Observable{Union{Nothing, Workspace}}(nothing), Observable(false))

"""
    TabbedFileEditor(files::Vector{String})

A file editor with `files` open.
"""
function TabbedFileEditor(files::Vector{String})
    tabs = TabbedFileEditor()
    foreach(file -> open_file!(tabs, file), files)
    return tabs
end

"The language Monaco highlights the file at `path` in."
function monaco_language(path::AbstractString;
        languages = Dict(
            ".jl" => "julia", ".md" => "markdown", ".py" => "python", ".js" => "javascript", ".mjs" => "javascript",
            ".ts" => "typescript", ".json" => "json", ".css" => "css", ".html" => "html", ".toml" => "ini",
            ".yml" => "yaml", ".yaml" => "yaml", ".sh" => "shell", ".xml" => "xml",
        ))
    return get(languages, lowercase(last(splitext(path))), "plaintext")
end

"Ask the page for the text in `editor`. It arrives as the editor's `source`, which is written to the file."
save!(editor::FileEditor) = send(editor.editor; type = "get-source")

"""
    file_panel(tabs, file, editor) -> DOM

What a tab shows: a bar with the path, a button that saves and one that hides the
files, and the editor below. `Ctrl+S` in the editor saves as well; the button is for
screens without a keyboard.
"""
function file_panel(tabs::TabbedFileEditor, file::String, editor::FileEditor)
    save_button, save_click = SmallButton("save"; title = "Save (Ctrl+S)", class = "file-panel-save")
    on(save_click) do _
        save!(editor)
    end
    hide_button, hide_click = SmallButton("close"; title = "Hide the files", class = "file-panel-hide")
    on(hide_click) do _
        tabs.visible[] = false
    end
    # A long path is cut at its start, so that the file name stays. The mark keeps
    # the leading slash in its place although the text is laid out from the right.
    path = DOM.span("\u200e" * file; class = "file-panel-path", title = file)
    bar = DOM.div(path, DOM.div(save_button, hide_button; class = "file-panel-buttons"); class = "file-panel-bar")
    return DOM.div(bar, DOM.div(editor; class = "file-panel-editor"); class = "file-panel")
end

"""
    open_file!(tabs::TabbedFileEditor, filepath; line = nothing)

Show `filepath` in a tab, a new one unless the file is open already, and put the cursor
on `line`.
"""
function open_file!(tabs::TabbedFileEditor, filepath::String; line::Union{Int, Nothing} = nothing)
    if !isfile(filepath)
        @warn "Could not find file: $filepath"
        return
    end
    file = abspath(filepath)
    if haskey(tabs.editors, file)
        activate_panel!(tabs.workspace[], file)
        isnothing(line) || send(tabs.editors[file].editor; type = "goto-line", line = line)
    else
        # the editor does not exist in the page yet: it goes to the line once it does
        at_line = isnothing(line) ? js"() => {}" : js"(editor) => editor.process_message({type: 'goto-line', line: $(line)})"
        editor = FileEditor(file; language = monaco_language(file), js_init_func = at_line)
        on(editor.editor.source) do source
            write(file, source)
        end
        tabs.editors[file] = editor
        panel = Panel(file, file_panel(tabs, file, editor); label = basename(file), closable = true)
        if tabs.workspace[] === nothing
            workspace = Workspace(panel)
            # the workspace has removed the panel by now: forget its editor, too
            on(workspace.closed) do closed
                delete!(tabs.editors, closed)
                isempty(tabs.editors) && (tabs.visible[] = false)
            end
            tabs.workspace[] = workspace
        else
            add_panel!(tabs.workspace[], panel)
        end
    end
    tabs.visible[] = true
    return
end

function Bonito.jsrender(session::Session, tabs::TabbedFileEditor)
    resize_handle = DOM.div(; class = "book-file-panel-resize")
    panel = DOM.div(
        resize_handle, DOM.div(tabs.workspace; class = "book-file-panel-body");
        class = map(visible -> visible ? "book-file-panel open" : "book-file-panel", session, tabs.visible),
    )
    # Dragging the left edge sets the width, as a share of the window.
    resize = js"""
    (() => {
        const handle = $(resize_handle);
        const panel = handle.parentElement;
        let dragging = false;
        handle.addEventListener('pointerdown', (e) => {
            dragging = true;
            handle.setPointerCapture(e.pointerId);
            e.preventDefault();
        });
        handle.addEventListener('pointermove', (e) => {
            if (!dragging) return;
            const share = Math.min(0.8, Math.max(0.2, 1 - e.clientX / window.innerWidth));
            panel.style.setProperty('--file-panel-width', (share * 100) + 'vw');
        });
        const stop = () => { dragging = false; };
        handle.addEventListener('pointerup', stop);
        handle.addEventListener('pointercancel', stop);
    })()
    """
    return Bonito.jsrender(session, DOM.div(panel, resize; class = "book-file-panel-container"))
end


using InteractiveUtils

bedit(func, types) =  (func, types)

"""
    @bedit f(args...)

Open the source of the method that `f(args...)` calls in the file editor of the
notebook. Use it in a cell of a notebook opened with `execution = :inprocess`.
"""
macro bedit(expr)
    quote
        func, types = $(InteractiveUtils.gen_call_with_extracted_types(__module__, bedit, expr))
        book = $(__module__).current_book()
        fe = BonitoBook.get_file_editor(book)
        file, line = InteractiveUtils.functionloc(func, types)
        BonitoBook.open_file!(fe, file; line=Int64(line))
    end
end

export @bedit
