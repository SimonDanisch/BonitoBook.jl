const asset = Asset("https://cdnjs.cloudflare.com/ajax/libs/html-to-image/1.10.10/html-to-image.min.js")

function export_svg(element)
    return DOM.div(
        asset,
        js"""(()=> {
            function filter (node) {
                return (node.tagName !== 'SCRIPT');
            }
            if (typeof htmlToImage === 'undefined') {
                console.error('htmlToImage library not loaded');
                return;
            }
            htmlToImage.toSvg($element, {filter}).then((dataUrl) => {
                const link = document.createElement('a');
                link.href = dataUrl;
                link.download = 'output.svg';
                link.click();
            }).catch(function (error) {
                console.error('Could not convert', error);
            })
        })()
        """
    )
end

"""
    export_html(filename, book)

Export book to static HTML file.

- `filename::String`: Output file path
- `book::Book`: Book to export
"""
function export_html(filename, book)
    return Bonito.export_static(filename, App(book))
end

struct InlineBook
    book::AbstractBook
end

function run_all!(book::AbstractBook)
    hasproperty(book, :book) && run_all!(book.book)
    return book
end

function run_all!(book::Book)
    for cell in book.cells
        run_sync!(cell.editor)
    end
    return book
end

function InlineBook(path::String; replace_style::Bool = false)
    book = create_book(path; replace_style=replace_style)
    run_all!(book)
    return InlineBook(book)
end

# Just render the whole book for any plugin
function export_dom(::Session, book::AbstractBook)
    return book
end

function Bonito.jsrender(session::Session, inline_book::InlineBook)
    return Bonito.jsrender(session, export_dom(session, inline_book.book))
end

function export_dom(session::Session, book::Book; cells = book.cells)
    markdown = IOBuffer()
    export_md(markdown, book)
    notebook = Bonito.BinaryAsset(take!(markdown), "text/markdown")
    save_md = DOM.a(
        BonitoBook.icon("markdown");
        class = "small-button",
        aria_label = "Download Markdown notebook",
        href = Bonito.url(session, notebook),
        download = basename(book.file),
    )
    save_pdf = DOM.div(
        BonitoBook.icon("file-pdf");
        class = "small-button",
        onclick = js"""()=> window.print();"""
    )

    export_menu = DOM.div(DOM.div(
        save_md, save_pdf;
        class = "saving small-menu-bar"
    ); class = "book-main-menu")

    body = Centered(DOM.div(export_menu, cells))
    document = DOM.div(DOM.div(body; style = Styles("width" => "100%")))
    # Inject script to set export mode global variable and add CSS class
    export_mode_script = js"""
        window.BONITO_EXPORT_MODE = true;
        document.body.classList.add('bonito-export-mode');
    """
    return DOM.div(book.style_eval.last_valid_output, export_mode_script, document)
end

function export_cell(cell::CellEditor)
    editor = cell.editor
    content = editor.source[]
    language = cell.language
    source = if editor.show_editor[]
        DOM.div(DOM.pre(DOM.code(content; class = "language-$language")); class = "markdown-body")
    end
    logging = if editor.show_logging[]
        DOM.div(editor.terminal_output; class = "cell-logging")
    end
    output = if editor.show_output[]
        value = language == "markdown" ? parse_source(editor.runner, content; code_editor = false) : editor.output[]
        DOM.div(value; class = "cell-output cell-output-$language")
    end
    return DOM.div(source, logging, output; class = "cell-editor-container $(cell.class)", id = cell.uuid)
end

"""
    export_html(file, book)

Export book to HTML with styling.

- `file::AbstractString`: Output file path
- `book::Book`: Book to export
"""
function export_html(file::AbstractString, book::Book)
    Bonito.export_static(file, App(s -> export_dom(s, book; cells = map(export_cell, book.cells))))
    return file
end

"""
    cell_metadata_string(cell::Union{Cell, CellEditor})

Build the metadata-options string for a code-cell fence: the
`editor=… , logging=… , output=… , id=… , …extra_metadata` payload that
goes after the language in `\`\`\`julia (editor=true, …)`. The roundtrip
through `markdown2book` only knows how to parse this exact format, so
both `export_md` and any plugin that emits a fenced cell should go
through this helper instead of rebuilding the string locally. A plain
`Cell` covers code that writes a notebook without a live book.
"""
cell_metadata_string(cell::Cell) =
    cell_metadata_string(cell.show_editor, cell.show_logging, cell.show_output, cell.id, cell.metadata)

function cell_metadata_string(cell_editor::CellEditor)
    editor = cell_editor.editor
    return cell_metadata_string(editor.show_editor[], editor.show_logging[], editor.show_output[],
                                cell_editor.uuid, cell_editor.metadata)
end

function cell_metadata_string(show_editor::Bool, show_logging::Bool, show_output::Bool,
                              id::Integer, metadata::AbstractDict{Symbol})
    opts = ["editor=$(show_editor)",
            "logging=$(show_logging)",
            "output=$(show_output)",
            "id=$(id)"]
    for (key, val) in metadata
        val_str = if val isa Symbol
            ":$val"
        elseif val isa String
            "\"$val\""
        else
            string(val)
        end
        push!(opts, "$key=$val_str")
    end
    return join(opts, ", ")
end

"""
    write_code_fence(io, info, content)

Write `\`\`\`info` + `content` + closing fence to `io`, growing the fence
length until it can't collide with any backtick run inside `content`.
Without this an arbitrary-length backtick prefix in user code would
break the round-trip (the closing fence would land in the middle of
the cell content).
"""
function write_code_fence(io::IO, info::AbstractString, content::AbstractString)
    fence = "```"
    while occursin(fence, content)
        fence *= "`"
    end
    println(io, fence, info)
    println(io, content)
    println(io, fence)
    return
end

"""
    write_code_fence(io, cell::Union{Cell, CellEditor})

Write one notebook cell as the fenced block `markdown2book` reads back
as that cell: its language, its options (`cell_metadata_string`) and
its source.
"""
write_code_fence(io::IO, cell::Cell) =
    write_code_fence(io, string(cell.language, " (", cell_metadata_string(cell), ")"), cell.source)

write_code_fence(io::IO, cell_editor::CellEditor) =
    write_code_fence(io, string(cell_editor.language, " (", cell_metadata_string(cell_editor), ")"),
                     cell_editor.editor.source[])

"""
    export_md(file, book)

Export book to markdown with cell metadata. Each non-markdown cell
becomes a fenced block tagged with `(editor=…, logging=…, output=…,
id=…)` so `Book(file)` round-trips back to the same cell layout.

- `file::AbstractString`: Output file path
- `book::Book`: Book to export
"""
function export_md(file::AbstractString, book::Book)
    open(file, "w") do io
        export_md(io, book)
    end
    return file
end

function export_md(io::IO, book::Book)
    for cell_editor in book.cells
        write_code_fence(io, cell_editor)
    end
    return nothing
end

"""
    cell_output_to_file(output_dir, cell_id, value) -> Union{String, Nothing}

Save a cell's output value to a file in the output directory.
Returns the relative path to the saved file, or nothing if the value can't be saved.

Tries formats in order: image/png, image/svg+xml, text/html, text/plain.
"""
function cell_output_to_file(output_dir::String, cell_id::Int, value)
    isnothing(value) && return nothing
    # Unwrap NoSplat
    if value isa NoSplat
        value = value.value
    end
    isnothing(value) && return nothing

    mkpath(output_dir)

    # Try PNG
    if showable(MIME"image/png"(), value)
        path = joinpath(output_dir, "cell_$(cell_id).png")
        open(path, "w") do io
            show(io, MIME"image/png"(), value)
        end
        return "cell_$(cell_id).png"
    end

    # Try SVG
    if showable(MIME"image/svg+xml"(), value)
        path = joinpath(output_dir, "cell_$(cell_id).svg")
        open(path, "w") do io
            show(io, MIME"image/svg+xml"(), value)
        end
        return "cell_$(cell_id).svg"
    end

    # Try text/html - save as .html snippet for reference
    if showable(MIME"text/html"(), value)
        html_path = joinpath(output_dir, "cell_$(cell_id).html")
        html = sprint(io -> show(io, MIME"text/html"(), value))
        open(html_path, "w") do io
            write(io, html)
        end

        # If HTML contains inline SVG, extract it so Markdown/GitHub/PDF can render it as an image.
        svg_match = match(r"(?is)<svg\b.*?</svg>", html)
        if svg_match !== nothing
            svg_path = joinpath(output_dir, "cell_$(cell_id).svg")
            open(svg_path, "w") do io
                write(io, svg_match.match)
            end
            return "cell_$(cell_id).svg"
        end

        # Create a plain-text fallback for Markdown/PDF flows that do not render HTML.
        txt_path = joinpath(output_dir, "cell_$(cell_id).txt")
        txt = if showable(MIME"text/plain"(), value)
            sprint(io -> show(io, MIME"text/plain"(), value))
        else
            # Very lightweight HTML-to-text fallback for readability.
            t = replace(html, r"(?is)<script\b.*?</script>" => "")
            t = replace(t, r"(?is)<style\b.*?</style>" => "")
            t = replace(t, r"(?i)<br\s*/?>" => "\n")
            t = replace(t, r"(?i)</p\s*>" => "\n\n")
            t = replace(t, r"(?is)<[^>]+>" => "")
            t = replace(t, "&nbsp;" => " ", "&lt;" => "<", "&gt;" => ">", "&amp;" => "&")
            strip(t)
        end
        if !isempty(strip(txt))
            open(txt_path, "w") do io
                write(io, txt)
            end
        end

        return "cell_$(cell_id).html"
    end

    # Fallback: text/plain
    path = joinpath(output_dir, "cell_$(cell_id).txt")
    open(path, "w") do io
        show(io, MIME"text/plain"(), value)
    end
    return "cell_$(cell_id).txt"
end

function _capture_output_png_from_browser(output_dir::String, cell_editor::CellEditor; timeout::Real = 5.0)
    msg = capture_output!(cell_editor.editor; format = "png", timeout = timeout)
    # See note in `capture_output!`: the JS→Julia bridge may deliver
    # `Dict{Any, Any}`. Match on `AbstractDict` so we accept both.
    msg isa AbstractDict || return nothing
    get(msg, "ok", false) || return nothing
    data_url = get(msg, "data_url", nothing)
    data_url isa AbstractString || return nothing
    prefix = "data:image/png;base64,"
    startswith(data_url, prefix) || return nothing
    bytes = Base64.base64decode(data_url[length(prefix)+1:end])
    path = joinpath(output_dir, "cell_$(cell_editor.uuid).png")
    open(path, "w") do io
        write(io, bytes)
    end
    return basename(path)
end

"""
    write_cell_output_md(io, output_file, output_dir, rel_output_dir, cell_editor, book)

Inline the rendered output of one code cell into the markdown stream
at `io`. `output_file` is the basename returned by `cell_output_to_file`;
- `.png` / `.svg` → `![Output](rel/path)`
- `.html` → tries to capture a PNG from the live browser, then falls
  back to a link + plain-text block from the matching `.txt` sidecar.
- `.txt` → fenced ```text block.

Factored out of `export_md_with_results` so plugins emitting custom
result blocks can reuse it.
"""
function write_cell_output_md(io::IO, output_file::AbstractString,
                              output_dir::AbstractString, rel_output_dir::AbstractString,
                              cell_editor::CellEditor, book::Book)
    rel_path = joinpath(rel_output_dir, output_file)
    if endswith(output_file, ".png") || endswith(output_file, ".svg")
        println(io, "![Output]($(rel_path))")
    elseif endswith(output_file, ".html")
        # Prefer a live browser snapshot when available — that gives us
        # a static PNG for an otherwise-interactive HTML output (e.g.,
        # a WGLMakie figure that only renders inside a real DOM).
        browser_img = if !isnothing(book.session) && isopen(book.session)
            _capture_output_png_from_browser(output_dir, cell_editor)
        else
            nothing
        end
        if browser_img !== nothing
            img_rel_path = joinpath(rel_output_dir, browser_img)
            println(io, "![Output]($(img_rel_path))")
            println(io)
        end
        # Always keep a link to the raw HTML plus a plain-text fallback
        # for GitHub / PDF flows that don't render HTML inline.
        println(io, "[Output (HTML)]($(rel_path))")
        txt_file = replace(output_file, r"\.html$" => ".txt")
        txt_path = joinpath(output_dir, txt_file)
        if isfile(txt_path)
            txt = read(txt_path, String)
            if !isempty(strip(txt))
                println(io)
                write_code_fence(io, "text", txt)
            end
        end
    elseif endswith(output_file, ".txt")
        txt = read(joinpath(output_dir, output_file), String)
        if !isempty(strip(txt))
            write_code_fence(io, "text", txt)
        end
    end
    return
end

"""
    export_md_with_results(file, book; output_dir="")

Export book to markdown with cell outputs inlined as images or code
blocks. Output files are saved to `output_dir` (defaults to
`./<name>-bbook/data/output/`). The generated markdown is plain
(GitHub-renderable): each Julia cell becomes a `\`\`\`julia` fence
followed by a referenced image / text block for its result.

- `file::AbstractString`: Output file path
- `book::Book`: Book to export
- `output_dir`: Directory for output files (default: auto)
"""
function export_md_with_results(file::AbstractString, book::Book; output_dir::String = "")
    if isempty(output_dir)
        output_dir = joinpath(book.folder, "data", "output")
    end
    mkpath(output_dir)

    md_dir = dirname(abspath(file))
    rel_output_dir = relpath(abspath(output_dir), md_dir)

    open(file, "w") do io
        for cell_editor in book.cells
            language = cell_editor.language
            content  = cell_editor.editor.source[]

            if language == "markdown"
                println(io, content)
            else
                # Plain fence (no metadata) so the markdown renders on
                # GitHub. Use the shared fence helper so backticks in
                # the cell source can't break the closing delimiter.
                write_code_fence(io, language, content)
                println(io)

                output_file = cell_output_to_file(output_dir, cell_editor.uuid,
                                                  cell_editor.editor.output[])
                if !isnothing(output_file)
                    write_cell_output_md(io, output_file, output_dir,
                                         rel_output_dir, cell_editor, book)
                end
            end
            println(io)
        end
    end
    return file
end

"""
    export_quarto(file, book)

Export book to Quarto format.

- `file::AbstractString`: Output file path
- `book::Book`: Book to export
"""
function export_quarto(file::AbstractString, book::Book)
    open(file, "w") do io
        for cell_editor in book.cells
            language = cell_editor.language
            editor = cell_editor.editor
            content = editor.source[]

            if language == "markdown"
                println(io, content)
            else
                options = IOBuffer()
                editor.show_editor[] || println(options, "#| echo: false")
                editor.show_output[] || println(options, "#| output: false")
                print(options, content)
                write_code_fence(io, "{$language}", String(take!(options)))
            end
            println(io) # Add blank line between cells
        end
    end
    return file
end
using ZipFile, p7zip_jll

"""
    export_ipynb(file, book)

Export book to Jupyter notebook format.

- `file::AbstractString`: Output file path
- `book::Book`: Book to export
"""
function export_ipynb(file::AbstractString, book::Book)

    # Create notebook structure
    cells = []

    for cell_editor in book.cells
        language = cell_editor.language
        editor = cell_editor.editor
        content = editor.source[]
        show_editor = editor.show_editor[]
        show_output = editor.show_output[]
        metadata = cell_editor.metadata

        # Split content into lines for Jupyter format
        source_lines = split(content, '\n', keepempty=true)
        # Add newlines to all lines except the last
        source_array = [i < length(source_lines) ? line * "\n" : line for (i, line) in enumerate(source_lines)]

        if language == "markdown"
            cell = Dict(
                "id" => string(cell_editor.uuid),
                "cell_type" => "markdown",
                "metadata" => Dict(),
                "source" => source_array
            )
        else
            # Build bonitobook metadata including cell metadata
            bb_meta = Dict(
                "show_editor" => show_editor,
                "show_output" => show_output
            )
            # Add additional metadata
            for (k, v) in metadata
                bb_meta[string(k)] = v
            end

            cell = Dict(
                "id" => string(cell_editor.uuid),
                "cell_type" => "code",
                "execution_count" => nothing,
                "metadata" => Dict(
                    "bonitobook" => bb_meta
                ),
                "outputs" => [],
                "source" => source_array
            )
        end

        push!(cells, cell)
    end

    # Create notebook metadata - default to Julia kernel
    kernelspec = Dict(
        "display_name" => "Julia",
        "language" => "julia",
        "name" => "julia"
    )

    languages = Set(cell.language for cell in book.cells if cell.language != "markdown")
    if languages == Set(["python"])
        kernelspec = Dict(
            "display_name" => "Python 3",
            "language" => "python",
            "name" => "python3"
        )
    end

    notebook = Dict(
        "cells" => cells,
        "metadata" => Dict(
            "kernelspec" => kernelspec,
            "language_info" => Dict(
                "name" => kernelspec["language"]
            ),
            "bonitobook" => Dict(
                "exported_from" => "BonitoBook.jl"
            )
        ),
        "nbformat" => 4,
        "nbformat_minor" => 5
    )

    # Write JSON to file
    open(file, "w") do io
        JSON3.pretty(io, notebook)
    end

    return file
end

"""
    export_zip(book::Book, zip_path::String; portable_project=false)

Export a book and its Julia project to a ZIP file.

# Arguments
- `book::Book`: Book to export
- `zip_path::String`: Output ZIP file path

# Returns
Path to the exported ZIP file.

The ZIP contains:
- The current notebook as Markdown
- The book's hidden folder structure (`.book-name-bbook/`)
- Project.toml and, when available, Manifest.toml from the current Julia project
- Data files in the book's folder

Browser exports use `portable_project=true` to include the project's dependencies
without the generated Whisk application packages and the browser manifest.

# Examples
```julia
book = Book("mybook.md")
export_zip(book, "mybook.zip")
```
"""
function export_zip(book::Book, zip_path::String; portable_project::Bool = false)
    destination = abspath(zip_path)
    project = Base.active_project()
    folder_name = basename(normpath(book.folder))
    add_entry(zip, name) = ZipFile.addfile(zip, name; method = ZipFile.Deflate)
    function add_file(zip, path, name)
        open(path, "r") do source
            write(add_entry(zip, name), source)
        end
    end
    mktempdir(dirname(destination)) do staging
        temporary = joinpath(staging, basename(destination))
        zip = ZipFile.Writer(temporary)
        try
            export_md(add_entry(zip, basename(splitext(book.file)[1]) * ".md"), book)
            for (directory, subdirs, files) in walkdir(book.folder)
                filter!(name -> joinpath(abspath(directory), name) != staging, subdirs)
                relative_dir = relpath(directory, book.folder)
                entry_dir = relative_dir == "." ? folder_name : folder_name * "/" * replace(relative_dir, '\\' => '/')
                if isempty(subdirs) && isempty(files) && directory != book.folder
                    ZipFile.addfile(zip, entry_dir * "/")
                end
                for file in files
                    path = joinpath(directory, file)
                    abspath(path) == destination && continue
                    add_file(zip, path, entry_dir * "/" * file)
                end
            end
            if project !== nothing && isfile(project)
                if portable_project
                    dependencies = get(TOML.parsefile(project), "deps", Dict{String,Any}())
                    for name in ("WhiskApp", "WhiskAppCompiled", "WhiskHost")
                        pop!(dependencies, name, nothing)
                    end
                    TOML.print(add_entry(zip, "Project.toml"), Dict("deps" => dependencies); sorted = true)
                else
                    add_file(zip, project, "Project.toml")
                    manifest = Base.project_file_manifest_path(project)
                    manifest === nothing || add_file(zip, manifest, "Manifest.toml")
                end
            end
        finally
            close(zip)
        end
        mv(temporary, destination; force = true)
    end
    @info "Exported book to ZIP: $zip_path"
    return zip_path
end

"""
    import_zip(zip_path::String, target_dir::String="")

Import a book from a ZIP file created by export_zip.

# Arguments
- `zip_path::String`: Path to the ZIP file to import
- `target_dir::String`: Directory to extract to (default: uses zip filename)

# Returns
Path to the extracted book file.

# Examples
```julia
# Extract to directory named after zip file
book_path = import_zip("mybook.zip")

# Extract to specific directory
book_path = import_zip("mybook.zip", "/path/to/extract")
```
"""
function import_zip(zip_path::String, target_dir::String="")
    if !isfile(zip_path)
        error("ZIP file not found: $zip_path")
    end

    # Determine extraction directory
    if isempty(target_dir)
        zip_name = splitext(basename(zip_path))[1]
        target_dir = joinpath(dirname(zip_path), zip_name)
    end

    # Create target directory if it doesn't exist
    if !isdir(target_dir)
        mkpath(target_dir)
    elseif !isempty(readdir(target_dir))
        @warn "Target directory is not empty: $target_dir"
    end

    # Extract ZIP file
    run(`$(p7zip_jll.p7zip()) x -tzip -y -o$(target_dir) $(zip_path)`)
    book_file = joinpath(target_dir, basename(splitext(zip_path)[1]) * ".md")
    @info "Imported book from ZIP to: $book_file"
    return book_file, target_dir
end

# ============================================================================
# Typst / PDF Export
# ============================================================================

"""
    export_typst(file, book; output_dir="", style_path=nothing)

Export book to Typst markup. Uses `export_md_with_results` to generate markdown
with inlined outputs, then converts to Typst via CommonMark's `typst()` writer.

# Arguments
- `file::AbstractString`: Output .typ file path
- `book::Book`: Book to export
- `output_dir::String`: Directory for output files (default: auto)
- `style_path`: Custom style.typ path (default: loaded via `get_file_path`)
"""
function export_typst(file::AbstractString, book::Book; output_dir::String="", style_path=nothing)
    # Step 1: Generate markdown with results
    tmp_md = tempname() * ".md"
    export_md_with_results(tmp_md, book; output_dir=output_dir)

    # Step 2: Parse with CommonMark
    source = read(tmp_md, String)
    rm(tmp_md; force=true)

    parser = Bonito.bonito_parser()
    ast = parser(source)

    # Step 3: Convert to Typst markup
    typst_content = CommonMark.typst(ast)

    # Step 4: Load style template
    if style_path === nothing
        style_path, _ = get_file_path(book.folder, "style.typ")
    end
    style_content = if isfile(style_path)
        read(style_path, String)
    else
        ""
    end

    # Step 5: Write combined Typst file
    open(file, "w") do io
        if !isempty(style_content)
            println(io, style_content)
            println(io)
        end
        write(io, typst_content)
    end

    @info "Exported book to Typst: $file"
    return file
end

"""
    export_pdf(file, book; output_dir="", style_path=nothing)

Export book to PDF via Typst. Generates a .typ intermediate file,
then compiles it with `typst compile`.

# Arguments
- `file::AbstractString`: Output .pdf file path
- `book::Book`: Book to export
- `output_dir::String`: Directory for output files (default: auto)
- `style_path`: Custom style.typ path (default: loaded via `get_file_path`)
"""
function export_pdf(file::AbstractString, book::Book; output_dir::String="", style_path=nothing)
    # Generate .typ intermediate
    typ_file = tempname() * ".typ"
    export_typst(typ_file, book; output_dir=output_dir, style_path=style_path)

    # Compile with Typst
    try
        run(`$(Typst_jll.typst()) compile $(typ_file) $(file)`)
        @info "Exported book to PDF: $file"
    finally
        rm(typ_file; force=true)
    end

    return file
end
