isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

let results = Pair{String,Bool}[]
    select_code = ".cell-editor .monaco-editor-div.language-julia"
    editor_instance = "document.querySelector($(TH.JSON.json(select_code)))._editor_instance"
    selected_suggestion = "document.querySelector('.suggest-widget.visible .monaco-list-row.focused')"

    for completions in (false, true)
        mktempdir() do directory
            file = TH.write_book(directory, "completion"; body=TH.julia_cell("1"))
            ctx = TH.open_book(BonitoBook.Book(file; completions))
            try
                TH.set_window_size(ctx, 1280, 900)
                @assert TH.wait_for(ctx, "Boolean(document.querySelector($(TH.JSON.json(select_code)))?._editor_instance)")
                TH.click_mouse(ctx, TH.Input.Sel("$select_code .monaco-editor"; rel=(0.2, 0.5)))
                Core.eval(ctx.book.runner.mod, :(bonitobook_completion_fixture = 1))
                TH.select_all(ctx)
                TH.insert_text(ctx, "bonitobook_completion_fixt")
                TH.keyboard(ctx, "Space"; modifiers=["control"])
                julia_suggestion = TH.wait_for(ctx, "$selected_suggestion?.textContent.includes('bonitobook_completion_fixture')"; timeout=3.0)
                push!(results, "Julia-backed completion enabled=$completions" => (julia_suggestion == completions))
                TH.keyboard(ctx, "Escape")

                for (prefix, name, symbol, accept) in (
                    (raw"\alp", raw"\alpha", "α", "Tab"),
                    (raw"\_1", raw"\_1", "₁", "Enter"),
                    (raw"\in", raw"\in", "∈", "Tab"),
                    (raw"\:smile:", raw"\:smile:", "😄", "Enter"),
                )
                    TH.select_all(ctx)
                    TH.insert_text(ctx, prefix)
                    TH.keyboard(ctx, "Space"; modifiers=["control"])
                    suggestion = TH.wait_for(ctx, "$selected_suggestion?.textContent.includes($(TH.JSON.json(name)))")
                    push!(results, "$prefix suggestion with Julia-backed completion enabled=$completions" => suggestion)
                    if prefix == raw"\alp" && !completions
                        TH.emit_screenshot(ctx; label="release-browser-completion")
                    end
                    TH.keyboard(ctx, accept)
                    inserted = TH.wait_for(ctx, "$editor_instance.then(e => e.getValue() === $(TH.JSON.json(symbol)))")
                    push!(results, "$prefix inserts $symbol on $accept with Julia-backed completion enabled=$completions" => inserted)
                    TH.keyboard(ctx, "Escape")
                end
            finally
                TH.shutdown(ctx)
            end
        end
    end
    TH.report!("Julia and browser-side code completions", results)
    all(last, results) || error("Editor completion failed")
end
