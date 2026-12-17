module Website

using BonitoBook
using BonitoBook.Bonito
using LazyArtifacts
using Markdown

# Asset helpers
function asset_path(files...)
    path = normpath(joinpath(@__DIR__, "assets", files...))
    return path
end

const LOGO = Asset(asset_path("bonitobook-logo.svg"))

function notebook(path; replace_style=false)
    inline = BonitoBook.InlineBook(path; replace_style)
    book = inline.book
    while !(book isa BonitoBook.Book) && hasproperty(book, :book)
        book = book.book
    end
    if book isa BonitoBook.Book
        for (index, cell) in enumerate(book.cells)
            output = cell.editor.output[]
            output isa BonitoBook.InteractiveError || continue
            error("$(basename(path)), cell $index: $(sprint(showerror, output.error))")
        end
    end
    return inline
end

# Include components
include("components.jl")
include("index.jl")
include("examples.jl")
include("howto.jl")
include("blog.jl")

function create_routes()
    routes = Routes(
        "/" => App(index, title="BonitoBook"),
        "/examples" => App(examples, title="Examples"),
        "/howto" => App(howto, title="How-to guides"),
        "/blog" => App(blog, title="Blog"),
    )
    add_example_routes!(routes)
    add_howto_routes!(routes)
    add_blogposts!(routes)
    for app in values(routes.routes)
        app.favicon = LOGO
    end
    return routes
end

function export_site(dir, routes=create_routes())
    Bonito.export_static(dir, routes)
    for (route, app) in routes.routes
        session = app.session[]
        isnothing(session) && error("Docs route $route did not render")
        render_error = session.init_error[]
        if !isnothing(render_error)
            error("Docs route $route failed to render\n$(sprint(showerror, render_error))")
        end
    end
    export_katex_fonts(dir)
    font = Asset(asset_path("fonts", "source-sans-3.woff2"))
    font_dir = dirname(Bonito.url(AssetFolder(dir, dir), font))
    license = "SourceSans3-OFL.txt"
    cp(asset_path("fonts", license), joinpath(dir, font_dir, license); force=true)
    return dir
end

function export_katex_fonts(dir)
    # Bonito exports the stylesheet as an asset. Its font URLs are relative
    # to that stylesheet, so include the matching distribution's fonts there.
    assets = AssetFolder(dir, dir)
    stylesheet = joinpath(dir, Bonito.url(assets, Bonito.KaTeXCSS))
    distribution = joinpath(artifact"katex", "package")
    for font in eachmatch(r"url\((fonts/[^)]+)\)", read(stylesheet, String))
        relative = only(font.captures)
        destination = joinpath(dirname(stylesheet), relative)
        mkpath(dirname(destination))
        cp(joinpath(distribution, "dist", relative), destination; force=true)
    end
    cp(joinpath(distribution, "LICENSE"), joinpath(dirname(stylesheet), "KaTeX-LICENSE"); force=true)
    return nothing
end

end
