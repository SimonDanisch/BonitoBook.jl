isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

let
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    initial = "[1 2; 3 4]"
    ctx = TH.open_book(TH.write_book(mktempdir(), "adjoint"; body=TH.julia_cell(initial)))
    editor = "document.querySelector('.language-julia')._editor_instance"
    focus() = TH.click_mouse(ctx, TH.Input.Sel(".language-julia .monaco-editor"; rel=(0.2, 0.5)))
    function source_is(text)
        matches = TH.wait_for(ctx, "$editor.then(e => e.getValue() === $(TH.JSON.json(text)))")
        matches || @info "Unexpected Julia editor contents" expected=text actual=TH.eval_js(ctx, "$editor.then(e => e.getValue())")
        return matches
    end
    function replace_source(text)
        TH.select_all(ctx)
        TH.keyboard(ctx, "Backspace")
        isempty(text) || TH.insert_text(ctx, text)
    end
    try
        focus()
        TH.wait_for(ctx, "$editor.then(e => e.hasTextFocus())") || error("Julia cell did not receive focus")
        TH.keyboard(ctx, "End")
        TH.insert_text(ctx, "'")
        check("Typing a postfix apostrophe adds exactly one character", source_is(initial * "'"))
        cell = only(filter(cell -> cell.language == "julia", ctx.book.cells))
        TH.click_mouse(ctx, ".run-all")
        transposed = TH.Bonito.wait_for(timeout=10) do
            result = cell.editor.output[]
            result isa BonitoBook.NoSplat && result.value == [1 3; 2 4]
        end
        check("Run All evaluates the transposed matrix", transposed == :success)

        focus()
        replace_source("([1 2; 3 4])")
        TH.keyboard(ctx, "Left")
        TH.insert_text(ctx, "'")
        check("A postfix apostrophe stays single before a closing parenthesis", source_is("([1 2; 3 4]')"))

        replace_source("")
        for character in ("'", "x", "'")
            TH.insert_text(ctx, character)
        end
        check("A character literal can be typed manually", source_is("'x'"))

        replace_source("")
        TH.insert_text(ctx, "\"")
        check("Double quotes still auto-close", source_is("\"\""))

        replace_source("x")
        TH.keyboard(ctx, "Home")
        TH.insert_text(ctx, "sin")
        TH.insert_text(ctx, "(")
        check("An opening bracket before an identifier stays single", source_is("sin(x"))

        replace_source("sin")
        TH.insert_text(ctx, "(")
        check("Brackets close at the end of a line", source_is("sin()"))

        replace_source("(sin)")
        TH.keyboard(ctx, "Left")
        TH.insert_text(ctx, "(")
        check("Brackets close inside an existing pair", source_is("(sin())"))
    finally
        TH.report!("Julia editor punctuation", results)
        TH.shutdown(ctx)
    end
    all(last, results) || error("Julia editor punctuation checks failed")
end
