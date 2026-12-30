using BonitoBook, Test

@testset "External Markdown edits" begin
    mktempdir() do directory
        file = joinpath(directory, "sync.md")
        code(id, source; language="julia", logging=false) =
            "```$language (editor=true, logging=$logging, output=true, id=$id)\n$source\n```\n"
        write(file, code(1, "1") * code(2, "2") * code(3, "3"))
        chmod(file, 0o640)
        mode = filemode(file)
        book = BonitoBook.Book(file)
        @test filemode(file) == mode
        session = BonitoBook.Bonito.Session()
        try
            first_cell, kept, removed = book.cells
            BonitoBook.setup_editor_callbacks!(session, book, kept)
            kept.editor.output[] = :previous_output
            replacement = code(30, "# Added text"; language="markdown") *
                code(2, "error(\"external saves do not execute Julia\")"; logging=true) *
                code(1, "1")
            write(file, replacement)
            BonitoBook.apply_file_changes!(book)

            @test [cell.uuid for cell in book.cells] == [30, 2, 1]
            @test book.cells[2] === kept
            @test book.cells[3] === first_cell
            @test !(removed in book.cells)
            @test kept.editor.output[] === :previous_output
            @test kept.editor.show_logging[]
            @test book.cells[1].editor.runner.folder == book.folder
            @test book.cell_id_counter[] == 31
            @test read(file, String) == replacement
            @test isempty(readdir(joinpath(book.folder, ".versions")))

            # A change in the language replaces the editor and its evaluator.
            write(file, code(2, "# Converted"; language="markdown"))
            BonitoBook.apply_file_changes!(book)
            @test only(book.cells).language == "markdown"
            @test only(book.cells) !== kept
        finally
            close(session)
            close(book.runner)
            book.style_eval.close[] = true
        end
    end
end

# A save stores the hash of the new file and then replaces the file. The watcher runs in
# another task, on any thread, and must not see one without the other: it would take the
# save for an edit from outside and set the cells back to the file it read.
@testset "The watcher does not undo a save" begin
    mktempdir() do directory
        file = joinpath(directory, "save.md")
        write(file, "```julia (editor=true, logging=false, output=true, id=1)\n0\n```\n")
        book = BonitoBook.Book(file)
        editor = only(book.cells).editor
        running = Threads.Atomic{Bool}(true)
        watcher = Threads.@spawn while running[]
            BonitoBook.apply_file_changes!(book)
            yield()
        end
        undone = 0
        try
            for round in 1:500
                editor.source[] = string(round)
                BonitoBook.save(book)
                yield()
                undone += editor.source[] != string(round)
            end
        finally
            running[] = false
            wait(watcher)
            close(book)
        end
        @test undone == 0
    end
end
