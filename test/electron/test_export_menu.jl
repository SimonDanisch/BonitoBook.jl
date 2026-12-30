# Stress test (5): the export menu + `export_md_with_results` with a
# live browser (the WGLMakie path that the unit tests can't cover).
#
# Coverage:
#   1. Each export entry of the toolbar's menu (`.book-menu-item.export-*`) fires its
#      export handler when clicked, and the resulting file lands on
#      disk with sane content. The PDF entry requests the native print dialog.
#      Electron also produces the corresponding print PDF without a dialog.
#   2. `export_md_with_results` against a WGLMakie figure: with a live
#      `book.session`, the HTML output triggers a browser-side
#      `htmlToImage.toPng` capture and a PNG lands in the output dir.
#      Without this test we'd only know the unit-test synthetic-HTML
#      path works — we wouldn't know the real WebGL path does.
isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

results = Pair{String,Bool}[]
record(name, ok) = push!(results, name => ok)

# ── Set up a book with a Julia cell that produces a small scalar.
# WGLMakie is loaded later only if the test reaches that section, so
# the menu-button test stays fast even if Makie isn't available.
tmp  = mktempdir()
file = TH.write_book(tmp, "export"; body = """
# Export menu test

A regular markdown cell with some content.

```julia (editor=false, logging=false, output=false)
import Dates
```

```julia (editor=true, logging=false, output=true)
1 + 1
```

```julia (editor=true, logging=false, output=true)
"hello export"
```
""")

ctx  = TH.open_book(file)
book = ctx.book

# Wait until the toolbar's menu is mounted: the exports are its entries
# (`export_menu_items`), one `.book-menu-item` per format.
TH.wait_for(ctx, """
    document.querySelectorAll('.book-more-menu .book-menu-item[class*="export-"]').length >= 5
"""; timeout = 30.0)

function click_export_button(ctx, format::AbstractString)
    TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
    selector = ".book-more-menu button.export-$format"
    TH.wait_for(ctx, """
        document.querySelector($(repr(selector))).getBoundingClientRect().height > 0
        """) || return false
    TH.click_mouse(ctx, selector)
    return true
end

# Block until `predicate()` becomes true or `timeout` elapses. Used
# in place of TH.wait_for when the condition is checked Julia-side
# (e.g., a file appearing on disk) rather than via JS.
function wait_until(predicate::Function; timeout::Float64 = 15.0, interval::Float64 = 0.1)
    deadline = time() + timeout
    while time() < deadline
        try
            predicate() && return true
        catch
        end
        sleep(interval)
    end
    return false
end

try
    downloads = mkpath(joinpath(tmp, "downloads"))
    TH.main_process(ctx, """
        wc.session.on('will-download', (event, item) => {
            const path = require('path').join($(repr(downloads)), item.getFilename());
            item.setSavePath(path);
            item.once('done', (_, state) => {
                if (state === 'completed') require('fs').writeFileSync(path + '.done', '');
            });
        });
        return true;
        """)

    TH.section("Menu fits all icon sizes and accepts the print action") do
        TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
        record("open export menu icons are uniformly bounded",
            TH.wait_for(ctx, """
                [...document.querySelectorAll('.book-more-menu .bw-menu-list img.codicon')]
                   .filter(i => i.getBoundingClientRect().width > 0)
                   .every(i => i.complete && i.naturalWidth > 0 && i.width <= 24 && i.height <= 24)
                """))
        TH.emit_screenshot(ctx; label="Export menu icons")
        TH.keyboard(ctx, "Escape")
        TH.eval_js(ctx, "window.printRequests = 0; window.print = () => window.printRequests++; null")
        record("clicked Print to PDF", click_export_button(ctx, "pdf"))
        record("Print opens the native print action once", TH.wait_for(ctx, "window.printRequests === 1"))
        pdf_path = joinpath(tmp, "printed-book.pdf")
        TH.main_process(ctx, """
            const pdf = await wc.printToPDF({preferCSSPageSize: true});
            require('fs').writeFileSync($(repr(pdf_path)), pdf);
            return true;
            """)
        record("Chromium prints the notebook as a PDF",
               isfile(pdf_path) && filesize(pdf_path) > 1024 && open(io -> read(io, 5), pdf_path) == codeunits("%PDF-"))
    end

    TH.section("All menu buttons present in the DOM") do
        n = TH.dom_count(ctx, ".book-more-menu .book-menu-item[class*=\"export-\"]")
        record("Six export buttons rendered", @TH.test_eq n 6)
    end

    TH.section("A download leaves an open menu open") do
        note = joinpath(tmp, "note.txt")
        write(note, "a file to download")
        TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
        menu_open = "!!document.querySelector('.book-more-menu.bw-menu-open, .book-more-menu .bw-menu-open')"
        record("the menu opens", TH.wait_for(ctx, menu_open))
        BonitoBook.trigger_js_download(ctx.session, note)
        record("the file is downloaded", wait_until(() -> isfile(joinpath(downloads, "note.txt.done"))))
        record("the menu is still open", TH.eval_js(ctx, menu_open) === true)
        TH.keyboard(ctx, "Escape")
    end

    TH.section("Markdown button → export_md writes book.file") do
        # The handler overwrites `book.file` with the canonical export.
        # We can detect it by deleting the file beforehand and waiting
        # for it to reappear.
        rm(book.file; force = true)
        record("clicked markdown export button",
               @TH.test_true click_export_button(ctx, "markdown"))
        ok = wait_until(() -> isfile(book.file) && filesize(book.file) > 0;
                        timeout = 10.0)
        record("book.file written by markdown export", @TH.test_true ok)
        if ok
            text = read(book.file, String)
            # Round-trip parity: every fenced cell carries its metadata.
            record("exported markdown contains fenced julia cell",
                   @TH.test_true occursin("```julia", text))
            record("exported markdown contains the metadata id=",
                   @TH.test_true occursin("id=", text))
        end
    end

    TH.section("HTML button → export_html writes book.folder/book.html") do
        html_file = joinpath(book.folder, "book.html")
        rm(html_file; force = true)
        record("clicked HTML export button",
               @TH.test_true click_export_button(ctx, "html"))
        # HTML export goes through Bonito.export_static which can take
        # a few seconds while serialising assets — give it a longer
        # budget than the lighter exports.
        ok = wait_until(() -> isfile(html_file) && filesize(html_file) > 1024;
                        timeout = 60.0)
        record("book.html written and >1KB", @TH.test_true ok)
        if ok
            head = read(html_file, 200)
            record("HTML file looks like HTML",
                   @TH.test_true occursin("<!DOCTYPE html>",
                                          String(copy(head))) ||
                                 occursin("<html", String(copy(head))))
        end
    end

    TH.section("Quarto button → export_quarto writes book.qmd") do
        qmd_file = joinpath(book.folder, "book.qmd")
        rm(qmd_file; force = true)
        record("clicked Quarto export button",
               @TH.test_true click_export_button(ctx, "quarto"))
        ok = wait_until(() -> isfile(qmd_file) && filesize(qmd_file) > 0;
                        timeout = 10.0)
        record("book.qmd written by Quarto export", @TH.test_true ok)
        if ok
            text = read(qmd_file, String)
            record("Quarto visibility options appear inside the Julia fence",
                   @TH.test_true occursin("```{julia}\n#| echo: false\n#| output: false\nimport Dates", text))
        end
    end

    TH.section("Jupyter button → export_ipynb writes book.ipynb") do
        ipynb_file = joinpath(book.folder, "book.ipynb")
        rm(ipynb_file; force = true)
        record("clicked ipynb export button",
               @TH.test_true click_export_button(ctx, "ipynb"))
        ok = wait_until(() -> isfile(ipynb_file) && filesize(ipynb_file) > 0;
                        timeout = 10.0)
        record("book.ipynb written by ipynb export", @TH.test_true ok)
        if ok
            notebook = BonitoBook.JSON.parse(read(ipynb_file, String))
            record("Jupyter uses the Julia kernel for Julia imports",
                   @TH.test_true notebook.metadata.kernelspec.language == "julia")
            record("Jupyter cell IDs are unique",
                   @TH.test_true length(unique(cell.id for cell in notebook.cells)) == length(notebook.cells))
        end
    end

    TH.section("ZIP button → export_zip writes <name>.zip") do
        zip_file = joinpath(book.folder, "$(splitext(basename(book.file))[1]).zip")
        write(joinpath(mkpath(joinpath(book.folder, "data")), "results.txt"), "notebook data")
        rm(zip_file; force = true)
        record("clicked ZIP export button",
               @TH.test_true click_export_button(ctx, "zip"))
        ok = wait_until(() -> isfile(zip_file) && filesize(zip_file) > 64;
                        timeout = 30.0)
        record("zip archive written", @TH.test_true ok)
        if ok
            archive = BonitoBook.ZipFile.Reader(zip_file)
            try
                entries = Dict(entry.name => entry for entry in archive.files)
                record("ZIP includes the exported notebook and project",
                       @TH.test_true haskey(entries, "Project.toml") &&
                                     occursin("hello export", read(entries["export.md"], String)))
                record("ZIP excludes itself",
                       @TH.test_true all(name -> !endswith(name, "/export.zip"), keys(entries)))
            finally
                close(archive)
            end
        end
    end

    TH.section("No JS errors during the full export-menu cycle") do
        errs = TH.js_errors(ctx)
        record("No JS errors during exports", @TH.test_true isempty(errs))
        for name in ("export.md", "book.html", "book.qmd", "book.ipynb", "export.zip")
            record("$name finished downloading", wait_until(() -> isfile(joinpath(downloads, "$name.done"))))
        end
        renamed_zip = joinpath(downloads, "export (1).zip")
        cp(joinpath(downloads, "export.zip"), renamed_zip)
        imported = BonitoBook.Book(renamed_zip)
        try
            record("Renamed download reopens the notebook",
                   basename(imported.file) == "export.md" && occursin("hello export", read(imported.file, String)))
            record("Reopened notebook uses the archived data directory",
                   isfile(joinpath(imported.folder, "data", "results.txt")) &&
                   read(joinpath(imported.folder, "data", "results.txt"), String) == "notebook data")
        finally
            close(imported.runner)
        end
    end

    TH.section("export_md_with_results with a live browser captures WGLMakie as PNG") do
        # We load WGLMakie at this point so the rest of the test could
        # have run without it. If it's unavailable, mark the section as
        # skipped rather than failing the suite.
        wglmakie_loaded = try
            Core.eval(book.runner.mod, :(using WGLMakie))
            true
        catch e
            @warn "WGLMakie unavailable in runner module — skipping live-capture test" exception = e
            false
        end

        if !wglmakie_loaded
            record("WGLMakie available in runner — SKIPPED", false)
        else
            # Insert + run a plot cell. The figure renders inside the
            # cell's output_div; we then call export_md_with_results
            # which sees book.session !== nothing and calls the
            # browser-side `htmlToImage.toPng` to snapshot the output.
            plot_cell = TH.insert_julia_cell!(ctx,
                "using WGLMakie\nscatter(1:10, 1:10; color=:blue, markersize=18)"; pos = :end)
            TH.wait_for(ctx,
                "document.getElementById(\"$(plot_cell.uuid)\") !== null";
                timeout = 10.0)
            TH.cell_run_sync!(plot_cell)

            # Wait for the cell's .cell-output to actually contain a
            # canvas (WGLMakie mounts via a sub-session that resolves
            # asynchronously). If no canvas after the timeout, we can
            # still proceed — the capture path will succeed against
            # whatever HTML is in there, but a missing canvas means
            # the test won't have proved much.
            canvas_ok = TH.wait_for(ctx, """
                (() => {
                    const out = document.querySelectorAll('.cell-output');
                    return Array.from(out).some(e => e.querySelector('canvas'));
                })()
            """; timeout = 30.0)
            record("WGLMakie canvas rendered into cell output",
                   @TH.test_true canvas_ok)

            # Now actually export — this is the bit that exercises
            # `_capture_output_png_from_browser`.
            out_dir = joinpath(tmp, "live-output")
            out_md  = joinpath(tmp, "live.md")
            # WGLMakie was loaded inside this top-level expression, which runs in the
            # world from before: there, a figure has no methods to be shown with.
            Base.invokelatest(BonitoBook.export_md_with_results, out_md, book; output_dir = out_dir)
            text = read(out_md, String)

            png_file = joinpath(out_dir, "cell_$(plot_cell.uuid).png")
            record("browser-snapshot PNG was written for the plot cell",
                   @TH.test_true isfile(png_file))
            if isfile(png_file)
                # Sanity-check it's a real PNG (first 8 bytes).
                hdr = read(png_file, 8)
                record("PNG file has the 0x89 PNG magic bytes",
                       @TH.test_true (hdr == UInt8[0x89, 0x50, 0x4e, 0x47,
                                                    0x0d, 0x0a, 0x1a, 0x0a]))
                content = Base.invokelatest() do
                    WGL = book.runner.mod.WGLMakie
                    colors = WGL.Makie.Colors
                    pixels = WGL.PNGFiles.load(png_file)
                    return count(pixels) do pixel
                        colors.blue(pixel) > 0.6 && colors.red(pixel) < 0.35
                    end
                end
                record("PNG contains the blue scatter markers", @TH.test_true content > 50)
            end

            # The markdown should reference that PNG as an image.
            record("exported markdown references the captured PNG",
                   @TH.test_true occursin("cell_$(plot_cell.uuid).png", text))
        end
    end

    TH.emit_screenshot(ctx; label = "export menu — after full cycle")
finally
    TH.report!("Export menu + live results", results)
    TH.shutdown(ctx)
end
