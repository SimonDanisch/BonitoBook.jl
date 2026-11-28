# A book on a phone: a narrow window with a touch screen.
#
# What a finger has to be able to do, checked on the rendered page with real touch
# events (`TH.emulate_phone`, `TH.tap`, `TH.swipe`):
#   - scroll the cells by dragging from anywhere: text, code, an output, a plot.
#     Monaco and a plot with orbit controls claim every touch they get, so each of
#     them once kept the page from scrolling
#   - tap text without turning it into an editor
#   - tap code to edit it, and tap elsewhere to stop
#   - reach the buttons of a cell: a bar at the bottom of the screen for the
#     selected cell, with a button that runs it (there is no Shift+Enter)
#   - edit a text cell through that bar
#   - turn a 3D plot after tapping it
#   - jump to a heading through the outline
#   - open the menu, and edit the style of the book from it
isdefined(Main, :TH) || include(joinpath(@__DIR__, "helpers.jl"))

results = Pair{String,Bool}[]
record(name, ok) = push!(results, name => ok)

# The plot checks need WGLMakie in the environment the tests run in.
has_makie = Base.find_package("WGLMakie") !== nothing
has_makie || println("WGLMakie is not in this environment: the plot checks are left out")

paragraphs(section, n) = join(("Paragraph $i of $section: long enough to take a few lines on a phone " *
    "and to give the page something to scroll through." for i in 1:n), "\n\n")

plot_cells = has_makie ? """
## Plots

```julia (editor=true, logging=false, output=true)
using WGLMakie
lines(1:10, cumsum(randn(10)))
```

```julia (editor=true, logging=false, output=true)
lines([Point3f(cos(t), sin(t), t / 10) for t in 0:0.1:20])
```
""" : ""

tmp = mktempdir()
file = TH.write_book(tmp, "mobile"; body = """
# Mobile test

$(paragraphs("the introduction", 3))

## Code

```julia (editor=true, logging=false, output=true)
numbers = collect(1:5)
sum(numbers)
```

$(paragraphs("the code section", 2))

```julia (editor=true, logging=false, output=true)
string("stamp ", time_ns())
```

$(plot_cells)
## Text

$(paragraphs("the text section", 4))

### A subsection

$(paragraphs("the subsection", 4))
""")

ctx = TH.open_book(file)
book = ctx.book
code_cells = filter(cell -> cell.language == "julia", book.cells)
foreach(TH.cell_run_sync!, code_cells)
stamp_cell = code_cells[2]

# The state of the page that the checks below ask about, as one object.
page_state(ctx) = TH.eval_js(ctx, """
    (() => {
        const shown = [...document.querySelectorAll('.hover-buttons')].filter((b) => getComputedStyle(b).opacity === '1');
        const bar = shown.length === 1 ? shown[0].getBoundingClientRect() : null;
        return {
            editors: document.querySelectorAll('.monaco-editor').length,
            locked: document.querySelectorAll('.cell-editor .monaco-editor-div.bb-locked').length,
            selected: document.querySelectorAll('.bb-cell.bb-selected').length,
            editing: !!(document.activeElement && document.activeElement.closest('.cell-editor .monaco-editor')),
            bars: shown.length,
            bar: bar && {top: bar.top, bottom: bar.bottom, left: bar.left, right: bar.right},
            tappable_hidden_bars: [...document.querySelectorAll('.hover-buttons')].filter((b) =>
                getComputedStyle(b).opacity !== '1' && getComputedStyle(b).pointerEvents !== 'none').length,
        };
    })()
""")

"The text of the output of `cell`."
output_text(ctx, cell) = TH.eval_js(ctx, "document.getElementById('$(cell.uuid)').querySelector('.cell-output').textContent")

# A tap outside of every cell: on the toolbar, between the title and the buttons.
# It has to be well away from the cells, since the browser moves a tap that lands
# next to something clickable onto it (a tap on the page margin edits the cell
# beside it).
tap_outside(ctx) = TH.tap(ctx, TH.eval_js(ctx, "innerWidth") * 0.45, 24)

try
    TH.emulate_phone(ctx) do
        width, height = TH.eval_js(ctx, "[innerWidth, innerHeight]")

        TH.section("A phone: touch input, and everything inside the window") do
            record("the page sees a touch screen",
                   @TH.test_true TH.eval_js(ctx, "matchMedia('(pointer: coarse)').matches && matchMedia('(hover: none)').matches"))
            record("nothing is wider than the window",
                   @TH.test_true TH.eval_js(ctx, "document.documentElement.scrollWidth <= innerWidth && document.querySelector('.book-cells-area').scrollWidth <= innerWidth"))
            toolbar = TH.eval_js(ctx, """
                (() => {
                    const shown = [...document.querySelectorAll('.book-main-menu .small-button')].filter((b) => b.getBoundingClientRect().width > 0);
                    return {count: shown.length, right: Math.max(...shown.map((b) => b.getBoundingClientRect().right)),
                            smallest: Math.min(...shown.map((b) => Math.min(b.getBoundingClientRect().width, b.getBoundingClientRect().height)))};
                })()
            """)
            record("the toolbar keeps outline, run, stop and menu ($(toolbar["count"]) buttons)",
                   @TH.test_eq toolbar["count"] 4)
            record("the toolbar ends inside the window", @TH.test_true (toolbar["right"] <= width))
            record("its buttons are at least 40px for a finger ($(toolbar["smallest"]))",
                   @TH.test_true (toolbar["smallest"] >= 40))
        end

        TH.section("A finger dragged from anywhere scrolls the cells") do
            targets = ["text" => ".cell-output-markdown p", "code" => ".cell-editor .monaco-editor .view-lines",
                       "an output" => ".cell-output-julia"]
            for (name, selector) in targets
                moved = TH.scrolled_by(ctx, selector)
                record("dragging from $name scrolls ($(round(Int, moved))px)", @TH.test_true (moved > 100))
            end
        end

        TH.section("A tap on text selects the cell and edits nothing") do
            TH.eval_js(ctx, "document.querySelector('.book-cells-area').scrollTop = 0, 1")
            tap_outside(ctx)
            before = page_state(ctx)
            TH.tap(ctx, ".cell-output-markdown p")
            sleep(0.5)
            after = page_state(ctx)
            record("no editor appeared", @TH.test_eq after["editors"] before["editors"])
            record("the cell is selected", @TH.test_eq after["selected"] 1)
            record("exactly one cell shows its buttons", @TH.test_eq after["bars"] 1)
            bar = after["bar"]
            record("they are a bar at the bottom of the screen, inside the window",
                   @TH.test_true (bar !== nothing && bar["top"] > height / 2 && bar["bottom"] <= height &&
                                  bar["left"] >= 0 && bar["right"] <= width))
            record("the hidden buttons of the other cells take no taps",
                   @TH.test_eq after["tappable_hidden_bars"] 0)
            tap_outside(ctx)
            record("a tap outside selects nothing", @TH.test_eq page_state(ctx)["selected"] 0)
        end

        TH.section("A tap on code edits it, a tap outside ends that") do
            before = page_state(ctx)
            record("no cell is being edited", @TH.test_eq before["editing"] false)
            record("the editors of the cells take no touches (locked: $(before["locked"]))",
                   @TH.test_true (before["locked"] >= length(code_cells)))
            TH.tap(ctx, ".cell-editor .monaco-editor-div")
            sleep(0.6)
            editing = page_state(ctx)
            record("the keyboard focus is in the editor", @TH.test_eq editing["editing"] true)
            record("that editor takes touches now", @TH.test_eq editing["locked"] (before["locked"] - 1))
            tap_outside(ctx)
            sleep(0.5)
            after = page_state(ctx)
            record("after a tap outside nothing is edited", @TH.test_eq after["editing"] false)
            record("and the editor is locked again", @TH.test_eq after["locked"] before["locked"])
        end

        TH.section("The bar runs the selected cell") do
            TH.eval_js(ctx, "document.getElementById('$(stamp_cell.uuid)').scrollIntoView({block: 'center'}), 1")
            sleep(0.3)
            before = output_text(ctx, stamp_cell)
            box = TH.eval_js(ctx, "(() => { const r = document.getElementById('$(stamp_cell.uuid)').querySelector('.cell-output').getBoundingClientRect(); return [r.x + 40, r.y + r.height / 2]; })()")
            TH.tap(ctx, box[1], box[2])
            record("the cell is selected by a tap on its output", @TH.test_eq page_state(ctx)["selected"] 1)
            TH.tap(ctx, ".bb-cell.bb-selected .hover-buttons .run-cell")
            ran = TH.wait_for(ctx, "document.getElementById('$(stamp_cell.uuid)').querySelector('.cell-output').textContent !== $(TH.JSON.json(before))"; timeout = 15.0)
            record("its output is a new one", @TH.test_true ran)
            tap_outside(ctx)
        end

        TH.section("A text cell is edited through the bar") do
            TH.eval_js(ctx, "document.querySelector('.book-cells-area').scrollTop = 0, 1")
            sleep(0.3)
            TH.tap(ctx, ".cell-output-markdown p")
            TH.tap(ctx, ".bb-cell.bb-selected .hover-buttons .toggle-button")      # the first toggle: the code
            shown = TH.wait_for(ctx, "document.querySelector('.bb-cell.bb-selected .monaco-editor') !== null"; timeout = 10.0)
            record("the code button shows the source of the text", @TH.test_true shown)
            sleep(0.6)
            TH.tap(ctx, ".bb-cell.bb-selected .monaco-editor-div")
            sleep(0.6)
            record("a tap on it starts editing", @TH.test_eq page_state(ctx)["editing"] true)
            TH.insert_text(ctx, "TYPED-ON-A-PHONE ")
            sleep(0.3)
            tap_outside(ctx)
            rendered = TH.wait_for(ctx, "[...document.querySelectorAll('.cell-output-markdown')].some((o) => o.textContent.includes('TYPED-ON-A-PHONE') && o.getBoundingClientRect().height > 0)"; timeout = 15.0)
            record("after a tap outside the text is rendered with what was typed", @TH.test_true rendered)
            record("and the book has it", @TH.test_true any(cell -> occursin("TYPED-ON-A-PHONE", cell.editor.source[]), book.cells))
        end

        if has_makie
            TH.section("Plots: dragging scrolls, a tapped 3D plot takes the touches") do
                plots_ready = TH.wait_for(ctx, "document.querySelectorAll('.cell-output canvas').length >= 2"; timeout = 60.0)
                record("both plots are on the page", @TH.test_true plots_ready)
                sleep(1.0)
                sizes = TH.eval_js(ctx, "[...document.querySelectorAll('.cell-output canvas')].map((c) => { const r = c.getBoundingClientRect(); return [r.width, r.height, c.width / c.height]; })")
                record("the plots are scaled into the window, keeping their proportions",
                       @TH.test_true all(size -> size[1] <= width && abs(size[1] / size[2] - size[3]) < 0.02, sizes))
                # the canvases get marks to tell them apart
                TH.eval_js(ctx, "[...document.querySelectorAll('.cell-output canvas')].forEach((c, i) => c.dataset.plot = i), 1")
                flat, orbit = "canvas[data-plot='0']", "canvas[data-plot='1']"
                moved = TH.scrolled_by(ctx, flat)
                record("dragging from the 2D plot scrolls ($(round(Int, moved))px)", @TH.test_true (moved > 100))
                record("the 3D plot handles touches itself (`touch-action: none` inline)",
                       @TH.test_eq TH.eval_js(ctx, "document.querySelector($(TH.JSON.json(orbit))).style.touchAction") "none")
                moved = TH.scrolled_by(ctx, orbit)
                record("dragging from the 3D plot scrolls all the same ($(round(Int, moved))px)", @TH.test_true (moved > 100))
                TH.eval_js(ctx, "document.querySelector($(TH.JSON.json(orbit))).scrollIntoView({block: 'center'}), 1")
                sleep(0.3)
                TH.tap(ctx, orbit)
                record("a tap makes the 3D plot the active one",
                       @TH.test_true TH.eval_js(ctx, "document.querySelector($(TH.JSON.json(orbit))).classList.contains('bb-active')"))
                moved = TH.scrolled_by(ctx, orbit)
                record("now a drag on it turns the plot and scrolls nothing ($(round(Int, moved))px)", @TH.test_eq moved 0)
                tap_outside(ctx)
                record("a tap outside gives the touches back to the page",
                       @TH.test_eq TH.eval_js(ctx, "document.querySelectorAll('canvas.bb-active').length") 0)
                TH.tap(ctx, flat)
                record("a 2D plot has nothing to take over: a tap leaves it as it is",
                       @TH.test_eq TH.eval_js(ctx, "document.querySelectorAll('canvas.bb-active').length") 0)
                tap_outside(ctx)
            end
        end

        TH.section("The outline jumps to a heading") do
            TH.eval_js(ctx, "document.querySelector('.book-cells-area').scrollTop = 0, 1")
            TH.tap(ctx, ".book-outline-button")
            listed = TH.eval_js(ctx, "[...document.querySelectorAll('.book-outline.open .book-outline-item')].map((i) => i.textContent)")
            headings = TH.eval_js(ctx, "[...document.querySelectorAll('.cell-output-markdown :is(h1, h2, h3)')].map((h) => h.textContent)")
            record("it lists the headings of the book ($(length(listed)))",
                   @TH.test_true (length(listed) >= 4 && listed == headings))
            sheet = TH.dom_rect(ctx, ".book-outline-sheet")
            record("as a drawer inside the window", @TH.test_true (sheet["left"] >= 0 && sheet["right"] <= width && sheet["h"] > height / 2))
            TH.tap(ctx, ".book-outline-item.level-3")
            arrived = TH.wait_for(ctx, """
                (() => {
                    const heading = [...document.querySelectorAll('.cell-output-markdown h3')].find((h) => h.textContent === 'A subsection');
                    const top = heading.getBoundingClientRect().top;
                    return top > 0 && top < 160 && !document.querySelector('.book-outline').classList.contains('open');
                })()
            """; timeout = 5.0)
            record("a tap on an entry scrolls its heading to the top and closes the outline", @TH.test_true arrived)
        end

        TH.section("The menu, and the style of the book edited from it") do
            TH.tap(ctx, ".book-more-menu .bw-menu-trigger")
            list = TH.eval_js(ctx, """
                (() => {
                    const list = document.querySelector('.book-more-menu .bw-menu-list');
                    const r = list.getBoundingClientRect();
                    return {shown: getComputedStyle(list).display !== 'none', left: r.left, right: r.right, bottom: r.bottom,
                            entries: [...list.querySelectorAll('.bw-menu-item')].filter((i) => i.getBoundingClientRect().height > 0).length};
                })()
            """)
            record("the menu opens inside the window",
                   @TH.test_true (list["shown"] && list["left"] >= 0 && list["right"] <= width && list["bottom"] <= height))
            record("with the style, the files, the exports and the settings ($(list["entries"]) entries)",
                   @TH.test_eq list["entries"] 10)
            TH.tap(ctx, ".bw-menu-item.edit-style")
            opened = TH.wait_for(ctx, "document.querySelector('.book-file-panel.open .monaco-editor') !== null"; timeout = 30.0)
            record("its style entry opens the style file", @TH.test_true opened)
            sleep(1.0)
            panel = TH.dom_rect(ctx, ".book-file-panel")
            toolbar = TH.dom_rect(ctx, ".book-menu-container")
            covered = (round.(Int, (panel["left"], panel["top"], panel["right"], panel["bottom"])), round(Int, toolbar["bottom"]))
            record("the files cover the cells, below the toolbar ($(covered) in $(width)x$(height))",
                   @TH.test_true (abs(panel["left"]) <= 1 && abs(panel["right"] - width) <= 1 &&
                                  abs(panel["top"] - toolbar["bottom"]) <= 2 && abs(panel["bottom"] - height) <= 1))
            record("in a tab named after the file",
                   @TH.test_eq TH.eval_js(ctx, "[...document.querySelectorAll('.book-file-panel .bw-tab-label')].map((t) => t.textContent)") Any["style.jl"])
            edited = TH.eval_js(ctx, """
                document.querySelector('.book-file-panel .monaco-editor-div')._editor_instance.then((editor) => {
                    editor.setValue(editor.getValue().replace('    # editor_width = "90ch",', '    editor_width = "33ch",'));
                    return editor.getValue().includes('    editor_width = "33ch",');
                })
            """)
            record("the template is there to edit", @TH.test_true edited)
            TH.tap(ctx, ".file-panel-save")
            applied = TH.wait_for(ctx, "getComputedStyle(document.documentElement).getPropertyValue('--editor-width').trim() === '33ch'"; timeout = 30.0)
            record("saving restyles the page", @TH.test_true applied)
            TH.tap(ctx, ".file-panel-hide")
            hidden = TH.wait_for(ctx, "!document.querySelector('.book-file-panel').classList.contains('open')"; timeout = 5.0)
            record("the close button brings the cells back", @TH.test_true hidden)
        end

        TH.emit_screenshot(ctx; label = "mobile — after the checks")
    end

    TH.section("No JS errors on the phone") do
        errors = TH.js_errors(ctx)
        record("no JS error ($(length(errors)))", @TH.test_eq length(errors) 0)
        isempty(errors) || foreach(println, errors)
    end
finally
    TH.report!("A book on a phone", results)
    TH.shutdown(ctx)
end
