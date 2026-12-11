@testset "HTML export includes a Markdown download" begin
    mktempdir() do directory
        path = joinpath(directory, "notebook.md")
        write(path, "# Original notebook\n")
        book = BonitoBook.Book(path)
        try
            BonitoBook.run_all!(book)
            source = read(path)
            only(book.cells).editor.source[] = "# Updated notebook"
            html = joinpath(directory, "output", "index.html")
            mkpath(dirname(html))
            BonitoBook.export_html(html, book)

            @test read(path) == source
            page = read(html, String)
            @test occursin("download=\"notebook.md\"", page)
            download = match(r"data:text/markdown;base64,([A-Za-z0-9+/=]+)", page)
            @test download !== nothing
            @test occursin("# Updated notebook", String(BonitoBook.base64decode(only(download.captures))))
        finally
            close(book.runner)
            book.style_eval.close[] = true
        end
    end
end
