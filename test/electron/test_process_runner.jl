isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

mktempdir() do directory
    sources = [
        "using BonitoBook, WGLMakie; getpid()",
        """
        slider = Bonito.Slider(1:10)
        ys = map(slider.value) do factor
            factor .* [1.0, 2.0, 3.0]
        end
        fig = Figure(size=(420, 300))
        ax = Axis(fig[1, 1]; limits=(0, 4, 0, 34))
        lines!(ax, 1:3, ys)
        DOM.div(slider, DOM.span(slider.value; class="slider-echo"), fig)
        """,
        "println(\"waiting\"); sleep(60); 99",
        "println(\"busy\"); sleep(0.35); deadline = time() + 40; while time() < deadline end; 99",
        "getpid()",
        "current_book()",
    ]
    body = join(TH.julia_cell(source; id, show_logging=true) for (id, source) in enumerate(sources))
    file = TH.write_book(directory, "process-runner"; body)
    book = BonitoBook.Book(file; execution=:subprocess)
    ctx = TH.open_book(book)
    results = Pair{String,Bool}[]

    function check(name, predicate; timeout=10.0)
        passed = TH.wait_for(ctx, predicate; timeout)
        push!(results, name => passed)
        passed || error("Timed out checking $name")
    end
    run(id) = TH.eval_js(ctx, "document.getElementById('$id-container').querySelector('.run-cell').click()")
    output(id) = "document.getElementById('$id-container').querySelector('.cell-output')"
    canvases = "document.querySelectorAll('canvas[data-jp-suppress-context-menu]').length"
    function move_slider(value)
        check("Slider output has initialized", """
            (() => {
                const id = $(output(2)).querySelector('[data-bonito-remote]')?.dataset.bonitoRemote;
                return Bonito.Sessions.SESSIONS[id]?.[1] === "delete";
            })()
        """)
        TH.eval_js(ctx, """
            (() => {
                const slider = $(output(2)).querySelector('input[type=range]');
                slider.value = $value;
                slider.dispatchEvent(new Event('input', {bubbles:true}));
                slider.dispatchEvent(new Event('change', {bubbles:true}));
            })()
        """)
        check("Slider reports $value", "document.querySelector('.slider-echo')?.textContent === '$value'")
    end

    try
        check("Monaco is ready", "document.querySelectorAll('.monaco-editor').length === $(length(sources))")
        run(1)
        check("Cell returns a different process ID",
              "Number($(output(1)).innerText) > 0 && Number($(output(1)).innerText) !== $(getpid())"; timeout=180.0)
        kernel = book.runner.process.kernel
        pid = kernel.worker.proc_pid
        run(2)
        check("Slider and first plot mount", "$canvases === 1 && !!document.querySelector('.slider-echo')"; timeout=90.0)
        for value in (2, 8, 4, 10, 5, 1, 7, 3, 9, 6, 2, 7)
            move_slider(value)
        end

        extra = TH.insert_julia_cell!(ctx, "scatter(1:5, 1:5)"; pos=:end)
        check("New Julia cell mounts", "!!document.getElementById('$(extra.uuid)-container')")
        BonitoBook.run!(extra.editor)
        check("Second WGLMakie plot mounts", "$canvases === 2")
        for n in 1:3
            previous = TH.eval_js(ctx, "$(output(2)).querySelector('[data-bonito-remote]').dataset.bonitoRemote")
            run(2)
            check("Replacement plot $n mounts",
                  "$canvases === 2 && ($(output(2)).querySelector('[data-bonito-remote]')?.dataset.bonitoRemote ?? '$previous') !== '$previous'")
            move_slider(8 - n)
        end
        TH.eval_js(ctx, "document.getElementById('$(extra.uuid)-container').querySelector('[title=\"Delete cell\"]').click()")
        check("Deleting the second plot leaves the first", "$canvases === 1 && !document.getElementById('$(extra.uuid)-container')")
        move_slider(4)

        run(6)
        check("A cell is told where the Book is", "$(output(6)).textContent.includes('execution = :inprocess')")
        check("The trace of an error ends with the cell",
              "$(output(6)).textContent.includes('top-level scope') && !$(output(6)).textContent.includes('evaluate_remote_cell')")
        report = try
            BonitoBook.export_md_with_results(joinpath(directory, "report.md"), book)
            "exported"
        catch err
            sprint(showerror, err)
        end
        push!(results, "A report says that the values are in the other process" => occursin("execution = :inprocess", report))

        run(3)
        check("Sleeping cell starts", "document.getElementById('3-container').innerText.includes('waiting')")
        TH.eval_js(ctx, "document.querySelector('.interrupt-cell').click()")
        check("Interrupt reaches the cell", "$(output(3)).textContent.includes('InterruptException')")
        run(5)
        check("Interrupt preserves the worker", "Number($(output(5)).innerText) === $pid")

        run(4)
        check("Non-yielding cell is about to start", "document.getElementById('4-container').innerText.includes('busy')")
        sleep(0.5)
        TH.eval_js(ctx, "document.querySelector('.stop-all').click()")
        stopped = TH.Bonito.wait_for(() -> !BonitoBook.Malt.isrunning(kernel.worker); timeout=8) === :success
        push!(results, "Stop terminates the hung process" => stopped)
        stopped || error("Notebook process did not stop")
        run(5)
        check("Run starts a fresh process",
              "Number($(output(5)).innerText) > 0 && Number($(output(5)).innerText) !== $pid"; timeout=60.0)
        push!(results, "No browser errors" => isempty(TH.js_errors(ctx)))
    finally
        TH.report!("Subprocess runner", results)
        TH.shutdown(ctx)
    end
end

# A plugin that shows the results of all cells runs them in its constructor,
# before the notebook has a page. The separate process starts with the page.
mktempdir() do directory
    sources = ["getpid()", "6 * 7"]
    body = join(TH.julia_cell(source; id) for (id, source) in enumerate(sources))
    file = TH.write_book(directory, "run-all-before-page"; body)
    book = BonitoBook.Book(file; execution=:subprocess)
    BonitoBook.run_all!(book)
    results = Pair{String,Bool}[]
    push!(results, "Cells wait for the page" =>
        (all(cell -> cell.editor.loading[], book.cells) && isnothing(book.runner.process.kernel)))
    ctx = TH.open_book(book)
    output(id) = "document.getElementById('$id-container').querySelector('.cell-output').innerText.trim()"
    try
        ran = TH.wait_for(ctx, "Number($(output(1))) > 0 && Number($(output(1))) !== $(getpid()) && $(output(2)) === '42'"; timeout=180.0)
        push!(results, "Cells queued before the page run when it opens" => ran)
        push!(results, "No browser errors" => isempty(TH.js_errors(ctx)))
    finally
        TH.report!("Run all before the page", results)
        TH.shutdown(ctx)
    end
end
