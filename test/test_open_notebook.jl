using Test, Logging, Bonito, BonitoBook

@testset "Opening notebooks" begin
    mktempdir() do dir
        @testset "a Jupyter notebook is imported next to itself" begin
            notebook = joinpath(mkpath(joinpath(dir, "jupyter")), "sunny.ipynb")
            cp(joinpath(@__DIR__, "..", "docs", "examples", "sunny.ipynb"), notebook)
            jupyter = read(notebook)
            book = BonitoBook.Book(notebook)
            @test read(notebook) == jupyter
            @test book.file == joinpath(dirname(notebook), "sunny.md")
            @test isfile(book.file)
            # the Markdown notebook is the one that opens from now on
            again = BonitoBook.Book(notebook)
            @test again.file == book.file
            @test length(again.cells) == length(book.cells)
            @test read(notebook) == jupyter
        end

        @testset "a wrong file name creates nothing" begin
            @test_throws "not a markdown, zip or ipynb file" BonitoBook.Book(joinpath(dir, "notes.txt"))
            @test !isfile(joinpath(dir, "notes.txt"))
            @test_throws "There is no ZIP file" BonitoBook.Book(joinpath(dir, "missing.zip"))
            @test !isfile(joinpath(dir, "missing.zip"))
            @test_throws "There is no Jupyter notebook" BonitoBook.Book(joinpath(dir, "missing.ipynb"))
        end

        @testset "a configuration folder made by hand" begin
            shared = mkpath(joinpath(dir, "shared"))
            file = joinpath(shared, "notes.md")
            write(file, "# Notes\n")
            folder = mkpath(joinpath(shared, ".bbook"))
            write(joinpath(folder, "style.jl"), "style = BonitoBook.generate_style(current_book())\nstyle\n")
            book = @test_logs min_level = Logging.Warn BonitoBook.Book(file)
            @test book.folder == folder
            @test isfile(joinpath(folder, "meta.toml"))
            @test book.style_eval.last_valid_output[] isa Styles
            # style.jl has a module of its own: the cells do not see its variables
            @test !isdefined(book.runner.mod, :style)
        end

        @testset "a style.jl that fails" begin
            file = joinpath(mkpath(joinpath(dir, "broken")), "notes.md")
            write(file, "# Notes\n")
            folder = BonitoBook.create_book_structure(file)
            write(joinpath(folder, "style.jl"), "BonitoBook.generate_style(current_book(); editor_fontsize = 16)\n")
            book = @test_logs (:warn, r"Error evaluating") (:warn, r"did not evaluate to a `Styles`") match_mode = :any BonitoBook.Book(file)
            # the page gets the default style, and the error for its popup
            @test book.style_eval.last_valid_output[] isa Styles
            @test book.style_eval.current_output[] isa Exception
            # the message names the keyword and does not print the notebook
            message = sprint(showerror, book.style_eval.current_output[])
            @test occursin("editor_fontsize", message)
            @test length(message) < 3000
        end
    end
end
