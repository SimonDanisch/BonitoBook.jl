using Test, Bonito, BonitoBook

@testset "Plugins" begin
    notebook_text = """
    # Notes

    Some text.

    ---

    ```julia (editor=true, logging=false, output=true)
    1 + 1
    ```
    """
    slide_rule = ".slideshow-container"
    style_css(book::Book) = sprint(show, MIME"text/plain"(), book.style_eval.last_valid_output[])
    function new_notebook(dir, name)
        file = joinpath(dir, name * ".md")
        write(file, notebook_text)
        return file, BonitoBook.create_book_structure(file)
    end
    function rendered(dir, shown)
        page = joinpath(dir, "page.html")
        Bonito.export_static(page, App(() -> shown))
        return read(page, String)
    end
    examples = joinpath(@__DIR__, "..", "docs", "examples")

    mktempdir() do dir
        @testset "plugin for one call" begin
            file, folder = new_notebook(dir, "keyword")
            slides = BonitoBook.create_book(file; plugin = SlideshowBook)
            @test slides isa SlideshowBook
            css = style_css(slides.book)
            @test occursin(slide_rule, css)
            @test occursin("--editor-width: 80vw", css)
            # slides follow the theme of the browser, as the plain notebook does
            @test occursin("@media (prefers-color-scheme: dark)", css)
            @test !occursin("@media (max-width: 0px)", css)
            @test occursin("slideshow-container", rendered(dir, slides))
            # nothing is written, so the notebook stays a plain notebook
            @test !isfile(joinpath(folder, "book.jl"))
            plain = BonitoBook.create_book(file)
            @test plain isa Book
            @test !occursin(slide_rule, style_css(plain))
            @test !occursin("@media (max-width: 0px)", style_css(plain))

            branded = BonitoBook.create_book(file; plugin = book -> SlideshowBook(book; branding_text = "Lab"))
            @test branded.branding_text == "Lab"
        end

        @testset "the notebook's style.jl applies with a plugin" begin
            file, folder = new_notebook(dir, "styled")
            write(joinpath(folder, "style.jl"), """
            style = BonitoBook.generate_style(current_book(); editor_width = "55ch")
            Styles(style, Styles(CSS(".my-own-rule", "color" => "red")))
            """)
            css = style_css(BonitoBook.create_book(file))
            @test occursin(".my-own-rule", css) && !occursin(slide_rule, css)
            css = style_css(BonitoBook.create_book(file; plugin = SlideshowBook).book)
            @test occursin(".my-own-rule", css) && occursin(slide_rule, css)
            # an option set in style.jl wins over the plugin's default
            @test occursin("--editor-width: 55ch", css)
        end

        @testset "book.jl binds a notebook to a plugin" begin
            file, folder = new_notebook(dir, "bound")
            write(joinpath(folder, "book.jl"), "book -> SlideshowBook(book; branding_text = \"Lab meeting\")\n")
            slides = BonitoBook.create_book(file)
            @test slides isa SlideshowBook
            @test slides.branding_text == "Lab meeting"
            @test occursin(slide_rule, style_css(slides.book))
            @test BonitoBook.create_book(file; plugin = identity) isa Book
        end

        @testset "a plugin written in book.jl" begin
            file, folder = new_notebook(dir, "local")
            plugin_file = joinpath(folder, "book.jl")
            write(plugin_file, """
            struct NotesBook <: BonitoBook.AbstractBook
                book::BonitoBook.Book
                title::String
            end

            function Bonito.jsrender(session::Session, notes::NotesBook)
                setup = BonitoBook.standard_setup!(session, notes.book)
                content = DOM.main(DOM.h1(notes.title), notes.book.cells...; class = "lab-notes")
                return Bonito.jsrender(session, DOM.div(setup, content))
            end

            function BonitoBook.plugin_style(::NotesBook, book::BonitoBook.Book; kwargs...)
                css = Styles(CSS(".lab-notes", "max-width" => "60rem"))
                return Styles(BonitoBook.notebook_style(book; editor_width = "100%", kwargs...), css)
            end

            book -> NotesBook(book, "Lab notes")
            """)
            notes = BonitoBook.create_book(file)
            @test nameof(typeof(notes)) == :NotesBook
            css = style_css(notes.book)
            @test occursin(".lab-notes", css) && occursin("--editor-width: 100%", css)
            @test occursin("Lab notes", rendered(dir, notes))
            # the file has a module of its own, the cells do not see its names
            @test !isdefined(notes.book.runner.mod, :NotesBook)

            # the file is evaluated again only after it changed
            folder_plugin = BonitoBook.FolderPlugin(folder)
            plugin = BonitoBook.current_plugin!(folder_plugin)
            @test BonitoBook.current_plugin!(folder_plugin) === plugin
            evaluated = folder_plugin.mtime
            while mtime(plugin_file) == evaluated
                sleep(0.1)
                touch(plugin_file)
            end
            @test BonitoBook.current_plugin!(folder_plugin) !== plugin
            @test BonitoBook.current_plugin!(BonitoBook.FolderPlugin(mktempdir())) === identity
        end

        @testset "what is not a plugin" begin
            file, folder = new_notebook(dir, "errors")
            write(joinpath(folder, "book.jl"), """
            module AutoPluginBook
            using BonitoBook
            create_book(book::BonitoBook.Book; kwargs...) = book
            end
            """)
            @test_throws "A plugin is a function" BonitoBook.create_book(file)
            @test_throws "A plugin is a function" BonitoBook.create_book(file; plugin = BonitoBook)
            @test_throws "has to return an `AbstractBook`" BonitoBook.create_book(file; plugin = book -> 1)
            @test_throws MethodError BonitoBook.create_book(file; plugin = identity, branding_text = "Lab")
            @test_throws "A plugin is a function" BonitoBook.create_book(file; plugin = "SlideshowBook")
            @test_throws "branding_logo" BonitoBook.create_book(file; plugin = book -> SlideshowBook(book; branding_logo = "missing.svg"))
            # a book.jl that does not end with the plugin
            write(joinpath(folder, "book.jl"), "book -> SlideshowBook(book)\nlabel = \"slides\"\nnothing\n")
            @test_throws "A plugin is a function" BonitoBook.create_book(file)
        end

        @testset "the book.jl of the examples" begin
            copy = joinpath(dir, "examples")
            cp(examples, copy)
            slides = BonitoBook.create_book(joinpath(copy, "slideshow_example.md"))
            @test slides isa SlideshowBook
            @test slides.branding_text == "Makie.jl"
            @test isfile(slides.branding_logo)
            @test occursin(slide_rule, style_css(slides.book))

            canvas = BonitoBook.create_book(joinpath(copy, "draggable_example.md"))
            @test nameof(typeof(canvas)) == :DraggableBook
            @test occursin(".draggable-canvas", style_css(canvas.book))

            # Reusing the layout of an example: copy its book.jl into the folder of another notebook
            file, folder = new_notebook(dir, "reuse")
            cp(joinpath(examples, ".book-example-bbook", "book.jl"), joinpath(folder, "book.jl"))
            layout = BonitoBook.create_book(file)
            @test nameof(typeof(layout)) == :RealBook
            @test occursin(".real-book-container", style_css(layout.book))
            @test occursin("real-book-container", rendered(dir, layout))
        end
    end
end
