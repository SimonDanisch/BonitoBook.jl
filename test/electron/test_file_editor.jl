# The files next to the cells, the style editor, and the buttons of a cell with a
# mouse.
#
# The book has no side menu and no chat. Files open in a panel beside the cells,
# one tab per file (a `BonitoWidgets.Workspace`), from the toolbar or from Julia
# (`open_file!`). The paint can opens the book's `style.jl` there, and saving it
# restyles the page.
isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

results = Pair{String,Bool}[]
record(name, ok) = push!(results, name => ok)

tmp = mktempdir()
file = TH.write_book(tmp, "files"; body = """
# Files

Some text to click on.

```julia (editor=true, logging=false, output=true)
string("stamp ", time_ns())
```

More text.

```julia (editor=true, logging=false, output=true)
1 + 1
```
""")
notes = joinpath(tmp, "notes.jl")
write(notes, join(("# line $i" for i in 1:40), "\n") * "\n")

ctx = TH.open_book(file)
book = ctx.book
files = BonitoBook.get_file_editor(book)
code_cells = filter(cell -> cell.language == "julia", book.cells)
foreach(TH.cell_run_sync!, code_cells)

tab_labels(ctx) = TH.eval_js(ctx, "[...document.querySelectorAll('.book-file-panel .bw-tab-label')].map((t) => t.textContent)")
panel_open(ctx) = TH.eval_js(ctx, "document.querySelector('.book-file-panel').classList.contains('open')")
root_var(ctx, name) = TH.eval_js(ctx, "getComputedStyle(document.documentElement).getPropertyValue($(TH.JSON.json(name))).trim()")

"The tab that is shown, as a selector: the workspace marks the hidden ones."
shown_tab = ".book-file-panel .bw-ws-panel:not([data-bw-visible='false'])"
# The editor of that tab, as a JavaScript expression: a promise of the Monaco editor.
# While the tab has no editor yet, it is something whose `then` gives `false`, so
# that waiting for a property of the editor just waits.
shown_editor = "(document.querySelector(\"$shown_tab .monaco-editor-div\")?._editor_instance ?? {then: () => Promise.resolve(false)})"

"Wait until Julia sees `predicate()` come true."
function wait_until(predicate; timeout::Float64 = 10.0)
    deadline = time() + timeout
    while time() < deadline
        predicate() && return true
        sleep(0.1)
    end
    return false
end

try
    TH.set_window_size(ctx, 1280, 900)

    TH.section("No side menu, no chat") do
        record("no vertical sidebar", @TH.test_eq TH.dom_count(ctx, ".sidebar-main-container.vertical") 0)
        record("no chat in the page", @TH.test_eq TH.dom_count(ctx, "[class*='chat']") 0)
        record("the files are closed", @TH.test_eq panel_open(ctx) false)
        cells = TH.dom_rect(ctx, ".book-cells-area")
        record("the cells have the whole window", @TH.test_true (abs(cells["w"] - 1280) < 2))
    end

    TH.section("The paint can opens the style of the book beside the cells") do
        record("clicked the paint can", @TH.test_true TH.click_mouse(ctx, ".small-button.edit-style"))
        opened = TH.wait_for(ctx, "document.querySelector('.book-file-panel.open .monaco-editor') !== null"; timeout = 30.0)
        record("the style file is open in an editor", @TH.test_true opened)
        sleep(1.0)
        panel = TH.dom_rect(ctx, ".book-file-panel")
        cells = TH.dom_rect(ctx, ".book-cells-area")
        record("the panel stands right of the cells",
               @TH.test_true (abs(panel["left"] - cells["right"]) <= 2 && panel["w"] > 300 && cells["w"] > 300 && abs(panel["right"] - 1280) <= 1))
        record("one tab, named after the file", @TH.test_eq tab_labels(ctx) Any["style.jl"])
        record("the file is a copy in the folder of the book", @TH.test_true isfile(joinpath(book.folder, "style.jl")))
        lines = TH.eval_js(ctx, "$shown_editor.then((editor) => editor.getModel().getLineCount())")
        record("with the template in it ($(lines) lines)", @TH.test_true (lines > 50))
    end

    TH.section("Saving the style restyles the page") do
        record("the page starts with the default column width", @TH.test_eq root_var(ctx, "--editor-width") "90ch")
        style = read(joinpath(book.folder, "style.jl"), String)
        edited_style = replace(style,
            "    # editor_width = \"90ch\"," => "    editor_width = \"44ch\",",
            r"(?m)^    # editor_font_size = .*$" => "    editor_font_size = 20,",
            r"(?m)^    # text_font = .*$" => "    text_font = \"Georgia, serif\",")
        TH.click_mouse(ctx, TH.Input.Sel("$shown_tab .monaco-editor"; rel=(0.4, 0.3)))
        TH.select_all(ctx)
        TH.insert_text(ctx, edited_style)
        edited = TH.wait_for(ctx, "$shown_editor.then(editor => editor.getValue().includes('    editor_width = \"44ch\",'))")
        record("changed a value in the editor", @TH.test_true edited)
        record("clicked save", @TH.test_true TH.click_mouse(ctx, ".file-panel-save"))
        applied = TH.wait_for(ctx, "getComputedStyle(document.documentElement).getPropertyValue('--editor-width').trim() === '44ch'"; timeout = 30.0)
        record("the page has the new width", @TH.test_true applied)
        record("the saved text font reaches the notebook prose",
            TH.wait_for(ctx, """
                getComputedStyle(document.querySelector('.cell-output-markdown p')).fontFamily.includes('Georgia')
                """))
        record("the saved code font size reaches the mounted cell editors",
            TH.wait_for(ctx, """
                getComputedStyle(document.querySelector('.cell-editor .language-julia .view-lines')).fontSize === '20px'
                """))
        record("and the file on disk the new line",
               @TH.test_true occursin("    editor_width = \"44ch\",", read(joinpath(book.folder, "style.jl"), String)))
        column = TH.dom_rect(ctx, ".book-cells")
        record("the cell column is as narrow as the style says now ($(round(Int, column["w"]))px)",
               @TH.test_true (column["w"] < 500))
    end

    TH.section("A second file, opened from Julia at a line") do
        BonitoBook.open_file!(files, notes; line = 30)
        both = TH.wait_for(ctx, "document.querySelectorAll('.book-file-panel .bw-tab-label').length === 2"; timeout = 15.0)
        record("a second tab", @TH.test_true both)
        record("the tabs in the order they were opened", @TH.test_eq tab_labels(ctx) Any["style.jl", "notes.jl"])
        at_line = TH.wait_for(ctx, "$shown_editor.then((editor) => editor.getPosition().lineNumber === 30)"; timeout = 15.0)
        record("the cursor is on the line", @TH.test_true at_line)
        BonitoBook.open_file!(files, notes; line = 5)
        sleep(0.5)
        record("opening it again adds no tab", @TH.test_eq tab_labels(ctx) Any["style.jl", "notes.jl"])
        moved = TH.wait_for(ctx, "$shown_editor.then((editor) => editor.getPosition().lineNumber === 5)"; timeout = 15.0)
        record("but moves the cursor", @TH.test_true moved)
        TH.click_mouse(ctx, TH.Input.Sel("$shown_tab .monaco-editor"; rel=(0.4, 0.3)))
        TH.wait_for(ctx, "$shown_editor.then(editor => editor.hasTextFocus())") ||
            error("The notes editor did not receive focus")
        TH.select_all(ctx)
        TH.wait_for(ctx, """
            $shown_editor.then(editor => editor.getModel().getValueInRange(editor.getSelection()) === editor.getValue())
            """) || error("Ctrl+A did not select the notes: " *
                repr(TH.eval_js(ctx, "$shown_editor.then(editor => ({ selection: editor.getSelection(), focused: editor.hasTextFocus(), active: document.activeElement?.className }))")))
        TH.insert_text(ctx, "# rewritten\n")
        TH.wait_for(ctx, "$shown_editor.then(editor => editor.getValue() === '# rewritten\\n')") ||
            error("Unexpected notes editor source: " * repr(TH.eval_js(ctx, "$shown_editor.then(editor => editor.getValue())")))
        TH.click_mouse(ctx, "$shown_tab .file-panel-save")
        record("saving writes the file of the tab that is shown",
               @TH.test_true wait_until(() -> read(notes, String) == "# rewritten\n"))
    end

    TH.section("Closing the tabs closes the panel, and it opens again") do
        TH.click_mouse(ctx, TH.Input.JS("""
            (() => {
                const tab = [...document.querySelectorAll('.book-file-panel .bw-tab')]
                    .find(t => t.textContent.includes('notes.jl'));
                const r = tab.querySelector('.bw-tab-close').getBoundingClientRect();
                return [r.x + r.width / 2, r.y + r.height / 2];
            })()
            """))
        one = TH.wait_for(ctx, "document.querySelectorAll('.book-file-panel .bw-tab-label').length === 1"; timeout = 10.0)
        record("the close button of a tab closes that file", @TH.test_true one)
        record("the panel stays for the other", @TH.test_eq panel_open(ctx) true)
        TH.click_mouse(ctx, ".book-file-panel .bw-tab .bw-tab-close")
        closed = TH.wait_for(ctx, "!document.querySelector('.book-file-panel').classList.contains('open')"; timeout = 10.0)
        record("closing the last file closes the panel", @TH.test_true closed)
        record("Julia holds no editor any more", @TH.test_true wait_until(() -> isempty(files.editors)))
        cells = TH.dom_rect(ctx, ".book-cells-area")
        record("the cells have the whole window again", @TH.test_true (abs(cells["w"] - 1280) < 2))
        TH.click_mouse(ctx, ".small-button.edit-style")
        reopened = TH.wait_for(ctx, "document.querySelector('.book-file-panel.open') !== null && document.querySelectorAll('.book-file-panel .bw-tab-label').length === 1"; timeout = 30.0)
        record("the paint can opens the style again", @TH.test_true reopened)
        kept = TH.wait_for(ctx, "$shown_editor.then((editor) => editor.getValue().includes('    editor_width = \"44ch\",'))"; timeout = 15.0)
        record("with what was saved", @TH.test_true kept)
        TH.click_mouse(ctx, ".file-panel-hide")
        record("the hide button closes the panel and keeps the file open",
               @TH.test_true (TH.wait_for(ctx, "!document.querySelector('.book-file-panel').classList.contains('open')"; timeout = 5.0) && length(files.editors) == 1))
        TH.click_mouse(ctx, ".small-button.toggle-files")
        record("the files button shows it again",
               @TH.test_true TH.wait_for(ctx, "document.querySelector('.book-file-panel').classList.contains('open')"; timeout = 5.0))
        TH.click_mouse(ctx, ".small-button.toggle-files")
        sleep(0.3)
    end

    TH.section("The buttons of a cell, with a mouse") do
        stamp = code_cells[1]
        hidden = TH.eval_js(ctx, "[...document.querySelectorAll('.hover-buttons')].every((b) => getComputedStyle(b).opacity === '0' && getComputedStyle(b).pointerEvents === 'none')")
        record("hidden, they take no clicks", @TH.test_true hidden)
        TH.move_mouse(ctx, "[id='$(stamp.uuid)'] .cell-editor")
        TH.wait_for(ctx, "document.querySelector('.bb-cell.bb-hover') !== null")
        shown = TH.eval_js(ctx, "[...document.querySelectorAll('.hover-buttons')].filter((b) => getComputedStyle(b).opacity === '1').length")
        record("the mouse over a cell shows that cell's buttons", @TH.test_eq shown 1)
        bar = TH.eval_js(ctx, "(() => { const b = [...document.querySelectorAll('.hover-buttons')].find((b) => getComputedStyle(b).opacity === '1'); const r = b.getBoundingClientRect(); const c = b.closest('.bb-cell').getBoundingClientRect(); return [r.right <= c.right, r.left >= c.left, Math.abs(r.top - c.top) < 30]; })()")
        record("at the upper right edge of the cell", @TH.test_eq bar Any[true, true, true])
        before = TH.eval_js(ctx, "document.getElementById('$(stamp.uuid)').querySelector('.cell-output').textContent")
        record("clicked the run button", @TH.test_true TH.click_mouse(ctx, ".bb-cell.bb-hover .run-cell"))
        ran = TH.wait_for(ctx, "document.getElementById('$(stamp.uuid)').querySelector('.cell-output').textContent !== $(TH.JSON.json(before))"; timeout = 15.0)
        record("the cell ran: its output is a new one", @TH.test_true ran)
        for (label, setting) in (("the output", stamp.editor.show_output), ("the code", stamp.editor.show_editor),
                                 ("what the cell printed", stamp.editor.show_logging))
            toggle = "[id='$(stamp.uuid)'] .hover-buttons button[title='Show or hide $label']"
            original = setting[]
            TH.click_mouse(ctx, toggle)
            record("The button for $label flips visibility", wait_until(() -> setting[] !== original))
            if label == "the output"
                output = "document.getElementById('$(stamp.uuid)').querySelector('.cell-output')"
                record("The collapsed output is invisible", TH.wait_for(ctx, """
                    getComputedStyle($output).visibility === 'hidden' && $output.getBoundingClientRect().height === 6
                    """))
            end
            TH.click_mouse(ctx, toggle)
            record("The button for $label restores visibility on a second click", wait_until(() -> setting[] === original))
        end
        TH.click_mouse(ctx, ".bb-cell.bb-hover .run-cell")
        TH.move_mouse(ctx, ".book-title")
        record("the buttons stay available while the run button keeps focus",
            TH.wait_for(ctx, "document.activeElement?.classList.contains('run-cell')"))
        TH.click_mouse(ctx, ".book-title")
        record("the buttons hide when the mouse and focus leave",
            TH.wait_for(ctx, "[...document.querySelectorAll('.hover-buttons')].every(b => getComputedStyle(b).opacity === '0')"))
    end

    TH.section("With a mouse, a click on text edits it") do
        editors = TH.dom_count(ctx, ".monaco-editor")
        record("clicked a paragraph", @TH.test_true TH.click_mouse(ctx, ".cell-output-markdown p"))
        editing = TH.wait_for(ctx, "document.querySelectorAll('.monaco-editor').length === $(editors + 1)"; timeout = 10.0)
        record("its source opens in an editor", @TH.test_true editing)
    end

    TH.section("No JS errors") do
        errors = TH.js_errors(ctx)
        record("no JS error ($(length(errors)))", @TH.test_eq length(errors) 0)
        isempty(errors) || foreach(println, errors)
    end

    TH.emit_screenshot(ctx; label = "file editor — after the checks")
finally
    TH.report!("Files beside the cells, and the style editor", results)
    TH.shutdown(ctx)
end
