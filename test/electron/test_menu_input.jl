isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

let
    results = Pair{String,Bool}[]
    check(label, passed) = push!(results, label => passed)
    body = "# Controls\n\nClick or use the keyboard.\n\n" * TH.julia_cell("42")
    folder = mktempdir()
    collection = mkpath(joinpath(folder, "Example files"))
    write(joinpath(collection, "notes.jl"), "# open via the file picker\n")
    ctx = TH.open_book(TH.write_book(folder, "menu-input"; body))
    function check_icons(mode)
        TH.main_process(ctx, "electron.nativeTheme.themeSource = '$mode'; return true;")
        TH.move_mouse(ctx, ".new-cell-plus")
        check("$mode Add cell menu shows three loaded, bounded icons", TH.wait_for(ctx, """
            (() => {
                const menu = document.querySelector('.new-cell-buttons');
                const icons = Array.from(menu.querySelectorAll('img'));
                return getComputedStyle(menu).visibility === 'visible' && icons.length === 3 &&
                    icons.every(i => i.complete && i.naturalWidth > 0 &&
                        i.getBoundingClientRect().width <= 24 && i.getBoundingClientRect().height <= 24);
            })()
            """))
        TH.emit_screenshot(ctx; label="Add cell icons ($mode)")
    end
    try
        TH.click_mouse(ctx, TH.Input.Sel(".language-julia .monaco-editor"; rel=(0.2, 0.5)))
        TH.wait_for(ctx, """
            document.querySelector('.language-julia')._editor_instance.then(editor => editor.hasTextFocus())
            """) || error("The one-line editor did not receive focus")
        TH.raw_key(ctx, "F1", "F1", 112)
        check("F1 in a one-line cell shows clickable command rows", TH.wait_for(ctx, """
            (() => {
                const palette = document.querySelector('.quick-input-widget');
                const rows = [...(palette?.querySelectorAll('.monaco-list-row') ?? [])];
                return rows.filter(row => {
                    const box = row.getBoundingClientRect();
                    return row.contains(document.elementFromPoint(box.left + 10, box.top + box.height / 2));
                }).length >= 5;
            })()
            """))
        TH.insert_text(ctx, "Go to Line/Column")
        command = ".quick-input-widget .monaco-list-row.focused"
        check("The command palette filters to Go to Line/Column",
            TH.wait_for(ctx, "document.querySelector($(repr(command)))?.textContent.includes('Go to Line/Column')"))
        TH.click_mouse(ctx, command)
        check("Clicking a palette result opens its input", TH.wait_for(ctx, """
            document.querySelector('.quick-input-widget .quick-input-box input')?.value.startsWith(':')
            """))
        TH.insert_text(ctx, "1:2")
        TH.keyboard(ctx, "Enter")
        check("The selected command moves the cursor", TH.wait_for(ctx, """
            document.querySelector('.language-julia')._editor_instance.then(editor => editor.getPosition().column === 2)
            """))

        check_icons("dark")
        check_icons("light")

        before = length(ctx.book.cells)
        TH.click_mouse(ctx, ".new-cell-buttons button[aria-label='Add a Julia cell']")
        check("Clicking the Julia logo inserts a Julia cell",
            TH.wait_for(ctx, "document.querySelectorAll('.cell-editor-container').length === $(before + 1)") &&
            ctx.book.cells[2].language == "julia")

        TH.move_mouse(ctx, ".new-cell-plus")
        python = ".new-cell-buttons button[aria-label='Add a Python cell']"
        python_unavailable = TH.eval_js(ctx, "document.querySelector($(repr(python))).getAttribute('aria-disabled') === 'true'")
        TH.click_mouse(ctx, python)
        if python_unavailable
            check("Clicking an unavailable Python button leaves the cells intact",
                !TH.wait_for(ctx, "document.querySelectorAll('.cell-editor-container').length !== $(before + 1)"; timeout=0.5))
        else
            before += 1
            check("Clicking the Python logo inserts a Python cell",
                TH.wait_for(ctx, "document.querySelectorAll('.cell-editor-container').length === $(before + 1)") &&
                ctx.book.cells[2].language == "python")
        end
        TH.move_mouse(ctx, ".new-cell-plus")
        TH.click_mouse(ctx, ".new-cell-buttons button[aria-label='Add a Markdown cell']")
        check("Clicking the Markdown icon inserts a text cell",
            TH.wait_for(ctx, "document.querySelectorAll('.cell-editor-container').length === $(before + 2)") &&
            ctx.book.cells[2].language == "markdown")

        TH.click_mouse(ctx, ".book-outline-button")
        check("Outline opens and lists the heading", TH.wait_for(ctx, """
            (() => {
                const outline = document.querySelector('.book-outline-list');
                return outline.getBoundingClientRect().height > 0 && outline.textContent.includes('Controls');
            })()
            """))
        TH.click_mouse(ctx, ".book-outline-item")
        check("Clicking a heading closes the outline", TH.wait_for(ctx, """
            !document.querySelector('.book-outline').classList.contains('open')
            """))

        TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
        TH.click_mouse(ctx, ".book-more-menu .open-settings")
        check("Settings opens from the toolbar menu", TH.wait_for(ctx, """
            document.querySelector('.popup-overlay .logmode-picker')?.getBoundingClientRect().height > 0
            """))
        for (index, mode) in ((2, :show_all), (3, :hide_all), (4, :console), (1, :respect_cell))
            selector = ".logmode-option:nth-of-type($index)"
            TH.click_mouse(ctx, selector)
            check("Settings selects $mode", TH.wait_for(ctx, """
                document.body.classList.contains('logmode-$mode') &&
                    document.querySelector($(repr(selector))).getAttribute('aria-pressed') === 'true'
                """))
        end
        TH.keyboard(ctx, "Tab")
        focused = TH.wait_for(ctx, "document.activeElement === document.querySelector('.logmode-option:nth-of-type(2)')")
        TH.keyboard(ctx, "Space")
        check("Tab and Space select the next logging mode",
            focused && TH.wait_for(ctx, "document.body.classList.contains('logmode-show_all')"))
        focused || @info "Focus after Tab in settings" element=TH.eval_js(ctx, "document.activeElement?.outerHTML.slice(0, 200)")
        TH.emit_screenshot(ctx; label="Notebook settings")
        TH.keyboard(ctx, "Escape")
        check("Escape closes settings", TH.wait_for(ctx, """
            [...document.querySelectorAll('.popup-overlay')].every(e => getComputedStyle(e).display === 'none')
            """))

        TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
        TH.wait_for(ctx, "document.querySelector('.book-more-menu .open-file').getBoundingClientRect().height > 0") ||
            error("The file action did not become visible")
        TH.click_mouse(ctx, ".book-more-menu .open-file")
        TH.wait_for(ctx, "document.querySelector('.file-dialog-input').getBoundingClientRect().height > 0") ||
            error("The file picker did not become visible")
        TH.click_mouse(ctx, ".file-dialog-input")
        TH.wait_for(ctx, "document.activeElement?.classList.contains('file-dialog-input')") ||
            error("The path field did not receive focus")
        TH.insert_text(ctx, joinpath(folder, "missing.jl"))
        TH.keyboard(ctx, "Enter")
        check("An invalid path stays in the picker with an error", TH.wait_for(ctx, """
            document.querySelector('.file-dialog-content [role=status]').textContent === 'File or folder not found.'
            """))
        TH.keyboard(ctx, "A"; modifiers=["control"])
        TH.insert_text(ctx, collection)
        TH.keyboard(ctx, "Enter")
        check("Enter on a directory lists its files without a trailing slash", TH.wait_for(ctx, """
            [...document.querySelectorAll('.file-dialog-file')].some(e => e.textContent.includes('notes.jl'))
            """))
        TH.click_mouse(ctx, ".file-dialog-file")
        check("Clicking a file opens the expected editor tab", TH.wait_for(ctx, """
            document.querySelector('.book-file-panel .bw-tab-label')?.textContent === 'notes.jl'
            """))
        TH.click_mouse(ctx, ".file-panel-hide")

        TH.set_window_size(ctx, 390, 844)
        TH.click_mouse(ctx, ".book-more-menu .bw-menu-trigger")
        check("Narrow toolbar menu stays inside the viewport", TH.wait_for(ctx, """
            (() => {
                const menu = document.querySelector('.book-more-menu .bw-menu-list');
                const bounds = menu.getBoundingClientRect();
                return bounds.width > 0 && bounds.left >= -1 && bounds.right <= innerWidth + 1 &&
                    bounds.bottom <= innerHeight + 1;
            })()
            """))
        TH.emit_screenshot(ctx; label="Narrow notebook toolbar menu")
        check("No browser errors while using the menus", isempty(TH.js_errors(ctx)))
    finally
        TH.report!("Notebook menu input", results)
        TH.shutdown(ctx)
    end
end
