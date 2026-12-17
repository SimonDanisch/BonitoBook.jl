isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

mktempdir() do directory
    failing_file = joinpath(directory, "failing example.jl")
    write(failing_file, "error(\"This cell failed on purpose\")\n")
    fixture = TH.write_book(directory, "cell-error"; body=TH.julia_cell("include($(repr(failing_file)))"))
    ctx = TH.open_book(fixture)
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    try
        TH.click_mouse(ctx, ".run-all")
        rendered = TH.wait_for(ctx, """
            document.querySelector('.interactive-error-widget')?.textContent.includes('This cell failed on purpose')
            """; timeout=15)
        check("Run all displays the cell error", rendered)
        rendered || error("The failing cell did not display an error")

        header = ".interactive-error-widget .collapsible-header"
        TH.eval_js(ctx, "document.querySelector($(repr(header))).scrollIntoView({block:'center', behavior:'instant'}); true")
        check("The stacktrace starts collapsed", TH.eval_js(ctx, """
            document.querySelector($(repr(header))).getAttribute('aria-expanded') === 'false'
            """))
        TH.click_mouse(ctx, header)
        check("Clicking opens the stacktrace", TH.wait_for(ctx, """
            document.querySelector($(repr(header))).getAttribute('aria-expanded') === 'true'
            """))
        TH.keyboard(ctx, "Space")
        check("The focused stacktrace button collapses from the keyboard", TH.wait_for(ctx, """
            document.querySelector($(repr(header))).getAttribute('aria-expanded') === 'false'
            """))
        TH.click_mouse(ctx, header)
        check("Clicking reopens the stacktrace", TH.wait_for(ctx, """
            document.querySelector($(repr(header))).getAttribute('aria-expanded') === 'true'
            """))

        toggle = "button[title='Toggle stacktrace filtering']"
        stacktrace_lines = "document.querySelectorAll('.stacktrace-content br').length"
        filtered_lines = TH.eval_js(ctx, stacktrace_lines)
        TH.click_mouse(ctx, toggle)
        check("Clicking the filter reveals additional stacktrace lines",
            TH.wait_for(ctx, "$stacktrace_lines > $filtered_lines"))
        TH.emit_screenshot(ctx; label="Cell error and stacktrace")

        link = ".error-file-link[title*='failing example.jl']"
        TH.eval_js(ctx, "document.querySelector($(repr(link))).scrollIntoView({block:'center', behavior:'instant'}); true")
        TH.click_mouse(ctx, link)
        check("Clicking a stack frame opens the source tab", TH.wait_for(ctx, """
            document.querySelector('.book-file-panel.open .bw-tab-label')?.textContent === 'failing example.jl'
            """))
        check("The error controls produce no browser errors", isempty(TH.js_errors(ctx)))
    finally
        TH.report!("Cell error controls", results)
        TH.shutdown(ctx)
    end
end
