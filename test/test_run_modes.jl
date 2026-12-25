using PlutoDependencyExplorer

@testset "Optional dependency order" begin
    @test Base.get_extension(BonitoBook, :BonitoBookPlutoDependencyExplorerExt) !== nothing
    mktempdir() do directory
        path = joinpath(directory, "dependencies.md")
        open(path, "w") do io
            for (id, source) in enumerate(("y = x + 1", "x = 2", "z = y * 3", "100"))
                BonitoBook.write_code_fence(io, "julia (id=$id)", source)
            end
        end
        book = BonitoBook.Book(path; run_mode=:dependency_order)
        try
            first, dependency, dependent, unrelated = [cell.editor for cell in book.cells]
            @test BonitoBook.run_plan(Val(:dependency_order), book, [first]) == [dependency, first, dependent]
            BonitoBook.run!(first)
            @test BonitoBook.Bonito.wait_for(() -> !isnothing(dependent.output[])) === :success
            @test dependent.output[].value == 9
            @test unrelated.output[] === nothing
            dependency.source[] = "x = y + 1"
            @test_throws PlutoDependencyExplorer.CyclicReferenceError BonitoBook.run_plan(Val(:dependency_order), book, [first])
        finally
            close(book.runner)
            book.style_eval.close[] = true
        end
    end
end
