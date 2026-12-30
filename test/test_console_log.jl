using BonitoBook, Test
using BonitoBook: ConsoleLog, LogEntry

@testset "Console log" begin
    @testset "keeps the newest entries within its cap" begin
        log = ConsoleLog(; byte_cap = 10)
        foreach(id -> push!(log, LogEntry(id, "abcd", 0.0)), 1:5)
        @test [entry.cell_id for entry in log[]] == [4, 5]
        # an entry larger than the cap stays, so that the newest output is always there
        push!(log, LogEntry(6, "longer than the cap", 0.0))
        @test [entry.cell_id for entry in log[]] == [6]
        @test isempty(empty!(log)[])
    end

    # The reader of the host's output and the relay of the output of the notebook's
    # process append at once, on different threads.
    @testset "takes entries from several threads" begin
        log = ConsoleLog()
        seen = Ref(0)
        BonitoBook.Bonito.on(entries -> seen[] = length(entries), log.entries)
        per_writer = 5_000
        writers = map(1:2) do writer
            Threads.@spawn foreach(_ -> push!(log, LogEntry(writer, "x", 0.0)), 1:per_writer)
        end
        foreach(wait, writers)
        entries = log[]
        @test count(entry -> entry.cell_id == 1, entries) == per_writer
        @test count(entry -> entry.cell_id == 2, entries) == per_writer
        @test seen[] == 2 * per_writer
    end
end
