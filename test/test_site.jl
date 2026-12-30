using Test, Bonito, BonitoBook

@testset "Sites of several notebooks" begin
    julia_cell(code) = "```julia (editor=true, logging=false, output=true)\n$code\n```\n"
    function notebooks(dir)
        mkpath(dir)
        write(joinpath(dir, "01-intro.md"), "# Getting *started*\n\nFirst page.\n\n" * julia_cell("1 + 1"))
        write(joinpath(dir, "02-methods.md"), "```julia\n# not a heading\n```\n\n## Methods and `code`\n\n" * julia_cell("\"page-two-\" * string(6 * 7)"))
        write(joinpath(dir, "03-results.md"), "No heading here.\n\n" * julia_cell("sum(1:10)"))
        return dir
    end
    titles(routes) = [routes.routes[route].title for route in sort!(collect(keys(routes.routes)))]

    mktempdir() do root
        @testset "pages and their titles" begin
            dir = notebooks(joinpath(root, "titles"))
            routes = BonitoBook.notebook_site(dir; title = "My book")
            @test sort!(collect(keys(routes.routes))) == ["/", "/02-methods", "/03-results"]
            @test titles(routes) == ["Getting started · My book", "Methods and code · My book", "03-results · My book"]

            files = joinpath.(dir, ["03-results.md", "01-intro.md"])
            routes = BonitoBook.notebook_site(["Results" => files[1], files[2]])
            @test sort!(collect(keys(routes.routes))) == ["/", "/01-intro"]
            @test titles(routes) == ["Results", "Getting started"]

            @test_throws "at least one notebook" BonitoBook.notebook_site(String[])
            other = notebooks(joinpath(root, "other"))
            @test_throws "different file names" BonitoBook.notebook_site([files[1], files[2], joinpath(other, "01-intro.md")])
        end

        @testset "served pages" begin
            dir = notebooks(joinpath(root, "served"))
            server = Bonito.Server("127.0.0.1", 8931)
            try
                route!(server, BonitoBook.notebook_site(dir; title = "My book"))
                for route in ("/", "/02-methods", "/03-results")
                    response = Bonito.HTTP.get(Bonito.online_url(server, route); status_exception = false)
                    page = String(response.body)
                    @test response.status == 200
                    @test occursin("site-bar", page)
                    @test occursin("site-pager", page)
                    @test count("aria-current=\"page\"", page) == 1
                end
            finally
                close(server)
            end
        end

        @testset "static files" begin
            dir = notebooks(joinpath(root, "static"))
            site = joinpath(root, "site")
            routes = BonitoBook.notebook_site(dir; title = "My book")
            @test BonitoBook.export_site(site, routes) == site
            @test isfile(joinpath(site, "index.html"))
            page = read(joinpath(site, "02-methods", "index.html"), String)
            @test occursin("page-two-42", page)
            # the links work from any folder the site is served under
            @test occursin("href=\"../\"", page)
            @test occursin("href=\"../03-results\"", page)
            # a page closes its notebook
            for app in values(routes.routes)
                book = only(BonitoBook.shown_notebooks(app.session[]))
                @test !isopen(book.runner.task_queue)
                @test book.style_eval.close[]
            end

            # a layout of one's own
            layout = (site, index, notebook) -> DOM.div(DOM.h1("Page $index of $(length(site.pages))"; class = "own-layout"), notebook)
            BonitoBook.export_site(joinpath(root, "own"), BonitoBook.notebook_site(dir; layout))
            page = read(joinpath(root, "own", "03-results", "index.html"), String)
            @test occursin("Page 3 of 3", page)
            @test !occursin("site-bar", page)
        end

        @testset "a failed cell fails the export" begin
            dir = notebooks(joinpath(root, "failing"))
            write(joinpath(dir, "04-broken.md"), "# Broken\n\n" * julia_cell("error(\"boom\")"))
            failed = @test_throws ErrorException BonitoBook.export_site(joinpath(root, "failing-site"), BonitoBook.notebook_site(dir))
            problem = failed.value.msg
            @test occursin("/04-broken: 04-broken.md, cell 2", problem)
            @test occursin("boom", problem)
            @test !occursin("/02-methods", problem)
        end

        @testset "opening a notebook again leaves its file alone" begin
            dir = notebooks(joinpath(root, "unchanged"))
            file = joinpath(dir, "01-intro.md")
            close(BonitoBook.Book(file))    # the first time brings the file into the saved form
            saved = (read(file), mtime(file))
            sleep(1.1)
            book = BonitoBook.Book(file)
            @test (read(file), mtime(file)) == saved
            close(book)
            @test !isopen(book.runner.task_queue)
        end
    end
end
