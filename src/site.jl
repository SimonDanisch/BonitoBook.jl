"""
    SitePage

A page of a `NotebookSite`: the notebook `file`, the `title` that links to the
page show, and the `route` of the page.
"""
struct SitePage
    title::String
    route::String
    file::String
end

"""
    NotebookSite

The `pages` of a site made with `notebook_site`, in reading order, and the
`title` of the site. A layout draws the navigation from it.
"""
struct NotebookSite
    title::String
    pages::Vector{SitePage}
end

# Headings may contain inline Markdown: links keep their text, emphasis and code lose their marks
plain_heading(heading) = strip(replace(heading, r"\[([^\]]*)\]\([^)]*\)" => s"\1", r"[`*_]" => ""))

"""
    first_heading(markdown)

The text of the first heading in `markdown`, `nothing` without one. Lines of
fenced code are not headings.
"""
function first_heading(markdown::AbstractString)
    in_code = false
    for line in eachline(IOBuffer(markdown))
        if startswith(lstrip(line), "```")
            in_code = !in_code
        elseif !in_code
            heading = match(r"^#{1,6}\s+(.+?)\s*$", line)
            isnothing(heading) || return plain_heading(heading[1])
        end
    end
    return nothing
end

page_name(file::AbstractString) = first(splitext(basename(file)))
page_name(entry::Pair) = page_name(last(entry))

"""
    page_title(file)

The title of a notebook in the navigation of a site: the first heading of a
Markdown notebook, or the name of the file.
"""
function page_title(file::AbstractString)
    if endswith(lowercase(file), ".md")
        for cell in load_book(file)
            cell.language == "markdown" || continue
            heading = first_heading(cell.source)
            isnothing(heading) || return heading
        end
    end
    return page_name(file)
end

SitePage(file::AbstractString, route::AbstractString) = SitePage(page_title(file), route, abspath(file))
SitePage(entry::Pair, route::AbstractString) = SitePage(String(first(entry)), route, abspath(last(entry)))

"""
    notebook_files(folder)

The Markdown notebooks in `folder`, sorted by name.
"""
function notebook_files(folder::AbstractString)
    return [joinpath(folder, name) for name in readdir(folder) if endswith(lowercase(name), ".md") && !startswith(name, ".")]
end

"""
    notebook_site(notebooks; title = "", plugin = nothing, layout = site_page)

Return Bonito `Routes` with one page per notebook, linked to each other.
The first notebook is the page at `/`, the others are at `/<file name>`.

`notebooks` is a list of files in reading order, or a folder, which stands for
its Markdown notebooks sorted by name. A link to a page shows the first heading
of its notebook. To set it, pass `"Title" => file`.

    using BonitoBook, BonitoBook.Bonito

    routes = BonitoBook.notebook_site(["intro.md", "methods.md", "results.md"]; title = "My book")

    # serve the pages
    server = Bonito.Server("127.0.0.1", 8080)
    route!(server, routes)

    # or write them as static files
    BonitoBook.export_site("build", routes)

A page opens its notebook and runs all cells when it is requested. `plugin`
works as in `book`. `layout` is a function of the `NotebookSite`, the index of
the page and the notebook to show, and returns the page: the default is
`site_page`, which adds a bar with the list of pages and links to the previous
and next page.
"""
function notebook_site(notebooks::AbstractVector; title::AbstractString = "", plugin = nothing, layout = site_page)
    isempty(notebooks) && error("A site needs at least one notebook.")
    pages = [SitePage(entry, index == 1 ? "/" : "/" * page_name(entry)) for (index, entry) in enumerate(notebooks)]
    allunique(page.route for page in pages) || error(
        "Two notebooks of a site need different file names, got: " * join((basename(page.file) for page in pages), ", ")
    )
    site = NotebookSite(String(title), pages)
    routes = Routes()
    for (index, page) in enumerate(pages)
        window_title = isempty(site.title) || index == 1 && page.title == site.title ? page.title : "$(page.title) · $(site.title)"
        routes[page.route] = App(; title = window_title) do session::Session
            shown = InlineBook(page.file; plugin)
            # The notebook of a page ends with the page
            on(session.on_close) do closed
                closed && close(shown.book)
                return
            end
            return layout(site, index, shown)
        end
    end
    return routes
end

notebook_site(folder::AbstractString; kwargs...) = notebook_site(notebook_files(folder); kwargs...)

page_link(page::SitePage, content...; attributes...) = DOM.a(content...; href = Bonito.Link(page.route), attributes...)

# A link to the page before or after: without such a page it keeps its place and does nothing
step_link(::Nothing, symbol, label) = DOM.span(symbol; class = "site-step", ariaHidden = "true")
step_link(page::SitePage, symbol, label) = page_link(page, symbol; class = "site-step", ariaLabel = "$label: $(page.title)", title = page.title)

neighbor(site::NotebookSite, index::Integer) = checkbounds(Bool, site.pages, index) ? site.pages[index] : nothing

function site_bar(site::NotebookSite, index::Integer)
    entries = map(enumerate(site.pages)) do (page_index, page)
        return DOM.li(page_link(page, page.title; ariaCurrent = page_index == index ? "page" : "false"))
    end
    home = first(site.pages)
    return DOM.nav(
        page_link(home, isempty(site.title) ? home.title : site.title; class = "site-title"),
        DOM.details(DOM.summary("Pages"), DOM.ol(entries...); class = "site-contents"),
        step_link(neighbor(site, index - 1), "‹", "Previous page"),
        step_link(neighbor(site, index + 1), "›", "Next page");
        class = "site-bar", ariaLabel = "Pages",
    )
end

pager_link(::Nothing, label, class) = DOM.span(; class)
pager_link(page::SitePage, label, class) = page_link(page, DOM.small(label), page.title; class)

function site_pager(site::NotebookSite, index::Integer)
    return DOM.nav(
        pager_link(neighbor(site, index - 1), "Previous", "site-previous"),
        pager_link(neighbor(site, index + 1), "Next", "site-next");
        class = "site-pager", ariaLabel = "Previous and next page",
    )
end

# The navigation uses the variables of the notebook's theme, so it follows light and dark with it
function site_style()
    link = ("color" => "inherit", "text-decoration" => "none")
    return Styles(
        CSS(".notebook-site", "--header-height" => "44px", "font-family" => "var(--text-font)", "color" => "var(--text-primary)"),
        CSS(".site-bar",
            "position" => "sticky", "top" => "0", "z-index" => "var(--z-menu)", "box-sizing" => "border-box",
            "height" => "var(--header-height)", "display" => "flex", "align-items" => "center", "gap" => "8px",
            "padding" => "0 16px", "background-color" => "var(--bg-primary)",
            "border-bottom" => "1px solid var(--border-primary)", "font-size" => "14px"),
        CSS(".site-title", link..., "font-weight" => "600", "margin-right" => "auto",
            "overflow" => "hidden", "text-overflow" => "ellipsis", "white-space" => "nowrap"),
        CSS(".site-contents", "position" => "relative"),
        CSS(".site-contents summary, .site-step",
            link..., "display" => "flex", "align-items" => "center", "justify-content" => "center",
            "box-sizing" => "border-box", "height" => "28px", "min-width" => "28px", "padding" => "0 10px",
            "border" => "1px solid var(--border-primary)", "border-radius" => "var(--border-radius-small)",
            "cursor" => "pointer", "user-select" => "none", "list-style" => "none"),
        CSS(".site-contents summary::-webkit-details-marker", "display" => "none"),
        CSS(".site-contents summary:hover, a.site-step:hover, .site-contents a:hover", "background-color" => "var(--hover-bg)"),
        CSS("span.site-step", "opacity" => "0.35", "cursor" => "default"),
        CSS(".site-contents ol",
            "position" => "absolute", "right" => "0", "top" => "calc(100% + 6px)", "margin" => "0", "padding" => "6px",
            "list-style" => "none", "width" => "max-content", "min-width" => "14rem", "max-width" => "min(26rem, 90vw)",
            "max-height" => "70vh", "overflow-y" => "auto", "background-color" => "var(--bg-primary)",
            "border" => "1px solid var(--border-primary)", "border-radius" => "var(--border-radius-large)",
            "box-shadow" => "var(--shadow-soft)"),
        CSS(".site-contents a", link..., "display" => "block", "padding" => "6px 10px", "border-radius" => "var(--border-radius-small)"),
        CSS(".site-contents a[aria-current=page]", "color" => "var(--accent-blue)", "font-weight" => "600"),
        # A plain notebook is a column as wide as in its own page, and the pager below has that width too
        CSS(".site-notebook .inline-book, .site-pager", "box-sizing" => "border-box", "width" => "min(var(--editor-width), 100vw - 2rem)"),
        CSS(".site-pager", "display" => "flex", "gap" => "16px", "margin" => "32px auto 48px"),
        CSS(".site-pager > *", "flex" => "1 1 0", "min-width" => "0"),
        CSS(".site-pager a",
            link..., "padding" => "12px 16px", "border" => "1px solid var(--border-primary)",
            "border-radius" => "var(--border-radius-large)"),
        CSS(".site-pager a:hover", "border-color" => "var(--accent-blue)"),
        CSS(".site-pager small", "display" => "block", "color" => "var(--text-secondary)", "margin-bottom" => "2px"),
        CSS(".site-next", "text-align" => "right"),
        CSS("@media print", CSS(".site-bar, .site-pager", "display" => "none")),
    )
end

"""
    site_page(site::NotebookSite, index, notebook)

The default layout of a page of `notebook_site`: a bar with the title of the
site, the list of pages and links to the previous and next page, then the
notebook, then the previous and next page with their titles.
"""
function site_page(site::NotebookSite, index::Integer, notebook)
    return DOM.div(site_style(), site_bar(site, index), DOM.div(notebook; class = "site-notebook"),
                   site_pager(site, index); class = "notebook-site")
end

"The cells of `book` that failed, as text for a report."
function failed_cells(book::Book)
    return [
        "$(basename(book.file)), cell $index: $(sprint(showerror, cell.editor.output[].error))"
        for (index, cell) in enumerate(book.cells) if cell.editor.output[] isa InteractiveError
    ]
end

page_problems(route, ::Nothing) = ["$route: the page was not rendered"]

function page_problems(route, session::Session)
    render_error = session.init_error[]
    isnothing(render_error) || return ["$route: $(sprint(showerror, render_error))"]
    return ["$route: $problem" for book in shown_notebooks(session) for problem in failed_cells(book)]
end

"""
    export_site(dir, routes)

Write the pages of `routes` to `dir` as static files, like
`Bonito.export_static`, and throw if a page could not be rendered or a cell of
a notebook on it failed. The error lists every problem with its route, notebook
and cell. `routes` come from `notebook_site`, or are any Bonito `Routes` whose
pages show notebooks.
"""
function export_site(dir::AbstractString, routes::Routes)
    Bonito.export_static(String(dir), routes)
    problems = String[]
    for route in sort!(collect(keys(routes.routes)))
        append!(problems, page_problems(route, routes.routes[route].session[]))
    end
    isempty(problems) || error("The site in $dir has pages with problems:\n" * join(problems, "\n"))
    return dir
end
