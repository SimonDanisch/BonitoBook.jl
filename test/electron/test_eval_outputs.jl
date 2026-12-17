isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

using Base64, WGLMakie

mktempdir() do directory
    cell(id, source; kwargs...) = TH.julia_cell(source; id=id+100, kwargs...)
    output(id) = "document.getElementById('$(id+100)-container')?.querySelector('.cell-output')"
    body = """
    # River station readings

    A field notebook comparing water levels at three stations. Run all cells to
    rebuild the table, figures, and calculations.

    ## Readings and summary
    """ * cell(1, raw"""
    using Markdown, WGLMakie
    levels = [1.32 1.41 1.38; 0.84 0.92 1.07; 2.19 2.32 2.25]
    stations = ["North Fork", "Mill Bridge", "Estuary"]
    struct FieldOutput{Format,Data}
        data::Data
    end
    FieldOutput(format::MIME{Format}, data) where {Format} = FieldOutput{Format,typeof(data)}(data)
    Base.show(io::IO, ::MIME{Format}, value::FieldOutput{Format}) where {Format} = write(io, value.data)
    Base.show(io::IO, ::MIME"text/plain", value::FieldOutput{Symbol("text/plain")}) = write(io, value.data)
    Markdown.parse("**Nine readings** across three stations. Water levels are in metres.")
    """; show_editor=false) * cell(2, raw"""
    rows = join("<tr><th>$station</th>" * join("<td>$v</td>" for v in levels[i, :]) * "</tr>"
                for (i, station) in enumerate(stations))
    css = "<style>.reading-table {border-collapse: collapse; font-family: var(--text-font)}
        .reading-table :is(th,td) {padding: .35rem .65rem; border-bottom: 1px solid var(--border-primary); text-align: right}
        .reading-table :is(th,td):first-child {text-align: left}</style>"
    FieldOutput(MIME"text/html"(), css * "<table class='reading-table'><thead><tr><th>Station</th><th>08:00</th><th>12:00</th><th>16:00</th></tr></thead><tbody>$rows</tbody></table>")
    """; show_editor=false) * cell(3, "levels") *
    "\n## Interactive levels\n\nChoose a station to redraw its readings.\n\n" *
    cell(4, raw"""
    station = Bonito.Slider(1:3)
    values = map(i -> levels[i, :], station.value)
    label = map(i -> stations[i], station.value)
    fig = Figure(size=(510, 305))
    axis = Axis(fig[1, 1]; xlabel="Observation", ylabel="Water level (m)", xticks=1:3)
    lines!(axis, 1:3, values; linewidth=3)
    scatter!(axis, 1:3, values; markersize=13)
    DOM.div(DOM.div("Station ", station, DOM.strong(label; class="selected-station")), fig)
    """) *
    "\n## Field report\n\nStatic and mathematical outputs from Julia.\n\n" *
    cell(5, raw"""FieldOutput(MIME"text/latex"(), raw"\bar{x} = \frac{1}{n}\sum_{i=1}^{n} x_i")""") *
    cell(6, raw"""
    FieldOutput(MIME"image/svg+xml"(), "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 300 90' width='300' height='90'><rect width='300' height='90' rx='8' fill='#e8f2f4'/><path d='M 0 43 Q 60 12 140 48 T 300 36 V 90 H 0 Z' fill='#226e9e'/><text x='14' y='25' fill='#173248' font-size='15'>North Fork · waterline</text></svg>")
    """; show_editor=false) *
    cell(7, raw"""FieldOutput(MIME"image/png"(), read(joinpath(dirname(current_book().file), "sample.png")))"""; show_editor=false) *
    cell(8, raw"""FieldOutput(MIME"image/jpeg"(), read(joinpath(dirname(current_book().file), "sample.jpg")))"""; show_editor=false) *
    cell(9, raw"""FieldOutput(MIME"text/markdown"(), "**Gauge checked** after the noon reading.")"""; show_editor=false) *
    cell(10, raw"""@async begin sleep(0.35); DOM.strong("Report ready") end""") *
    "\n## Diagnostics\n\nThe intentionally failing cell tests that later readings still run.\n\n" *
    cell(11, raw"""
    println("Read all station measurements")
    println(stderr, "One gauge needs recalibration")
    sleep(0.08)
    length(stations)
    """; show_logging=true) *
    cell(12, "nothing") *
    cell(13, "\"hidden-result\";  # keep the report concise") *
    cell(14, raw"""error("Calibration value missing")""") *
    cell(15, "length(stations) * 10 + 1") *
    cell(16, "?round"; show_editor=false) *
    cell(17, "missing") *
    cell(18, "[[1, 2], [3, 4]]") *
    cell(19, "11 + )") *
    cell(20, raw"""@async error("Asynchronous calibration failed")""") *
    cell(21, Sys.iswindows() ? ";cmd /c echo shell-cell-ok" : ";echo shell-cell-ok"; show_logging=true) *
    cell(22, "]status"; show_logging=true) *
    cell(23, raw"""printstyled("Quality check passed"; color=:green, bold=true); sleep(0.08); nothing"""; show_logging=true) *
    cell(24, "sleep(0.7); \"Batch complete\"") *
    cell(25, raw"""FieldOutput(MIME"text/plain"(), "\e[90m┌ \e[38;5;209m2\e[39m×\e[38;5;32m2\e[39m StationArray \e[90m┐\e[0m")""") * "\n"

    ctx = TH.open_book(TH.write_book(directory, "River station readings"; body))
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    ready(id, predicate; timeout=15.0) = TH.wait_for(ctx, "((el) => !!el && ($predicate))($(output(id)))"; timeout)
    text_is(id, expected) = ready(id, "el.textContent.trim() === $(repr(expected))")
    cell_editor(id) = only(c.editor for c in ctx.book.cells if c.uuid == id + 100)
    logged(id, text) = TH.wait_for(ctx, """
        document.querySelector('[id="$(id+100)-container"] .cell-logging')?.textContent.includes($(repr(text))) === true
        """)
    section(selector) = TH.eval_js(ctx, """
        (() => {
            document.querySelector($(repr(selector))).scrollIntoView({block:'start', behavior:'instant'});
            return new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true))));
        })()
        """)
    capture(selector, label) = (section(selector); TH.emit_screenshot(ctx; label))
    try
        rasters = TH.eval_js(ctx, """
            (() => {
                const c = document.createElement('canvas');
                c.width = 300; c.height = 78;
                const p = c.getContext('2d');
                p.fillStyle = '#e8f2f4'; p.fillRect(0,0,300,78);
                p.fillStyle = '#2c78a7';
                p.fillRect(20,46,74,16); p.fillRect(113,28,74,34); p.fillRect(206,13,74,49);
                return [c.toDataURL('image/png'), c.toDataURL('image/jpeg')];
            })()
            """)
        for (filename, uri) in zip(("sample.png", "sample.jpg"), rasters)
            write(joinpath(directory, filename), base64decode(split(uri, ','; limit=2)[2]))
        end

        TH.set_window_size(ctx, 1280, 900)
        TH.main_process(ctx, "electron.nativeTheme.themeSource = 'dark'; return true;")
        check("Existing code editors switch to dark syntax colors",
            TH.wait_for(ctx, "!!document.querySelector('[id=\"103-container\"] .monaco-editor.vs-dark')"))
        TH.main_process(ctx, "electron.nativeTheme.themeSource = 'light'; return true;")
        check("Existing code editors switch back to light syntax colors",
            TH.wait_for(ctx, "!!document.querySelector('[id=\"103-container\"] .monaco-editor.vs')"))
        check("Before Run All, the editor has loaded and the dependent cell has no result",
            TH.wait_for(ctx, "!!document.querySelector('[id=\"103-container\"] .monaco-editor')") &&
            isnothing(cell_editor(15).output[]))
        TH.click_mouse(ctx, ".run-all")
        finished = text_is(15, "31")
        check("Run All reaches a dependent cell after a runtime error", finished)
        finished || error("Run All did not finish the report")
        check("Run All hides its progress bar after completing the queue",
            TH.wait_for(ctx, "document.querySelector('.book-spinner')?.classList.contains('hidden') === true";
                timeout=20.0))
        cases = [
            (1, "Rendered Markdown.MD bold text", "el.querySelector('strong')?.textContent === 'Nine readings'"),
            (2, "HTML MIME preserves the table and last decimal", "el.querySelectorAll('tbody tr').length === 3 && el.textContent.includes('2.25')"),
            (3, "Matrix retains its dimensions and values", "el.textContent.includes('3×3 Matrix') && el.textContent.includes('1.32')"),
            (4, "Bonito widget and WGLMakie draw together", "!!el.querySelector('input[type=range]') && !!el.querySelector('canvas')?.wglmakie_screen?.renderer"),
            (5, "LaTeX MIME renders KaTeX", "!!el.querySelector('.katex') && !el.querySelector('.katex-error')"),
            (6, "SVG MIME loads with a valid image size", "el.querySelector('img')?.naturalWidth === 300"),
            (7, "PNG MIME loads with a valid image size", "el.querySelector('img')?.naturalWidth === 300"),
            (8, "JPEG MIME loads with a valid image size", "el.querySelector('img')?.naturalWidth === 300"),
            (9, "Markdown-only MIME renders formatting", "el.querySelector('strong')?.textContent === 'Gauge checked'"),
            (10, "A Task replaces its spinner with the result", "el.querySelector('strong')?.textContent === 'Report ready'"),
            (12, "Nothing leaves the result blank", "el.textContent.trim() === ''"),
            (13, "A trailing semicolon suppresses output before a comment", "el.textContent.trim() === ''"),
            (14, "Runtime error renders in its own cell", "el.querySelector('.interactive-error-widget')?.textContent.includes('Calibration value missing')"),
            (16, "Help mode renders documentation", "el.textContent.includes('round') && el.textContent.length > 100"),
            (17, "Missing prints explicitly instead of disappearing", "el.textContent.trim() === 'missing'"),
            (18, "Nested arrays retain their shape", "el.textContent.includes('Vector{Vector{Int64}}') && el.textContent.includes('[3, 4]')"),
            (19, "Syntax errors render in their own cell", "el.querySelector('.interactive-error-widget')?.textContent.includes('ParseError')"),
            (20, "A failed Task replaces its spinner with an error", "el.textContent.includes('Asynchronous calibration failed')"),
            (25, "Custom ANSI show renders aligned text and 256-color spans", """
                el.textContent.includes('2×2 StationArray') && !el.textContent.includes('[38;5;') &&
                    new Set([...el.querySelectorAll('.terminal-output span')]
                        .filter(span => span.textContent === '2')
                        .map(span => getComputedStyle(span).color)).size === 2
                """),
        ]
        for (id, label, predicate) in cases
            passed = ready(id, predicate; timeout=3.0)
            check(label, passed)
            if id == 25 && !passed
                capture("[id='125-container']", "ANSI result")
            end
        end
        check("stdout and stderr reach the producing cell", TH.wait_for(ctx, """
            (() => {
                const log = document.querySelector('[id="111-container"] .cell-logging').textContent;
                return log.includes('Read all station measurements') && log.includes('One gauge needs recalibration');
            })()
            """))
        check("Shell mode writes to the cell log", logged(21, "shell-cell-ok"))
        check("Package status inspects the active project and writes to the cell log", logged(22, "Status"))
        check("Styled Julia output reaches the cell log", logged(23, "Quality check passed"))
        check("The queue reaches the batch result after both failures", text_is(24, "Batch complete"))

        capture(".book-cells", "River desktop report")
        capture("[id='104-container']", "River desktop plot")
        capture("[id='105-container']", "River desktop rich outputs")
        capture("[id='111-container']", "River desktop diagnostics")

        section("[id='104-container'] input[type=range]")
        TH.click_mouse(ctx, TH.Input.Sel("[id='104-container'] input[type=range]"; rel=(0.9,0.5)))
        check("Mouse changes the station observable and plot data", ready(4, "el.querySelector('.selected-station')?.textContent === 'Estuary'") &&
              Base.invokelatest(() -> ctx.book.runner.mod.values[] == [2.19, 2.32, 2.25]))

        section("[id='115-container']")
        TH.click_mouse(ctx, TH.Input.Sel("[id='115-container'] .monaco-editor"; rel=(0.18,0.2)))
        TH.select_all(ctx)
        TH.insert_text(ctx, "length(stations) * 20 + 2")
        TH.click_mouse(ctx, ".run-all")
        check("Run All uses a pending Monaco edit and recomputes the dependent result", text_is(15, "62"))

        TH.emulate_phone(ctx) do
            TH.tap(ctx, ".run-all")
            check("Phone Run All renders the mixed notebook again", TH.wait_for(ctx, """
                $(output(4)).querySelector('.selected-station')?.textContent === 'North Fork' &&
                    !!$(output(4)).querySelector('canvas')?.wglmakie_screen?.renderer
                """; timeout=30.0) && text_is(15, "62") && text_is(24, "Batch complete"))
            TH.wait_for(ctx, "document.querySelector('.book-spinner')?.classList.contains('hidden') === true")
            check("The notebook fits the phone without page overflow", TH.eval_js(ctx, """
                document.documentElement.scrollWidth <= innerWidth &&
                document.querySelector('.book-cells-area').scrollWidth <= innerWidth + 1
                """))
            capture(".book-cells", "River mobile report")
            capture("[id='104-container']", "River mobile plot")
            capture("[id='105-container']", "River mobile rich outputs")
            capture("[id='111-container']", "River mobile diagnostics")
        end
        check("Mixed outputs produced no browser errors", isempty(TH.js_errors(ctx)))
        isempty(TH.js_errors(ctx)) || foreach(println, TH.js_errors(ctx))
    finally
        TH.report!("Julia outputs and Run All", results)
        TH.shutdown(ctx)
    end
end

mktempdir() do directory
    source = raw"""
    println("Calibration started")
    sleep(12)
    42
    """
    fixture = TH.write_book(directory, "Stop an evaluation"; body=TH.julia_cell(source; show_logging=true))
    ctx = TH.open_book(fixture)
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    try
        TH.click_mouse(ctx, ".run-all")
        started = TH.wait_for(ctx, """
            document.querySelector('.cell-logging')?.textContent.includes('Calibration started') === true
            """; timeout=10.0)
        check("Run All starts a yielding Julia cell", started)
        started || error("The Stop fixture did not start")
        check("Run All shows its progress bar while the cell is still running", TH.eval_js(ctx, """
            !document.querySelector('.book-spinner').classList.contains('hidden')
            """))
        TH.click_mouse(ctx, ".stop-all")
        check("Stop interrupts the running cell", TH.wait_for(ctx, """
            document.querySelector('.interactive-error-widget')?.textContent.includes('InterruptException') === true
            """))
        check("Stop clears the progress bar", TH.wait_for(ctx, """
            document.querySelector('.book-spinner')?.classList.contains('hidden') === true
            """))
        TH.click_mouse(ctx, TH.Input.Sel(".monaco-editor"; rel=(0.2,0.2)))
        TH.select_all(ctx)
        TH.insert_text(ctx, "21 * 2")
        TH.click_mouse(ctx, ".run-all")
        check("Run All works again after Stop", TH.wait_for(ctx, """
            document.querySelector('.cell-output').textContent.trim() === '42' &&
                !document.querySelector('.interactive-error-widget')
            """))
    finally
        TH.report!("Run All and Stop", results)
        TH.shutdown(ctx)
    end
end
